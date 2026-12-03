package id.masjidalanwar.jam_masjid_tv

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Layar Jam Digital. Layar dikunci selalu menyala (FLAG_KEEP_SCREEN_ON) selama aplikasi tampil,
 * sehingga TV box tidak masuk screen saver / tidur. Kanal "id.masjidalanwar.jamtv/tv" melayani
 * izin auto-start, mode launcher, dan versi aplikasi untuk panel pengaturan Flutter.
 */
class MainActivity : FlutterActivity() {
    private val aliasLauncher by lazy { ComponentName(this, "$packageName.LauncherAlias") }

    // Memperbarui alarm PemulihCrash tiap 60 detik selama proses hidup (lihat PemulihCrash.kt).
    private val pengulang = Handler(Looper.getMainLooper())
    private val perbaruiPemulih = object : Runnable {
        override fun run() {
            PemulihCrash.pasang(applicationContext)
            pengulang.postDelayed(this, 60_000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        pengulang.post(perbaruiPemulih)
    }

    override fun onDestroy() {
        pengulang.removeCallbacks(perbaruiPemulih)
        if (isFinishing) {
            // Keluar dengan sengaja (menu "Keluar aplikasi") → jangan dibuka ulang otomatis.
            PemulihCrash.batal(applicationContext)
        }
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "id.masjidalanwar.jamtv/tv")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "izinOverlay" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
                    )
                    "bukaIzinOverlay" -> result.success(bukaIzinOverlay())
                    "launcherAktif" -> result.success(
                        packageManager.getComponentEnabledSetting(aliasLauncher) ==
                            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    )
                    "aturLauncher" -> {
                        val aktif = call.arguments as? Boolean ?: false
                        packageManager.setComponentEnabledSetting(
                            aliasLauncher,
                            if (aktif) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                            PackageManager.DONT_KILL_APP,
                        )
                        result.success(null)
                    }
                    "bukaPengaturan" -> result.success(bukaPengaturan(call.arguments as? String))
                    "autostartBerubah" -> {
                        // Pengaturan "Buka otomatis" baru disimpan Flutter → pasang/batalkan pemulih.
                        PemulihCrash.pasang(applicationContext)
                        result.success(null)
                    }
                    "versi" -> result.success(
                        packageManager.getPackageInfo(packageName, 0).versionName ?: "-"
                    )
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Membuka Pengaturan Android — penting saat mode launcher aktif (mis. password WiFi masjid
     * berganti). "wifi" mencoba layar WiFi dulu; bila tidak ada, jatuh ke Pengaturan umum.
     */
    private fun bukaPengaturan(jenis: String?): Boolean {
        val kandidat = buildList {
            if (jenis == "wifi") add(Intent(Settings.ACTION_WIFI_SETTINGS))
            add(Intent(Settings.ACTION_SETTINGS))
        }
        return bukaPertamaYangAda(kandidat)
    }

    private fun bukaIzinOverlay(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return bukaPertamaYangAda(
            listOf(
                Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")),
                Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION),
            )
        )
    }

    private fun bukaPertamaYangAda(kandidat: List<Intent>): Boolean {
        for (intent in kandidat) {
            if (intent.resolveActivity(packageManager) != null) {
                return try {
                    startActivity(intent)
                    true
                } catch (_: Exception) {
                    false
                }
            }
        }
        return false
    }
}
