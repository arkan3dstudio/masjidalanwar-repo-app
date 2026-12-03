import 'package:flutter/services.dart';

/// Jembatan ke kode Android (MainActivity.kt): izin auto-start, mode launcher, versi aplikasi.
class PlatformTv {
  static const _kanal = MethodChannel('id.masjidalanwar.jamtv/tv');

  /// Android 10+ hanya mengizinkan aplikasi terbuka sendiri saat TV menyala bila izin
  /// "Tampilkan di atas aplikasi lain" (SYSTEM_ALERT_WINDOW) diberikan.
  static Future<bool> izinAutostart() async => await _kanal.invokeMethod<bool>('izinOverlay') ?? false;

  /// Membuka layar izin di Pengaturan Android. false = layar itu tidak ada di perangkat ini.
  static Future<bool> bukaIzinAutostart() async => await _kanal.invokeMethod<bool>('bukaIzinOverlay') ?? false;

  static Future<bool> launcherAktif() async => await _kanal.invokeMethod<bool>('launcherAktif') ?? false;

  /// Menjadikan aplikasi ini layar utama (HOME). Setelah aktif, tekan tombol Home di remote
  /// lalu pilih "Jam Masjid Al-Anwar" → "Selalu".
  static Future<void> aturLauncher(bool aktif) => _kanal.invokeMethod('aturLauncher', aktif);

  /// Membuka Pengaturan Android: [wifi] = layar WiFi (bila ada), selain itu Pengaturan umum.
  /// false = tidak ada layar pengaturan yang bisa dibuka di perangkat ini.
  static Future<bool> bukaPengaturan({bool wifi = false}) async =>
      await _kanal.invokeMethod<bool>('bukaPengaturan', wifi ? 'wifi' : 'umum') ?? false;

  /// Memberi tahu Android bahwa "Buka otomatis" berubah, agar pemulih crash ikut dipasang/dibatalkan.
  static Future<void> autostartBerubah() => _kanal.invokeMethod('autostartBerubah');

  static Future<String> versi() async => await _kanal.invokeMethod<String>('versi') ?? '-';
}
