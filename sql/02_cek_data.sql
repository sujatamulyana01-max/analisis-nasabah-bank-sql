-- 02. APAKAH DATANYA BISA DIPERCAYA?
-- Setiap baris hasil adalah satu pemeriksaan. "bermasalah" harus 0 supaya LOLOS.

DROP TABLE IF EXISTS hasil_cek_data;
DROP TABLE IF EXISTS hasil_uji_kode_vyber;

CREATE TABLE hasil_cek_data AS
WITH selisih_saldo AS (
    -- Urutan transaksi dalam satu hari tidak dicatat, jadi saldo hitungan
    -- dibandingkan dengan saldo tercatat yang paling dekat pada hari itu.
    SELECT s.id_rekening,
           s.tanggal,
           COUNT(*)                    AS jumlah_transaksi,
           MIN(ABS(t.saldo - s.saldo)) AS selisih
    FROM saldo_harian s
    JOIN transaksi t ON t.id_rekening = s.id_rekening AND t.tanggal = s.tanggal
    GROUP BY s.id_rekening, s.tanggal
),
pemeriksaan AS (
    SELECT 1 AS no, 'Nomor transaksi ganda' AS pemeriksaan,
           COUNT(*) AS diperiksa, COUNT(*) - COUNT(DISTINCT trans_id) AS bermasalah
    FROM mentah_trans
    UNION ALL
    SELECT 2, 'Transaksi sebelum rekening dibuka',
           COUNT(*), COUNT(*) FILTER (WHERE t.tanggal < r.tanggal_buka)
    FROM transaksi t JOIN rekening r ON r.id_rekening = t.id_rekening
    UNION ALL
    SELECT 3, 'Nominal transaksi negatif',
           COUNT(*), COUNT(*) FILTER (WHERE nominal < 0)
    FROM transaksi
    UNION ALL
    SELECT 4, 'Rekening tanpa tepat satu pemilik',
           COUNT(*), COUNT(*) FILTER (WHERE pemilik <> 1)
    FROM (
        SELECT r.id_rekening, COUNT(k.id_kepemilikan) AS pemilik
        FROM rekening r
        LEFT JOIN kepemilikan k ON k.id_rekening = r.id_rekening AND k.peran = 'PEMILIK'
        GROUP BY r.id_rekening
    ) p
    UNION ALL
    SELECT 5, 'Jumlah pinjaman tidak sama dengan cicilan x tenor',
           COUNT(*), COUNT(*) FILTER (WHERE jumlah <> cicilan * tenor_bulan)
    FROM pinjaman
    UNION ALL
    SELECT 6, 'Kartu terbit sebelum rekening dibuka',
           COUNT(*), COUNT(*) FILTER (WHERE k.tanggal_terbit < r.tanggal_buka)
    FROM kartu k
    JOIN kepemilikan m ON m.id_kepemilikan = k.id_kepemilikan
    JOIN rekening r ON r.id_rekening = m.id_rekening
    UNION ALL
    SELECT 7, 'Saldo hitung ulang beda lebih dari 3 koruna (semua hari)',
           COUNT(*), COUNT(*) FILTER (WHERE selisih > 3)
    FROM selisih_saldo
    UNION ALL
    SELECT 8, 'Saldo hitung ulang beda lebih dari 3 koruna (hari dengan satu transaksi)',
           COUNT(*), COUNT(*) FILTER (WHERE selisih > 3)
    FROM selisih_saldo
    WHERE jumlah_transaksi = 1
)
SELECT no, pemeriksaan, diperiksa, bermasalah,
       CASE WHEN bermasalah = 0 THEN 'LOLOS' ELSE 'PERLU DICEK' END AS status
FROM pemeriksaan
ORDER BY no;

-- Ada 16.666 transaksi berkode VYBER yang tidak dijelaskan di dokumentasi.
-- Kalau dihitung sebagai uang keluar, semua saldo cocok. Kalau sebagai uang masuk, tidak.
CREATE TABLE hasil_uji_kode_vyber AS
WITH mutasi AS (
    SELECT id_rekening,
           tanggal,
           SUM(CASE WHEN kode_asli = 'PRIJEM' THEN nominal ELSE -nominal END)             AS vyber_keluar,
           SUM(CASE WHEN kode_asli IN ('PRIJEM', 'VYBER') THEN nominal ELSE -nominal END) AS vyber_masuk
    FROM transaksi
    GROUP BY id_rekening, tanggal
),
saldo_uji AS (
    SELECT id_rekening,
           tanggal,
           SUM(vyber_keluar) OVER (PARTITION BY id_rekening ORDER BY tanggal) AS saldo_keluar,
           SUM(vyber_masuk)  OVER (PARTITION BY id_rekening ORDER BY tanggal) AS saldo_masuk
    FROM mutasi
),
selisih AS (
    SELECT u.id_rekening,
           u.tanggal,
           MIN(ABS(t.saldo - u.saldo_keluar)) AS beda_keluar,
           MIN(ABS(t.saldo - u.saldo_masuk))  AS beda_masuk
    FROM saldo_uji u
    JOIN transaksi t ON t.id_rekening = u.id_rekening AND t.tanggal = u.tanggal
    GROUP BY u.id_rekening, u.tanggal
)
SELECT 'VYBER = uang keluar' AS anggapan,
       COUNT(*) AS hari_diperiksa,
       COUNT(*) FILTER (WHERE beda_keluar <= 3) AS hari_cocok,
       ROUND(100.0 * COUNT(*) FILTER (WHERE beda_keluar <= 3) / COUNT(*), 1) AS persen_cocok
FROM selisih
UNION ALL
SELECT 'VYBER = uang masuk',
       COUNT(*),
       COUNT(*) FILTER (WHERE beda_masuk <= 3),
       ROUND(100.0 * COUNT(*) FILTER (WHERE beda_masuk <= 3) / COUNT(*), 1)
FROM selisih;
