package com.termux.terminal;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Before;
import org.junit.Test;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

public class RemoteTerminalSessionTest {

    private static class NoopClient implements TerminalSessionClient {
        int textChanged = 0;
        @Override public void onTextChanged(TerminalSession s) { textChanged++; }
        @Override public void onTitleChanged(TerminalSession s) { }
        @Override public void onSessionFinished(TerminalSession s) { }
        @Override public void onCopyTextToClipboard(TerminalSession s, String t) { }
        @Override public void onPasteTextFromClipboard(TerminalSession s) { }
        @Override public void onBell(TerminalSession s) { }
        @Override public void onColorsChanged(TerminalSession s) { }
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

    private NoopClient client;
    private ByteArrayOutputStream input;
    private List<byte[]> chunks;
    private int cols, rows, resizes;
    private List<String> remoteCopies;
    private RemoteTerminalSession session;

    @Before
    public void setUp() {
        client = new NoopClient();
        input = new ByteArrayOutputStream();
        chunks = new ArrayList<>();
        resizes = 0;
        remoteCopies = new ArrayList<>();
        session = new RemoteTerminalSession(1000, client, new RemoteTerminalSession.Listener() {
            @Override public void onInput(byte[] data) { input.write(data, 0, data.length); chunks.add(data); }
            @Override public void onResize(int c, int r) { cols = c; rows = r; resizes++; }
            @Override public void onRemoteCopy(String text) { remoteCopies.add(text); }
        });
    }

    private static byte[] b(String s) { return s.getBytes(StandardCharsets.UTF_8); }

    @Test
    public void outputAppendedBeforeSizeIsBufferedThenShown() {
        session.appendOutput(b("hello\r\nworld"), 0, 12);
        assertEquals(null, session.getEmulator());
        session.updateSize(40, 10, 8, 16);
        assertEquals(40, cols);
        assertEquals(10, rows);
        String text = session.getEmulator().getScreen().getTranscriptText();
        assertEquals("hello\nworld", text);
    }

    @Test
    public void malformedOsc104DoesNotThrowAndLaterOutputIsShown() {
        session.updateSize(40, 5, 8, 16);
        session.appendOutput(b("\033]104;abc\007\033]104;999\007\033]104;1;x;2\007ok"), 0, 34);
        assertEquals("ok", session.getEmulator().getScreen().getTranscriptText());
    }

    private static String repeat(char c, int n) {
        StringBuilder sb = new StringBuilder(n);
        for (int i = 0; i < n; i++) sb.append(c);
        return sb.toString();
    }

    @Test
    public void osc52LongerThanOtherOscStringsIsSwallowedNotPrinted() {
        session.updateSize(40, 5, 8, 16);
        // 20000 base64 characters used to overflow the 8192 limit and print the tail as text.
        String seq = "\033]52;c;" + repeat('A', 20000) + "\007ok";
        session.appendOutput(b(seq), 0, seq.length());
        assertEquals("ok", session.getEmulator().getScreen().getTranscriptText());
    }

    @Test
    public void osc52OverTheCapIsDroppedAndTheRestOfTheStreamIsKept() {
        session.updateSize(40, 5, 8, 16);
        String seq = "\033]52;c;" + repeat('A', 1_500_000) + "\033\\ok";
        session.appendOutput(b(seq), 0, seq.length());
        assertEquals("ok", session.getEmulator().getScreen().getTranscriptText());
        assertTrue(remoteCopies.isEmpty());
    }

    @Test
    public void otherOscStringsKeepTheShortLimit() {
        session.updateSize(40, 5, 8, 16);
        String seq = "\033]0;" + repeat('t', 9000) + "\007";
        session.appendOutput(b(seq), 0, seq.length());
        assertEquals(null, session.getEmulator().getTitle());
    }

    @Test
    public void outputAfterSizeUpdatesScreenAndNotifies() {
        session.updateSize(20, 5, 8, 16);
        int before = client.textChanged;
        session.appendOutput(b("xxabc"), 2, 3);
        assertEquals("abc", session.getEmulator().getScreen().getTranscriptText());
        assertTrue(client.textChanged > before);
    }

    @Test
    public void writeGoesToInputListener() {
        session.updateSize(20, 5, 8, 16);
        session.write("ls\r");
        session.writeCodePoint(true, 'b'); // Alt+b => ESC b
        assertArrayEquals(b("ls\r\033b"), input.toByteArray());
    }

    @Test
    public void emulatorRepliesGoToInput() {
        session.updateSize(20, 5, 8, 16);
        session.appendOutput(b("\033[5n"), 0, 4); // device status report: terminal ok
        assertEquals("\033[0n", new String(input.toByteArray(), StandardCharsets.UTF_8));
    }

