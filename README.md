# Jam Masjid Al-Anwar — aplikasi Android TV

Menampilkan layar Jam Digital website (`/id/jam-digital`) secara penuh di Android TV / TV box:
layar **selalu menyala** (tanpa screen saver), **terbuka otomatis** saat TV box menyala, dan
**sinkron otomatis** dengan website.

APK siap pasang (v1.3.0, satu APK per jenis prosesor):

| Berkas | Untuk | Ukuran |
|---|---|---|
| `rilis/JamMasjidAlAnwar-TV-v1.3.0-armeabi-v7a.apk` | **Pilihan aman untuk hampir semua TV box ARM** (32-bit; juga jalan di prosesor 64-bit) | 14,7 MB |
| `rilis/JamMasjidAlAnwar-TV-v1.3.0-arm64-v8a.apk` | TV box/HP ARM 64-bit murni | 17,3 MB |
| `rilis/JamMasjidAlAnwar-TV-v1.3.0-x86_64.apk` | Emulator / perangkat Intel | 18,7 MB |

Cek jenis prosesor: `adb shell getprop ro.product.cpu.abilist` (ada `armeabi-v7a` → pakai APK armeabi-v7a).
Bila salah pilih, Android menolak memasang ("App not installed") — coba berkas lain.
Versi lama universal (`v1.0.0.apk`, 51 MB) masih disimpan; v1.3.0 bisa dipasang menimpanya tanpa uninstall.

### Perubahan v1.3.0
- **Tetap tampil walau website down / WiFi putus** — selama aplikasi pernah sekali berhasil memuat Jam Digital.
  Lihat bagian "Tahan offline & website down" di bawah.

### Perubahan v1.2.0
- **Penyesuaian layar otomatis** (menu → **Penyesuaian layar**) — mengganti bingkai hitam 16:9 dari v1.1.1.
  Aplikasi mengecek langsung di halaman apakah ada tulisan terpotong; bila ada, area jam dirapatkan selangkah demi
  selangkah (¼:9) sampai semua tulisan utuh — paling rapat 16:9. Pilihan:
  - **Penuh — sesuaikan otomatis** (bawaan): setelah dirapatkan, direntangkan kembali selebar layar → penuh, tanpa
    bingkai, tanpa tulisan terpotong. Rentangannya kecil: HP 19,5:9 cukup dirapatkan ke 18,75:9 (±4%).
  - **Pas — sesuaikan otomatis**: dirapatkan tanpa direntangkan → bentuk asli, bingkai tipis kiri-kanan (±16 px).
  - **Penuh — tanpa penyesuaian**: seperti versi awal (tulisan bisa terpotong di layar sangat lebar).
  Di TV 16:9 dan mode tegak tidak ada perubahan. Penyesuaian dilakukan di balik layar "Memuat…" saat pertama tampil,
  dan dicek ulang setiap sinkron (isi halaman bisa berganti).

### Perubahan v1.1.2
- **Mode tegak kembali penuh sampai tepi** — tidak ada lagi sisi kosong di kiri-kanan. Penyebabnya jarak inset
  sistem (notch/status bar) yang ditambahkan di v1.1.1; saat tampilan diputar, inset atas/bawah layar fisik menjadi
  sisi kiri-kanan. Jarak itu dihapus: area jam selalu memenuhi layar.

### Perubahan v1.1.1
- **Tulisan tidak lagi terpotong di HP.** Website mengukur huruf dengan `vw` (lebar layar); di HP mendatar yang jauh
  lebih lebar dari TV (19,5:9 / 20:9) tingginya tidak cukup — terukur: nama waktu sholat di jadwal terpotong.
  Area jam kini dibatasi maksimal **16:9** di tengah (sisanya bingkai hitam). TV 16:9 & layar tegak tidak berubah.
  *(Diganti penyesuaian otomatis di v1.2.0.)*
