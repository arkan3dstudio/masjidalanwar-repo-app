import 'dart:convert';

/// Skrip yang disuntikkan ke halaman Jam Digital setiap kali selesai dimuat.
///
/// Website versi terbaru sudah mengenali aplikasi lewat User-Agent `AlAnwarJamTV` (tanpa tombol
/// Layar penuh & video pengaman, plus `window.jamDigitalSinkron()`). Versi website yang belum
/// diperbarui — atau salinan lama dari service worker — belum, sehingga:
///  - tombol "Layar penuh" tampil, padahal tidak bisa diklik (ketukan membuka menu aplikasi);
///  - video pengaman screen saver 2 px tetap berputar (tak perlu: layar dijaga Android);
///  - `window.jamDigitalSinkron` tidak ada, sehingga aplikasi terpaksa memuat ulang halaman saat
///    sinkron — bisa terjadi saat adzan/iqamah.
///
/// Skrip ini menyamakan perilaku kedua versi: menyembunyikan tombol & video, dan menyediakan
/// `jamDigitalSinkron()` yang memanggil `cekSinkron()` milik halaman (memuat ulang hanya bila
/// data berubah DAN fase normal). Aman dijalankan berulang dan tidak berbuat apa-apa di versi baru.
/// Ditulis tanpa sintaks JS modern agar jalan di WebView lama.
const String skripPenyesuaianHalaman = r'''
(function () {
  function komponenJam() {
    var el = document.querySelector('[x-data^="jamDigital"]');
    if (!el) return null;
    try {
      if (window.Alpine && typeof window.Alpine.$data === 'function') return window.Alpine.$data(el);
    } catch (e) {}
    return el._x_dataStack && el._x_dataStack.length ? el._x_dataStack[0] : null;
  }

  if (!document.getElementById('alanwar-jamtv-gaya')) {
    var gaya = document.createElement('style');
    gaya.id = 'alanwar-jamtv-gaya';
    gaya.textContent = 'button[\\@click="alihLayarPenuh()"],button[x-on\\:click="alihLayarPenuh()"]{display:none!important}';
    (document.head || document.documentElement).appendChild(gaya);
  }

  var tombol = document.querySelectorAll('button');
  for (var i = 0; i < tombol.length; i++) {
    var aksi = tombol[i].getAttribute('@click') || tombol[i].getAttribute('x-on:click') || '';
    if (aksi.indexOf('alihLayarPenuh') !== -1) tombol[i].style.setProperty('display', 'none', 'important');
  }

  var video = document.querySelectorAll('video');
  for (var j = 0; j < video.length; j++) {
    var v = video[j];
    if (v.width === 2 && v.height === 2 && v.getAttribute('aria-hidden') === 'true') {
      var wadah = v.parentNode && v.parentNode !== document.body ? v.parentNode : v;
      wadah.style.setProperty('display', 'none', 'important');
      try { v.pause(); } catch (e) {}
    }
  }

  var jam = komponenJam();
  if (jam) {
    jam.diAplikasi = true;
    if (typeof window.jamDigitalSinkron !== 'function' && typeof jam.cekSinkron === 'function') {
      window.jamDigitalSinkron = function () {
        var k = komponenJam();
        if (k && typeof k.cekSinkron === 'function') k.cekSinkron();
      };
    }
  }
  return jam ? 'jam' : 'tanpa-jam';
})()
''';

/// Menghitung tulisan yang terpotong secara tegak di halaman (kotak lebih pendek dari tulisannya dan
/// isinya disembunyikan). Dipakai penyesuaian layar otomatis. Sengaja diabaikan: tulisan yang memang
/// dipotong dengan rapi oleh website (line-clamp / elipsis mendatar), teks berjalan (bergerak
/// mendatar), dan elemen tersembunyi. Mengembalikan angka.
const String skripHitungTeksTerpotong = r'''
(function () {
  var n = 0;
  var semua = document.querySelectorAll('body *');
  for (var i = 0; i < semua.length; i++) {
    var el = semua[i];
    var punyaTeks = false;
    for (var c = el.firstChild; c; c = c.nextSibling) {
      if (c.nodeType === 3 && c.textContent.trim()) { punyaTeks = true; break; }
    }
    if (!punyaTeks || el.clientHeight === 0) continue;
    var s = getComputedStyle(el);
    if (s.display === 'none' || s.visibility === 'hidden') continue;
    var klem = s.webkitLineClamp || s.getPropertyValue('-webkit-line-clamp');
    if (klem && klem !== 'none') continue;
    if (s.overflowY === 'visible' && s.overflow === 'visible') continue;
    if (el.scrollHeight > el.clientHeight + 2) n++;
  }
  return n;
})()
''';

/// Nama penyimpanan cadangan halaman milik aplikasi (CacheStorage, terpisah dari milik website
/// sehingga tidak ikut terhapus saat service worker website berganti versi).
const String namaCadanganAplikasi = 'jamtv-apk-cadangan';

