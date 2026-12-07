package com.example.mobile_application

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val EVENT_CHANNEL = "exam_proctor/events"
    private val METHOD_CHANNEL = "exam_proctor/control"

    private var eventSink: EventChannel.EventSink? = null
    private var examActive = false
    private var screenshotObserver: ContentObserver? = null
    private var previousInterruptionFilter: Int = NotificationManager.INTERRUPTION_FILTER_ALL

    private fun emitViolation(type: String, detail: String = "") {
        if (!examActive) return
        runOnUiThread {
            eventSink?.success(mapOf("type" to type, "detail" to detail))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isDndAccessEnabled" -> {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(nm.isNotificationPolicyAccessGranted)
                    }
                    "openDndAccessSettings" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                        result.success(true)
                    }
                    "enterExamLockdown" -> {
                        examActive = true
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        applyTrueFullscreen(true)
                        enableExamDnd(true)
                        registerScreenshotObserver()
                        result.success(true)
                    }
                    "exitExamLockdown" -> {
                        examActive = false
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        applyTrueFullscreen(false)
                        enableExamDnd(false)
                        unregisterScreenshotObserver()
                        result.success(true)
                    }
                    "isInSplitScreen" -> {
                        val multi = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            isInMultiWindowMode
                        } else {
                            false
                        }
                        result.success(multi)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun applyTrueFullscreen(enable: Boolean) {
        runOnUiThread {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.setDecorFitsSystemWindows(!enable)
                val controller = window.insetsController
                if (controller != null) {
                    if (enable) {
                        controller.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                        controller.systemBarsBehavior =
                            WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    } else {
                        controller.show(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                    }
                }
            } else {
                @Suppress("DEPRECATION")
                window.decorView.systemUiVisibility = if (enable) {
                    (View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        or View.SYSTEM_UI_FLAG_FULLSCREEN)
                } else {
                    View.SYSTEM_UI_FLAG_VISIBLE
                }
            }
        }
    }

    private fun enableExamDnd(enable: Boolean) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.isNotificationPolicyAccessGranted) {
                if (enable) {
                    // Save student's current notification state so we can restore it after the quiz
                    previousInterruptionFilter = nm.currentInterruptionFilter
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        nm.notificationPolicy = NotificationManager.Policy(
                            0,
                            0,
                            0,
                            NotificationManager.Policy.SUPPRESSED_EFFECT_PEEK or
                                NotificationManager.Policy.SUPPRESSED_EFFECT_FULL_SCREEN_INTENT or
                                NotificationManager.Policy.SUPPRESSED_EFFECT_BADGE or
                                NotificationManager.Policy.SUPPRESSED_EFFECT_LIGHTS or
                                NotificationManager.Policy.SUPPRESSED_EFFECT_STATUS_BAR
                        )
                    }
                    nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_NONE)
                } else {
                    // Restore phone's normal notification state automatically
                    nm.setInterruptionFilter(previousInterruptionFilter)
                }
            }
        } catch (_: Exception) {}
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!examActive) return

        if (hasFocus) {
            applyTrueFullscreen(true)
            return
        }

        val inSplit = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) isInMultiWindowMode else false
        if (inSplit) {
            emitViolation("split_screen", "Split-screen / multi-window mode activated")
        } else {
            emitViolation("notification_shade_or_overlay", "Notification shade pulled or floating bubble opened")
        }
    }

    override fun onMultiWindowModeChanged(isInMultiWindowMode: Boolean, newConfig: Configuration) {
        super.onMultiWindowModeChanged(isInMultiWindowMode, newConfig)
        if (examActive && isInMultiWindowMode) {
            emitViolation("split_screen", "Split-screen / multi-window mode activated")
        }
    }

    private fun registerScreenshotObserver() {
        if (screenshotObserver != null) return
        screenshotObserver = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean, uri: Uri?) {
                super.onChange(selfChange, uri)
                if (uri != null && uri.toString().contains("images/media", ignoreCase = true)) {
                    emitViolation("screenshot_attempt", "Screenshot capture attempted during exam")
                }
            }
        }
        try {
            contentResolver.registerContentObserver(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                true,
                screenshotObserver!!
            )
        } catch (_: Exception) {}
    }

    private fun unregisterScreenshotObserver() {
        screenshotObserver?.let {
            try {
                contentResolver.unregisterContentObserver(it)
            } catch (_: Exception) {}
        }
        screenshotObserver = null
    }
}