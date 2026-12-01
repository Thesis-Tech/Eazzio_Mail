package com.eazzio.mail.eazzio_mail_mobile

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val intentChannelName = "com.eazzio.mail/intents"
    private var intentChannel: MethodChannel? = null
    private var pendingMailtoUri: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureMailtoUri(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        intentChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, intentChannelName)
        intentChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialMailto") {
                val uri = pendingMailtoUri
                pendingMailtoUri = null
                result.success(uri)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = extractMailtoUri(intent)
        if (uri != null) {
            if (intentChannel != null) {
                intentChannel?.invokeMethod("onMailtoIntent", uri)
            } else {
                pendingMailtoUri = uri
            }
        }
    }

    private fun captureMailtoUri(intent: Intent?) {
        val uri = extractMailtoUri(intent)
        if (uri != null) {
            pendingMailtoUri = uri
        }
    }

    private fun extractMailtoUri(intent: Intent?): String? {
        val dataString = intent?.dataString ?: return null
        return if (dataString.startsWith("mailto:", ignoreCase = true)) dataString else null
    }
}
