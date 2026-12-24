-- 04. SINYAL APA YANG SUDAH TERLIHAT SEBELUM PINJAMAN DICAIRKAN?
-- Tiga belas sinyal diuji dengan cara yang sama. Yang paling tajam dipakai di file 05.
-- Semuanya dihitung hanya dari data SEBELUM tanggal pinjaman. Kalau transaksi sesudahnya ikut dipakai,
-- hasilnya tampak hebat tapi tidak berguna: saat memutuskan pinjaman, bank belum punya data itu.

DROP TABLE IF EXISTS hasil_profil_pinjaman;
DROP TABLE IF EXISTS hasil_sinyal_pinjaman;
DROP TABLE IF EXISTS hasil_risiko_pinjaman;
DROP TABLE IF EXISTS profil_pinjaman;

-- Satu baris per pinjaman. Jendela 90 hari dipakai supaya semua peminjam dinilai
-- dari rentang yang sama (rekening termuda sudah berumur 102 hari saat meminjam).
CREATE TABLE profil_pinjaman AS
WITH riwayat AS (
    -- Sejak rekening dibuka
    SELECT p.id_pinjaman,
           MIN(t.saldo)   AS saldo_terendah,
           MAX(t.tanggal) AS transaksi_terakhir
    FROM pinjaman p
    JOIN transaksi t ON t.id_rekening = p.id_rekening AND t.tanggal < p.tanggal
    GROUP BY p.id_pinjaman
),
transaksi_90 AS (
    SELECT p.id_pinjaman,
           COUNT(*) FILTER (WHERE t.oleh_nasabah)                                AS jumlah_transaksi,
           SUM(t.nominal) FILTER (WHERE t.arah = 'MASUK' AND t.oleh_nasabah) / 3 AS uang_masuk_per_bulan,
           COUNT(*) FILTER (WHERE t.keperluan = 'TAGIHAN RUMAH TANGGA')          AS bayar_tagihan
    FROM pinjaman p
    JOIN transaksi t ON t.id_rekening = p.id_rekening
                    AND t.tanggal >= p.tanggal - 90
                    AND t.tanggal < p.tanggal
    GROUP BY p.id_pinjaman
),
saldo_90 AS (
    -- Saldo akhir setiap hari di jendela yang sama, termasuk saldo yang terbawa dari sebelum jendela
    SELECT p.id_pinjaman,
           MIN(s.saldo)                                                  AS terendah,
           MIN(s.saldo) FILTER (WHERE s.berlaku_sampai > p.tanggal - 60) AS terendah_60_hari,
           MIN(s.saldo) FILTER (WHERE s.berlaku_sampai > p.tanggal - 30) AS terendah_30_hari,
           MAX(s.saldo) FILTER (WHERE s.berlaku_sampai >= p.tanggal)     AS terakhir,
           SUM(s.saldo * (LEAST(s.berlaku_sampai, p.tanggal) - GREATEST(s.tanggal, p.tanggal - 90))) / 90 AS rata_rata
    FROM pinjaman p
    JOIN saldo_harian s ON s.id_rekening = p.id_rekening
                       AND s.tanggal < p.tanggal
                       AND s.berlaku_sampai > p.tanggal - 90
    GROUP BY p.id_pinjaman
)
SELECT p.id_pinjaman,
       p.id_rekening,
       p.tanggal,
       p.status,
       p.bermasalah,
       p.jumlah,
       p.tenor_bulan,
       p.cicilan,
       p.tanggal - r.tanggal_buka                 AS umur_rekening_hari,
       h.transaksi_terakhir,
       h.saldo_terendah < 0                       AS pernah_minus,
       s.terendah                                 AS saldo_terendah_90_hari,
       s.rata_rata                                AS saldo_rata_90_hari,
       s.terakhir                                 AS saldo_terakhir,
       1.0 * s.terendah / p.cicilan               AS cadangan,            -- berapa kali cicilan yang selalu tersisa
       1.0 * s.terendah_60_hari / p.cicilan       AS cadangan_60_hari,
       1.0 * s.terendah_30_hari / p.cicilan       AS cadangan_30_hari,
       COALESCE(t.uang_masuk_per_bulan, 0)        AS uang_masuk_per_bulan,
       100.0 * p.cicilan / t.uang_masuk_per_bulan AS beban_cicilan_persen, -- NULL kalau tidak ada uang masuk
       COALESCE(t.jumlah_transaksi, 0)            AS jumlah_transaksi,
       COALESCE(t.bayar_tagihan, 0) > 0           AS bayar_tagihan_rumah_tangga,
       EXISTS (SELECT 1 FROM kepemilikan k
               WHERE k.id_rekening = p.id_rekening AND k.peran = 'PENGGUNA') AS ada_pengguna_kedua
