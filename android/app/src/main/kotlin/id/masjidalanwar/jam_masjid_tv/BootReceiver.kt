package id.masjidalanwar.jam_masjid_tv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper

/**
 * Membuka layar Jam Digital otomatis saat TV/TV box selesai menyala, dan setelah aplikasi
 * diperbarui. Bisa dimatikan dari panel ("Buka otomatis saat TV menyala"), yang disimpan
 * Flutter di SharedPreferences sebagai `flutter.autostart`.
 *
 * Android 10+ membatasi aplikasi membuka layar dari latar belakang; agar ini berhasil, berikan
 * izin "Tampilkan di atas aplikasi lain" atau jadikan aplikasi sebagai launcher (layar utama).
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val aksiDikenal = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            "android.intent.action.QUICKBOOT_POWERON",
            "com.htc.intent.action.QUICKBOOT_POWERON",
        )
        if (intent.action !in aksiDikenal) return

        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.autostart", true)) return

        val buka = Intent(context, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
        )
        val hasil = goAsync()
        // Beri jeda singkat agar launcher bawaan TV selesai tampil dulu, baru layar jam di depannya.
        Handler(Looper.getMainLooper()).postDelayed({
            try {
                context.startActivity(buka)
            } catch (_: Exception) {
                // dibatasi sistem (izin belum diberikan) — pengguna bisa membuka manual
            } finally {
                hasil.finish()
            }
        }, 4000)
    }
}
