package com.example.safewalk_ai_project

import android.os.Build
import android.telephony.SmsManager
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.example.safewalk/sms"

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "sendSms") {
                val num = call.argument<String>("phone")
                val msg = call.argument<String>("message")

                if (num != null && msg != null) {
                    try {
                        val smsManager: SmsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            this.getSystemService(SmsManager::class.java)
                        } else {
                            @Suppress("DEPRECATION")
                            SmsManager.getDefault()
                        }

                        val parts = smsManager.divideMessage(msg)
                        smsManager.sendMultipartTextMessage(num, null, parts, null, null)
                        result.success("Sent")
                    } catch (e: Exception) {
                        result.error("Err", e.message, null)
                    }
                } else {
                    result.error("Err", "Invalid phone or message", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
