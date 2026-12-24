-- 05. KALAU DIJADIKAN ATURAN, APA UNTUNG DAN RUGINYA?
-- Aturan yang dipakai: tinjau manual kalau rekening pernah minus, ATAU cadangan saldonya kurang dari dua kali
-- cicilan. Cadangan = saldo terendah dalam 90 hari sebelum pinjaman, dibagi cicilan per bulan.
-- Ini aturan untuk PENINJAUAN, bukan penolakan otomatis: hampir separuh yang tertandai ternyata lancar.

DROP TABLE IF EXISTS hasil_aturan_dibandingkan;
DROP TABLE IF EXISTS hasil_aturan_per_batas;
DROP TABLE IF EXISTS hasil_aturan_per_periode;
DROP TABLE IF EXISTS hasil_aturan_per_umur_rekening;

-- Aturan yang dipakai (nomor 4) diadu dengan patokan umum beban cicilan 30% dan jendela yang lebih pendek.
CREATE TABLE hasil_aturan_dibandingkan AS
WITH tanda AS (
    SELECT p.bermasalah, p.jumlah, a.no, a.aturan, a.ditinjau
    FROM profil_pinjaman p
    CROSS JOIN LATERAL (VALUES
        (1, 'cicilan di atas 30% uang masuk',
            COALESCE(p.beban_cicilan_persen > 30, TRUE)),
        (2, 'pernah minus, atau cicilan di atas 30% uang masuk',
            p.pernah_minus OR COALESCE(p.beban_cicilan_persen > 30, TRUE)),
        (3, 'cadangan di bawah 2 kali cicilan',
            p.cadangan < 2),
        (4, 'pernah minus, atau cadangan di bawah 2 kali cicilan',
            p.pernah_minus OR p.cadangan < 2),
        (5, 'nomor 4 dengan jendela 60 hari',
            p.pernah_minus OR p.cadangan_60_hari < 2),
        (6, 'nomor 4 dengan jendela 30 hari',
            p.pernah_minus OR p.cadangan_30_hari < 2)
    ) AS a(no, aturan, ditinjau)
)
SELECT no,
       aturan,
       COUNT(*) FILTER (WHERE ditinjau)                    AS ditinjau,
       COUNT(*) FILTER (WHERE ditinjau AND bermasalah)     AS bermasalah_tertangkap,
       COUNT(*) FILTER (WHERE ditinjau AND NOT bermasalah) AS lancar_ikut_tertahan,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE bermasalah), 1) AS persen_tertangkap,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE ditinjau), 1)   AS persen_tepat,
       ROUND(100.0 * SUM(jumlah) FILTER (WHERE ditinjau AND bermasalah) / SUM(jumlah) FILTER (WHERE bermasalah), 1) AS persen_nilai_tertangkap,
       ROUND(SUM(jumlah) FILTER (WHERE ditinjau AND NOT bermasalah) / 1000000, 1) AS nilai_lancar_tertahan_juta
FROM tanda
GROUP BY no, aturan
ORDER BY no;

-- Batas dua kali cicilan dipilih karena bulat dan mudah dijelaskan. Batas lain ditampilkan sebagai pembanding.
CREATE TABLE hasil_aturan_per_batas AS
WITH tanda AS (
    SELECT b.batas,
           p.bermasalah,
           p.jumlah,
           p.pernah_minus OR p.cadangan < b.batas AS ditinjau
    FROM profil_pinjaman p
    CROSS JOIN (VALUES (1.0), (1.5), (2.0), (2.5), (3.0), (4.0)) AS b(batas)
)
SELECT batas AS batas_cadangan,
       COUNT(*) FILTER (WHERE ditinjau) AS ditinjau,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ditinjau) / COUNT(*), 1) AS persen_ditinjau,
       COUNT(*) FILTER (WHERE ditinjau AND bermasalah) AS bermasalah_tertangkap,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE bermasalah), 1) AS persen_tertangkap,
       COUNT(*) FILTER (WHERE ditinjau AND NOT bermasalah) AS lancar_ikut_tertahan,
       ROUND(100.0 * COUNT(*) FILTER (WHERE NOT ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE NOT ditinjau), 1) AS persen_bermasalah_sisa,
       ROUND(100.0 * SUM(jumlah) FILTER (WHERE ditinjau AND bermasalah) / SUM(jumlah) FILTER (WHERE bermasalah), 1) AS persen_nilai_tertangkap
FROM tanda
GROUP BY batas
ORDER BY batas;

-- Apakah polanya stabil? Aturan dicoba terpisah di pinjaman lama, pinjaman baru,
-- dan hanya pinjaman yang sudah selesai (status akhirnya pasti).
CREATE TABLE hasil_aturan_per_periode AS
WITH tanda AS (
    SELECT p.*, pernah_minus OR cadangan < 2 AS ditinjau
    FROM profil_pinjaman p
),
potong AS (
    SELECT 1 AS urutan, '1993-1996' AS kelompok, ditinjau, bermasalah FROM tanda WHERE tanggal < DATE '1997-01-01'
    UNION ALL
    SELECT 2, '1997-1998', ditinjau, bermasalah FROM tanda WHERE tanggal >= DATE '1997-01-01'
    UNION ALL
    SELECT 3, 'hanya pinjaman selesai (A dan B)', ditinjau, bermasalah FROM tanda WHERE status IN ('A', 'B')
)
SELECT urutan,
       kelompok,
       COUNT(*) AS pinjaman,
       COUNT(*) FILTER (WHERE bermasalah) AS bermasalah,
       COUNT(*) FILTER (WHERE ditinjau) AS ditinjau,
       COUNT(*) FILTER (WHERE ditinjau AND bermasalah) AS bermasalah_tertangkap,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE bermasalah), 1) AS persen_tertangkap,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE ditinjau), 1) AS persen_bermasalah_ditinjau,
       ROUND(100.0 * COUNT(*) FILTER (WHERE NOT ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE NOT ditinjau), 1) AS persen_bermasalah_lolos
FROM potong
GROUP BY urutan, kelompok
ORDER BY urutan;

-- Di mana aturan ini lemah? Rekening yang masih muda belum punya cukup riwayat saldo.
CREATE TABLE hasil_aturan_per_umur_rekening AS
WITH tanda AS (
    SELECT CASE WHEN umur_rekening_hari < 365 THEN 'di bawah 1 tahun' ELSE '1 tahun atau lebih' END AS umur_rekening,
           pernah_minus OR cadangan < 2 AS ditinjau,
           bermasalah
    FROM profil_pinjaman
)
SELECT umur_rekening,
       COUNT(*) AS pinjaman,
       COUNT(*) FILTER (WHERE bermasalah) AS bermasalah,
       COUNT(*) FILTER (WHERE ditinjau) AS ditinjau,
       COUNT(*) FILTER (WHERE ditinjau AND bermasalah) AS bermasalah_tertangkap,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ditinjau AND bermasalah) / COUNT(*) FILTER (WHERE bermasalah), 1) AS persen_tertangkap
FROM tanda
GROUP BY umur_rekening
ORDER BY umur_rekening DESC;
