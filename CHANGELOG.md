# Changelog

Catatan perkembangan aplikasi **POS & Manajemen Stok Toko Kelontong** per gate.

---

## gate-1 — Fondasi

### 1. Perubahan

- Membangun alur utama kasir secara penuh: cari/filter barang → tambah ke keranjang dengan validasi batas stok → pembayaran (Tunai dengan hitung kembalian otomatis / QRIS) → pemotongan stok atomik → pratinjau & salin struk digital → pencatatan ke riwayat transaksi.
- Menerapkan navigasi konsisten untuk 3 layar utama sungguhan: **Kasir (POS)**, **Manajemen Stok**, dan **Riwayat Transaksi** menggunakan `MainShell` adaptif (`NavigationBar` untuk layar `< 600px` dan `NavigationRail` scrollable untuk `>= 600px`).
- Memisahkan lapisan tampilan (`presentation/`) dari lapisan data & state menggunakan **Riverpod** dan penyimpanan lokal **SQLite (Drift)** lengkap dengan data awal contoh barang toko kelontong.
- Menyesuaikan tata letak agar aman tanpa _overflow_ pada mode HP potret, HP _landscape_, tablet/jendela lebar (termasuk _split-view_ kasir dan batas lebar baca daftar), serta skala teks sistem 150%.

### 2. Keputusan

- **SQLite (Drift) dengan tipe `int` untuk nominal uang:** Dipilih agar pencatatan struk dan pemotongan stok berjalan dalam satu transaksi atomik (ACID), terhindar dari bug pembulatan desimal (`double`), serta mendukung _snapshot_ harga modal/jual dan _soft delete_ produk.
- **Riverpod sebagai pengelola state & pemisah data:** Dipilih agar UI hanya membaca _stream_ reaktif dari database tanpa menyimpan data langsung di dalam widget.
- **Menghapus `supabase_flutter` lebih awal:** SDK backend dihapus dari `pubspec.yaml` agar pada Gate 2 integrasi server tetap memakai HTTP REST murni sesuai ketentuan.
- **Menunda layar Laporan Ringkas ke gate berikutnya:** Daripada menampilkan tab kosong/_placeholder_ di Gate 1, navigasi difokuskan pada 3 layar inti yang sudah berfungsi penuh.

### 3. Kendala & Verifikasi

- Sempat ditemukan potensi _overflow_ pada chip kategori tinggi statis (`36px`), kartu grid produk, baris keranjang belanja, dan input 2 kolom di form barang ketika skala teks dinaikkan ke 150% serta saat HP diputar _landscape_. Masalah diselesaikan dengan tinggi grid adaptif berbasis `textScaler`, tata letak 2 baris di panel keranjang, dan form pasangan input yang otomatis menumpuk vertikal di ruang sempit.
- Validasi form diperketat dengan pembatasan panjang digit angka agar input kosong maupun angka ekstrem tidak menyebabkan error atau _overflow_ perhitungan.
- Fitur yang belum masuk di gate ini (direncanakan untuk Gate 2 & 3): autentikasi akun, sinkronisasi REST HTTP ke server, layar Laporan Ringkas, pengujian otomatis, dan fitur perangkat.

### 4. Penggunaan AI
<<<<<<< HEAD

- AI (Gemini) digunakan sebagai mentor untuk menyusun arsitektur awal (_Feature-First_), merancang skema tabel Drift beserta transaksi atomik, membantu _boilerplate_ layar responsif, serta mengaudit titik rawan _overflow_ untuk skala teks 150%.
- Seluruh kode diuji langsung secara manual di perangkat/emulator (alur transaksi 3× berturut-turut, masukan kosong/ekstrem, rotasi _landscape_, tablet, dan skala teks 150%) sebelum dikunci pada tag `gate-1`.

=======
- AI (Gemini) digunakan sebagai mentor untuk menyusun arsitektur awal (*Feature-First*), merancang skema tabel Drift beserta transaksi atomik, membantu *boilerplate* layar responsif, serta mengaudit titik rawan *overflow* untuk skala teks 150%.
- Seluruh kode diuji langsung secara manual di perangkat/emulator (alur transaksi 3× berturut-turut, masukan kosong/ekstrem, rotasi *landscape*, tablet, dan skala teks 150%) sebelum dikunci pada tag `gate-1`.
>>>>>>> df6be14ad7286b4f40ba20f5c7b89ae77f4148b0
## gate-2 — Data

### 1. Perubahan

- Mengintegrasikan backend Supabase melalui HTTP REST murni (`http`) tanpa SDK untuk autentikasi (`/auth/v1/signup`, `/auth/v1/token`, `/auth/v1/logout`) dan CRUD entitas `products` (`GET`, `POST` upsert, `DELETE`).
- Menyimpan token sesi secara aman menggunakan `flutter_secure_storage` agar status masuk bertahan setelah aplikasi ditutup ulang, termasuk saat dibuka dalam mode pesawat.
- Membangun `SyncNotifier` berbasis `connectivity_plus` untuk mendeteksi status jaringan, menampung antrean perubahan lokal (`isSynced = false`), dan otomatis menyinkronkan ke server saat jaringan kembali aktif.
- Memisahkan penanganan kegagalan jaringan/server menjadi kategori tegas (`NoNetworkException`, `SessionExpiredException`, `DataRejectedException`, `ServerFailureException`) dengan warna, ikon, dan pesan berbeda di UI.
- Mengamankan `SUPABASE_URL` dan `SUPABASE_ANON_KEY` melalui `--dart-define-from-file=env.json` yang diabaikan oleh `.gitignore`.

### 2. Keputusan

- **REST murni (`http`) menggantikan `supabase_flutter`:** Dipilih sesuai ketentuan Gate 2 agar struktur _request_ HTTP, header `Authorization: Bearer`, kode status, dan _parsing_ error terkontrol penuh.
- **Push-before-Pull dengan proteksi perubahan offline:** Perubahan lokal yang belum tersinkronisasi dikirim terlebih dahulu sebelum menarik data server, dan `mergeRemoteProducts` melewati ID yang masih `isSynced = false` agar editan offline tidak pernah tertimpa.
- **Soft-delete lokal + HTTP `DELETE` ke server:** Menghapus produk tetap memakai `isDeleted = true` di SQLite agar relasi riwayat transaksi lokal aman, sementara saat sinkronisasi aplikasi mengirim `HTTP DELETE` ke tabel server.

### 3. Kendala & Verifikasi

- Menambahkan jeda 1 detik setelah `connectivity_plus` mendeteksi jaringan kembali menyala dari mode pesawat agar tidak memicu gagal DNS sesaat sebelum rute internet siap.
- Menyediakan tombol pengujian _debug_ (`kDebugMode`) untuk merusak token di _secure storage_ guna memverifikasi respons HTTP 401 menampilkan pesan "Sesi Berakhir".

### 4. Penggunaan AI

- AI (Gemini) membantu merancang struktur `ApiErrorParser`, skema RLS PostgreSQL, serta pola sinkronisasi _push-then-pull_ dengan `connectivity_plus` v6 (`List<ConnectivityResult>`).
- Seluruh skenario (kunci aman, persistensi login, mode pesawat, perubahan offline→online, token rusak 401, dan URL server salah) diverifikasi langsung pada perangkat/emulator.
