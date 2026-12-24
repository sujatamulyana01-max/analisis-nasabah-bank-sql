# Proses pengerjaan

Dokumen ini menjelaskan langkah dari data mentah sampai rekomendasi, keputusan di tiap langkah, dan alasannya. Hasil akhirnya ada di [README](README.md).

```mermaid
flowchart LR
    asc["7 file .asc<br>kode berbahasa Ceko"] --> satu["01 tabel bersih<br>+ saldo harian"]
    satu --> dua["02 cek data"]
    dua --> tiga["03 aktivitas<br>dan dana"]
    dua --> empat["04 uji<br>13 sinyal"]
    empat --> lima["05 aturan<br>peninjauan"]
    lima --> web["web/<br>halaman interaktif"]
    dua --> enam["06 calon<br>pemegang kartu"]
```

## 1. Mengenali data dan menerjemahkannya

Data mentahnya tujuh file teks dengan kode berbahasa Ceko dan tanggal berformat `YYMMDD`. File [`01_tabel.sql`](sql/01_tabel.sql) mengubahnya menjadi tabel dengan nama yang jelas, tipe data yang benar, serta kunci utama dan kunci asing. Kunci itu ikut memeriksa data: kalau ada transaksi untuk rekening yang tidak dikenal, proses langsung berhenti.

| Kode asli | Arti yang dipakai |
|---|---|
| `PRIJEM` / `VYDAJ` / `VYBER` | Uang masuk / keluar / keluar (dibuktikan di langkah 2) |
| `UROK`, `SANKC. UROK`, `SLUZBY` | Bunga, denda saldo minus, biaya admin. Dibuat oleh bank, bukan nasabah |
| Status pinjaman `A`, `B`, `C`, `D` | Lunas, selesai tapi tidak lunas, berjalan lancar, berjalan tapi menunggak |
| Nomor lahir, bulan ditambah 50 | Perempuan |

Pinjaman disebut bermasalah kalau statusnya `B` atau `D`.

## 2. Memeriksa data

Sebelas pemeriksaan, semuanya lolos ([`cek_data.csv`](hasil/cek_data.csv)). Yang terpenting adalah saldo: saldo setiap rekening dihitung ulang dari transaksi pertama dengan `SUM() OVER`, lalu dibandingkan dengan saldo yang tercatat di 814.768 pasangan rekening dan hari. Semuanya cocok, dengan selisih terbesar 2,8 koruna karena pembulatan.

Pemeriksaan yang sama menjawab arti kode `VYBER`, yang muncul di 16.666 transaksi tapi tidak ada di dokumentasi. Kalau dianggap uang masuk, hanya 76,0% saldo yang cocok ([`uji_kode_vyber.csv`](hasil/uji_kode_vyber.csv)).

**Keputusan:** urutan transaksi dalam satu hari tidak dicatat, jadi yang dibandingkan adalah saldo akhir hari, bukan saldo setiap transaksi.

## 3. Pertanyaan pertama: apakah nasabah pergi?

Sebuah rekening dihitung aktif kalau ada minimal satu transaksi oleh nasabah pada bulan itu. Bunga dan biaya admin tidak dihitung. Hasilnya nyaris 100% setiap bulan, dan itu justru mencurigakan.

[`buka_dan_berhenti.csv`](hasil/buka_dan_berhenti.csv) menunjukkan sebabnya: tidak ada rekening yang dibuka pada 1998, dan hanya 27 dari 4.500 rekening (0,6%) yang berhenti bertransaksi sebelum November 1998. Kehilangan sesedikit itu dalam enam tahun sulit dipercaya untuk sebuah bank. Jadi 4.500 rekening ini kemungkinan besar dipilih dari yang masih bertahan.

**Keputusan:** pertanyaan ini dinyatakan tidak terjawab, dan pekerjaan dipindahkan ke pinjaman dan kartu.

## 4. Pertanyaan kedua: sinyal apa yang terlihat sebelum pinjaman cair?

