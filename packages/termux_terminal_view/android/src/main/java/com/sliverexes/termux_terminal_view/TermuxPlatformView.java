package com.sliverexes.termux_terminal_view;

import android.app.AlertDialog;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.util.Log;
import android.view.ContextMenu;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.inputmethod.InputMethodManager;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.termux.terminal.KeyHandler;
import com.termux.terminal.RemoteTerminalSession;
import com.termux.terminal.TerminalEmulator;
import com.termux.terminal.TerminalSession;
import com.termux.terminal.TerminalSessionClient;
import com.termux.terminal.TextStyle;
import com.termux.view.TerminalRenderer;
import com.termux.view.TerminalView;
import com.termux.view.TerminalViewClient;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.platform.PlatformView;

import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * One Termux {@link TerminalView} backed by a {@link RemoteTerminalSession}, driven from Dart over a
 * per-view MethodChannel. Also the view client and session client (Termux-like defaults).
 */
final class TermuxPlatformView implements PlatformView, MethodChannel.MethodCallHandler,
    RemoteTerminalSession.Listener, TerminalSessionClient, TerminalViewClient {

    private static final String TAG = "TermuxPlatformView";
    private static final int BELL_NONE = 0, BELL_VIBRATE = 1, BELL_VISUAL = 2;
    private static final long BELL_MIN_GAP_MS = 250;
    /** At most one remote (OSC 52) clipboard write per this time; the rest are dropped. */
    private static final long OSC52_MIN_GAP_MS = 1000;
    private static final int MOD_OFF = 0, MOD_LOCKED = 2;
    private static final Pattern URL_PATTERN = Pattern.compile("(?:https?|ftp|ssh|git|file)://[^\\s\"'<>`]{1,2048}");

    private final Context context;
    private final MethodChannel channel;
    private final FlutterPlugin.FlutterAssets assets;
    private final TerminalView view;
    private final RemoteTerminalSession session;
    /** Set when the session is kept per tab (see {@link SessionRegistry}). */
    @Nullable private final String sessionId;
    private final boolean sessionReused;

    private float density;
    private float fontSizeDp = 13f;
    private int cursorStyle = TerminalEmulator.TERMINAL_CURSOR_STYLE_BLOCK;
    private int cursorBlinkRate = 0;
    private int bellMode = BELL_VIBRATE;
    private long lastBellUptime = -BELL_MIN_GAP_MS;
    private boolean charBasedInput = true;
    private boolean allowOsc52 = true;
    private long lastOsc52Uptime = -OSC52_MIN_GAP_MS;
    private int ctrlState = MOD_OFF, altState = MOD_OFF;
    private boolean disposed = false;

    TermuxPlatformView(Context context, int viewId, BinaryMessenger messenger,
                       FlutterPlugin.FlutterAssets assets, @Nullable Map<String, Object> params) {
        this.context = context;
        this.assets = assets;
        this.density = context.getResources().getDisplayMetrics().density;
        channel = new MethodChannel(messenger, TermuxTerminalViewPlugin.VIEW_TYPE + "/view_" + viewId);
        channel.setMethodCallHandler(this);

        int scrollback = 5000;
        if (params != null && params.get("scrollback") instanceof Number) {
            scrollback = ((Number) params.get("scrollback")).intValue();
        }
        sessionId = params != null && params.get("sessionId") instanceof String
            ? (String) params.get("sessionId") : null;
        if (sessionId != null) {
            SessionRegistry.Lease lease = SessionRegistry.acquire(sessionId, this, scrollback, this, this);
            session = lease.session;
            sessionReused = lease.reused;
        } else {
            session = new RemoteTerminalSession(scrollback, this, this);
            sessionReused = false;
        }

        view = new TerminalView(context, null);
        view.setFocusable(true);
        view.setFocusableInTouchMode(true);
        view.setDefaultFocusHighlightEnabled(false);
        view.setTerminalViewClient(this);
        view.setOnCreateContextMenuListener(this::onCreateContextMenu);

        if (params != null) applyConfig(params, true);
        view.removeCallbacks(applyFontSize);
        appliedTextPx = Math.round(fontSizeDp * density);
        view.setTextSize(appliedTextPx);
        view.attachSession(session);
        applyCursorBlink();
    }

    // ----- Config -----------------------------------------------------------------------------

    private void applyConfig(Map<String, Object> p, boolean initial) {
        if (p.get("fontSize") instanceof Number) setFontSize(((Number) p.get("fontSize")).doubleValue());
        if (p.get("typeface") instanceof String) setTypeface((String) p.get("typeface"));
        if (p.get("colors") instanceof Map) setColors(asMap(p.get("colors")));
        if (p.get("cursorStyle") instanceof Number) setCursorStyle(((Number) p.get("cursorStyle")).intValue());
        if (p.get("cursorBlinkRate") instanceof Number) cursorBlinkRate = ((Number) p.get("cursorBlinkRate")).intValue();
        if (p.get("boldAsBright") instanceof Boolean) TerminalRenderer.sBoldAsBright = (Boolean) p.get("boldAsBright");
        if (p.get("bell") instanceof Number) bellMode = ((Number) p.get("bell")).intValue();
        if (p.get("charBasedInput") instanceof Boolean) charBasedInput = (Boolean) p.get("charBasedInput");
        if (p.get("allowOsc52") instanceof Boolean) allowOsc52 = (Boolean) p.get("allowOsc52");
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> asMap(Object o) {
        return (Map<String, Object>) o;
    }

    /** Pinch steps arrive in bursts; each size change reflows the whole scrollback, so apply the last one once. */
    private static final long FONT_DEBOUNCE_MS = 120;
    private int appliedTextPx = -1;
    // A method reference, not a lambda: a lambda body may not name the blank final field `view` in an initializer.
    private final Runnable applyFontSize = this::applyFontSizeNow;

    private void applyFontSizeNow() {
        if (disposed) return;
        int px = Math.round(fontSizeDp * density);
        if (px == appliedTextPx) return;
        appliedTextPx = px;
        view.setTextSize(px);
        view.invalidate();
    }

    private void setFontSize(double dp) {
        fontSizeDp = (float) dp;
        view.removeCallbacks(applyFontSize);
        view.postDelayed(applyFontSize, FONT_DEBOUNCE_MS);
    }

    private void setTypeface(String assetKey) {
        try {
            String path = assets.getAssetFilePathByName(assetKey);
            Typeface tf = Typeface.createFromAsset(context.getAssets(), path);
            // setTypeface needs a renderer; setTextSize creates it.
            if (view.mRenderer == null) view.setTextSize(Math.round(fontSizeDp * density));
            view.setTypeface(tf);
        } catch (Exception e) {
            Log.w(TAG, "Cannot load typeface " + assetKey, e);
        }
    }

    private void setColors(Map<String, Object> c) {
        int[] scheme = session.getDefaultColors();
        Object palette = c.get("palette");
        if (palette instanceof List) {
            List<?> l = (List<?>) palette;
            for (int i = 0; i < l.size() && i < 16; i++) {
                if (l.get(i) instanceof Number) scheme[i] = ((Number) l.get(i)).intValue();
            }
        }
        if (c.get("foreground") instanceof Number) scheme[TextStyle.COLOR_INDEX_FOREGROUND] = ((Number) c.get("foreground")).intValue();
        if (c.get("background") instanceof Number) scheme[TextStyle.COLOR_INDEX_BACKGROUND] = ((Number) c.get("background")).intValue();
        if (c.get("cursor") instanceof Number) scheme[TextStyle.COLOR_INDEX_CURSOR] = ((Number) c.get("cursor")).intValue();
        session.setDefaultColors(scheme);
        // Tabs without a view keep their own copy: a theme change reaches them here.
        SessionRegistry.applyColorsToDetached(scheme);
        if (session.getEmulator() != null) view.onScreenUpdated();
    }

    private void setCursorStyle(int style) {
        cursorStyle = style;
        TerminalEmulator emulator = session.getEmulator();
        if (emulator != null) {
            emulator.setCursorStyle();
            view.invalidate();
        }
    }

    private void applyCursorBlink() {
        if (view.setTerminalCursorBlinkerRate(cursorBlinkRate) && cursorBlinkRate > 0) {
            view.setTerminalCursorBlinkerState(true, true);
        }
    }

    // ----- Dart -> native -----------------------------------------------------------------------

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        if (disposed) {
            result.success(null);
            return;
        }
        switch (call.method) {
            case "write": {
                byte[] data = call.arguments();
                if (data != null) session.appendOutput(data, 0, data.length);
                result.success(null);
                break;
            }
            case "configure": {
                Map<String, Object> p = asMap(call.arguments());
                applyConfig(p, false);
                if (p.containsKey("cursorBlinkRate")) applyCursorBlink();
                result.success(null);
                break;
            }
            case "setModifiers":
                ctrlState = call.argument("ctrl");
                altState = call.argument("alt");
                result.success(null);
                break;
            case "sendKey":
                result.success(sendKey((String) call.argument("key"),
                    Boolean.TRUE.equals(call.argument("ctrl")), Boolean.TRUE.equals(call.argument("alt"))));
                break;
            case "copySelection": {
                String text = view.getSelectedText();
                if (text != null && !text.isEmpty()) copyToClipboard(text);
                view.stopTextSelectionMode();
                result.success(text);
                break;
            }
            case "paste":
                onPasteTextFromClipboard(session);
                result.success(null);
                break;
            case "clearSelection":
                view.stopTextSelectionMode();
                result.success(null);
                break;
            case "scrollToBottom":
                view.setTopRow(0);
                view.onScreenUpdated();
                result.success(null);
                break;
            case "reset":
                if (session.getEmulator() != null) session.reset();
                result.success(null);
                break;
            case "finish":
                session.markFinished();
                result.success(null);
                break;
            case "showKeyboard":
                showKeyboard();
                result.success(null);
                break;
            case "hideKeyboard":
                hideKeyboard();
                result.success(null);
                break;
            case "sessionState":
                result.success(sessionReused);
                break;
            case "getSize": {
                TerminalEmulator e = session.getEmulator();
                result.success(e == null ? null : java.util.Arrays.asList(e.mColumns, e.mRows));
                break;
            }
            default:
                result.notImplemented();
        }
    }

    private boolean sendKey(String name, boolean ctrl, boolean alt) {
        if (session.getEmulator() == null) return false;
        int code = keyCodeFor(name);
        if (code == 0) return false;
        int mod = (ctrl ? KeyHandler.KEYMOD_CTRL : 0) | (alt ? KeyHandler.KEYMOD_ALT : 0);
        return view.handleKeyCode(code, mod);
    }

    private static int keyCodeFor(String name) {
        switch (name) {
            case "escape": return KeyEvent.KEYCODE_ESCAPE;
            case "tab": return KeyEvent.KEYCODE_TAB;
            case "enter": return KeyEvent.KEYCODE_ENTER;
            case "backspace": return KeyEvent.KEYCODE_DEL;
            case "delete": return KeyEvent.KEYCODE_FORWARD_DEL;
            case "insert": return KeyEvent.KEYCODE_INSERT;
            case "arrowUp": return KeyEvent.KEYCODE_DPAD_UP;
            case "arrowDown": return KeyEvent.KEYCODE_DPAD_DOWN;
            case "arrowLeft": return KeyEvent.KEYCODE_DPAD_LEFT;
            case "arrowRight": return KeyEvent.KEYCODE_DPAD_RIGHT;
            case "home": return KeyEvent.KEYCODE_MOVE_HOME;
            case "end": return KeyEvent.KEYCODE_MOVE_END;
            case "pageUp": return KeyEvent.KEYCODE_PAGE_UP;
            case "pageDown": return KeyEvent.KEYCODE_PAGE_DOWN;
            default:
                if (name.matches("f([1-9]|1[0-2])")) {
                    return KeyEvent.KEYCODE_F1 + Integer.parseInt(name.substring(1)) - 1;
                }
                return 0;
        }
    }

    private void showKeyboard() {
        view.requestFocus();
        view.post(() -> {
            InputMethodManager imm = (InputMethodManager) context.getSystemService(Context.INPUT_METHOD_SERVICE);
            if (imm != null) imm.showSoftInput(view, InputMethodManager.SHOW_IMPLICIT);
        });
    }

    private void hideKeyboard() {
        InputMethodManager imm = (InputMethodManager) context.getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm != null) imm.hideSoftInputFromWindow(view.getWindowToken(), 0);
    }

    // ----- Native -> Dart -----------------------------------------------------------------------

    private void emit(String method, Object args) {
        if (!disposed) channel.invokeMethod(method, args);
    }

    @Override
    public void onInput(byte[] data) {
        emit("input", data);
    }

    @Override
    public void onResize(int columns, int rows) {
        emit("resize", java.util.Arrays.asList(columns, rows));
    }

    // ----- Clipboard and menus ------------------------------------------------------------------

    private boolean copyToClipboard(String text) {
        ClipboardManager cm = (ClipboardManager) context.getSystemService(Context.CLIPBOARD_SERVICE);
        if (cm == null) return false;
        try {
            cm.setPrimaryClip(ClipData.newPlainText("", text));
            return true;
        } catch (RuntimeException e) {
            // A very large clip can exceed the binder transaction limit.
            Log.w(TAG, "Cannot set the clipboard (" + text.length() + " chars)", e);
            return false;
        }
    }

    /** The remote side wrote the clipboard (OSC 52): only when allowed, and Dart is told so it can say so. */
    @Override
    public void onRemoteCopy(String text) {
        if (!allowOsc52 || text == null || text.isEmpty()) return;
        long now = android.os.SystemClock.uptimeMillis();
        if (now - lastOsc52Uptime < OSC52_MIN_GAP_MS) {
            Log.w(TAG, "Dropped an OSC 52 clipboard write (" + text.length() + " chars): more than one per second");
            return;
        }
        lastOsc52Uptime = now;
        if (copyToClipboard(text)) emit("remoteCopied", text.length());
    }

    private void onCreateContextMenu(ContextMenu menu, View v, ContextMenu.ContextMenuInfo info) {
        menu.add(0, 1, 0, "Select URL").setOnMenuItemClickListener(i -> {
            showUrlSelection();
            return true;
        });
        menu.add(0, 2, 0, "Share text").setOnMenuItemClickListener(i -> {
            shareText();
            return true;
        });
        menu.add(0, 3, 0, "Reset terminal").setOnMenuItemClickListener(i -> {
            if (session.getEmulator() != null) session.reset();
            view.unsetStoredSelectedText();
            return true;
        });
    }

    private String transcriptText() {
        TerminalEmulator e = session.getEmulator();
        if (e == null) return "";
        String t = e.getScreen().getTranscriptTextWithFullLinesJoined();
        return t == null ? "" : t.trim();
    }

    private void shareText() {
        String stored = view.getStoredSelectedText();
        String text = stored != null && !stored.isEmpty() ? stored : transcriptText();
        view.unsetStoredSelectedText();
        if (text.length() > 100_000) text = text.substring(text.length() - 100_000);
        Intent send = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text);
        startChooser(send);
    }

    private void startChooser(Intent send) {
        try {
            Intent chooser = Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            context.startActivity(chooser);
        } catch (Exception e) {
            Log.w(TAG, "share failed", e);
        }
    }

    private void showUrlSelection() {
        view.unsetStoredSelectedText();
        LinkedHashSet<String> found = new LinkedHashSet<>();
        Matcher m = URL_PATTERN.matcher(transcriptText());
        while (m.find()) {
            String url = m.group();
            int end = url.length();
            while (end > 0 && ".,;:!?)]".indexOf(url.charAt(end - 1)) >= 0) end--;
            found.add(url.substring(0, end));
        }
        final List<String> urls = new ArrayList<>(found);
        java.util.Collections.reverse(urls); // newest first
        if (urls.isEmpty()) {
            new AlertDialog.Builder(context).setMessage("No URLs found").setPositiveButton(android.R.string.ok, null).show();
            return;
        }
        new AlertDialog.Builder(context)
            .setTitle("Select URL")
            .setItems(urls.toArray(new CharSequence[0]), (d, which) -> {
                try {
                    context.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(urls.get(which)))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                } catch (Exception e) {
                    Log.w(TAG, "open url failed", e);
                }
            })
            .show();
    }

    // ----- PlatformView -------------------------------------------------------------------------

    @Override
    public View getView() {
        return view;
    }

    @Override
    public void dispose() {
        disposed = true;
        view.removeCallbacks(applyFontSize);
        channel.setMethodCallHandler(null);
        view.setTerminalCursorBlinkerState(false, false);
        if (sessionId != null) {
            SessionRegistry.detach(sessionId, this);
        } else {
            session.finishIfRunning();
        }
    }

    // ----- TerminalSessionClient ----------------------------------------------------------------

    @Override
    public void onTextChanged(@NonNull TerminalSession changedSession) {
        view.onScreenUpdated();
    }

    @Override
    public void onTitleChanged(@NonNull TerminalSession changedSession) {
        emit("title", changedSession.getTitle());
    }

    @Override
    public void onSessionFinished(@NonNull TerminalSession finishedSession) {
    }

    @Override
    public void onCopyTextToClipboard(@NonNull TerminalSession s, String text) {
        if (text != null && !text.isEmpty()) copyToClipboard(text);
    }

    @Override
    public void onPasteTextFromClipboard(@Nullable TerminalSession s) {
        ClipboardManager cm = (ClipboardManager) context.getSystemService(Context.CLIPBOARD_SERVICE);
        if (cm == null || !cm.hasPrimaryClip() || cm.getPrimaryClip() == null || cm.getPrimaryClip().getItemCount() == 0) return;
        CharSequence text = cm.getPrimaryClip().getItemAt(0).coerceToText(context);
        TerminalEmulator emulator = session.getEmulator();
        if (emulator != null && text != null && text.length() > 0) emulator.paste(text.toString());
    }

    @Override
    public void onBell(@NonNull TerminalSession s) {
        // Same minimum gap as Termux's BellHandler: a BEL flood must not queue binder calls.
        long now = android.os.SystemClock.uptimeMillis();
        if (now - lastBellUptime < BELL_MIN_GAP_MS) return;
        lastBellUptime = now;
        if (bellMode == BELL_VIBRATE) {
            Vibrator vib = (Vibrator) context.getSystemService(Context.VIBRATOR_SERVICE);
            if (vib != null && vib.hasVibrator()) {
                if (Build.VERSION.SDK_INT >= 26) {
                    vib.vibrate(VibrationEffect.createOneShot(50, VibrationEffect.DEFAULT_AMPLITUDE));
                } else {
                    vib.vibrate(50);
                }
            }
        } else if (bellMode == BELL_VISUAL) {
            view.setAlpha(0.6f);
            view.animate().alpha(1f).setDuration(150).start();
        }
    }

    @Override
    public void onColorsChanged(@NonNull TerminalSession s) {
        view.onScreenUpdated();
    }

    @Override
    public void onTerminalCursorStateChange(boolean state) {
    }

    @Override
    public Integer getTerminalCursorStyle() {
        return cursorStyle;
    }

    // ----- TerminalViewClient -------------------------------------------------------------------

    @Override
    public float onScale(float scale) {
        // Termux: step the font size by one when the pinch passes +-10 %.
        if (scale < 0.9f || scale > 1.1f) {
            float next = fontSizeDp + (scale > 1f ? 1f : -1f);
            emit("fontSizeStep", (double) next);
            return 1.0f;
        }
        return scale;
    }

    @Override
    public void onSingleTapUp(MotionEvent e) {
        TerminalEmulator term = session.getEmulator();
        if (term != null && !term.isMouseTrackingActive() && !e.isFromSource(android.view.InputDevice.SOURCE_MOUSE)) {
            showKeyboard();
        }
    }

    @Override
    public boolean shouldBackButtonBeMappedToEscape() {
        return false;
    }

    @Override
    public boolean shouldEnforceCharBasedInput() {
        return charBasedInput;
    }

    @Override
    public boolean shouldUseCtrlSpaceWorkaround() {
        return false;
    }

    @Override
    public boolean isTerminalViewSelected() {
        return true;
    }

    @Override
    public void copyModeChanged(boolean copyMode) {
        emit("selection", copyMode);
    }

    @Override
    public boolean onKeyDown(int keyCode, KeyEvent e, TerminalSession s) {
        return false; // Termux default: volume keys are not arrows, nothing is intercepted.
    }

    @Override
    public boolean onKeyUp(int keyCode, KeyEvent e) {
        return false;
    }

    @Override
    public boolean onLongPress(MotionEvent event) {
        return false; // let the view start text selection
    }

    private boolean readModifier(boolean isCtrl) {
        int state = isCtrl ? ctrlState : altState;
        if (state == MOD_OFF) return false;
        if (state != MOD_LOCKED) {
            if (isCtrl) ctrlState = MOD_OFF; else altState = MOD_OFF;
        }
        emit("modifierUsed", isCtrl ? "ctrl" : "alt");
        return true;
    }

    @Override
    public boolean readControlKey() {
        return readModifier(true);
    }

    @Override
    public boolean readAltKey() {
        return readModifier(false);
    }

    @Override
    public boolean readShiftKey() {
        return false;
    }

    @Override
    public boolean readFnKey() {
        return false;
    }

    @Override
    public boolean onCodePoint(int codePoint, boolean ctrlDown, TerminalSession s) {
        return false;
    }

    @Override
    public void onEmulatorSet() {
        TerminalEmulator e = session.getEmulator();
        if (e != null) e.setCursorStyle();
        if (cursorBlinkRate > 0) view.setTerminalCursorBlinkerState(true, true);
    }

    @Override public void logError(String tag, String message) { Log.e(tag, message); }
    @Override public void logWarn(String tag, String message) { Log.w(tag, message); }
    @Override public void logInfo(String tag, String message) { Log.i(tag, message); }
    @Override public void logDebug(String tag, String message) { Log.d(tag, message); }
    @Override public void logVerbose(String tag, String message) { }
    @Override public void logStackTraceWithMessage(String tag, String message, Exception e) { Log.e(tag, message, e); }
    @Override public void logStackTrace(String tag, Exception e) { Log.e(tag, "error", e); }
}
