package com.shadow.wifi

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "wifi_shadow/native"
    private val permissionCode = 4412
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestWifiPermissions" -> requestWifiPermissions(result)
                "scanWifi" -> scanWifi(result)
                "getConnection" -> result.success(getConnectionInfo())
                else -> result.notImplemented()
            }
        }
    }

    private fun requestWifiPermissions(result: MethodChannel.Result) {
        val needed = mutableListOf(
            Manifest.permission.ACCESS_FINE_LOCATION
        )
        if (Build.VERSION.SDK_INT >= 33) needed.add(Manifest.permission.NEARBY_WIFI_DEVICES)
        val missing = needed.filter { ActivityCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) {
            result.success(true)
        } else {
            permissionResult = result
            ActivityCompat.requestPermissions(this, missing.toTypedArray(), permissionCode)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permissionCode) {
            val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            permissionResult?.success(granted)
            permissionResult = null
        }
    }

    private fun scanWifi(result: MethodChannel.Result) {
        if (ActivityCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            result.error("PERMISSION_DENIED", "يلزم إذن الموقع لعرض نتائج مسح Wi-Fi على هذا الإصدار من Android.", null)
            return
        }
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        if (!wifi.isWifiEnabled) {
            result.error("WIFI_DISABLED", "يرجى تشغيل Wi-Fi أولاً.", null)
            return
        }
        val filter = IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION)
        var completed = false
        fun finishRows() {
            if (completed) return
            completed = true
            try {
                val rows = wifi.scanResults.map { item ->
                    mapOf(
                        "ssid" to item.SSID,
                        "bssid" to item.BSSID,
                        "rssi" to item.level,
                        "frequency" to item.frequency,
                        "security" to securityLabel(item.capabilities)
                    )
                }
                result.success(rows)
            } catch (e: SecurityException) {
                result.error("SECURITY_EXCEPTION", e.message, null)
            }
        }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                try { unregisterReceiver(this) } catch (_: Exception) {}
                finishRows()
            }
        }
        try {
            if (Build.VERSION.SDK_INT >= 33) {
                registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("DEPRECATION")
                registerReceiver(receiver, filter)
            }
            val started = wifi.startScan()
            if (!started) {
                Handler(Looper.getMainLooper()).postDelayed({
                    try { unregisterReceiver(receiver) } catch (_: Exception) {}
                    finishRows()
                }, 1800)
            } else {
                Handler(Looper.getMainLooper()).postDelayed({
                    if (!completed) {
                        try { unregisterReceiver(receiver) } catch (_: Exception) {}
                        finishRows()
                    }
                }, 12000)
            }
        } catch (e: Exception) {
            result.error("SCAN_FAILED", e.message, null)
        }
    }

    private fun securityLabel(caps: String): String {
        val c = caps.uppercase()
        return when {
            c.contains("WPA3") || c.contains("SAE") -> "WPA3 / SAE"
            c.contains("WPA2") || c.contains("RSN") -> "WPA2"
            c.contains("WPA") -> "WPA"
            c.contains("WEP") -> "WEP"
            else -> "مفتوحة / غير محددة"
        }
    }

    @Suppress("DEPRECATION")
    private fun getConnectionInfo(): Map<String, Any?> {
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        val info = wifi.connectionInfo
        val ssid = info.ssid?.removeSurrounding("\"")
        return mapOf(
            "ssid" to if (ssid == "<unknown ssid>") "" else ssid,
            "bssid" to info.bssid,
            "rssi" to info.rssi,
            "frequency" to info.frequency
        )
    }
}