Patokan yang paling umum adalah beban cicilan, yaitu maksimal 30% dari uang masuk. OJK memakainya untuk [pinjaman online sejak 2026](https://finansial.bisnis.com/read/20260112/563/1943510/tahun-ini-batas-maksimal-kredit-pinjol-diperketat-jadi-30-dari-gaji). Jadi patokan itu yang dicoba lebih dulu.

![Persen pinjaman bermasalah menurut besar cicilan dibanding uang masuk](gambar/beban-cicilan.png)

Hasilnya kurang tajam. Pinjaman dengan beban 10–20% dan 20–30% sama seringnya bermasalah, dan lonjakannya baru terjadi di atas 40%. Karena itu pertanyaannya diperluas: dari semua yang sudah diketahui bank sebelum pinjaman cair, sinyal mana yang paling tajam?

[`04_risiko_pinjaman.sql`](sql/04_risiko_pinjaman.sql) membuat satu baris per pinjaman dengan 13 sinyal:

| Kelompok | Sinyal |
|---|---|
| Saldo 90 hari terakhir | Terendah, terendah dibagi cicilan (disebut cadangan), rata-rata, sehari sebelum pinjaman |
| Riwayat rekening | Pernah minus, umur rekening, jumlah transaksi, membayar tagihan rumah tangga |
| Penghasilan | Uang masuk per bulan, beban cicilan |
| Pinjamannya | Jumlah, cicilan, tenor |

Setiap sinyal diukur dengan daya pisah (AUC): kalau diambil satu pinjaman bermasalah dan satu yang lancar, seberapa sering sinyal itu menunjuk yang benar. Nilai 50% sama dengan melempar koin. Lima teratas dari [`sinyal_pinjaman.csv`](hasil/sinyal_pinjaman.csv):

| Sinyal | Memilih, 1993–1996 | Menguji, 1997–1998 |
|---|---|---|
| **Cadangan saldo** | **77,5%** | **87,7%** |
| Saldo terendah 90 hari | 77,4% | 85,2% |
| Saldo rata-rata 90 hari | 74,1% | 77,1% |
| Beban cicilan | 69,6% | 69,1% |
| Saldo sehari sebelum pinjaman | 67,6% | 77,0% |

**Keputusan:**

- **Transaksi pada atau setelah tanggal pinjaman tidak boleh dipakai.** Tunggakan membuat saldo turun, jadi memasukkannya sama saja dengan mengintip jawaban. Pemeriksaan nomor 9 menjaga aturan ini.
- **Peringkat sinyal dihitung dari pinjaman 1993–1996 saja**, lalu dicek apakah bertahan di pinjaman 1997–1998. Sinyal yang hanya kebetulan cocok akan jatuh di periode kedua.
- **Jendelanya 90 hari untuk semua orang**, karena rekening termuda baru berumur 102 hari saat meminjam. Pemeriksaan nomor 10 memastikannya.
- **Setiap persentase disertai rentang kepercayaan 95%** dengan rumus Wilson, yang tetap masuk akal untuk kelompok kecil. Contohnya 27 dari 27 pinjaman bermasalah: persentasenya 100%, tapi batas bawahnya 87,5% ([`risiko_pinjaman.csv`](hasil/risiko_pinjaman.csv)).

## 5. Pertanyaan ketiga: untung rugi sebuah aturan

Cadangan dipasangkan dengan "pernah minus". Ke-27 peminjam yang saldonya pernah minus semuanya bermasalah, dan lima di antaranya tidak tertangkap oleh cadangan. Gabungannya diadu dengan patokan 30% dan dengan jendela yang lebih pendek ([`aturan_dibandingkan.csv`](hasil/aturan_dibandingkan.csv)):

| Tinjau kalau | Ditinjau | Bermasalah tertangkap (dari 76) | Lancar ikut tertahan |
|---|---|---|---|
| Cicilan di atas 30% uang masuk | 112 | 32 | 80 |
| Pernah minus, atau cicilan di atas 30% uang masuk | 128 | 48 | 80 |
| Cadangan di bawah 2 kali cicilan | 88 | 44 | 44 |
| **Pernah minus, atau cadangan di bawah 2 kali cicilan** | **93** | **49** | **44** |
| Sama, dengan jendela 60 hari | 74 | 45 | 29 |
| Sama, dengan jendela 30 hari | 64 | 41 | 23 |

Batas lain juga dicoba ([`aturan_per_batas.csv`](hasil/aturan_per_batas.csv)):

| Batas cadangan | Ditinjau | Bermasalah tertangkap (dari 76) | Lancar ikut tertahan |
|---|---|---|---|
| 1 kali cicilan | 63 | 42 | 21 |
| 1,5 kali | 80 | 45 | 35 |
| **2 kali** | **93** | **49** | **44** |
| 2,5 kali | 121 | 50 | 71 |
| 3 kali | 143 | 53 | 90 |
| 4 kali | 209 | 56 | 153 |

Risikonya paling tinggi di bawah satu kali cicilan, turun tajam sampai dua kali, lalu mulai mendatar:

![Persen pinjaman bermasalah menurut cadangan saldo, dari 63,2% di bawah satu kali cicilan sampai 3,8% untuk lima kali atau lebih](gambar/cadangan.png)

**Keputusan:** dipakai dua kali cicilan, karena bulat, mudah dijelaskan, dan sama dengan cadangan yang diminta [Fannie Mae untuk kredit rumah kedua](https://selling-guide.fanniemae.com/sel/b3-4.1-01/minimum-reserve-requirements). Naik ke 2,5 kali hanya menambah satu tangkapan, dengan 27 peminjam lancar tambahan yang ikut tertahan. Bank yang lebih sayang pada peminjam lancar bisa memilih satu kali cicilan.

**Catatan:** batas ini ditetapkan setelah melihat seluruh data, termasuk pinjaman 1997–1998. Jadi uji di bawah menunjukkan apakah polanya stabil, bukan jaminan hasil yang sama di pinjaman yang benar-benar baru.

Lalu aturannya diuji terpisah di beberapa kelompok ([`aturan_per_periode.csv`](hasil/aturan_per_periode.csv), [`aturan_per_umur_rekening.csv`](hasil/aturan_per_umur_rekening.csv)):

| Kelompok | Ditinjau | Bermasalah tertangkap |
|---|---|---|
| Pinjaman 1993–1996 | 41 | 27 dari 46 (58,7%) |
| Pinjaman 1997–1998 | 52 | 22 dari 30 (73,3%) |
| Hanya pinjaman yang sudah selesai | 30 | 18 dari 31 (58,1%) |
| Rekening berumur 1 tahun atau lebih | 60 | 36 dari 41 (87,8%) |
| Rekening di bawah 1 tahun | 33 | 13 dari 35 (37,1%) |

Dua baris terakhir menunjukkan batas pemakaiannya. Untuk rekening yang belum setahun, bank perlu bukti lain.

## 6. Apakah machine learning lebih baik?

[`bandingkan_model.py`](uji/bandingkan_model.py) melatih tiga model dengan ke-13 sinyal di pinjaman 1993–1996, lalu mengadunya dengan aturan di pinjaman 1997–1998. Setiap model boleh meninjau 52 pinjaman, sama dengan aturan.

| Cara | Rekening 1 tahun atau lebih | Rekening di bawah 1 tahun | Total |
|---|---|---|---|
| **Aturan** | **19 dari 19** | **3 dari 11** | **22 dari 30** |
| Regresi logistik | 18 dari 19 | 8 dari 11 | 26 dari 30 |
| Gradient boosting | 19 dari 19 | 5 dari 11 | 24 dari 30 |
| Random forest | 16 dari 19 | 5 dari 11 | 21 dari 30 |

**Keputusan:** aturan sederhana tetap dipakai. Di rekening yang sudah setahun, tidak ada model yang mengalahkannya, dan alasannya bisa dijelaskan ke petugas maupun peminjam. Regresi logistik layak dicoba khusus untuk rekening muda, tapi 11 kasus terlalu sedikit untuk memastikannya. Perlu diingat, aturan ini sedikit diuntungkan, karena batasnya ditetapkan setelah melihat seluruh data sedangkan model hanya belajar dari pinjaman lama.

## 7. Pertanyaan keempat: siapa yang layak ditawari kartu?

![Persen rekening yang punya kartu menurut saldo rata-rata, dari 2,2% di kelompok terendah sampai 46,8% di kelompok tertinggi](gambar/kartu-per-saldo.png)

Potretnya semester kedua 1998. Saldo rata-rata ditimbang menurut jumlah hari, supaya saldo yang bertahan 20 hari dihitung 20 kali saldo sehari. Calon pemegang kartu adalah rekening yang:

- belum punya kartu,
- saldo rata-rata dan uang masuknya minimal setara nilai tengah pemegang kartu,
- tidak pernah minus di periode itu, dan tidak punya pinjaman bermasalah.

Hasilnya 277 rekening, diberi peringkat per wilayah dengan `RANK()`.

## 8. Membuat halaman interaktif

`jalankan.py` menulis [`web/data.json`](web/data.json) langsung dari tabel hasil SQL, dan [`web/titik.js`](web/titik.js) menggambarnya tanpa pustaka tambahan. Sumbu grafiknya sekaligus menjadi penggeser batas. Skalanya rapat ke kanan, karena selisih antara satu dan dua kali cicilan jauh lebih penting daripada antara 20 dan 21.

## 9. Menguji hasil

| Uji | Cara | Hasil |
|---|---|---|
| [`uji_hasil.py`](uji/uji_hasil.py) | Hitung ulang dengan pandas langsung dari file `.asc`, dengan cara yang berbeda dari SQL-nya | 10.942 angka, 0 beda |
| [`uji_postgres.py`](uji/uji_postgres.py) | Jalankan SQL yang sama di PostgreSQL 16, bandingkan setiap sel dengan DuckDB | 14.187 sel, 0 beda |

Contoh cara yang berbeda: di SQL, daya pisah dihitung dari peringkat. Di uji pandas, setiap pinjaman bermasalah diadu satu per satu dengan setiap pinjaman lancar.

## Yang dipertimbangkan tapi tidak dipakai

- **Pengguna kedua di rekening.** Dari 145 pinjaman di rekening yang punya pengguna kedua, tidak satu pun bermasalah. Tapi tanggal penunjukannya tidak dicatat, jadi tidak bisa dipastikan sudah diketahui saat pinjaman cair.
- **Umur dan jenis kelamin.** Datanya ada, tapi aturan yang membedakan orang karena dua hal itu tidak adil.
- **Pengangguran di wilayah peminjam.** Angkanya untuk 1995 dan 1996, jadi belum diketahui saat pinjaman-pinjaman awal cair.
- **File `order.asc`** (perintah pembayaran tetap). Tidak diperlukan untuk keempat pertanyaan.
- **Penolakan otomatis.** Dari 93 pinjaman yang tertandai, 44 ternyata lancar.

## Isi folder `hasil/`

| File | Isi |
|---|---|
| `cek_data.csv`, `uji_kode_vyber.csv` | Pemeriksaan data |
| `aktivitas_bulanan.csv`, `buka_dan_berhenti.csv`, `konsentrasi_dana.csv` | Rekening aktif, dana per bulan, rekening yang dibuka dan berhenti, sebaran dana per sepersepuluh rekening |
| `profil_pinjaman.csv` | Semua sinyal untuk setiap pinjaman, satu baris per pinjaman |
| `sinyal_pinjaman.csv`, `risiko_pinjaman.csv` | Daya pisah setiap sinyal, dan persen bermasalah per kelompok |
| `aturan_dibandingkan.csv`, `aturan_per_batas.csv`, `aturan_per_periode.csv`, `aturan_per_umur_rekening.csv` | Hasil aturan peninjauan |
| `kartu_per_saldo.csv`, `calon_kartu.csv`, `calon_kartu_ringkas.csv` | Kepemilikan kartu dan daftar calon |
