import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jam_masjid_tv/orientasi_layar.dart';
import 'package:jam_masjid_tv/pengaturan.dart';

/// Menu tiruan: tiga tombol bersusun (seperti panel pengaturan), dalam tampilan yang diputar.
Widget _aplikasi(Orientasi orientasi, List<FocusNode> fokus, {void Function(Size)? ukuran}) {
  return MaterialApp(
    shortcuts: {...WidgetsApp.defaultShortcuts, ...pintasanPanah(orientasi.putaran)},
    builder: (context, child) => putarTampilan(context, orientasi, child!),
    home: Builder(
      builder: (context) {
        ukuran?.call(MediaQuery.sizeOf(context));
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < fokus.length; i++)
                  TextButton(focusNode: fokus[i], autofocus: i == 0, onPressed: () {}, child: Text('Tombol $i')),
              ],
            ),
          ),
        );
      },
    ),
  );
}

void main() {
  for (final orientasi in Orientasi.values) {
    testWidgets('${orientasi.name}: panah bawah/atas memindah fokus ke tombol berikutnya/sebelumnya', (tester) async {
      tester.view.physicalSize = const Size(1280, 720); // layar TV mendatar
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final fokus = List.generate(3, (i) => FocusNode(debugLabel: 'tombol-$i'));
      Size? ukuranTampilan;
      await tester.pumpWidget(_aplikasi(orientasi, fokus, ukuran: (s) => ukuranTampilan = s));
      await tester.pump();

      // Website/widget melihat layar tegak (tinggi > lebar) hanya pada mode tegak.
      expect(ukuranTampilan!.height > ukuranTampilan!.width, orientasi.tegak);
      expect(fokus[0].hasPrimaryFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(fokus[1].hasPrimaryFocus, isTrue, reason: 'bawah → tombol 1');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(fokus[2].hasPrimaryFocus, isTrue, reason: 'bawah → tombol 2');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(fokus[1].hasPrimaryFocus, isTrue, reason: 'atas → tombol 1');

      for (final f in fokus) {
        f.dispose();
      }
    });
  }
}
