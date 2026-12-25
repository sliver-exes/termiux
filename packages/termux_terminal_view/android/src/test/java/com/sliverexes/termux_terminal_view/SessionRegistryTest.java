package com.sliverexes.termux_terminal_view;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNotSame;
import static org.junit.Assert.assertSame;
import static org.junit.Assert.assertTrue;

import com.termux.terminal.RemoteTerminalSession;
import com.termux.terminal.TerminalSession;
import com.termux.terminal.TerminalSessionClient;

import org.junit.After;
import org.junit.Test;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

public class SessionRegistryTest {

    private static class Client implements TerminalSessionClient {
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

    private static class Listener implements RemoteTerminalSession.Listener {
        final List<Integer> sizes = new ArrayList<>();
        @Override public void onInput(byte[] data) { }
        @Override public void onResize(int columns, int rows) { sizes.add(columns * 1000 + rows); }
    }

    private static byte[] b(String s) { return s.getBytes(StandardCharsets.UTF_8); }

    @After
    public void tearDown() {
        SessionRegistry.setReplySink(null);
        SessionRegistry.clear();
    }

    @Test
    public void secondAcquireReturnsTheSameSessionWithItsScreen() {
        Object first = new Object(), second = new Object();
        Client c1 = new Client(), c2 = new Client();
        Listener l1 = new Listener(), l2 = new Listener();

        SessionRegistry.Lease a = SessionRegistry.acquire("tab", first, 100, c1, l1);
        assertFalse(a.reused);
        a.session.updateSize(20, 5, 10, 10);
        a.session.appendOutput(b("kept"), 0, 4);
        SessionRegistry.detach("tab", first);

        SessionRegistry.Lease again = SessionRegistry.acquire("tab", second, 100, c2, l2);
        assertTrue(again.reused);
        assertSame(a.session, again.session);
        assertTrue(again.session.getEmulator().getScreen().getTranscriptText().startsWith("kept"));

        again.session.appendOutput(b("!"), 0, 1);
        assertEquals(1, c2.textChanged);
        again.session.updateSize(30, 8, 10, 10);
        assertEquals(1, l2.sizes.size());
        assertEquals(30008, (int) l2.sizes.get(0));
    }

    @Test
    public void detachedSessionStillTakesOutputAndNoticesNobody() {
        Object owner = new Object();
        Client client = new Client();
        SessionRegistry.Lease lease = SessionRegistry.acquire("tab", owner, 100, client, new Listener());
        lease.session.updateSize(20, 5, 10, 10);
        SessionRegistry.detach("tab", owner);
        int before = client.textChanged;

        assertTrue(SessionRegistry.write("tab", b("later")));
        assertEquals(before, client.textChanged);
        assertTrue(lease.session.getEmulator().getScreen().getTranscriptText().startsWith("later"));
    }

    @Test
    public void outputWhileDetachedResetsTheSavedScrollPosition() {
        Object owner = new Object();
        SessionRegistry.Lease lease = SessionRegistry.acquire("tab", owner, 100, new Client(), new Listener());
        lease.session.updateSize(20, 5, 10, 10);
        lease.session.getEmulator().setTopRow(-7);
        SessionRegistry.detach("tab", owner);

        SessionRegistry.write("tab", b("new"));
        assertEquals(0, lease.session.getEmulator().getTopRow());
    }

    @Test
    public void detachFromAnOldOwnerKeepsTheNewOne() {
        Object old = new Object(), current = new Object();
        Client c = new Client();
        SessionRegistry.acquire("tab", old, 100, new Client(), new Listener());
        SessionRegistry.Lease lease = SessionRegistry.acquire("tab", current, 100, c, new Listener());
        lease.session.updateSize(20, 5, 10, 10);

        SessionRegistry.detach("tab", old);
        SessionRegistry.write("tab", b("x"));
        assertEquals(1, c.textChanged);
    }

    @Test
    public void releaseForgetsTheSession() {
        Object owner = new Object();
        SessionRegistry.Lease first = SessionRegistry.acquire("tab", owner, 100, new Client(), new Listener());
        SessionRegistry.release("tab");
        assertFalse(first.session.isRunning());
        assertFalse(SessionRegistry.contains("tab"));
        assertFalse(SessionRegistry.write("tab", b("x")));

        SessionRegistry.Lease next = SessionRegistry.acquire("tab", owner, 100, new Client(), new Listener());
        assertFalse(next.reused);
        assertNotSame(first.session, next.session);
        assertNotNull(next.session);
    }

    @Test
    public void detachedSessionForwardsQueryRepliesToTheSink() {
        Object owner = new Object();
        SessionRegistry.Lease lease = SessionRegistry.acquire("tab", owner, 100, new Client(), new Listener());
        lease.session.updateSize(20, 5, 10, 10);
        List<String> got = new ArrayList<>();
        SessionRegistry.setReplySink((id, data) -> got.add(id + ":" + new String(data, StandardCharsets.UTF_8)));
        SessionRegistry.detach("tab", owner);

        SessionRegistry.write("tab", b("\033[c"));
        assertEquals(1, got.size());
        assertTrue(got.get(0).startsWith("tab:\033[?"));
    }

    @Test
    public void colourSchemesAreKeptPerSession() {
        Object o1 = new Object(), o2 = new Object();
        SessionRegistry.Lease a = SessionRegistry.acquire("a", o1, 100, new Client(), new Listener());
        SessionRegistry.Lease other = SessionRegistry.acquire("b", o2, 100, new Client(), new Listener());
        a.session.updateSize(20, 5, 10, 10);
        other.session.updateSize(20, 5, 10, 10);
        int[] scheme = a.session.getDefaultColors();
        scheme[0] = 0xff123456;
        a.session.setDefaultColors(scheme);

        assertEquals(0xff123456, a.session.getEmulator().mColors.mCurrentColors[0]);
        assertEquals(0xff000000, other.session.getEmulator().mColors.mCurrentColors[0]);
        assertEquals(0xff000000, com.termux.terminal.TerminalColors.COLOR_SCHEME.mDefaultColors[0]);

        // A session without an emulator yet takes its scheme when the emulator appears.
        SessionRegistry.Lease late = SessionRegistry.acquire("c", new Object(), 100, new Client(), new Listener());
        late.session.setDefaultColors(scheme);
        late.session.updateSize(20, 5, 10, 10);
        assertEquals(0xff123456, late.session.getEmulator().mColors.mCurrentColors[0]);

        // A theme change reaches a tab without a view.
        SessionRegistry.detach("b", o2);
        scheme[0] = 0xff654321;
        SessionRegistry.applyColorsToDetached(scheme);
        assertEquals(0xff654321, other.session.getEmulator().mColors.mCurrentColors[0]);
        assertEquals(0xff123456, a.session.getEmulator().mColors.mCurrentColors[0]);
    }
}
