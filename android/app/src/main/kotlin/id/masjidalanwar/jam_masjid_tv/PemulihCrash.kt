package id.masjidalanwar.jam_masjid_tv

import android.app.ActivityOptions
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock

/**
 * Pemulih otomatis bila aplikasi mati mendadak (mis. proses WebView dihentikan sistem karena RAM
 * TV box penuh — plugin WebView tidak menangani ini, sehingga seluruh aplikasi ikut tertutup).
 *
 * Cara kerja ("dead man's switch"): selama aplikasi hidup, MainActivity memperbarui alarm ini tiap
 * 60 detik agar selalu berbunyi [JEDA_MS] dari sekarang — jadi tidak pernah berbunyi. Bila proses
 * mati, pembaruan berhenti, alarm berbunyi, dan layar jam dibuka lagi.
 *
 * Alarm dibatalkan saat pengguna sengaja keluar (menu "Keluar aplikasi") dan tidak dipasang bila
 * "Buka otomatis" dimatikan. Seperti auto-start saat boot, membuka layar dari latar belakang di
 * Android 10+ butuh izin "Tampil di atas aplikasi lain" atau mode layar utama (launcher).
 */
object PemulihCrash {
    private const val KODE = 7301
    private const val JEDA_MS = 3 * 60_000L

    fun autostartAktif(context: Context): Boolean =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getBoolean("flutter.autostart", true)

    fun pasang(context: Context) {
        val alarm = context.getSystemService(AlarmManager::class.java) ?: return
        if (!autostartAktif(context)) {
            alarm.cancel(pendingIntent(context))
            return
        }
        alarm.set(
            AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + JEDA_MS,
            pendingIntent(context),
        )
    }

    fun batal(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(pendingIntent(context))
    }

    private fun pendingIntent(context: Context): PendingIntent {
        val buka = Intent(context, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
        )
        // Android 14+: pembuat PendingIntent harus menyatakan izin membuka layar dari latar belakang.
        val opsi = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            @Suppress("DEPRECATION")
            ActivityOptions.makeBasic()
                .setPendingIntentCreatorBackgroundActivityStartMode(
                    ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
                )
                .toBundle()
        } else {
            null
        }
        return PendingIntent.getActivity(
            context,
            KODE,
            buka,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            opsi,
        )
    }
}
