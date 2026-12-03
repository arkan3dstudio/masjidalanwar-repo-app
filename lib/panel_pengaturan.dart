import 'package:flutter/material.dart';

import 'orientasi_layar.dart';
import 'pengaturan.dart';
import 'platform_tv.dart';

/// Hasil panel yang perlu ditindaklanjuti layar utama.
enum AksiPanel { sinkron, hapusCache, pengaturanBerubah, keluar }

const _hijau = Color(0xFF0A4F3C);
const _emas = Color(0xFFC9A24A);

/// Panel menu (dibuka dengan tombol OK di remote). Semua tombol bisa dipilih dengan
/// panah atas/bawah lalu OK; tombol Back menutup panel.
class PanelPengaturan extends StatefulWidget {
  const PanelPengaturan({super.key, required this.pengaturan, this.terakhirSinkron, this.dariCadangan = false});

  final Pengaturan pengaturan;
  final DateTime? terakhirSinkron;

  /// Yang tampil sekarang salinan tersimpan (server tidak dapat diakses).
  final bool dariCadangan;

  @override
  State<PanelPengaturan> createState() => _PanelPengaturanState();
}

class _PanelPengaturanState extends State<PanelPengaturan> {
  bool _izinAutostart = true;
  bool _launcher = false;
  bool _berubah = false;
  String _versi = '';

  Pengaturan get _p => widget.pengaturan;

  @override
  void initState() {
    super.initState();
    _muatStatus();
  }

  Future<void> _muatStatus() async {
    final izin = await PlatformTv.izinAutostart();
    final launcher = await PlatformTv.launcherAktif();
    final versi = await PlatformTv.versi();
    if (mounted) {
      setState(() {
        _izinAutostart = izin;
        _launcher = launcher;
        _versi = versi;
      });
    }
  }

  void _tutup([AksiPanel? aksi]) {
    Navigator.of(context).pop(aksi ?? (_berubah ? AksiPanel.pengaturanBerubah : null));
  }

