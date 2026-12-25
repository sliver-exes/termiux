package com.sliverexes.termux_terminal_view;

import androidx.annotation.NonNull;

import com.termux.terminal.RemoteTerminalSession;
import com.termux.terminal.TerminalEmulator;
import com.termux.terminal.TerminalSession;
import com.termux.terminal.TerminalSessionClient;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;

/**
 * Keeps the native session of a tab alive while its platform view is gone, so a tab switch can
 * re-attach the same emulator (screen, scrollback and modes) instead of replaying raw output.
 * Main thread only, like the rest of the terminal code.
 */
final class SessionRegistry {

    static final class Lease {
        final RemoteTerminalSession session;
        /** False when the session was created by this call. */
        final boolean reused;

        Lease(RemoteTerminalSession session, boolean reused) {
            this.session = session;
            this.reused = reused;
        }
    }

    /** Where replies to terminal queries go while no view shows a session (set by the plugin). */
    interface ReplySink {
        void onDetachedInput(String id, byte[] data);
    }

    private static ReplySink replySink;

    static void setReplySink(ReplySink sink) {
        replySink = sink;
    }

    private static final class Entry {
        final RemoteTerminalSession session;
        final Detached detached;
        Object owner;

        Entry(String id, RemoteTerminalSession session, Object owner) {
            this.session = session;
            this.detached = new Detached(id);
            this.owner = owner;
        }
    }

    private static final Map<String, Entry> ENTRIES = new HashMap<>();

    /** Receives the session's callbacks while no view shows it. */
    private static final class Detached implements TerminalSessionClient, RemoteTerminalSession.Listener {
        private final String id;

        Detached(String id) {
            this.id = id;
        }

        /** Replies to DA, CPR, OSC colour queries and the like: the shell still waits for them. */
        @Override public void onInput(byte[] data) {
            ReplySink sink = replySink;
            if (sink != null) sink.onDetachedInput(id, data);
        }
        @Override public void onResize(int columns, int rows) { }
        /** New output scrolls a shown view to the bottom; do the same for the saved position. */
        @Override public void onTextChanged(@NonNull TerminalSession s) {
            TerminalEmulator e = s.getEmulator();
            if (e == null) return;
            e.setTopRow(0);
            e.clearScrollCounter();
        }
        @Override public void onTitleChanged(@NonNull TerminalSession s) { }
        @Override public void onSessionFinished(@NonNull TerminalSession s) { }
        @Override public void onCopyTextToClipboard(@NonNull TerminalSession s, String text) { }
        @Override public void onPasteTextFromClipboard(TerminalSession s) { }
        @Override public void onBell(@NonNull TerminalSession s) { }
        @Override public void onColorsChanged(@NonNull TerminalSession s) { }
        @Override public void onTerminalCursorStateChange(boolean state) { }
        @Override public Integer getTerminalCursorStyle() { return null; }
        @Override public void logError(String tag, String message) { }
        @Override public void logWarn(String tag, String message) { }
        @Override public void logInfo(String tag, String message) { }
        @Override public void logDebug(String tag, String message) { }
        @Override public void logVerbose(String tag, String message) { }
        @Override public void logStackTraceWithMessage(String tag, String message, Exception e) { }
        @Override public void logStackTrace(String tag, Exception e) { }
    }

    private SessionRegistry() {
    }

    /** The session for [id], created on first use; [owner] gets its callbacks from now on. */
    static Lease acquire(String id, Object owner, int scrollback,
                         TerminalSessionClient client, RemoteTerminalSession.Listener listener) {
        Entry e = ENTRIES.get(id);
        if (e == null) {
            RemoteTerminalSession session = new RemoteTerminalSession(scrollback, client, listener);
            ENTRIES.put(id, new Entry(id, session, owner));
            return new Lease(session, false);
        }
        e.owner = owner;
        e.session.setListener(listener);
        e.session.updateTerminalSessionClient(client);
        return new Lease(e.session, true);
    }

    /** The view [owner] is gone; the session stays. A newer owner is left alone. */
    static void detach(String id, Object owner) {
        Entry e = ENTRIES.get(id);
        if (e == null || e.owner != owner) return;
        unbind(e);
    }

    /** Remote output for a session that has no view right now. False when there is no such session. */
    static boolean write(String id, byte[] data) {
        Entry e = ENTRIES.get(id);
        if (e == null) return false;
        e.session.appendOutput(data, 0, data.length);
        return true;
    }

    /** A theme change: sessions without a view take the new defaults too (shown ones get their own configure). */
    static void applyColorsToDetached(int[] scheme) {
        for (Entry e : ENTRIES.values()) {
            if (e.owner == null) e.session.setDefaultColors(scheme);
        }
    }

    static boolean contains(String id) {
        return ENTRIES.containsKey(id);
    }

    /** The tab is closed: end the session and forget it. */
    static void release(String id) {
        Entry e = ENTRIES.remove(id);
        if (e == null) return;
        unbind(e);
        e.session.finishIfRunning();
    }

    static void clear() {
        for (String id : new ArrayList<>(ENTRIES.keySet())) release(id);
    }

    private static void unbind(Entry e) {
        e.owner = null;
        e.session.setListener(e.detached);
        e.session.updateTerminalSessionClient(e.detached);
    }
}
