package com.sliverexes.termux_terminal_view;

import android.content.Context;

import androidx.annotation.NonNull;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

import java.util.Map;

/** Registers the {@code com.sliverexes.termux_terminal_view} platform view (Termux's TerminalView). */
public class TermuxTerminalViewPlugin implements FlutterPlugin {
    static final String VIEW_TYPE = "com.sliverexes.termux_terminal_view";

    private MethodChannel sessions;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        final BinaryMessenger messenger = binding.getBinaryMessenger();
        sessions = new MethodChannel(messenger, VIEW_TYPE + "/sessions");
        sessions.setMethodCallHandler((call, result) -> {
            final String id = call.argument("id");
            if (id == null) {
                result.error("bad_args", "missing session id", null);
                return;
            }
            switch (call.method) {
                case "write": {
                    final byte[] data = call.argument("data");
                    result.success(data != null && SessionRegistry.write(id, data));
                    break;
                }
                case "release":
                    SessionRegistry.release(id);
                    result.success(null);
                    break;
                default:
                    result.notImplemented();
            }
        });
        final FlutterAssets assets = binding.getFlutterAssets();
        binding.getPlatformViewRegistry().registerViewFactory(VIEW_TYPE,
            new PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                @NonNull
                @Override
                @SuppressWarnings("unchecked")
                public PlatformView create(Context context, int viewId, Object args) {
                    return new TermuxPlatformView(context, viewId, messenger, assets,
                        args instanceof Map ? (Map<String, Object>) args : null);
                }
            });
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        if (sessions != null) sessions.setMethodCallHandler(null);
        SessionRegistry.clear();
    }
}
