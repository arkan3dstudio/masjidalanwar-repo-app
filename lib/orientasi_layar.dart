import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'pengaturan.dart';

/// Kunci arah layar di sisi Android. Mode mendatar/tegak tetap mengunci landscape (gambar HDMI TV box
/// memang mendatar; putaran tegak dilakukan di dalam aplikasi). "Ikuti perangkat" melepas kunci.
Future<void> terapkanKunciArah(Orientasi orientasi) {
  return SystemChrome.setPreferredOrientations(
    orientasi == Orientasi.ikutiPerangkat
        ? const <DeviceOrientation>[]
        : const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
  );
}

/// Memutar seluruh tampilan aplikasi (WebView, menu, dialog) sesuai [orientasi].
///
/// Struktur widget sengaja selalu sama (RotatedBox + MediaQuery, juga saat putaran 0) agar
/// mengganti arah tidak membuat ulang WebView — halaman hanya menata ulang tata letaknya.
Widget putarTampilan(BuildContext context, Orientasi orientasi, Widget child) {
  final mq = MediaQuery.of(context);
  final tegak = orientasi.tegak;
  return RotatedBox(
    quarterTurns: orientasi.putaran,
    child: MediaQuery(
      // Ukuran ditukar agar widget (mis. lebar dialog) tahu layarnya tegak. Inset sistem ikut diputar
      // agar tetap menunjuk sisi fisik yang sama (layar jam sendiri tidak memakainya — tampil penuh).
      // viewInsets (keyboard sistem) diabaikan: keyboard tidak ikut berputar.
      data: orientasi.putaran == 0
          ? mq
          : mq.copyWith(
              size: tegak ? mq.size.flipped : mq.size,
              padding: putarInset(mq.padding, orientasi.putaran),
              viewPadding: putarInset(mq.viewPadding, orientasi.putaran),
              viewInsets: EdgeInsets.zero,
            ),
      child: child,
    ),
  );
}

/// Inset layar fisik [fisik] dilihat dari dalam tampilan yang diputar [putaran] × 90° searah jarum jam.
/// Contoh putaran 1: sisi atas tampilan berada di sisi kanan layar fisik.
EdgeInsets putarInset(EdgeInsets fisik, int putaran) {
  return switch (putaran % 4) {
    1 => EdgeInsets.fromLTRB(fisik.top, fisik.right, fisik.bottom, fisik.left),
    2 => EdgeInsets.fromLTRB(fisik.right, fisik.bottom, fisik.left, fisik.top),
    3 => EdgeInsets.fromLTRB(fisik.bottom, fisik.left, fisik.top, fisik.right),
    _ => fisik,
  };
}

/// Batas paling rapat penyesuaian otomatis: rasio TV 16:9, tempat website dirancang. Website mengukur
/// huruf dengan `vw` (lebar layar), sehingga di layar yang jauh lebih lebar — HP mendatar 19,5:9 /
/// 20:9 — tingginya tidak cukup dan tulisan terpotong (terukur: nama waktu sholat di jadwal; masih
/// utuh sampai ±18,5:9).
const double rasioTerapat = 16 / 9;

/// Besar satu langkah perapatan otomatis (¼ dari x:9), mis. 19,5:9 → 19,25:9.
const double langkahRasio = 0.25 / 9;

/// Ukuran area jam di dalam [layar] bila lebarnya dibatasi [rasioMaks] (lebar:tinggi).
/// null = tanpa batas. Hanya membatasi layar mendatar yang lebih lebar dari batas itu.
Size ukuranAreaJam(Size layar, double? rasioMaks) {
  if (rasioMaks == null || layar.isEmpty || layar.width / layar.height <= rasioMaks) {
    return layar;
  }
  return Size(layar.height * rasioMaks, layar.height);
}

/// Rasio berikutnya saat masih ada tulisan terpotong; null bila sudah di batas paling rapat (16:9).
double? rasioLebihRapat(double rasioSekarang) {
  if (rasioSekarang <= rasioTerapat + 0.0001) {
    return null;
  }
  final berikut = rasioSekarang - langkahRasio;
  return berikut < rasioTerapat ? rasioTerapat : berikut;
}

const _urutanArah = [TraversalDirection.up, TraversalDirection.right, TraversalDirection.down, TraversalDirection.left];

/// Arah di layar fisik untuk arah [arah] yang dilihat jamaah, bila tampilan diputar [putaran] × 90°
/// searah jarum jam. Contoh putaran 1: "bawah" yang dilihat jamaah = kiri di layar fisik.
TraversalDirection arahFisik(TraversalDirection arah, int putaran) =>
    _urutanArah[(_urutanArah.indexOf(arah) + putaran) % 4];

/// Pintasan tombol panah remote yang disesuaikan dengan putaran tampilan. Perpindahan fokus Flutter
/// memakai posisi di layar fisik, jadi tanpa ini panah "bawah" di TV tegak akan bergerak ke samping.
Map<ShortcutActivator, Intent> pintasanPanah(int putaran) {
  DirectionalFocusIntent intent(TraversalDirection arah) => DirectionalFocusIntent(arahFisik(arah, putaran));
  return {
    const SingleActivator(LogicalKeyboardKey.arrowUp): intent(TraversalDirection.up),
    const SingleActivator(LogicalKeyboardKey.arrowDown): intent(TraversalDirection.down),
    const SingleActivator(LogicalKeyboardKey.arrowLeft): intent(TraversalDirection.left),
    const SingleActivator(LogicalKeyboardKey.arrowRight): intent(TraversalDirection.right),
  };
}