- Teks website tidak ikut membesar oleh setelan **Ukuran font** HP/TV (`textZoom` dikunci 100%).
- ~~Area notch/kamera berlubang dihindari~~ (dibatalkan di v1.1.2 — menimbulkan sisi kosong pada mode tegak).
- Layar "Memuat… / Belum bisa terhubung" mengecil otomatis di layar pendek agar tidak terpotong.

### Perubahan v1.1.0
- **Tampilan tegak (portrait)** untuk TV yang dipasang berdiri. Menu → **Arah layar** (tekan OK berulang):
  Mendatar → Tegak (putar kanan) → Tegak (putar kiri) → Ikuti perangkat. Pilih yang tulisannya tampak tegak di TV;
  langsung berlaku tanpa memuat ulang halaman, dan tersimpan. Lihat bagian "TV dipasang tegak" di bawah.

### Perubahan v1.0.2
- **Tombol "Layar penuh" website disembunyikan di aplikasi** (sebelumnya tampil tapi tidak bisa diklik — ketukan
  membuka menu aplikasi). Aplikasi menyuntikkan `lib/penyesuaian_halaman.dart` setiap halaman selesai dimuat, sehingga
  website versi lama (atau salinan lama dari service worker) berperilaku sama dengan versi baru yang mengenali
  User-Agent `AlAnwarJamTV`: tombol Layar penuh & video pengaman screen saver disembunyikan, dan
  `window.jamDigitalSinkron()` disediakan (memanggil `cekSinkron()` halaman → muat ulang hanya bila data berubah dan
  fase normal). Akibatnya sinkron otomatis tidak lagi memaksa muat ulang saat adzan/iqamah.

### Perubahan v1.0.1
- **Buka ulang otomatis bila aplikasi mati mendadak** (mis. WebView dihentikan sistem karena RAM penuh) — dalam ±3 menit.
- **Error server (5xx, mis. Cloudflare Tunnel mati)** tidak lagi menampilkan halaman error Cloudflare; muncul layar
  "Server sedang bermasalah" dan mencoba lagi tiap 30 detik.
- Menu: tombol **Pengaturan WiFi** dan **Pengaturan Android** (berguna saat mode layar utama aktif).
- Mengganti interval sinkron tidak lagi memuat ulang halaman (tidak mengganggu hitung mundur iqamah).

## Fitur

| Fitur | Cara kerja |
|---|---|
| Layar selalu menyala | `FLAG_KEEP_SCREEN_ON` di Android — TV box tidak tidur/screen saver selama aplikasi tampil |
| Buka otomatis saat menyala | `BootReceiver` (BOOT_COMPLETED) + setelah aplikasi diperbarui. Bisa dimatikan di menu |
| Mode layar utama (launcher) | Opsional: aplikasi menjadi "Home" TV box → selalu tampil saat menyala / tombol Home |
| Sinkron otomatis | Tiap 1/5/10/15/30 menit memanggil `window.jamDigitalSinkron()` di halaman (halaman hanya memuat ulang saat fase normal, tidak saat adzan/iqamah/sholat) |
| Sinkron saat WiFi kembali | Koneksi tersambung lagi → sinkron |
| Sinkron sekarang | Tombol di menu (muat ulang langsung) |
| Penjaga (watchdog) | Tiap 60 dtk halaman dicek; 2× tidak menjawab → muat ulang |
| Pemulih crash | `PemulihCrash.kt`: alarm 3 menit yang terus dimundurkan selama aplikasi hidup; bila proses mati, alarm berbunyi → layar jam dibuka lagi. Ikut setelan "Buka otomatis"; batal bila keluar lewat menu. Butuh izin yang sama dengan auto-start (overlay atau mode layar utama) |
| Error server 5xx | Halaman utama dijawab 5xx → layar "Server sedang bermasalah", coba lagi tiap 30 dtk |
| Offline & website down | Tampilan terakhir yang berhasil selalu dipakai saat WiFi putus atau website down (lihat "Tahan offline & website down") |
| Server tidak terjangkau saat pertama | Layar "Belum bisa terhubung", mencoba lagi tiap 30 dtk |
| Beep langsung bunyi | Pemutaran audio tanpa perlu menekan tombol dulu |
| Aman | Halaman hanya boleh berpindah di domain yang sama; alamat hanya http/https |
| Penyesuaian layar otomatis | Di layar yang lebih lebar dari TV (HP mendatar), tulisan terpotong dideteksi di halaman (`skripHitungTeksTerpotong`) lalu area jam dirapatkan seperlunya (min. 16:9) dan — mode bawaan — direntangkan kembali selebar layar. Area jam selalu sampai tepi (tanpa jarak inset); `textZoom` WebView dikunci 100% |
| Tampilan tegak (portrait) | `lib/orientasi_layar.dart`: seluruh tampilan diputar 90° di dalam aplikasi → WebView berukuran tegak → website memakai susunan `portrait:` (CSS `orientation: portrait`). Panah remote ikut disesuaikan |

