import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'panel_pengaturan.dart';
import 'orientasi_layar.dart';
import 'pengaturan.dart';
import 'penyesuaian_halaman.dart';

/// Penanda di User-Agent: halaman web tahu sedang tampil di aplikasi ini, sehingga tombol
/// "Layar penuh" & video pengaman screen saver tidak dipakai (layar sudah dijaga Android).
const String penandaAplikasi = 'AlAnwarJamTV/1.0';

/// Layar utama: WebView layar penuh berisi Jam Digital + sinkron otomatis + penjaga.
///
/// Sinkron:
///  - tiap [Pengaturan.intervalSinkron] menit: memanggil `window.jamDigitalSinkron()` di halaman
///    (halaman memuat ulang sendiri hanya saat fase normal, tidak saat adzan/iqamah/sholat);
///    bila halaman sedang gagal/kosong dan server bisa dihubungi → muat ulang.
///  - saat WiFi tersambung kembali → langkah yang sama.
///  - tombol "Sinkron sekarang" di panel → muat ulang langsung.
/// Penjaga: tiap 60 detik halaman ditanya; 2× tidak menjawab → muat ulang.
class LayarJam extends StatefulWidget {
  const LayarJam({super.key, required this.pengaturan});

  final Pengaturan pengaturan;

  @override
  State<LayarJam> createState() => _LayarJamState();
}

class _LayarJamState extends State<LayarJam> {
  late final WebViewController _web;
  final FocusNode _fokus = FocusNode(debugLabel: 'layar-jam');

  Timer? _timerSinkron;
  Timer? _timerPenjaga;
  Timer? _timerCobaLagi;
  Timer? _timerPesan;
  StreamSubscription<List<ConnectivityResult>>? _langgananJaringan;

  bool _gagalMuat = false;
  bool _sudahTampil = false;
  bool _adaJaringan = true;
  int _penjagaGagal = 0;
  int? _statusGagal; // kode HTTP 5xx bila server menjawab error, null bila tak terjangkau
  Uri? _halamanAktif; // halaman utama yang sedang dimuat (untuk mengenali error HTTP-nya)
  String? _pesan;
  DateTime? _terakhirSinkron;

  // Tampil dari data tersimpan saat server down (lihat _pulihkanDariCadangan).
  bool _perluPulih = false; // halaman utama baru saja dijawab 5xx → pulihkan saat selesai dimuat
  bool _dariCadangan = false; // yang tampil sekarang = salinan terakhir yang berhasil, bukan dari server

  // Penyesuaian layar lebar (lihat ModeLayar): batas rasio area jam hasil pengecekan tulisan terpotong.
  Size? _layar; // ukuran layar terakhir; berubah (mis. arah diganti) → penyesuaian diulang
  double? _rasioMaks; // null = belum dibatasi (selebar layar)
  bool _menyesuaikan = false;

  Pengaturan get _p => widget.pengaturan;

  @override
  void initState() {
    super.initState();
    _web = _buatWebView();
    _mulaiTimer();
    _langgananJaringan = Connectivity().onConnectivityChanged.listen(_jaringanBerubah);
    _p.modeLayar.addListener(_modeLayarBerubah);
  }

  void _modeLayarBerubah() {
    setState(() => _rasioMaks = null);
    _sesuaikanUkuran(tunda: true);
  }

  /// Penyesuaian layar otomatis: selama masih ada tulisan terpotong di halaman, area jam dirapatkan
  /// selangkah (¼:9) lalu dicek lagi, paling rapat 16:9. Hanya merapatkan — tidak melebarkan lagi —
  /// sehingga stabil walau isi halaman berganti (slide, info Jumat). Diulang dari awal bila ukuran
  /// layar atau mode berubah. Di TV 16:9 tidak pernah merapatkan.
  Future<void> _sesuaikanUkuran({bool tunda = false}) async {
    if (_menyesuaikan || _gagalMuat) {
      return;
    }
    _menyesuaikan = true;
    try {
      if (tunda) {
        await Future<void>.delayed(const Duration(milliseconds: 800)); // tata letak & font selesai
      }
      for (var i = 0; i < 24 && mounted; i++) {
        final layar = _layar;
        if (_p.modeLayar.value == ModeLayar.penuh || layar == null || layar.width <= layar.height) {
          return;
        }
        final terpotong = await _tanyaHalaman(skripHitungTeksTerpotong);
        if (terpotong == null || terpotong.toString() == '0') {
          return; // utuh, atau halaman tidak menjawab (biarkan seperti sekarang)
        }
        final berikut = rasioLebihRapat(_rasioMaks ?? layar.width / layar.height);
        if (berikut == null || !mounted) {
          return; // sudah 16:9 — lebih rapat dari ini bukan lagi soal layar lebar
        }
        setState(() => _rasioMaks = berikut);
        await Future<void>.delayed(const Duration(milliseconds: 800)); // WebView menata ulang
      }
    } finally {
      _menyesuaikan = false;
    }
  }

