import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'layar_jam.dart';
import 'orientasi_layar.dart';
import 'pengaturan.dart';

/// Jam Masjid Al-Anwar — aplikasi Android TV yang menampilkan layar Jam Digital website
/// secara penuh, selalu menyala, dan terbuka otomatis saat TV/TV box dinyalakan.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final pengaturan = await Pengaturan.muat();
  await terapkanKunciArah(pengaturan.orientasi.value);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(JamMasjidApp(pengaturan: pengaturan));
}

class JamMasjidApp extends StatelessWidget {
  const JamMasjidApp({super.key, required this.pengaturan});

  final Pengaturan pengaturan;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Orientasi>(
      valueListenable: pengaturan.orientasi,
      builder: (context, orientasi, _) => MaterialApp(
        title: 'Jam Masjid Al-Anwar',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0A4F3C), brightness: Brightness.dark),
          useMaterial3: true,
        ),
        shortcuts: {
          ...WidgetsApp.defaultShortcuts,
          // Tombol tengah (OK) remote Android TV = menekan tombol yang sedang dipilih.
          const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
          // Panah remote mengikuti arah yang dilihat jamaah saat tampilan diputar tegak.
          ...pintasanPanah(orientasi.putaran),
        },
        // Seluruh tampilan (termasuk menu & dialog) ikut diputar pada mode tegak.
        builder: (context, child) => putarTampilan(context, orientasi, child!),
        home: Scaffold(
          backgroundColor: const Color(0xFF0A4F3C),
          body: LayarJam(pengaturan: pengaturan),
        ),
      ),
    );
  }
}
