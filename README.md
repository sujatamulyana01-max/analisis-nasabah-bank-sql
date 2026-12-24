# Analisis Nasabah Bank dengan SQL

Dari 682 pinjaman di sebuah bank, 76 berakhir bermasalah. Proyek ini mencari tandanya di 1.056.320 transaksi dengan SQL, lalu menyusun satu aturan: pinjaman mana yang perlu ditinjau petugas sebelum uangnya cair. Proyek portofolio data analysis.

**In English:** an SQL analysis of 1,056,320 transactions from a Czech bank. One rule, based on the lowest balance of the last 90 days, sends 93 of 682 loans to a manual check and catches 49 of the 76 that went wrong. The common 30% instalment limit reviews more loans and catches fewer. The same SQL gives identical results in DuckDB and PostgreSQL. This page and the table names are in Indonesian.

[![Sebaran 682 pinjaman menurut cadangan saldo. Titik hitam, yang bermasalah, menumpuk di sisi kiri garis batas](gambar/halaman.png)](https://sujatamulyana01-max.github.io/analisis-nasabah-bank-sql/web/)

**[Coba geser sendiri batasnya](https://sujatamulyana01-max.github.io/analisis-nasabah-bank-sql/web/)** | **[Buka folder SQL](sql)** | **[Baca proses pengerjaannya](PROSES.md)**

## Temuan utama

Aturannya: **tinjau kalau rekening pernah minus, atau saldo terendahnya dalam 90 hari terakhir kurang dari dua kali cicilan.**

| | Aturan ini | Patokan umum: cicilan di atas 30% uang masuk | Dipilih acak |
|---|---|---|---|
| Pinjaman yang ditinjau | 93 dari 682 | 112 dari 682 | 93 dari 682 |
| Bermasalah yang tertangkap | **49 dari 76** | 32 dari 76 | sekitar 10 |
| Peminjam lancar yang ikut tertahan | **44** | 80 | sekitar 83 |

- **Bertahan di pinjaman yang lebih baru.** Cadangan saldo adalah sinyal paling tajam di pinjaman 1993–1996, dan tetap begitu di pinjaman 1997–1998. Di periode kedua itu, aturan ini menangkap 22 dari 30 yang bermasalah.
- **Tajam untuk rekening berumur minimal setahun, lemah untuk yang lebih muda.** Yang tertangkap 36 dari 41, dibanding 13 dari 35. Rekening muda belum punya cukup riwayat saldo.
- **Machine learning hanya menambah di rekening muda.** Di pinjaman 1997–1998, aturan ini sudah menangkap 19 dari 19 yang bermasalah di rekening berumur minimal setahun. Tiga model dengan 13 sinyal menangkap 16 sampai 19.

## Kenapa cadangan saldo

Tiga belas sinyal yang sudah diketahui sebelum pinjaman cair diuji dengan cara yang sama. Cadangan saldo, yaitu saldo terendah 90 hari dibagi cicilan, paling tajam di kedua periode.

![Daya pisah 13 sinyal di pinjaman 1997-1998. Cadangan saldo 87,7%, beban cicilan 69,1%, tenor 56,0%](gambar/sinyal.png)

Makin tipis cadangannya, makin sering pinjamannya bermasalah. Kalau cadangannya di bawah satu kali cicilan, 63,2% bermasalah. Kalau lima kali atau lebih, hanya 3,8%.

Batas dua kali cicilan dipilih karena bulat dan mudah dijelaskan. Ukuran seperti ini juga dipakai di kredit rumah: Fannie Mae [meminta cadangan dua kali cicilan untuk rumah kedua](https://selling-guide.fanniemae.com/sel/b3-4.1-01/minimum-reserve-requirements). Hasil untuk batas lain ada di [`aturan_per_batas.csv`](hasil/aturan_per_batas.csv).

## Rekomendasi

1. **Pakai aturan ini untuk meninjau, bukan menolak.** Dari 93 pinjaman yang tertandai, 44 ternyata lancar.
2. **Minta bukti penghasilan untuk rekening di bawah setahun**, karena riwayat saldonya belum cukup untuk dinilai.
3. **Mulai catat dua tanggal:** kapan pengguna kedua ditambahkan dan kapan rekening ditutup. Tanpa keduanya, dua pertanyaan di bagian berikutnya tidak bisa dijawab.
4. **Tawarkan kartu ke 277 rekening** di [`calon_kartu.csv`](hasil/calon_kartu.csv), mulai dari peringkat teratas di tiap wilayah.

## Temuan lain

- **Satu sinyal yang terlalu bagus.** Dari 145 pinjaman di rekening yang punya pengguna kedua, tidak satu pun bermasalah. Sinyal ini tidak dipakai, karena bisa saja pengguna kedua itu baru ditambahkan setelah pinjamannya cair.
- **Apakah nasabah mulai pergi? Tidak bisa dijawab dari data ini.** Sepanjang 1998, 98,3–99,4% rekening bertransaksi setiap bulan. Angka itu terlalu bagus: tidak ada satu pun rekening yang dibuka pada 1998, dan tanggal penutupan tidak dicatat. Kemungkinan besar datanya memang hanya berisi rekening yang bertahan.
- **Ada 277 calon pemegang kartu.** Mereka belum punya kartu, tapi saldo dan uang masuknya minimal setara pemegang kartu yang tipikal. Di antara semua rekening yang memenuhi kriteria itu, 49,2% sudah punya kartu, dibanding 15,8% di luar kriteria.

## Metode

| File | Isi |
|---|---|
| [`01_tabel.sql`](sql/01_tabel.sql) | Menerjemahkan kode Ceko, memasang tipe data dan kunci, menghitung ulang saldo harian |
| [`02_cek_data.sql`](sql/02_cek_data.sql) | Pemeriksaan data dengan hasil LOLOS atau PERLU DICEK |
| [`03_aktivitas_dan_dana.sql`](sql/03_aktivitas_dan_dana.sql) | Rekening aktif per bulan, rekening yang dibuka dan berhenti, total dana, dan konsentrasi dana |
| [`04_risiko_pinjaman.sql`](sql/04_risiko_pinjaman.sql) | Tiga belas sinyal sebelum pinjaman, daya pisahnya, dan persen bermasalah per kelompok |
| [`05_aturan_peninjauan.sql`](sql/05_aturan_peninjauan.sql) | Enam aturan dibandingkan, lalu diuji per batas, per periode, dan per umur rekening |
| [`06_calon_kartu.sql`](sql/06_calon_kartu.sql) | Kepemilikan kartu menurut saldo dan daftar calon pemegang kartu |

Teknik SQL yang dipakai: JOIN lintas 7 tabel, CTE, `LATERAL`, window function (`SUM OVER`, `LEAD`, `RANK`, `NTILE`), `FILTER`, dan `PERCENTILE_CONT`.

### Mengukur 13 sinyal sekaligus

Daya pisah (AUC) menjawab satu pertanyaan: kalau diambil satu pinjaman bermasalah dan satu yang lancar, seberapa sering sinyal ini menunjuk yang benar? Nilai 50% sama dengan melempar koin. Di file 04 angka ini dihitung langsung dengan window function. Versi ringkasnya:

```sql
WITH peringkat AS (
    SELECT sinyal, bermasalah,
           -- Nilai yang sama mendapat peringkat rata-rata
           RANK() OVER (PARTITION BY sinyal ORDER BY nilai)
           + (COUNT(*) OVER (PARTITION BY sinyal, nilai) - 1) / 2.0 AS peringkat
    FROM nilai_sinyal
),
jumlah AS (
    SELECT sinyal,
           SUM(peringkat) FILTER (WHERE bermasalah) AS jumlah_peringkat,
           COUNT(*) FILTER (WHERE bermasalah)       AS bermasalah,
           COUNT(*) FILTER (WHERE NOT bermasalah)   AS lancar
    FROM peringkat
    GROUP BY sinyal
)
SELECT sinyal,
       100.0 * (jumlah_peringkat - bermasalah * (bermasalah + 1) / 2.0)
             / (bermasalah * lancar) AS daya_pisah
FROM jumlah;
```

### Membuktikan datanya benar

Kolom `type` di tabel transaksi didokumentasikan hanya punya dua nilai: `PRIJEM` (masuk) dan `VYDAJ` (keluar). Kenyataannya ada 16.666 transaksi dengan nilai ketiga, `VYBER`. Supaya tidak menebak, saldo setiap rekening dihitung ulang dari transaksi pertama, lalu dicocokkan dengan saldo yang tercatat.

| Anggapan | Hari yang saldonya cocok |
|---|---|
| `VYBER` adalah uang keluar | 814.768 dari 814.768 (100%) |
| `VYBER` adalah uang masuk | 619.454 dari 814.768 (76,0%) |

Jadi `VYBER` pasti uang keluar, dan saldo harian hasil hitungan sendiri itulah yang dipakai untuk menghitung cadangan.

### Hubungan antara ketujuh tabelnya

```mermaid
erDiagram
    wilayah ||--o{ rekening : ""
    wilayah ||--o{ nasabah : ""
    nasabah ||--o{ kepemilikan : ""
    rekening ||--o{ kepemilikan : ""
    rekening ||--o{ transaksi : ""
    rekening ||--o| pinjaman : ""
    kepemilikan ||--o| kartu : ""
```

## Cara menjalankan

Tidak perlu memasang server database. Dengan Python 3.11 atau lebih baru:

```
pip install -r requirements.txt
python unduh_data.py      # unduh data mentah (69 MB) ke data/mentah/
python jalankan.py        # muat data, jalankan semua SQL, simpan ke hasil/ dan web/
python buat_grafik.py     # gambar ulang grafik di halaman ini
```

Di Windows, jika `python` tidak dikenali, gunakan `py` (dan `py -m pip install -r requirements.txt`). Data mentahnya juga bisa diunduh sendiri dari folder [`data`](https://github.com/ldaniel/R_Bank_Berka/tree/master/data) di repo R_Bank_Berka, lalu file `.asc` disimpan di `data/mentah/`.

Untuk PostgreSQL:

```
createdb bank
psql -d bank -f postgres/jalankan.sql
```

Untuk membuka halaman interaktifnya di komputer sendiri, jalankan `python -m http.server -d web` lalu buka `http://localhost:8000`.

**Pengujian:**

- `uji/uji_hasil.py` menghitung ulang hasil utama dengan pandas, tanpa memakai SQL proyek ini. 10.942 angka dicocokkan, 0 beda.
- `uji/uji_postgres.py` menjalankan SQL yang sama di PostgreSQL 16 dan membandingkannya dengan DuckDB. 14.187 sel dicocokkan, 0 beda.
- `uji/bandingkan_model.py` melatih tiga model machine learning dan mengadunya dengan aturan. Bisa dijalankan tanpa mengunduh data mentah.

## Struktur repositori

```
.
├── sql/                 # enam file analisis, dijalankan berurutan
├── unduh_data.py        # unduh data mentah
├── jalankan.py          # muat data dan jalankan semua SQL di DuckDB
├── buat_grafik.py       # gambar grafik dari hasil/
├── web/                 # halaman interaktif, dipasang di GitHub Pages
├── postgres/            # pemuat data untuk PostgreSQL
├── uji/                 # pencocokan dengan pandas, PostgreSQL, dan machine learning
├── hasil/               # tabel hasil dalam CSV
├── gambar/
├── PROSES.md            # langkah, keputusan, dan alasannya
└── data/mentah/         # diunduh oleh skrip, tidak ikut diunggah
```

## Keterbatasan

- **Datanya lama dan dari Ceko.** Angkanya tidak berlaku untuk bank sekarang. Yang bisa dipakai ulang adalah cara mengujinya.
- **Hanya pinjaman yang disetujui yang terlihat.** Pemohon yang ditolak tidak ada di data, jadi aturan ini belum tentu sama bagusnya untuk semua pemohon.
- **Contohnya sedikit.** Hanya ada 76 pinjaman bermasalah, 30 di antaranya di periode uji. Selisih satu atau dua tangkapan belum berarti apa-apa.
- **Periode ujinya tidak sepenuhnya terpisah.** Peringkat sinyal dihitung dari pinjaman 1993–1996 saja, tapi batas dua kali cicilan ditetapkan setelah melihat seluruh data. Hasilnya di pinjaman yang benar-benar baru bisa sedikit lebih rendah.
- **Sinyal kedua hampir sama tajamnya.** Saldo terendah 90 hari tanpa dibagi cicilan hanya terpaut 0,1 poin saat memilih dan 2,5 poin saat diuji.
- **448 pinjaman masih berjalan** pada akhir 1998, jadi statusnya bisa berubah. Di 234 pinjaman yang sudah selesai, polanya sama: 60,0% bermasalah di kelompok yang ditinjau, 6,4% di sisanya.
- **Hubungan, bukan sebab-akibat.** Data ini tidak menunjukkan bahwa menambah saldo akan mencegah tunggakan.

## Sumber data dan atribusi

- **Data:** PKDD'99 Discovery Challenge, Financial Data Set, disusun oleh Petr Berka dan Marta Sochorova
- **Dokumentasi:** [halaman resmi tantangan](https://sorry.vse.cz/~berka/challenge/pkdd1999/berka.htm)
- **Salinan file yang dipakai:** [ldaniel/R_Bank_Berka](https://github.com/ldaniel/R_Bank_Berka)
- **Huruf di halaman interaktif:** Archivo, [SIL Open Font License](web/huruf-archivo-OFL.txt)

Halaman resminya tidak mencantumkan lisensi data, jadi file mentahnya tidak diunggah ulang di repo ini.
