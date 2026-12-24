-- 06. SIAPA YANG LAYAK DITAWARI KARTU?
-- Potret semester kedua 1998. Calon = belum punya kartu, tapi saldo rata-rata dan uang masuknya
-- minimal setara pemegang kartu yang tipikal (median), tidak pernah minus, dan tidak punya pinjaman bermasalah.

DROP TABLE IF EXISTS hasil_kartu_per_saldo;
DROP TABLE IF EXISTS hasil_calon_kartu;
DROP TABLE IF EXISTS hasil_calon_kartu_ringkas;
DROP TABLE IF EXISTS profil_rekening;

CREATE TABLE profil_rekening AS
WITH saldo AS (
    -- Rata-rata tertimbang hari: saldo yang bertahan 20 hari berbobot 20 kali saldo sehari.
    SELECT id_rekening,
           SUM(saldo * (berlaku_sampai - GREATEST(tanggal, DATE '1998-07-01'))) / 184 AS saldo_rata,
           MIN(saldo) AS saldo_terendah
    FROM saldo_harian
    WHERE berlaku_sampai > DATE '1998-07-01'
    GROUP BY id_rekening
),
uang_masuk AS (
    SELECT id_rekening, SUM(nominal) / 6 AS per_bulan
    FROM transaksi
    WHERE tanggal >= DATE '1998-07-01' AND arah = 'MASUK' AND oleh_nasabah
    GROUP BY id_rekening
),
pemegang_kartu AS (
    SELECT DISTINCT m.id_rekening
    FROM kartu k
    JOIN kepemilikan m ON m.id_kepemilikan = k.id_kepemilikan
)
SELECT r.id_rekening,
       m.id_nasabah,
       w.nama                         AS wilayah,
       s.saldo_rata,
       COALESCE(u.per_bulan, 0)       AS uang_masuk_per_bulan,   -- LEFT JOIN: rekening tanpa uang masuk tetap dihitung
       s.saldo_terendah < 0           AS pernah_minus,
       COALESCE(p.bermasalah, FALSE)  AS pinjaman_bermasalah,
       c.id_rekening IS NOT NULL      AS punya_kartu
FROM rekening r
JOIN kepemilikan m ON m.id_rekening = r.id_rekening AND m.peran = 'PEMILIK'
JOIN wilayah w ON w.id_wilayah = r.id_wilayah
JOIN saldo s ON s.id_rekening = r.id_rekening
LEFT JOIN uang_masuk u ON u.id_rekening = r.id_rekening
LEFT JOIN pinjaman p ON p.id_rekening = r.id_rekening
LEFT JOIN pemegang_kartu c ON c.id_rekening = r.id_rekening;

-- Pagar pengaman: JOIN yang salah bisa diam-diam membuang atau menggandakan rekening.
DELETE FROM hasil_cek_data WHERE no = 11;
INSERT INTO hasil_cek_data
SELECT 11,
       'Rekening hilang atau ganda di tabel profil',
       (SELECT COUNT(*) FROM rekening),
       ABS((SELECT COUNT(*) FROM rekening) - COUNT(DISTINCT id_rekening)) + COUNT(*) - COUNT(DISTINCT id_rekening),
       CASE WHEN COUNT(*) = (SELECT COUNT(*) FROM rekening) AND COUNT(*) = COUNT(DISTINCT id_rekening)
            THEN 'LOLOS' ELSE 'PERLU DICEK' END
FROM profil_rekening;

CREATE TABLE hasil_kartu_per_saldo AS
WITH kelompok AS (
    SELECT saldo_rata, punya_kartu,
           NTILE(5) OVER (ORDER BY saldo_rata, id_rekening) AS kelompok_saldo
    FROM profil_rekening
)
SELECT kelompok_saldo,                      -- 1 = saldo terendah, 5 = saldo tertinggi
       ROUND(MIN(saldo_rata), 0) AS saldo_dari,
       ROUND(MAX(saldo_rata), 0) AS saldo_sampai,
       COUNT(*) AS rekening,
       COUNT(*) FILTER (WHERE punya_kartu) AS punya_kartu,
       ROUND(100.0 * COUNT(*) FILTER (WHERE punya_kartu) / COUNT(*), 1) AS persen_punya_kartu
FROM kelompok
GROUP BY kelompok_saldo
ORDER BY kelompok_saldo;

CREATE TABLE hasil_calon_kartu AS
WITH patokan AS (
    SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY saldo_rata)           AS saldo_median,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY uang_masuk_per_bulan) AS masuk_median
    FROM profil_rekening
    WHERE punya_kartu
)
SELECT p.id_rekening,
       p.id_nasabah,
       p.wilayah,
       ROUND(p.saldo_rata, 0)           AS saldo_rata,
       ROUND(p.uang_masuk_per_bulan, 0) AS uang_masuk_per_bulan,
       RANK() OVER (PARTITION BY p.wilayah ORDER BY p.saldo_rata DESC) AS peringkat_di_wilayah
FROM profil_rekening p
CROSS JOIN patokan b
WHERE NOT p.punya_kartu
  AND NOT p.pernah_minus
  AND NOT p.pinjaman_bermasalah
  AND p.saldo_rata >= b.saldo_median
  AND p.uang_masuk_per_bulan >= b.masuk_median
ORDER BY p.saldo_rata DESC, p.id_rekening;

-- Dari semua rekening yang memenuhi kriteria, berapa yang sudah punya kartu?
CREATE TABLE hasil_calon_kartu_ringkas AS
WITH patokan AS (
    SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY saldo_rata)           AS saldo_median,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY uang_masuk_per_bulan) AS masuk_median
    FROM profil_rekening
    WHERE punya_kartu
),
tanda AS (
    SELECT p.punya_kartu,
           NOT p.pernah_minus
           AND NOT p.pinjaman_bermasalah
           AND p.saldo_rata >= b.saldo_median
           AND p.uang_masuk_per_bulan >= b.masuk_median AS memenuhi
    FROM profil_rekening p
    CROSS JOIN patokan b
)
SELECT CASE WHEN memenuhi THEN 'memenuhi kriteria' ELSE 'tidak memenuhi' END AS kelompok,
       COUNT(*) AS rekening,
       COUNT(*) FILTER (WHERE punya_kartu) AS sudah_punya_kartu,
       COUNT(*) FILTER (WHERE NOT punya_kartu) AS belum_punya_kartu,
       ROUND(100.0 * COUNT(*) FILTER (WHERE punya_kartu) / COUNT(*), 1) AS persen_punya_kartu
FROM tanda
GROUP BY memenuhi
ORDER BY 1;
