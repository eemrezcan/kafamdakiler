package com.eemrezcan.kafamdakiler

import android.content.Intent
import android.util.Log
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // The share plugin opens a shared picture while the intent is delivered. One whose sender gave no read access throws there,
    // which would close the app; the share is dropped instead.
    override fun onNewIntent(intent: Intent) {
        try {
            super.onNewIntent(intent)
        } catch (e: SecurityException) {
            Log.w("Kafamdakiler", "Shared content could not be read", e)
        }
    }
}