FROM pinjaman p
JOIN rekening r ON r.id_rekening = p.id_rekening
JOIN riwayat h  ON h.id_pinjaman = p.id_pinjaman
JOIN saldo_90 s ON s.id_pinjaman = p.id_pinjaman
LEFT JOIN transaksi_90 t ON t.id_pinjaman = p.id_pinjaman;

-- Pagar pengaman: tidak boleh ada ciri yang memakai transaksi pada atau setelah tanggal pinjaman,
-- dan jendela 90 hari harus terisi penuh untuk setiap peminjam.
DELETE FROM hasil_cek_data WHERE no IN (9, 10);
INSERT INTO hasil_cek_data
SELECT 9,
       'Ciri pinjaman memakai transaksi pada atau setelah tanggal pinjaman',
       COUNT(*),
       COUNT(*) FILTER (WHERE transaksi_terakhir >= tanggal),
       CASE WHEN COUNT(*) FILTER (WHERE transaksi_terakhir >= tanggal) = 0 THEN 'LOLOS' ELSE 'PERLU DICEK' END
FROM profil_pinjaman
UNION ALL
SELECT 10,
       'Rekening berumur kurang dari 90 hari saat meminjam',
       COUNT(*),
       COUNT(*) FILTER (WHERE umur_rekening_hari < 90),
       CASE WHEN COUNT(*) FILTER (WHERE umur_rekening_hari < 90) = 0 THEN 'LOLOS' ELSE 'PERLU DICEK' END
FROM profil_pinjaman;

