-- 03. APAKAH NASABAH MULAI PERGI, DAN DI MANA DANANYA?
-- Aktif = minimal satu transaksi oleh nasabah pada bulan itu
-- (bunga, denda, dan biaya admin tidak dihitung karena dibuat oleh bank).

DROP TABLE IF EXISTS hasil_aktivitas_bulanan;
DROP TABLE IF EXISTS hasil_buka_dan_berhenti;
DROP TABLE IF EXISTS hasil_konsentrasi_dana;

CREATE TABLE hasil_aktivitas_bulanan AS
WITH bulan AS (
    SELECT CAST(b AS DATE) AS awal,
           CAST(b + INTERVAL '1 month' AS DATE) AS awal_berikutnya
    FROM generate_series(TIMESTAMP '1993-01-01', TIMESTAMP '1998-12-01', INTERVAL '1 month') AS g(b)
),
aktif AS (
    SELECT CAST(date_trunc('month', tanggal) AS DATE) AS awal,
           COUNT(DISTINCT id_rekening) AS rekening_aktif
    FROM transaksi
    WHERE oleh_nasabah
    GROUP BY 1
),
saldo_akhir_bulan AS (
    SELECT b.awal,
           COUNT(*)                            AS rekening_terbuka,
           SUM(GREATEST(s.saldo, 0))           AS total_dana,
           COUNT(*) FILTER (WHERE s.saldo < 0) AS rekening_minus
    FROM bulan b
    JOIN saldo_harian s ON s.tanggal < b.awal_berikutnya
                       AND s.berlaku_sampai >= b.awal_berikutnya
    GROUP BY b.awal
)
SELECT s.awal AS bulan,
       s.rekening_terbuka,
       a.rekening_aktif,
       ROUND(100.0 * a.rekening_aktif / s.rekening_terbuka, 1) AS persen_aktif,
       ROUND(s.total_dana / 1000000, 1) AS total_dana_juta,
       s.rekening_minus
FROM saldo_akhir_bulan s
JOIN aktif a ON a.awal = s.awal
ORDER BY s.awal;

-- Angka di atas nyaris 100%, dan itu mencurigakan. Data ini tidak mencatat tanggal tutup rekening,
-- jadi "berhenti" dibaca dari transaksi terakhir nasabah: tidak ada lagi sejak 1 November 1998.
CREATE TABLE hasil_buka_dan_berhenti AS
WITH terakhir AS (
    SELECT id_rekening, MAX(tanggal) AS tanggal
    FROM transaksi
    WHERE oleh_nasabah
    GROUP BY id_rekening
),
dibuka AS (
    SELECT EXTRACT(YEAR FROM tanggal_buka) AS tahun, COUNT(*) AS rekening
    FROM rekening
    GROUP BY 1
),
berhenti AS (
    SELECT EXTRACT(YEAR FROM tanggal) AS tahun, COUNT(*) AS rekening
    FROM terakhir
    WHERE tanggal < DATE '1998-11-01'
    GROUP BY 1
)
SELECT t.tahun,
       COALESCE(d.rekening, 0) AS rekening_dibuka,
       COALESCE(b.rekening, 0) AS rekening_berhenti
FROM generate_series(1993, 1998) AS t(tahun)
LEFT JOIN dibuka d ON d.tahun = t.tahun
LEFT JOIN berhenti b ON b.tahun = t.tahun
ORDER BY t.tahun;

-- Rekening diurutkan dari saldo terbesar, lalu dibagi sepuluh kelompok sama banyak.
CREATE TABLE hasil_konsentrasi_dana AS
WITH akhir AS (
    SELECT id_rekening, GREATEST(saldo, 0) AS saldo
    FROM saldo_harian
    WHERE berlaku_sampai = DATE '1999-01-01'
),
kelompok AS (
    SELECT saldo, NTILE(10) OVER (ORDER BY saldo DESC, id_rekening) AS desil
    FROM akhir
)
SELECT desil,
       COUNT(*) AS rekening,
       ROUND(SUM(saldo) / 1000000, 1) AS dana_juta,
       ROUND(100.0 * SUM(saldo) / SUM(SUM(saldo)) OVER (), 1) AS persen_dana,
       ROUND(100.0 * SUM(SUM(saldo)) OVER (ORDER BY desil) / SUM(SUM(saldo)) OVER (), 1) AS persen_kumulatif
FROM kelompok
GROUP BY desil
ORDER BY desil;