## Tahan offline & website down

Setelah Jam Digital **sekali berhasil dimuat**, tampilan terakhir yang berhasil selalu dipakai bila server tidak
dapat diakses. Jadwal sholat tersimpan **setahun penuh (366 hari)** di halaman, jadi jam & jadwal tetap benar
berhari-hari tanpa internet.

| Kondisi | Yang terjadi |
|---|---|
| WiFi putus / tanpa internet / server lambat (> 6 dtk) | Service worker website menampilkan halaman tersimpan |
| **Website down tapi Cloudflare menjawab error (502/530…)** | Service worker website menampilkan halaman error → **aplikasi** menulis ulang dengan salinan terakhir yang berhasil (`skripPulihkanDariCadangan`), lalu mengecek server tiap menit; halaman baru dimuat lagi hanya setelah server sehat |
| TV box menyala saat website down / WiFi belum tersambung | Sama seperti dua baris di atas — langsung tampil dari salinan tersimpan |
| Sinkron sekarang / Hapus cache saat server tidak terjangkau | Tidak dijalankan — tampilan yang sedang jalan dipertahankan |
| Belum pernah sekali pun berhasil dimuat | Layar "Belum bisa terhubung / Server sedang bermasalah", mencoba lagi tiap 30 dtk |

Agar salinan tersimpan utuh (bukan hanya HTML), setiap kali halaman berhasil dimuat aplikasi mengamankan JS/CSS
(`/build/assets`), font (`/fonts/jam`), dan gambar (`/uploads`) ke penyimpanan service worker website — yang
semula hanya menyimpan halaman & gambar — serta menyimpan salinan halaman di penyimpanan aplikasi sendiri
(`jamtv-apk-cadangan`, tidak ikut terhapus saat service worker website berganti versi). Lihat
`lib/penyesuaian_halaman.dart`. Saat tampil dari salinan, menu menampilkan keterangan "menampilkan data tersimpan".

## Pemakaian dengan remote

- **OK** → buka menu. Pilih dengan panah atas/bawah, **OK** untuk menekan, **Back** untuk menutup.
- Menu: Sinkron sekarang · Arah layar · Penyesuaian layar · Interval sinkron · Buka otomatis saat TV menyala · Izin auto-start ·
  Jadikan layar utama · Ubah alamat website · Pengaturan WiFi · Pengaturan Android ·
  Hapus cache & muat ulang · Keluar aplikasi.
- Tombol **Back** di layar jam tidak menutup aplikasi (agar tidak tertutup tak sengaja).

## TV dipasang tegak (portrait)

1. Pasang TV berdiri, nyalakan aplikasi → tekan **OK** → **Arah layar**.
2. Tekan **OK** berulang sampai tulisan tampak tegak: **Tegak — putar kanan** atau **Tegak — putar kiri**
   (tergantung TV diputar ke arah mana). Menu ikut berputar, dan panah remote mengikuti arah yang terlihat
   (bawah = bawah). Pilihan tersimpan & tetap dipakai setelah TV box dinyalakan ulang.