  Future<void> _ubahAlamat() async {
    final kontrol = TextEditingController(text: _p.alamat);
    final baru = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Alamat layar Jam Digital'),
        content: SizedBox(
          width: 640,
          child: TextField(
            controller: kontrol,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(hintText: alamatBawaan),
            onSubmitted: (nilai) => Navigator.of(context).pop(nilai),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(alamatBawaan), child: const Text('Kembalikan bawaan')),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.of(context).pop(kontrol.text), child: const Text('Simpan')),
        ],
      ),
    );
    final rapi = normalisasiAlamat(baru);
    if (baru == null) {
      return;
    }
    if (rapi == null) {
      _beriTahu('Alamat tidak valid. Contoh: $alamatBawaan');
      return;
    }
    setState(() {
      _p.alamat = rapi;
      _berubah = true;
    });
  }

  void _gantiInterval() {
    final i = pilihanIntervalSinkron.indexOf(_p.intervalSinkron);
    setState(() {
      _p.intervalSinkron = pilihanIntervalSinkron[(i + 1) % pilihanIntervalSinkron.length];
      _berubah = true;
    });
  }

  Future<void> _gantiAutostart() async {
    setState(() => _p.autostart = !_p.autostart);
    await _p.simpan(); // langsung disimpan: dibaca BootReceiver & PemulihCrash di sisi Android
    await PlatformTv.autostartBerubah();
  }

  /// Ganti arah tampilan: langsung berlaku (tampilan & menu ikut berputar) dan langsung disimpan.
  /// Tekan OK berulang sampai tulisan tampak tegak/benar di TV.
  Future<void> _gantiOrientasi() async {
    final baru = _p.orientasi.value.berikutnya;
    setState(() => _p.orientasi.value = baru);
    await terapkanKunciArah(baru);
    await _p.simpan();
  }

  /// Ganti penyesuaian layar lebar: langsung berlaku dan langsung disimpan.
  Future<void> _gantiModeLayar() async {
    setState(() => _p.modeLayar.value = _p.modeLayar.value.berikutnya);
    await _p.simpan();
  }

  Future<void> _bukaPengaturan({required bool wifi}) async {
    final terbuka = await PlatformTv.bukaPengaturan(wifi: wifi);
    if (!terbuka) {
      _beriTahu('Layar pengaturan tidak tersedia di perangkat ini.');
    }
  }

  Future<void> _mintaIzinAutostart() async {
    final terbuka = await PlatformTv.bukaIzinAutostart();
    if (!terbuka) {
      _beriTahu(
        'Layar izin tidak tersedia di perangkat ini. Lihat README: perintah adb untuk memberi izin, '
        'atau gunakan "Jadikan layar utama".',
      );
    }
  }

  Future<void> _gantiLauncher() async {
    await PlatformTv.aturLauncher(!_launcher);
    await _muatStatus();
    if (_launcher) {
      _beriTahu('Tekan tombol Home di remote, pilih "Jam Masjid Al-Anwar", lalu "Selalu".');
    }
  }

  void _beriTahu(String pesan) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(pesan, style: const TextStyle(fontSize: 18)),
        actions: [FilledButton(autofocus: true, onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final terakhir = widget.terakhirSinkron;
    final jamTerakhir = terakhir == null
        ? 'belum'
        : '${terakhir.hour.toString().padLeft(2, '0')}:${terakhir.minute.toString().padLeft(2, '0')}';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _tutup();
        }
      },
      child: Dialog(
        backgroundColor: const Color(0xFF0E2A22),
        insetPadding: MediaQuery.orientationOf(context) == Orientation.portrait
            ? const EdgeInsets.symmetric(horizontal: 20, vertical: 40)
            : const EdgeInsets.symmetric(horizontal: 120, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Image.asset('assets/logo.png', width: 52, height: 52),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Text(
                          'Jam Masjid Al-Anwar',
                          style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Text('v$_versi', style: const TextStyle(color: Colors.white54, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_p.alamat}\nSinkron terakhir: $jamTerakhir',
                    style: const TextStyle(color: Colors.white60, fontSize: 15),
                  ),
                  if (widget.dariCadangan)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Server tidak dapat diakses — menampilkan data tersimpan. Dicek ulang tiap menit.',
                        style: TextStyle(color: Color(0xFFEAD39A), fontSize: 15),
                      ),
                    ),
                  const SizedBox(height: 20),
                  _Tombol(
                    ikon: Icons.sync,
                    teks: 'Sinkron sekarang',
                    autofocus: true,
                    onTekan: () => _tutup(AksiPanel.sinkron),
                  ),
                  _Tombol(
                    ikon: Icons.screen_rotation_outlined,
                    teks: 'Arah layar: ${_p.orientasi.value.label}',
                    keterangan: 'OK untuk mengganti — pilih yang tulisannya tampak tegak di TV',
                    onTekan: _gantiOrientasi,
                  ),
                  _Tombol(
                    ikon: Icons.aspect_ratio,
                    teks: 'Penyesuaian layar: ${_p.modeLayar.value.label}',
                    keterangan: 'Untuk layar lebih lebar dari TV (mis. HP). Di TV 16:9 tidak berpengaruh',
                    onTekan: _gantiModeLayar,
                  ),
                  _Tombol(
                    ikon: Icons.timer_outlined,
                    teks: 'Sinkron otomatis: tiap ${_p.intervalSinkron} menit',
                    keterangan: 'OK untuk mengganti',
                    onTekan: _gantiInterval,
                  ),
                  _Tombol(
                    ikon: Icons.power_settings_new,
                    teks: 'Buka otomatis saat TV menyala: ${_p.autostart ? 'NYALA' : 'MATI'}',
                    keterangan: 'Juga membuka ulang bila aplikasi mati mendadak',
                    onTekan: _gantiAutostart,
                  ),
                  if (_p.autostart && !_izinAutostart)
                    _Tombol(
                      ikon: Icons.warning_amber_rounded,
                      teks: 'Beri izin "Tampil di atas aplikasi lain"',
                      keterangan: 'Wajib agar bisa terbuka sendiri di Android 10+',
                      warna: const Color(0xFF7A5A12),
                      onTekan: _mintaIzinAutostart,
                    ),
                  _Tombol(
                    ikon: Icons.home_outlined,
                    teks: 'Jadikan layar utama (launcher): ${_launcher ? 'NYALA' : 'MATI'}',
                    keterangan: 'Paling andal untuk TV box khusus jam masjid',
                    onTekan: _gantiLauncher,
                  ),
                  _Tombol(ikon: Icons.link, teks: 'Ubah alamat website', onTekan: _ubahAlamat),
                  Row(
                    children: [
                      Expanded(
                        child: _Tombol(
                          ikon: Icons.wifi,
                          teks: 'Pengaturan WiFi',
                          onTekan: () => _bukaPengaturan(wifi: true),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Tombol(
                          ikon: Icons.settings_outlined,
                          teks: 'Pengaturan Android',
                          onTekan: () => _bukaPengaturan(wifi: false),
                        ),
                      ),
                    ],
                  ),
                  _Tombol(
                    ikon: Icons.cleaning_services_outlined,
                    teks: 'Hapus cache & muat ulang penuh',
                    keterangan: 'Bila tampilan tidak berubah setelah update website',
                    onTekan: () => _tutup(AksiPanel.hapusCache),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _Tombol(ikon: Icons.close, teks: 'Tutup menu', onTekan: _tutup),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Tombol(
                          ikon: Icons.logout,
                          teks: 'Keluar aplikasi',
                          warna: const Color(0xFF5A1F1F),
                          onTekan: () => _tutup(AksiPanel.keluar),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol besar yang jelas terlihat saat dipilih dengan remote (bingkai emas).
class _Tombol extends StatelessWidget {
  const _Tombol({
    required this.ikon,
    required this.teks,
    required this.onTekan,
    this.keterangan,
    this.autofocus = false,
    this.warna = _hijau,
  });

  final IconData ikon;
  final String teks;
  final String? keterangan;
  final VoidCallback onTekan;
  final bool autofocus;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: FilledButton(
        autofocus: autofocus,
        onPressed: onTekan,
        style: ButtonStyle(
          alignment: Alignment.centerLeft,
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 16)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused) ? _emas : warna,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused) ? _hijau : Colors.white,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) =>
                BorderSide(color: states.contains(WidgetState.focused) ? Colors.white : Colors.transparent, width: 3),
          ),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
        child: Row(
          children: [
            Icon(ikon, size: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(teks, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
                  if (keterangan != null) Text(keterangan!, style: const TextStyle(fontSize: 14)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
