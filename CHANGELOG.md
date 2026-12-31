# Changelog

Catatan perkembangan aplikasi **POS & Manajemen Stok Toko Kelontong** per gate.

---

## gate-1 — Fondasi

### 1. Perubahan
- Membangun alur utama kasir secara penuh: cari/filter barang → tambah ke keranjang dengan validasi batas stok → pembayaran (Tunai dengan hitung kembalian otomatis / QRIS) → pemotongan stok atomik → pratinjau & salin struk digital → pencatatan ke riwayat transaksi.
- Menerapkan navigasi konsisten untuk 3 layar utama sungguhan: **Kasir (POS)**, **Manajemen Stok**, dan **Riwayat Transaksi** menggunakan `MainShell` adaptif (`NavigationBar` untuk layar `< 600px` dan `NavigationRail` scrollable untuk `>= 600px`).
- Memisahkan lapisan tampilan (`presentation/`) dari lapisan data & state menggunakan **Riverpod** dan penyimpanan lokal **SQLite (Drift)** lengkap dengan data awal contoh barang toko kelontong.
- Menyesuaikan tata letak agar aman tanpa *overflow* pada mode HP potret, HP *landscape*, tablet/jendela lebar (termasuk *split-view* kasir dan batas lebar baca daftar), serta skala teks sistem 150%.

### 2. Keputusan
- **SQLite (Drift) dengan tipe `int` untuk nominal uang:** Dipilih agar pencatatan struk dan pemotongan stok berjalan dalam satu transaksi atomik (ACID), terhindar dari bug pembulatan desimal (`double`), serta mendukung *snapshot* harga modal/jual dan *soft delete* produk.
- **Riverpod sebagai pengelola state & pemisah data:** Dipilih agar UI hanya membaca *stream* reaktif dari database tanpa menyimpan data langsung di dalam widget.
- **Menghapus `supabase_flutter` lebih awal:** SDK backend dihapus dari `pubspec.yaml` agar pada Gate 2 integrasi server tetap memakai HTTP REST murni sesuai ketentuan.
- **Menunda layar Laporan Ringkas ke gate berikutnya:** Daripada menampilkan tab kosong/*placeholder* di Gate 1, navigasi difokuskan pada 3 layar inti yang sudah berfungsi penuh.

### 3. Kendala & Verifikasi
- Sempat ditemukan potensi *overflow* pada chip kategori tinggi statis (`36px`), kartu grid produk, baris keranjang belanja, dan input 2 kolom di form barang ketika skala teks dinaikkan ke 150% serta saat HP diputar *landscape*. Masalah diselesaikan dengan tinggi grid adaptif berbasis `textScaler`, tata letak 2 baris di panel keranjang, dan form pasangan input yang otomatis menumpuk vertikal di ruang sempit.
- Validasi form diperketat dengan pembatasan panjang digit angka agar input kosong maupun angka ekstrem tidak menyebabkan error atau *overflow* perhitungan.
- Fitur yang belum masuk di gate ini (direncanakan untuk Gate 2 & 3): autentikasi akun, sinkronisasi REST HTTP ke server, layar Laporan Ringkas, pengujian otomatis, dan fitur perangkat.

### 4. Penggunaan AI
- AI (Gemini) digunakan sebagai mentor untuk menyusun arsitektur awal (*Feature-First*), merancang skema tabel Drift beserta transaksi atomik, membantu *boilerplate* layar responsif, serta mengaudit titik rawan *overflow* untuk skala teks 150%.
- Seluruh kode diuji langsung secara manual di perangkat/emulator (alur transaksi 3× berturut-turut, masukan kosong/ekstrem, rotasi *landscape*, tablet, dan skala teks 150%) sebelum dikunci pada tag `gate-1`.