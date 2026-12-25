package com.termux.terminal;

import java.io.ByteArrayOutputStream;

/**
 * A {@link TerminalSession} with no pty and no subprocess (added by termux_terminal_view; not part of
 * Termux). The emulator is fed bytes by {@link #appendOutput(byte[], int, int)} (remote output) and
 * everything the emulator or the view wants to send (keystrokes, pastes, replies to queries like
 * "device attributes") comes out through {@link Listener#onInput(byte[])}.
 * <p>
 * Threading: like the rest of Termux's terminal code, call everything on the main thread.
 */
public final class RemoteTerminalSession extends TerminalSession {

    /** Receives what would have been written to the pty master. */
    public interface Listener {
        /** Bytes to send to the remote side (already UTF-8 encoded). */
        void onInput(byte[] data);

        /** The terminal size in cells changed (also called once when the emulator is created). */
        void onResize(int columns, int rows);

        /** The remote side asked for [text] to be put on the clipboard (OSC 52). */
        default void onRemoteCopy(String text) { }
    }

    private Listener mListener;
    private boolean mAlive = true;
    /** Writes made inside {@link #batchInput(Runnable)}, delivered as one chunk when the outermost batch ends. */
    private ByteArrayOutputStream mBatch;
    private int mBatchDepth;
    /** Output that arrived before the view measured itself (the emulator needs a size first). */
    private byte[] mPending = new byte[0];
    private int mPendingLen;
    /** PATCH (termux_terminal_view): cap on {@link #mPending}; the oldest bytes are dropped. */
    static final int MAX_PENDING_BYTES = 1024 * 1024;

    public RemoteTerminalSession(Integer transcriptRows, TerminalSessionClient client, Listener listener) {
        super(null, null, new String[0], new String[0], transcriptRows, client);
        mListener = listener;
    }

    /** Hands the session to a new owner, e.g. a view created after a tab switch. */
    public void setListener(Listener listener) {
        mListener = listener;
    }

    /** Colour defaults of this session, applied when the emulator is created (null: the static scheme). */
    private int[] mDefaultColors;

    /**
     * Sets the default colours (indexed 0..{@link TextStyle#NUM_INDEXED_COLORS}) of this session only, and
     * resets its current colours to them. Shorter arrays set the leading entries.
     */
    public void setDefaultColors(int[] colors) {
        if (mDefaultColors == null) mDefaultColors = TerminalColors.COLOR_SCHEME.mDefaultColors.clone();
        System.arraycopy(colors, 0, mDefaultColors, 0, Math.min(colors.length, mDefaultColors.length));
        applyDefaultColors();
    }

    /** The default colours in force for this session. */
    public int[] getDefaultColors() {
        return (mDefaultColors != null ? mDefaultColors : TerminalColors.COLOR_SCHEME.mDefaultColors).clone();
    }

    private void applyDefaultColors() {
        if (mEmulator == null || mDefaultColors == null) return;
        System.arraycopy(mDefaultColors, 0, mEmulator.mColors.mDefaultColors, 0, mDefaultColors.length);
        mEmulator.mColors.reset();
    }

    /** Remote output into the emulator; buffered until the emulator exists. */
    public void appendOutput(byte[] data, int offset, int count) {
        if (count <= 0) return;
        if (mEmulator == null) {
            bufferPending(data, offset, count);
            return;
        }
        feed(data, offset, count);
    }

    /** PATCH (termux_terminal_view): keeps the newest {@link #MAX_PENDING_BYTES} of output that arrived before the first layout. */
    private void bufferPending(byte[] data, int offset, int count) {
        if (count >= MAX_PENDING_BYTES) {
            offset += count - MAX_PENDING_BYTES;
            count = MAX_PENDING_BYTES;
            mPendingLen = 0;
        }
        int excess = mPendingLen + count - MAX_PENDING_BYTES;
        if (excess > 0) {
            System.arraycopy(mPending, excess, mPending, 0, mPendingLen - excess);
            mPendingLen -= excess;
        }
        int need = mPendingLen + count;
        if (need > mPending.length) {
            mPending = java.util.Arrays.copyOf(mPending, Math.min(MAX_PENDING_BYTES, Math.max(need, mPending.length * 2)));
        }
        System.arraycopy(data, offset, mPending, mPendingLen, count);
        mPendingLen += count;
    }

    private void feed(byte[] data, int offset, int count) {
        // TerminalEmulator.append reads from the start of the array.
        byte[] chunk = data;
        if (offset != 0) {
            chunk = new byte[count];
            System.arraycopy(data, offset, chunk, 0, count);
        }
        try {
            mEmulator.append(chunk, count);
        } catch (RuntimeException e) {
            // PATCH (termux_terminal_view): hostile output must not drop the chunk or skip the redraw.
            android.util.Log.w("RemoteTerminalSession", "emulator rejected output", e);
        }
        notifyScreenUpdate();
    }

    @Override
    public void initializeEmulator(int columns, int rows, int cellWidthPixels, int cellHeightPixels) {
        mEmulator = new TerminalEmulator(this, columns, rows, cellWidthPixels, cellHeightPixels, mTranscriptRows, mClient);
        applyDefaultColors();
        mListener.onResize(columns, rows);
        if (mPending != null) {
            byte[] pending = mPending;
            int len = mPendingLen;
            mPending = null;
            mPendingLen = 0;
            if (len > 0) feed(pending, 0, len);
        }
    }

    @Override
    public void updateSize(int columns, int rows, int cellWidthPixels, int cellHeightPixels) {
        if (mEmulator == null) {
            initializeEmulator(columns, rows, cellWidthPixels, cellHeightPixels);
        } else {
            mEmulator.resize(columns, rows, cellWidthPixels, cellHeightPixels);
            mListener.onResize(columns, rows);
        }
    }

    /** What the emulator and the view write: goes to the remote side. */
    @Override
    public void write(byte[] data, int offset, int count) {
        if (!mAlive || count <= 0) return;
        if (mBatch != null) {
            mBatch.write(data, offset, count);
            return;
        }
        byte[] copy = new byte[count];
        System.arraycopy(data, offset, copy, 0, count);
        mListener.onInput(copy);
    }

    /** Collects everything written by {@code r} and sends it to the listener as one chunk, even if {@code r} throws. */
    @Override
    public void batchInput(Runnable r) {
        if (mBatchDepth++ == 0) mBatch = new ByteArrayOutputStream();
        try {
            r.run();
        } finally {
            if (--mBatchDepth == 0) {
                byte[] all = mBatch.toByteArray();
                mBatch = null;
                if (all.length > 0) mListener.onInput(all);
            }
        }
    }

    /** Marks the session ended (remote closed); input is dropped afterwards. */
    public void markFinished() {
        mAlive = false;
    }

    /** OSC 52 from the remote: the listener decides (setting, notice); selection Copy does not come here. */
    @Override
    public void onRemoteClipboardWrite(String text) {
        mListener.onRemoteCopy(text);
    }

    @Override
    public boolean isRunning() {
        return mAlive;
    }

    @Override
    public void finishIfRunning() {
        mAlive = false;
    }

    @Override
    public int getPid() {
        return -1;
    }

    @Override
    public String getCwd() {
        return null;
    }
}