-- Daya pisah setiap sinyal (dikenal sebagai AUC): kalau diambil satu pinjaman bermasalah dan satu yang lancar
-- secara acak, seberapa sering sinyal ini menunjuk yang benar? 50 = melempar koin, 100 = selalu benar.
-- Pinjaman 1993-1996 dipakai untuk memilih sinyal, pinjaman 1997-1998 untuk mengujinya.
CREATE TABLE hasil_sinyal_pinjaman AS
WITH nilai_sinyal AS (
    -- Semua sinyal ditulis searah: makin besar nilainya, makin berisiko.
    SELECT s.sinyal,
           CASE WHEN p.tanggal < DATE '1997-01-01' THEN 'memilih' ELSE 'menguji' END AS tahap,
           p.bermasalah,
           s.nilai
    FROM profil_pinjaman p
    CROSS JOIN LATERAL (VALUES
        ('Cadangan saldo (saldo terendah 90 hari dibagi cicilan)', CAST(-p.cadangan AS DOUBLE PRECISION)),
        ('Saldo terendah 90 hari',           CAST(-p.saldo_terendah_90_hari AS DOUBLE PRECISION)),
        ('Saldo rata-rata 90 hari',          CAST(-p.saldo_rata_90_hari AS DOUBLE PRECISION)),
        ('Saldo sehari sebelum pinjaman',    CAST(-p.saldo_terakhir AS DOUBLE PRECISION)),
        ('Pernah minus',                     CAST(CASE WHEN p.pernah_minus THEN 1 ELSE 0 END AS DOUBLE PRECISION)),
        ('Beban cicilan (cicilan dibagi uang masuk)', CAST(COALESCE(p.beban_cicilan_persen, 1000000) AS DOUBLE PRECISION)),
        ('Uang masuk per bulan',             CAST(-p.uang_masuk_per_bulan AS DOUBLE PRECISION)),
        ('Besar cicilan',                    CAST(p.cicilan AS DOUBLE PRECISION)),
        ('Jumlah pinjaman',                  CAST(p.jumlah AS DOUBLE PRECISION)),
        ('Tenor',                            CAST(p.tenor_bulan AS DOUBLE PRECISION)),
        ('Umur rekening',                    CAST(-p.umur_rekening_hari AS DOUBLE PRECISION)),
        ('Jumlah transaksi 90 hari',         CAST(-p.jumlah_transaksi AS DOUBLE PRECISION)),
        ('Tidak membayar tagihan rumah tangga', CAST(CASE WHEN p.bayar_tagihan_rumah_tangga THEN 0 ELSE 1 END AS DOUBLE PRECISION))
    ) AS s(sinyal, nilai)
),
peringkat AS (
    -- Nilai yang sama mendapat peringkat rata-rata
    SELECT sinyal, tahap, bermasalah,
           RANK() OVER (PARTITION BY sinyal, tahap ORDER BY nilai)
           + (COUNT(*) OVER (PARTITION BY sinyal, tahap, nilai) - 1) / 2.0 AS peringkat
    FROM nilai_sinyal
),
jumlah AS (
    SELECT sinyal, tahap,
           SUM(peringkat) FILTER (WHERE bermasalah)  AS jumlah_peringkat,
           COUNT(*)       FILTER (WHERE bermasalah)  AS bermasalah,
           COUNT(*)       FILTER (WHERE NOT bermasalah) AS lancar
    FROM peringkat
    GROUP BY sinyal, tahap
),
daya_pisah AS (
    SELECT sinyal, tahap,
           100.0 * (jumlah_peringkat - bermasalah * (bermasalah + 1) / 2.0) / (bermasalah * lancar) AS persen
    FROM jumlah
)
SELECT RANK() OVER (ORDER BY MAX(persen) FILTER (WHERE tahap = 'memilih') DESC) AS urutan,
       sinyal,
       ROUND(CAST(MAX(persen) FILTER (WHERE tahap = 'memilih') AS NUMERIC(20, 10)), 1) AS daya_pisah_1993_1996,
       ROUND(CAST(MAX(persen) FILTER (WHERE tahap = 'menguji') AS NUMERIC(20, 10)), 1) AS daya_pisah_1997_1998
FROM daya_pisah
GROUP BY sinyal
ORDER BY urutan;

