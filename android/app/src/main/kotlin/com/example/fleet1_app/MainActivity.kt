package com.example.fleet1_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Flutter continues the same mark, so skip the platform icon fade.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // The server names it in functions/outbox-worker/push.ts.
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel("news", "Bookings and trips", NotificationManager.IMPORTANCE_HIGH)
            )
        }
    }
}