/// Dijalankan setiap halaman Jam Digital berhasil dimuat dari server: mengamankan semua yang
/// dibutuhkan untuk tampil tanpa server.
///  - aset halaman (JS/CSS `/build/assets`, font `/fonts/jam`, gambar `/uploads`) ditambahkan ke
///    penyimpanan service worker website — yang dilayani service worker saat offline. Service worker
///    website sendiri belum tentu menyimpan JS/font (terukur: hanya halaman & gambar).
///  - salinan halaman disimpan juga di [namaCadanganAplikasi].
/// Tidak menghapus apa pun. Ditulis tanpa sintaks JS modern agar jalan di WebView lama.
const String skripSimpanCadangan = r'''
(function () {
  if (!window.caches || !window.fetch || !document.querySelector('[x-data^="jamDigital"]')) return 'lewati';
  var asal = location.origin;
  var pola = /^\/(build\/assets|fonts\/jam|uploads)\//;
  var urls = {};
  function catat(alamat) {
    try {
      var u = new URL(alamat, location.href);
      if (u.origin === asal && pola.test(u.pathname)) urls[u.href] = true;
    } catch (e) {}
  }
  if (window.performance && performance.getEntriesByType) {
    performance.getEntriesByType('resource').forEach(function (e) { catat(e.name); });
  }
  [].forEach.call(document.querySelectorAll('script[src],link[href],img[src]'), function (el) {
    catat(el.getAttribute('src') || el.getAttribute('href'));
  });

  caches.keys().then(function (nama) {
    var milikWebsite = nama.filter(function (n) { return n.indexOf('jam-digital-') === 0; })[0] || 'jam-digital-v1';
    return caches.open(milikWebsite);
  }).then(function (cache) {
    return Promise.all(Object.keys(urls).map(function (u) {
      return cache.match(u).then(function (ada) {
        if (ada) return null;
        return fetch(u, { cache: 'no-store' }).then(function (r) { return r.ok ? cache.put(u, r) : null; });
      }).catch(function () {});
    }));
  }).catch(function () {});

  var kunci = asal + location.pathname.replace(/\/$/, '');
  fetch(location.href, { cache: 'no-store', credentials: 'same-origin' }).then(function (r) {
    if (!r.ok) return null;
    return r.clone().text().then(function (teks) {
      if (teks.indexOf('jamDigital') < 0) return null;
      return caches.open('jamtv-apk-cadangan').then(function (c) { return c.put(kunci, r); });
    });
  }).catch(function () {});
  return 'ok';
})()
''';

/// Dijalankan bila server menjawab error (mis. website down → 502) padahal halaman pernah berhasil
/// dimuat: menulis ulang dokumen dengan salinan halaman terakhir yang berhasil (dari penyimpanan
/// service worker website atau cadangan aplikasi). Aset diambil service worker dari penyimpanan.
/// `document.write` tidak menjalankan module script, jadi module script (JS utama website) dijalankan
/// ulang secara manual. Status ditulis di `window.__jamtvPulih`: ok | kosong | tanpa-cache | gagal.
/// Salinan dicari berdasarkan alamat halaman yang terbuka, lalu [alamatJam] dari pengaturan.
String skripPulihkanDariCadangan(String alamatJam) {
  final uri = Uri.tryParse(alamatJam);
  final kunci = uri == null ? '' : '${uri.origin}${uri.path.replaceAll(RegExp(r"/$"), '')}';
  return _skripPulihkan.replaceFirst('__KUNCI_PENGATURAN__', jsonEncode(kunci));
}

const String _skripPulihkan = r'''
(function () {
  window.__jamtvPulih = 'proses';
  if (!window.caches) { window.__jamtvPulih = 'tanpa-cache'; return 'tanpa-cache'; }
  var kunciHalaman = location.origin + location.pathname.replace(/\/$/, '');
  var kunciPengaturan = __KUNCI_PENGATURAN__;
  caches.match(kunciHalaman, { ignoreSearch: true }).then(function (r) {
    return r || (kunciPengaturan ? caches.match(kunciPengaturan, { ignoreSearch: true }) : null);
  }).then(function (r) {
    return r ? r.text() : null;
  }).then(function (html) {
    if (!html || html.indexOf('jamDigital') < 0) { window.__jamtvPulih = 'kosong'; return; }
    document.open();
    document.write(html);
    document.close();
    var modul = document.querySelectorAll('script[type="module"]');
    for (var i = 0; i < modul.length; i++) {
      var lama = modul[i], baru = document.createElement('script');
      for (var j = 0; j < lama.attributes.length; j++) baru.setAttribute(lama.attributes[j].name, lama.attributes[j].value);
      baru.textContent = lama.textContent;
      lama.parentNode.replaceChild(baru, lama);
    }
    window.__jamtvPulih = 'ok';
  }).catch(function () { window.__jamtvPulih = 'gagal'; });
  return 'proses';
})()
''';