-- Persen bermasalah per kelompok, dengan rentang kepercayaan 95% (rumus Wilson)
-- supaya kelompok kecil tidak dibaca terlalu yakin.
CREATE TABLE hasil_risiko_pinjaman AS
WITH kelompok AS (
    SELECT p.bermasalah, k.sinyal_ke, k.sinyal, k.kelompok_ke, k.kelompok
    FROM profil_pinjaman p
    CROSS JOIN LATERAL (VALUES
        (1, 'saldo sebelum pinjaman',
            CASE WHEN p.pernah_minus THEN 1 ELSE 2 END,
            CASE WHEN p.pernah_minus THEN 'pernah minus' ELSE 'tidak pernah minus' END),
        (2, 'cadangan saldo, dalam kali cicilan',
            CASE WHEN p.cadangan < 1 THEN 1 WHEN p.cadangan < 2 THEN 2 WHEN p.cadangan < 3 THEN 3 WHEN p.cadangan < 5 THEN 4 ELSE 5 END,
            CASE WHEN p.cadangan < 1 THEN 'di bawah 1' WHEN p.cadangan < 2 THEN '1 sampai 2'
                 WHEN p.cadangan < 3 THEN '2 sampai 3' WHEN p.cadangan < 5 THEN '3 sampai 5' ELSE '5 atau lebih' END),
        (3, 'cicilan dibanding uang masuk',
            CASE WHEN p.beban_cicilan_persen IS NULL THEN 6 WHEN p.beban_cicilan_persen <= 10 THEN 1 WHEN p.beban_cicilan_persen <= 20 THEN 2
                 WHEN p.beban_cicilan_persen <= 30 THEN 3 WHEN p.beban_cicilan_persen <= 40 THEN 4 ELSE 5 END,
            CASE WHEN p.beban_cicilan_persen IS NULL THEN 'tidak ada uang masuk' WHEN p.beban_cicilan_persen <= 10 THEN 'sampai 10%'
                 WHEN p.beban_cicilan_persen <= 20 THEN '10-20%' WHEN p.beban_cicilan_persen <= 30 THEN '20-30%'
                 WHEN p.beban_cicilan_persen <= 40 THEN '30-40%' ELSE 'di atas 40%' END),
        (4, 'pengguna kedua di rekening',
            CASE WHEN p.ada_pengguna_kedua THEN 1 ELSE 2 END,
            CASE WHEN p.ada_pengguna_kedua THEN 'ada' ELSE 'tidak ada' END)
    ) AS k(sinyal_ke, sinyal, kelompok_ke, kelompok)
),
hitung AS (
    SELECT sinyal_ke, sinyal, kelompok_ke, kelompok,
           CAST(COUNT(*) AS DOUBLE PRECISION)                           AS n,
           CAST(COUNT(*) FILTER (WHERE bermasalah) AS DOUBLE PRECISION) AS x
    FROM kelompok
    GROUP BY sinyal_ke, sinyal, kelompok_ke, kelompok
),
wilson AS (
    SELECT hitung.*,
           x / n                                                                      AS p,
           (x / n + 1.9208 / n) / (1 + 3.8416 / n)                                    AS tengah,
           1.96 * sqrt(x / n * (1 - x / n) / n + 0.9604 / (n * n)) / (1 + 3.8416 / n) AS lebar
    FROM hitung
)
SELECT sinyal_ke,
       sinyal,
       kelompok_ke,
       kelompok,
       CAST(n AS INTEGER)                                      AS pinjaman,
       CAST(x AS INTEGER)                                      AS bermasalah,
       ROUND(CAST(100 * p AS NUMERIC(20, 10)), 1)                AS persen_bermasalah,
       ROUND(CAST(100 * (tengah - lebar) AS NUMERIC(20, 10)), 1) AS batas_bawah,
       ROUND(CAST(100 * (tengah + lebar) AS NUMERIC(20, 10)), 1) AS batas_atas
FROM wilson
ORDER BY sinyal_ke, kelompok_ke;

-- Semua sinyal per pinjaman, untuk halaman interaktif di web/ dan pembanding di uji/bandingkan_model.py.
-- NUMERIC(20, 10) dulu, baru ROUND: kalau langsung dipotong ke sedikit desimal, angkanya dibulatkan dua kali.
CREATE TABLE hasil_profil_pinjaman AS
SELECT id_pinjaman,
       tanggal,
       bermasalah,
       pernah_minus,
       ROUND(CAST(cadangan AS NUMERIC(20, 10)), 4)             AS cadangan,
       saldo_terendah_90_hari,
       ROUND(CAST(saldo_rata_90_hari AS NUMERIC(20, 10)), 1)   AS saldo_rata_90_hari,
       saldo_terakhir,
       ROUND(CAST(uang_masuk_per_bulan AS NUMERIC(20, 10)), 1) AS uang_masuk_per_bulan,
       ROUND(CAST(beban_cicilan_persen AS NUMERIC(20, 10)), 1) AS beban_cicilan_persen,
       cicilan,
       jumlah,
       tenor_bulan,
       umur_rekening_hari,
       jumlah_transaksi,
       bayar_tagihan_rumah_tangga,
       ada_pengguna_kedua
FROM profil_pinjaman
ORDER BY id_pinjaman;