  WebViewController _buatWebView() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0A4F3C))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _gagalMuat = false;
            _statusGagal = null;
            _perluPulih = false;
            _dariCadangan = false;
            _halamanAktif = Uri.tryParse(url);
          },
          onPageFinished: (_) async {
            if (!mounted) {
              return;
            }
            if (_gagalMuat) {
              setState(() => _sudahTampil = false);
              return;
            }
            if (_perluPulih) {
              await _pulihkanDariCadangan();
              return;
            }
            _timerCobaLagi?.cancel();
            _penjagaGagal = 0;
            await _sesuaikanHalaman();
            _simpanCadangan();
            if (_sudahTampil) {
              _sesuaikanUkuran(tunda: true); // halaman dimuat ulang saat sudah tampil: sesuaikan di belakang
              return;
            }
            // Tampil pertama: sesuaikan ukuran dulu di balik layar "Memuat…" agar jamaah tidak melihat
            // tampilan bergeser.
            await _sesuaikanUkuran(tunda: true);
            if (mounted && !_gagalMuat) {
              setState(() => _sudahTampil = true);
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) {
              _halamanGagal();
            }
          },
          // Website down tapi server/Cloudflare masih menjawab (502/530…): service worker website hanya
          // memakai salinan tersimpan bila jaringan putus, bukan bila server menjawab error — jadi halaman
          // error yang tampil. Untuk halaman utama: tutup dengan layar "Memuat…", lalu pulihkan salinan
          // terakhir yang berhasil saat halaman error selesai dimuat (onPageFinished).
          onHttpError: (error) {
            final status = error.response?.statusCode ?? 0;
            final uri = error.request?.uri;
            if (status >= 500 && uri != null && _apakahHalamanUtama(uri) && mounted) {
              _perluPulih = true;
              setState(() {
                _statusGagal = status;
                _sudahTampil = false;
              });
            }
          },
          // Halaman hanya boleh berpindah di situs yang sama (mis. /id ↔ /en), bukan ke situs lain.
          onNavigationRequest: (request) {
            final tujuan = Uri.tryParse(request.url);
            final asal = Uri.tryParse(_p.alamat);
            final boleh = tujuan != null && asal != null && tujuan.host == asal.host;
            if (boleh && request.isMainFrame) {
              _halamanAktif = tujuan;
            }
            return boleh ? NavigationDecision.navigate : NavigationDecision.prevent;
          },
        ),
      );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      // Beep adzan/iqamah langsung berbunyi tanpa harus menekan tombol remote dulu.
      platform.setMediaPlaybackRequiresUserGesture(false);
      // WebView Android ikut membesarkan teks sesuai setelan "Ukuran font" HP/TV. Website sudah
      // mengukur huruf dengan vw (pas dengan layar); pembesaran membuat tulisan terpotong.
      platform.setTextZoom(100);
    }

    controller.getUserAgent().then((ua) async {
      await controller.setUserAgent('${ua ?? ''} $penandaAplikasi'.trim());
      await controller.loadRequest(Uri.parse(_p.alamat));
    });

    return controller;
  }

  void _mulaiTimer() {
    _timerSinkron?.cancel();
    _timerSinkron = Timer.periodic(Duration(minutes: _p.intervalSinkron), (_) => _sinkronOtomatis());
    _timerPenjaga?.cancel();
    _timerPenjaga = Timer.periodic(const Duration(seconds: 60), (_) => _jagaHalaman());
  }

  bool _apakahHalamanUtama(Uri uri) {
    final aktif = _halamanAktif;
    final alamat = Uri.tryParse(_p.alamat);
    return (aktif != null && samaHalaman(uri, aktif)) || (alamat != null && samaHalaman(uri, alamat));
  }

  void _halamanGagal({int? status}) {
    if (!mounted) {
      return;
    }
    setState(() {
      _gagalMuat = true;
      _sudahTampil = false;
      _statusGagal = status;
    });
    // Belum pernah tersimpan offline & server tak terjangkau → coba lagi tiap 30 detik.
    _timerCobaLagi?.cancel();
    _timerCobaLagi = Timer.periodic(const Duration(seconds: 30), (_) => _muatUlang(diam: true));
  }

  Future<void> _jaringanBerubah(List<ConnectivityResult> hasil) async {
    final ada = hasil.any((r) => r != ConnectivityResult.none);
    final baruTersambung = ada && !_adaJaringan;
    _adaJaringan = ada;
    if (baruTersambung) {
      await Future<void>.delayed(const Duration(seconds: 5)); // beri waktu DHCP/DNS
      _tampilkanPesan('Koneksi kembali — menyinkronkan…');
      await _sinkronOtomatis();
    }
  }

  /// Sinkron aman: serahkan ke halaman (ia tahu fase adzan/iqamah), atau muat ulang bila halaman rusak.
  Future<void> _sinkronOtomatis() async {
    _terakhirSinkron = DateTime.now();
    await _sesuaikanHalaman(); // pastikan jamDigitalSinkron tersedia juga di website versi lama
    final halamanSiap = await _tanyaHalaman("typeof window.jamDigitalSinkron === 'function'");
    if (halamanSiap == true) {
      await _web.runJavaScript('window.jamDigitalSinkron()').catchError((_) {});
      _sesuaikanUkuran(); // isi halaman bisa berganti (slide, info Jumat) → cek tulisan terpotong lagi
      return;
    }
    if (await _serverTerjangkau()) {
      await _muatUlang(diam: true);
    }
  }

  /// Setelah halaman berhasil dimuat dari server: amankan halaman + aset (JS, font, gambar) ke
  /// penyimpanan offline, agar bisa tampil utuh saat WiFi putus atau website down.
  Future<void> _simpanCadangan() async {
    if (_dariCadangan) {
      return;
    }
    try {
      await _web.runJavaScript(skripSimpanCadangan).timeout(const Duration(seconds: 10));
    } catch (_) {
      // tidak didukung / halaman sibuk — dicoba lagi saat halaman dimuat berikutnya
    }
  }

  /// Website down (server menjawab 5xx): tampilkan salinan halaman terakhir yang berhasil. Bila belum
  /// pernah tersimpan, baru tampil layar "Server sedang bermasalah". Server dicek tiap menit; halaman
  /// baru dimuat lagi hanya setelah server benar-benar sehat, sehingga layar tidak pernah kosong.
  Future<void> _pulihkanDariCadangan() async {
    _perluPulih = false;
    final status = _statusGagal;
    var berhasil = false;
    try {
      await _web.runJavaScript(skripPulihkanDariCadangan(_p.alamat)).timeout(const Duration(seconds: 10));
      // Tunggu salinan ditulis (status: 0 proses, 1 ok, ≥2 tidak ada / gagal, -1 tidak terbaca).
      Object? kode;
      for (var i = 0; i < 24; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        kode = await _tanyaHalaman(
          "(function(){var m={proses:0,ok:1,kosong:2,'tanpa-cache':3,gagal:4};"
          'var s=window.__jamtvPulih;return (s in m)?m[s]:-1})()',
        );
        if (kode?.toString() != '0') {
          break;
        }
      }
      if (kode?.toString() == '1' || kode?.toString() == '-1') {
        // Beri waktu JS website (Alpine) berjalan, lalu pastikan jam benar-benar hidup.
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        final hidup = await _tanyaHalaman(
          "(document.querySelector('[x-data^=\"jamDigital\"]') && window.Alpine) ? 1 : 0",
        );
        berhasil = hidup?.toString() == '1';
      }
    } catch (_) {
      berhasil = false;
    }
    if (!mounted) {
      return;
    }
    if (!berhasil) {
      _halamanGagal(status: status);
      return;
    }
    setState(() {
      _dariCadangan = true;
      _gagalMuat = false;
      _sudahTampil = true;
    });
    _penjagaGagal = 0;
    _tampilkanPesan('Server tidak dapat diakses — menampilkan data tersimpan');
    await _sesuaikanHalaman();
    _sesuaikanUkuran(tunda: true);
    _timerCobaLagi?.cancel();
    _timerCobaLagi = Timer.periodic(const Duration(seconds: 60), (_) async {
      if (_dariCadangan && await _serverTerjangkau()) {
        _timerCobaLagi?.cancel();
        await _muatUlang(diam: true);
      }
    });
  }

  /// Menyamakan halaman website versi lama dengan versi baru (lihat penyesuaian_halaman.dart):
  /// sembunyikan tombol Layar penuh & video pengaman, sediakan `window.jamDigitalSinkron()`.
  Future<void> _sesuaikanHalaman() async {
    try {
      await _web.runJavaScript(skripPenyesuaianHalaman).timeout(const Duration(seconds: 10));
    } catch (_) {
      // halaman belum siap / macet — ditangani penjaga & sinkron berikutnya
    }
  }

  Future<void> _jagaHalaman() async {
    if (_gagalMuat) {
      return; // sudah ditangani _timerCobaLagi
    }
    final jawaban = await _tanyaHalaman('1+1');
    if (jawaban == null) {
      _penjagaGagal++;
      if (_penjagaGagal >= 2) {
        _penjagaGagal = 0;
        await _muatUlang(diam: true);
      }
    } else {
      _penjagaGagal = 0;
    }
  }

  /// Menjalankan JS dan mengembalikan hasilnya (true/false/angka), atau null bila halaman macet.
  Future<Object?> _tanyaHalaman(String js) async {
    try {
      final hasil = await _web.runJavaScriptReturningResult(js).timeout(const Duration(seconds: 10));
      if (hasil is bool) {
        return hasil;
      }
      final teks = hasil.toString();
      return teks == 'true' ? true : (teks == 'false' ? false : teks);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _serverTerjangkau() async {
    final klien = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final permintaan = await klien.getUrl(alamatVersi(_p.alamat));
      final respons = await permintaan.close().timeout(const Duration(seconds: 10));
      await respons.drain<void>();
      return respons.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      klien.close(force: true);
    }
  }

  Future<void> _muatUlang({bool diam = false, bool hapusCache = false}) async {
    if (!diam) {
      _tampilkanPesan(hapusCache ? 'Menghapus cache & memuat ulang…' : 'Menyinkronkan…');
    }
    _terakhirSinkron = DateTime.now();
    if (hapusCache) {
      await _web.clearCache();
    }
    await _web.loadRequest(Uri.parse(_p.alamat));
  }

  void _tampilkanPesan(String pesan) {
    if (!mounted) {
      return;
    }
    setState(() => _pesan = pesan);
    _timerPesan?.cancel();
    _timerPesan = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _pesan = null);
      }
    });
  }

  Future<void> _bukaPanel() async {
    final alamatSebelum = _p.alamat;
    final hasil = await showDialog<AksiPanel>(
      context: context,
      builder: (_) => PanelPengaturan(pengaturan: _p, terakhirSinkron: _terakhirSinkron, dariCadangan: _dariCadangan),
    );
    _fokus.requestFocus();
    switch (hasil) {
      case AksiPanel.sinkron:
        if (await _bolehMuatUlang()) {
          await _muatUlang();
        }
      case AksiPanel.hapusCache:
        if (await _bolehMuatUlang()) {
          await _muatUlang(hapusCache: true);
        }
      case AksiPanel.pengaturanBerubah:
        await _p.simpan();
        _mulaiTimer();
        // Muat ulang hanya bila alamat berganti — mengganti interval saja tidak boleh
        // mengganggu layar (mis. sedang hitung mundur iqamah).
        if (_p.alamat != alamatSebelum) {
          await _muatUlang();
        } else {
          _tampilkanPesan('Pengaturan disimpan');
        }
      case AksiPanel.keluar:
        await SystemNavigator.pop();
      case null:
        break;
    }
  }

  /// Muat ulang manual hanya bila server sehat — kalau tidak, tampilan yang sedang jalan (termasuk
  /// salinan tersimpan) dipertahankan. Bila belum ada yang tampil, selalu boleh mencoba.
  Future<bool> _bolehMuatUlang() async {
    if (!_sudahTampil) {
      return true;
    }
    _tampilkanPesan('Memeriksa server…');
    if (await _serverTerjangkau()) {
      return true;
    }
    _tampilkanPesan('Server tidak dapat diakses — tetap memakai data tersimpan');
    return false;
  }

  KeyEventResult _tombolRemote(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final pembukaPanel = <LogicalKeyboardKey>{
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.contextMenu,
      LogicalKeyboardKey.gameButtonA,
    };
    if (pembukaPanel.contains(event.logicalKey)) {
      _bukaPanel();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _timerSinkron?.cancel();
    _timerPenjaga?.cancel();
    _timerCobaLagi?.cancel();
    _timerPesan?.cancel();
    _langgananJaringan?.cancel();
    _p.modeLayar.removeListener(_modeLayarBerubah);
    _fokus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // tombol Back tidak menutup aplikasi (keluar lewat panel)
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _tampilkanPesan('Tekan OK di remote untuk membuka menu');
        }
      },
      child: Focus(
        focusNode: _fokus,
        autofocus: true,
        onKeyEvent: _tombolRemote,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _bukaPanel, // untuk TV box dengan mouse/air-mouse/layar sentuh
          // Struktur sengaja selalu sama (hanya ukuran yang berubah) agar WebView tidak dibuat ulang
          // saat arah layar diganti.
          child: ColoredBox(
            color: Colors.black, // bingkai tipis kiri-kanan pada mode "Pas" di layar sangat lebar
            // Sengaja tanpa jarak inset sistem (notch/status bar): area jam memenuhi layar sampai tepi.
            // Inset itu justru menimbulkan bingkai kosong kiri-kanan pada mode tegak di HP.
            child: SizedBox.expand(
              child: LayoutBuilder(
                builder: (context, batas) {
                  final layar = batas.biggest;
                  if (layar != _layar) {
                    // Layar berubah (arah diganti / pertama kali): ulangi penyesuaian dari selebar layar.
                    final pertama = _layar == null;
                    _layar = layar;
                    _rasioMaks = null;
                    if (!pertama) {
                      WidgetsBinding.instance.addPostFrameCallback((_) => _sesuaikanUkuran(tunda: true));
                    }
                  }
                  final mode = _p.modeLayar.value;
                  final area = ukuranAreaJam(layar, mode == ModeLayar.penuh ? null : _rasioMaks);
                  // Mode "Penuh — sesuaikan otomatis": area yang sudah dirapatkan direntangkan kembali
                  // selebar layar (hanya sebesar perapatannya, mis. ±4% di HP 19,5:9).
                  final rentang = mode == ModeLayar.isiPenuh && area.width > 0 ? layar.width / area.width : 1.0;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // Struktur WebView selalu sama (hanya ukuran/skala yang berubah) agar tidak dibuat ulang.
                      Center(
                        child: Transform.scale(
                          scaleX: rentang,
                          scaleY: 1,
                          child: SizedBox(
                            width: area.width,
                            height: area.height,
                            // WebView hanya untuk tampil: tidak menerima fokus/sentuhan agar tombol remote
                            // selalu sampai ke aplikasi (OK = buka menu).
                            child: ExcludeFocus(
                              child: IgnorePointer(child: WebViewWidget(controller: _web)),
                            ),
                          ),
                        ),
                      ),
                      if (!_sudahTampil) _LayarMenunggu(gagal: _gagalMuat, status: _statusGagal, alamat: _p.alamat),
                      if (_pesan != null) Positioned(left: 24, bottom: 24, child: _Lencana(teks: _pesan!)),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LayarMenunggu extends StatelessWidget {
  const _LayarMenunggu({required this.gagal, required this.alamat, this.status});

  final bool gagal;
  final int? status;
  final String alamat;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0A4F3C),
      // Di layar pendek (HP mendatar) atau dengan font sistem besar, isi diperkecil agar muat utuh —
      // teks tetap terbungkus pada lebar layar, lalu seluruh kolom diskalakan bila terlalu tinggi.
      child: LayoutBuilder(
        builder: (context, batas) => Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: (batas.maxWidth - 32).clamp(0, double.infinity)),
                child: _isi(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _isi() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/logo.png', width: 140, height: 140),
        const SizedBox(height: 28),
        if (!gagal) const CircularProgressIndicator(color: Color(0xFFC9A24A)),
        const SizedBox(height: 20),
        Text(
          !gagal
              ? 'Memuat Jam Digital…'
              : (status != null ? 'Server sedang bermasalah' : 'Belum bisa terhubung ke server'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w600),
        ),
        if (gagal) ...[
          const SizedBox(height: 10),
          Text(
            status != null
                ? 'Server menjawab kode $status. Mencoba lagi otomatis tiap 30 detik.\n$alamat'
                : 'Periksa WiFi. Mencoba lagi otomatis tiap 30 detik.\n$alamat',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 18),
          ),
          const SizedBox(height: 10),
          const Text('Tekan OK di remote untuk menu', style: TextStyle(color: Color(0xFFEAD39A), fontSize: 16)),
        ],
      ],
    );
  }
}

class _Lencana extends StatelessWidget {
  const _Lencana({required this.teks});

  final String teks;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(999)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Text(teks, style: const TextStyle(color: Colors.white, fontSize: 18)),
      ),
    );
  }
}