3. Website otomatis berganti ke susunan tegak (jam besar di atas, jadwal sholat bersusun).

Rotasi dilakukan di dalam aplikasi, jadi tidak perlu pengaturan rotasi di TV box (banyak TV box memang tidak
menyediakannya). **Ikuti perangkat** hanya untuk tablet/HP atau box signage yang rotasinya sudah diatur di sistem
Android: aplikasi tidak memutar apa pun dan tidak mengunci arah.

Catatan: keyboard layar (saat **Ubah alamat website**) adalah milik sistem dan tidak ikut berputar — ubah alamat
saat mode Mendatar bila perlu.

## Memasang di TV box

1. Salin APK ke flashdisk → buka dengan aplikasi file manager di TV box, **atau** dari laptop:
   `adb connect <IP-TV-box>:5555` lalu `adb install -r rilis/JamMasjidAlAnwar-TV-v1.3.0-armeabi-v7a.apk`.
   (Izinkan "Sumber tidak dikenal" untuk file manager bila diminta.)
2. Buka aplikasi **Jam Masjid Al-Anwar** sekali.
3. Agar terbuka otomatis saat menyala (Android 10+), pilih salah satu:
   - Menu → **Beri izin "Tampil di atas aplikasi lain"** → aktifkan untuk Jam Masjid Al-Anwar, atau bila
     layar izin tidak ada di TV box: `adb shell appops set id.masjidalanwar.jam_masjid_tv SYSTEM_ALERT_WINDOW allow`
   - **Paling andal untuk TV box khusus jam:** Menu → **Jadikan layar utama: NYALA** → tekan **Home** di
     remote → pilih **Jam Masjid Al-Anwar** → **Selalu**. (Untuk membatalkan: menu → MATI.)
4. Pengaturan TV box: Screen saver / Daydream → **Tidak pernah**; Tidur → **Tidak pernah**.
5. TV LG/merek lain: input **HDMI** tempat TV box; **Mati otomatis** → Mati.

Uji cepat dari HP (scrcpy): pasang APK di HP Android, putar layar mendatar — aplikasi berjalan sama
(tanpa remote: ketuk layar untuk membuka menu).

## Pengembangan

```bash
flutter pub get
flutter analyze && flutter test
flutter build apk --release --split-per-abi   # hasil: build/app/outputs/flutter-apk/app-<abi>-release.apk
```

Naikkan `version:` di `pubspec.yaml` (mis. `1.0.2+3`) setiap rilis baru.

**Tetap pakai `--split-per-abi`.** Dengan split, versionCode = 1000×ABI + build (v1.0.1+2 → 1002/2002/4002).
Bila kembali membuat APK universal, versionCode-nya hanya `+build` (mis. 3) — lebih kecil dari 1002, sehingga
Android menolaknya sebagai "downgrade" di TV box yang sudah memasang versi split.

**Kunci tanda tangan** (`android/key.properties` + `android/app/jam-masjid-rilis.jks`) tidak di-commit.
**Simpan cadangannya** (flashdisk/cloud pribadi): APK pembaruan harus ditandatangani kunci yang sama;
bila hilang, aplikasi lama harus di-uninstall dulu sebelum memasang versi baru.

Berkas utama: `lib/layar_jam.dart` (WebView, sinkron, penjaga, remote), `lib/panel_pengaturan.dart` (menu),
`lib/pengaturan.dart`, `android/app/src/main/kotlin/.../MainActivity.kt` (layar menyala, launcher, izin),
`BootReceiver.kt` (auto-start).

Website pasangan: proyek `../masjidalanwar-laravel` (halaman mengenali aplikasi lewat User-Agent
`AlAnwarJamTV`, lalu menyembunyikan tombol Layar penuh & video pengaman screen saver).
#   m a s j i d a l a n w a r - r e p o - a p p  
 