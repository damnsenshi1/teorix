package com.senshilabs.teorix

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import org.json.JSONArray
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

/** Hourly check for a new direct-channel build; notifies once per build. */
class UpdateCheckWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        try {
            val url = inputData.getString("url").orEmpty()
            val key = inputData.getString("key").orEmpty()
            val prefKey = inputData.getString("prefKey").orEmpty()
            if (!url.startsWith("https://") || key.isEmpty() || prefKey.isEmpty()) return Result.success()

            val conn = URL(url).openConnection() as HttpURLConnection
            conn.connectTimeout = 15000
            conn.readTimeout = 15000
            conn.setRequestProperty("apikey", key)
            val body = try {
                if (conn.responseCode != 200) return Result.success()
                conn.inputStream.bufferedReader().use { it.readText() }
            } finally {
                conn.disconnect()
            }
            val rows = JSONArray(body)
            if (rows.length() == 0) return Result.success()
            val release = rows.getJSONObject(0)
            val build = release.getLong("version_code")

            val prefs = applicationContext.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            if (build <= installedBuild() || build <= prefs.getLong(prefKey, 0L)) return Result.success()
            if (notify(release.optString("version_name"), release.optString("notes"))) {
                prefs.edit().putLong(prefKey, build).apply()
            }
        } catch (_: Exception) {
            // The next hourly run tries again.
        }
        return Result.success()
    }

    private fun installedBuild(): Long {
        val info = applicationContext.packageManager.getPackageInfo(applicationContext.packageName, 0)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION") info.versionCode.toLong()
        }
    }

    private fun notify(version: String, notes: String): Boolean {
        val ctx = applicationContext
        if (Build.VERSION.SDK_INT >= 33 &&
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val manager = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel("teorix_updates", ctx.getString(R.string.update_channel), NotificationManager.IMPORTANCE_HIGH),
            )
        }
        val open = Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val text = notes.ifBlank { ctx.getString(R.string.update_text) }
        manager.notify(
            8101,
            NotificationCompat.Builder(ctx, "teorix_updates")
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(ctx.getString(R.string.update_title, version))
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(PendingIntent.getActivity(ctx, 8101, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
                .build(),
        )
        return true
    }

    companion object {
        fun schedule(context: Context, url: String, key: String, prefKey: String) {
            val request = PeriodicWorkRequest.Builder(UpdateCheckWorker::class.java, 1, TimeUnit.HOURS)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .setInputData(workDataOf("url" to url, "key" to key, "prefKey" to prefKey))
                .build()
            WorkManager.getInstance(context)
                .enqueueUniquePeriodicWork("teorix_update_check", ExistingPeriodicWorkPolicy.UPDATE, request)
        }
    }
}
