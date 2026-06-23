package com.clipsync.clip_sync

import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val eventsChannel = "clip_sync/clipboard_events"
    private val shareChannel = "clip_sync/share"

    private var clipListener: ClipboardManager.OnPrimaryClipChangedListener? = null
    private var methodChannel: MethodChannel? = null
    private var pendingSharedText: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Emit an event whenever the clipboard changes. This only fires while the
        // app is in the foreground (Android 10+ blocks background clipboard
        // access), matching the "auto-send while open" design.
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventsChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    val listener = ClipboardManager.OnPrimaryClipChangedListener {
                        events?.success(true)
                    }
                    clipListener = listener
                    cm.addPrimaryClipChangedListener(listener)
                }

                override fun onCancel(arguments: Any?) {
                    val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    clipListener?.let { cm.removePrimaryClipChangedListener(it) }
                    clipListener = null
                }
            })

        // Share-sheet: text shared from other apps ("Share -> ClipSync").
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannel)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getSharedText" -> {
                    result.success(pendingSharedText)
                    pendingSharedText = null
                }
                else -> result.notImplemented()
            }
        }

        captureSharedText(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureSharedText(intent)
        pendingSharedText?.let { text ->
            methodChannel?.invokeMethod("sharedText", text)
            pendingSharedText = null
        }
    }

    private fun captureSharedText(intent: Intent?) {
        if (intent == null) return
        if (intent.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)
            if (!text.isNullOrEmpty()) {
                pendingSharedText = text
            }
        }
    }
}