    @Test
    public void bracketedPasteWrapsText() {
        session.updateSize(20, 5, 8, 16);
        session.appendOutput(b("\033[?2004h"), 0, 8);
        session.getEmulator().paste("a\nb");
        assertEquals("\033[200~a\rb\033[201~", new String(input.toByteArray(), StandardCharsets.UTF_8));
    }

    @Test
    public void bracketedPasteIsOneChunk() {
        session.updateSize(20, 5, 8, 16);
        session.appendOutput(b("\033[?2004h"), 0, 8);
        session.getEmulator().paste("a\nb");
        assertEquals(1, chunks.size());
        assertArrayEquals(b("\033[200~a\rb\033[201~"), chunks.get(0));
    }

    @Test
    public void bracketedPasteModeFollowsTheApplication() {
        session.updateSize(20, 5, 8, 16);
        assertFalse(session.getEmulator().isBracketedPasteMode());
        session.appendOutput(b("\033[?2004h"), 0, 8);
        assertTrue(session.getEmulator().isBracketedPasteMode());
        session.appendOutput(b("\033[?2004l"), 0, 8);
        assertFalse(session.getEmulator().isBracketedPasteMode());
    }

    @Test
    public void plainPasteIsTextOnly() {
        session.updateSize(20, 5, 8, 16);
        session.getEmulator().paste("a\nb");
        assertEquals(1, chunks.size());
        assertArrayEquals(b("a\rb"), chunks.get(0));
    }

    @Test
    public void batchInputSendsOneChunk() {
        session.updateSize(20, 5, 8, 16);
        session.batchInput(() -> {
            session.writeCodePoint(false, 'a');
            session.writeCodePoint(false, '\r');
            session.writeCodePoint(false, 'b');
        });
        assertEquals(1, chunks.size());
        assertArrayEquals(b("a\rb"), chunks.get(0));
        session.write("c");
        assertEquals(2, chunks.size());
    }

    @Test
    public void batchInputFlushesWhenTheBodyThrows() {
        session.updateSize(20, 5, 8, 16);
        try {
            session.batchInput(() -> {
                session.write("x");
                throw new IllegalStateException("boom");
            });
        } catch (IllegalStateException expected) {
            // the partial write must still go out
        }
        assertEquals(1, chunks.size());
        assertArrayEquals(b("x"), chunks.get(0));
    }

    @Test
    public void pendingOutputBeforeLayoutKeepsOnlyTheNewestMebibyte() {
        byte[] big = new byte[RemoteTerminalSession.MAX_PENDING_BYTES];
        java.util.Arrays.fill(big, (byte) 'a');
        session.appendOutput(big, 0, big.length);
        session.appendOutput(b("\r\nTAIL"), 0, 6);
        session.updateSize(20, 5, 8, 16);
        String text = session.getEmulator().getScreen().getTranscriptText();
        assertTrue(text.trim().endsWith("TAIL"));
    }

    @Test
    public void resizeReportsNewSize() {
        session.updateSize(20, 5, 8, 16);
        session.updateSize(30, 8, 8, 16);
        assertEquals(30, cols);
        assertEquals(8, rows);
        assertEquals(2, resizes);
    }

    @Test
    public void inputIsDroppedAfterFinish() {
        session.updateSize(20, 5, 8, 16);
        assertTrue(session.isRunning());
        session.markFinished();
        assertFalse(session.isRunning());
        session.write("x");
        assertEquals(0, input.size());
    }

    @Test
    public void applicationCursorKeysUseKeyHandler() {
        session.updateSize(20, 5, 8, 16);
        session.appendOutput(b("\033[?1h"), 0, 5);
        TerminalEmulator e = session.getEmulator();
        assertTrue(e.isCursorKeysApplicationMode());
        assertEquals("\033OA", KeyHandler.getCode(android.view.KeyEvent.KEYCODE_DPAD_UP, 0, true, false));
        assertEquals("\033[A", KeyHandler.getCode(android.view.KeyEvent.KEYCODE_DPAD_UP, 0, false, false));
    }

    @Test
    public void erasingARowClearsItsLineWrapFlag() {
        TerminalBuffer buffer = new TerminalBuffer(10, 20, 5);
        buffer.setLineWrap(1);
        assertTrue(buffer.getLineWrap(1));
        buffer.blockSet(0, 1, 10, 1, ' ', 0L);
        assertFalse(buffer.getLineWrap(1));
        // A partial erase that stops short of the right edge keeps the flag.
        buffer.setLineWrap(2);
        buffer.blockSet(0, 2, 5, 1, ' ', 0L);
        assertTrue(buffer.getLineWrap(2));
    }
}
