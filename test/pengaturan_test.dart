import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jam_masjid_tv/orientasi_layar.dart';
import 'package:jam_masjid_tv/pengaturan.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('normalisasiAlamat', () {
    test('menambah https bila skema lupa diketik', () {
      expect(
        normalisasiAlamat('  alanwar.rizapahlawan.my.id/id/jam-digital '),
        'https://alanwar.rizapahlawan.my.id/id/jam-digital',
      );
    });

    test('mempertahankan http untuk server lokal', () {
      expect(normalisasiAlamat('http://192.168.1.10:8080/id/jam-digital'), 'http://192.168.1.10:8080/id/jam-digital');
    });

    test('menolak isian kosong dan skema selain http/https', () {
      expect(normalisasiAlamat(''), isNull);
      expect(normalisasiAlamat(null), isNull);
      expect(normalisasiAlamat('javascript://alert(1)'), isNull);
      expect(normalisasiAlamat('file:///sdcard/a.html'), isNull);
    });
  });

  group('alamatVersi', () {
    test('menambah /versi dan membuang query', () {
      expect(
        alamatVersi('https://contoh.id/id/jam-digital?uji=2026-11-30T18:13:00').toString(),
        'https://contoh.id/id/jam-digital/versi',
      );
    });

    test('mengabaikan garis miring di akhir', () {
      expect(alamatVersi('https://contoh.id/en/jam-digital/').toString(), 'https://contoh.id/en/jam-digital/versi');
    });
  });

  group('Orientasi', () {
    test('berputar melewati semua pilihan lalu kembali ke mendatar', () {
      var o = Orientasi.mendatar;
      final dilewati = <Orientasi>[];
      for (var i = 0; i < Orientasi.values.length; i++) {
        dilewati.add(o);
        o = o.berikutnya;
      }
      expect(dilewati.toSet(), Orientasi.values.toSet());
      expect(o, Orientasi.mendatar);
    });

    test('nama tersimpan yang tidak dikenal jatuh ke mendatar', () {
      expect(Orientasi.dariNama('tegakKiri'), Orientasi.tegakKiri);
      expect(Orientasi.dariNama('miring'), Orientasi.mendatar);
      expect(Orientasi.dariNama(null), Orientasi.mendatar);
    });

    test('panah remote mengikuti arah yang dilihat jamaah', () {
      // Tanpa putaran: tidak berubah.
      expect(arahFisik(TraversalDirection.down, 0), TraversalDirection.down);
      // Putar kanan (90° searah jarum jam): bawah tampilan = kiri layar fisik, kiri = atas.
      expect(arahFisik(TraversalDirection.down, 1), TraversalDirection.left);
      expect(arahFisik(TraversalDirection.left, 1), TraversalDirection.up);
      // Putar kiri (270°): bawah tampilan = kanan layar fisik, atas = kiri.
      expect(arahFisik(TraversalDirection.down, 3), TraversalDirection.right);
      expect(arahFisik(TraversalDirection.up, 3), TraversalDirection.left);
    });
  });

  group('Penyesuaian layar', () {
    test('tanpa batas (null) area selalu selebar layar', () {
      expect(ukuranAreaJam(const Size(851, 393), null), const Size(851, 393));
    });

    test('batas tidak mengubah layar yang sudah lebih sempit (TV 16:9, 16:10, tegak)', () {
      const batas = 18.75 / 9;
      expect(ukuranAreaJam(const Size(1920, 1080), batas), const Size(1920, 1080));
      expect(ukuranAreaJam(const Size(1280, 800), batas), const Size(1280, 800));
      expect(ukuranAreaJam(const Size(540, 960), batas), const Size(540, 960));
      expect(ukuranAreaJam(const Size(393, 851), batas), const Size(393, 851));
    });

    test('HP 19,5:9 dirapatkan ke batas, setinggi layar', () {
      final area = ukuranAreaJam(const Size(851, 393), 18.75 / 9);
      expect(area.height, 393);
      expect(area.width, closeTo(393 * 18.75 / 9, 0.001));
      // Mode "Penuh": direntangkan kembali hanya ±4%.
      expect(851 / area.width, closeTo(1.039, 0.002));
    });

    test('perapatan selangkah ¼:9 dan berhenti di 16:9', () {
      expect(rasioLebihRapat(19.5 / 9), closeTo(19.25 / 9, 1e-9));
      expect(rasioLebihRapat(16.1 / 9), closeTo(16 / 9, 1e-9));
      expect(rasioLebihRapat(16 / 9), isNull);
      expect(rasioLebihRapat(15 / 9), isNull);
    });

    test('mode layar: bawaan "Penuh — sesuaikan otomatis", berputar, nama asing jatuh ke bawaan', () {
      expect(ModeLayar.dariNama(null), ModeLayar.isiPenuh);
      expect(ModeLayar.dariNama('aneh'), ModeLayar.isiPenuh);
      expect(ModeLayar.dariNama('pas'), ModeLayar.pas);
      expect(ModeLayar.penuh.berikutnya, ModeLayar.isiPenuh);
    });
  });

  group('putarInset (notch/kamera ikut diputar)', () {
    const fisik = EdgeInsets.fromLTRB(40, 1, 2, 3); // notch di kiri layar fisik

    test('putaran 0 tidak berubah', () {
      expect(putarInset(fisik, 0), fisik);
    });

    test('putar kanan: kiri layar fisik menjadi bawah tampilan', () {
      expect(putarInset(fisik, 1), const EdgeInsets.fromLTRB(1, 2, 3, 40));
    });

    test('putar kiri: kiri layar fisik menjadi atas tampilan', () {
      expect(putarInset(fisik, 3), const EdgeInsets.fromLTRB(3, 40, 1, 2));
    });
  });

  group('samaHalaman', () {
    final utama = Uri.parse('https://contoh.id/id/jam-digital');

    test('mengabaikan skema, garis miring akhir, huruf besar host, dan fragmen', () {
      expect(samaHalaman(Uri.parse('http://contoh.id/id/jam-digital/'), utama), isTrue);
      expect(samaHalaman(Uri.parse('https://CONTOH.id/id/jam-digital#atas'), utama), isTrue);
    });

    test('membedakan aset halaman dan halaman lain', () {
      expect(samaHalaman(Uri.parse('https://contoh.id/build/app.js'), utama), isFalse);
      expect(samaHalaman(Uri.parse('https://contoh.id/id/jam-digital/versi'), utama), isFalse);
      expect(samaHalaman(Uri.parse('https://contoh.id/id/jam-digital?uji=1'), utama), isFalse);
      expect(samaHalaman(Uri.parse('https://lain.id/id/jam-digital'), utama), isFalse);
    });
  });

  group('Pengaturan', () {
    test('memakai nilai bawaan saat belum pernah disimpan', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await Pengaturan.muat();
      expect(p.alamat, alamatBawaan);
      expect(p.intervalSinkron, 5);
      expect(p.autostart, isTrue);
    });

    test('menyimpan lalu memuat ulang, dan menolak interval di luar pilihan', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await Pengaturan.muat()
        ..alamat = 'https://contoh.id/id/jam-digital'
        ..intervalSinkron = 15
        ..autostart = false;
      p.orientasi.value = Orientasi.tegakKanan;
      p.modeLayar.value = ModeLayar.pas;
      await p.simpan();

      final dimuat = await Pengaturan.muat();
      expect(dimuat.alamat, 'https://contoh.id/id/jam-digital');
      expect(dimuat.intervalSinkron, 15);
      expect(dimuat.autostart, isFalse);
      expect(dimuat.orientasi.value, Orientasi.tegakKanan);
      expect(dimuat.modeLayar.value, ModeLayar.pas);

      SharedPreferences.setMockInitialValues({'interval_sinkron': 7});
      expect((await Pengaturan.muat()).intervalSinkron, 5);
    });
  });
}
