import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Alamat bawaan layar Jam Digital (bisa diubah dari panel pengaturan aplikasi).
const String alamatBawaan = 'https://alanwar.rizapahlawan.my.id/id/jam-digital';

/// Pilihan interval sinkron otomatis (menit).
const List<int> pilihanIntervalSinkron = [1, 5, 10, 15, 30];

/// Arah tampilan layar.
///
/// TV box hampir selalu mengeluarkan gambar mendatar lewat HDMI dan banyak Android TV mengabaikan
/// permintaan rotasi dari aplikasi. Karena itu mode tegak memutar tampilan **di dalam aplikasi**
/// ([putaran] × 90° searah jarum jam): WebView mendapat ukuran tegak, sehingga website otomatis
/// memakai susunan `portrait:` (CSS `orientation: portrait`). Jalan di TV box apa pun.
enum Orientasi {
  mendatar('Mendatar (landscape)', 0),
  tegakKanan('Tegak (portrait) — putar kanan', 1),
  tegakKiri('Tegak (portrait) — putar kiri', 3),

  /// Tanpa putaran & tanpa kunci arah: untuk tablet/HP atau box signage yang rotasinya sudah
  /// diatur di sistem Android.
  ikutiPerangkat('Ikuti perangkat (rotasi sistem)', 0);

  const Orientasi(this.label, this.putaran);

  final String label;

  /// Jumlah putaran 90° searah jarum jam yang diterapkan aplikasi.
  final int putaran;

  bool get tegak => putaran.isOdd;

  Orientasi get berikutnya => values[(index + 1) % values.length];

  static Orientasi dariNama(String? nama) => values.firstWhere((o) => o.name == nama, orElse: () => Orientasi.mendatar);
}

/// Cara menyesuaikan tampilan di layar yang lebih lebar dari TV 16:9 (mis. HP mendatar 19,5:9).
///
/// Website mengukur huruf dengan `vw` (lebar layar), jadi di layar yang sangat lebar tingginya tidak
/// cukup dan tulisan terpotong. Mode otomatis mengecek tulisan terpotong langsung di halaman, lalu
/// merapatkan area tampil seperlunya (paling rapat 16:9). Di TV 16:9 tidak ada yang berubah.
enum ModeLayar {
  /// Dirapatkan seperlunya lalu direntangkan kembali selebar layar: penuh, tanpa bingkai, tanpa
  /// tulisan terpotong. Rentangan hanya sebesar yang dirapatkan (mis. ±5% di HP 19,5:9).
  isiPenuh('Penuh — sesuaikan otomatis'),

  /// Dirapatkan seperlunya tanpa direntangkan: bentuk asli, dengan bingkai tipis kiri-kanan.
  pas('Pas — sesuaikan otomatis (bingkai tipis)'),

  /// Tanpa penyesuaian: selalu selebar layar, tulisan bisa terpotong di layar yang sangat lebar.
  penuh('Penuh — tanpa penyesuaian');

  const ModeLayar(this.label);

  final String label;

  ModeLayar get berikutnya => values[(index + 1) % values.length];

  static ModeLayar dariNama(String? nama) => values.firstWhere((m) => m.name == nama, orElse: () => ModeLayar.isiPenuh);
}

/// Pengaturan aplikasi, disimpan di SharedPreferences (API lama, agar BootReceiver
/// di sisi Android bisa membaca kunci `flutter.autostart` dari berkas yang sama).
class Pengaturan {
  Pengaturan({
    required this.alamat,
    required this.intervalSinkron,
    required this.autostart,
    Orientasi orientasi = Orientasi.mendatar,
    ModeLayar modeLayar = ModeLayar.isiPenuh,
  }) : orientasi = ValueNotifier(orientasi),
       modeLayar = ValueNotifier(modeLayar);

  String alamat;
  int intervalSinkron;
  bool autostart;

  /// Didengarkan aplikasi agar tampilan langsung berputar saat diganti dari menu.
  final ValueNotifier<Orientasi> orientasi;

  /// Didengarkan layar jam agar penyesuaian langsung diterapkan saat diganti dari menu.
  final ValueNotifier<ModeLayar> modeLayar;

  static const _kunciAlamat = 'alamat';
  static const _kunciModeLayar = 'mode_layar';
  static const _kunciInterval = 'interval_sinkron';
  static const _kunciAutostart = 'autostart';
  static const _kunciOrientasi = 'orientasi';

  static Future<Pengaturan> muat() async {
    final prefs = await SharedPreferences.getInstance();
    final interval = prefs.getInt(_kunciInterval) ?? 5;
    return Pengaturan(
      alamat: normalisasiAlamat(prefs.getString(_kunciAlamat)) ?? alamatBawaan,
      intervalSinkron: pilihanIntervalSinkron.contains(interval) ? interval : 5,
      autostart: prefs.getBool(_kunciAutostart) ?? true,
      orientasi: Orientasi.dariNama(prefs.getString(_kunciOrientasi)),
      modeLayar: ModeLayar.dariNama(prefs.getString(_kunciModeLayar)),
    );
  }

  Future<void> simpan() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kunciAlamat, alamat);
    await prefs.setInt(_kunciInterval, intervalSinkron);
    await prefs.setBool(_kunciAutostart, autostart);
    await prefs.setString(_kunciOrientasi, orientasi.value.name);
    await prefs.setString(_kunciModeLayar, modeLayar.value.name);
  }
}

/// Merapikan alamat yang diketik di remote: tambah `https://` bila lupa, buang spasi.
/// Mengembalikan null bila bukan alamat http/https yang sah.
String? normalisasiAlamat(String? masukan) {
  final teks = masukan?.trim() ?? '';
  if (teks.isEmpty) {
    return null;
  }
  final denganSkema = teks.contains('://') ? teks : 'https://$teks';
  final uri = Uri.tryParse(denganSkema);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) {
    return null;
  }
  return uri.toString();
}

/// Apakah [a] dan [b] menunjuk halaman yang sama (dipakai untuk mengenali error HTTP halaman
/// utama vs. gambar/skrip). Skema (http↔https), garis miring akhir, dan #fragmen diabaikan.
bool samaHalaman(Uri a, Uri b) {
  String jalur(Uri u) => u.path.endsWith('/') ? u.path.substring(0, u.path.length - 1) : u.path;
  return a.host.toLowerCase() == b.host.toLowerCase() && jalur(a) == jalur(b) && a.query == b.query;
}

/// Alamat endpoint versi untuk mengecek server: `/id/jam-digital?x=1` → `/id/jam-digital/versi`.
Uri alamatVersi(String alamat) {
  final uri = Uri.parse(alamat);
  final jalur = uri.path.endsWith('/') ? uri.path.substring(0, uri.path.length - 1) : uri.path;
  return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: '$jalur/versi');
}
