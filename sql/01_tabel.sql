-- 01. TABEL BERSIH
-- Data asli memakai kode berbahasa Ceko dan tanggal berformat YYMMDD.
-- File ini mengubahnya menjadi tabel dengan tipe data, kunci, dan nama yang jelas.
-- Tabel "mentah_*" berisi isi file .asc apa adanya (semua kolom teks).

DROP TABLE IF EXISTS saldo_harian;
DROP TABLE IF EXISTS kartu;
DROP TABLE IF EXISTS pinjaman;
DROP TABLE IF EXISTS transaksi;
DROP TABLE IF EXISTS kepemilikan;
DROP TABLE IF EXISTS rekening;
DROP TABLE IF EXISTS nasabah;
DROP TABLE IF EXISTS wilayah;

CREATE TABLE wilayah (
    id_wilayah  INTEGER PRIMARY KEY,
    nama        VARCHAR NOT NULL,
    provinsi    VARCHAR NOT NULL
);

INSERT INTO wilayah
SELECT CAST(a1 AS INTEGER), a2, a3
FROM mentah_district;

-- Nomor lahir Ceko: YYMMDD, dan bulan ditambah 50 untuk perempuan.
CREATE TABLE nasabah (
    id_nasabah     INTEGER PRIMARY KEY,
    tanggal_lahir  DATE NOT NULL,
    jenis_kelamin  VARCHAR NOT NULL,
    id_wilayah     INTEGER NOT NULL REFERENCES wilayah (id_wilayah)
);

INSERT INTO nasabah
WITH pecah AS (
    SELECT CAST(client_id AS INTEGER)                 AS id_nasabah,
           substr(birth_number, 1, 2)                 AS tahun,
           CAST(substr(birth_number, 3, 2) AS INTEGER) AS bulan_kode,
           substr(birth_number, 5, 2)                 AS hari,
           CAST(district_id AS INTEGER)               AS id_wilayah
    FROM mentah_client
)
SELECT id_nasabah,
       CAST('19' || tahun || '-'
            || lpad(CAST(CASE WHEN bulan_kode > 50 THEN bulan_kode - 50 ELSE bulan_kode END AS VARCHAR), 2, '0')
            || '-' || hari AS DATE),
       CASE WHEN bulan_kode > 50 THEN 'P' ELSE 'L' END,
       id_wilayah
FROM pecah;

CREATE TABLE rekening (
    id_rekening   INTEGER PRIMARY KEY,
    id_wilayah    INTEGER NOT NULL REFERENCES wilayah (id_wilayah),
    tanggal_buka  DATE NOT NULL
);

INSERT INTO rekening
SELECT CAST(account_id AS INTEGER),
       CAST(district_id AS INTEGER),
       CAST('19' || substr(date, 1, 2) || '-' || substr(date, 3, 2) || '-' || substr(date, 5, 2) AS DATE)
FROM mentah_account;

-- Satu rekening punya satu PEMILIK dan bisa punya satu PENGGUNA tambahan.
CREATE TABLE kepemilikan (
    id_kepemilikan  INTEGER PRIMARY KEY,
    id_nasabah      INTEGER NOT NULL REFERENCES nasabah (id_nasabah),
    id_rekening     INTEGER NOT NULL REFERENCES rekening (id_rekening),
    peran           VARCHAR NOT NULL
);

INSERT INTO kepemilikan
SELECT CAST(disp_id AS INTEGER),
       CAST(client_id AS INTEGER),
       CAST(account_id AS INTEGER),
       CASE type WHEN 'OWNER' THEN 'PEMILIK' ELSE 'PENGGUNA' END
FROM mentah_disp;

-- Dokumentasi hanya menyebut dua jenis transaksi: PRIJEM (masuk) dan VYDAJ (keluar).
-- Di data ada jenis ketiga, VYBER. File 02 membuktikan bahwa VYBER adalah uang keluar.
CREATE TABLE transaksi (
    id_transaksi  INTEGER PRIMARY KEY,
    id_rekening   INTEGER NOT NULL REFERENCES rekening (id_rekening),
    tanggal       DATE NOT NULL,
    kode_asli     VARCHAR NOT NULL,
    arah          VARCHAR NOT NULL,
    keperluan     VARCHAR NOT NULL,
    oleh_nasabah  BOOLEAN NOT NULL,          -- FALSE untuk bunga, denda, dan biaya yang dibuat bank
    nominal       NUMERIC(12, 1) NOT NULL,
    saldo         NUMERIC(12, 1) NOT NULL
);

INSERT INTO transaksi
SELECT CAST(trans_id AS INTEGER),
       CAST(account_id AS INTEGER),
       CAST('19' || substr(date, 1, 2) || '-' || substr(date, 3, 2) || '-' || substr(date, 5, 2) AS DATE),
       type,
       CASE WHEN type = 'PRIJEM' THEN 'MASUK' ELSE 'KELUAR' END,
       CASE trim(COALESCE(k_symbol, ''))
            WHEN 'UROK'        THEN 'BUNGA'
            WHEN 'SANKC. UROK' THEN 'DENDA SALDO MINUS'
            WHEN 'SLUZBY'      THEN 'BIAYA ADMIN'
            WHEN 'DUCHOD'      THEN 'PENSIUN'
            WHEN 'SIPO'        THEN 'TAGIHAN RUMAH TANGGA'
            WHEN 'POJISTNE'    THEN 'ASURANSI'
            WHEN 'UVER'        THEN 'CICILAN PINJAMAN'
            ELSE 'LAINNYA'
       END,
       trim(COALESCE(k_symbol, '')) NOT IN ('UROK', 'SANKC. UROK', 'SLUZBY'),
       CAST(amount AS NUMERIC(12, 1)),
       CAST(balance AS NUMERIC(12, 1))
FROM mentah_trans;

-- Status asli: A = lunas, B = selesai tapi tidak lunas,
--              C = berjalan lancar, D = berjalan tapi menunggak.
CREATE TABLE pinjaman (
    id_pinjaman   INTEGER PRIMARY KEY,
    id_rekening   INTEGER NOT NULL REFERENCES rekening (id_rekening),
    tanggal       DATE NOT NULL,
    jumlah        NUMERIC(12, 1) NOT NULL,
    tenor_bulan   INTEGER NOT NULL,
    cicilan       NUMERIC(12, 1) NOT NULL,
    status        VARCHAR NOT NULL,
    bermasalah    BOOLEAN NOT NULL
);

INSERT INTO pinjaman
SELECT CAST(loan_id AS INTEGER),
       CAST(account_id AS INTEGER),
       CAST('19' || substr(date, 1, 2) || '-' || substr(date, 3, 2) || '-' || substr(date, 5, 2) AS DATE),
       CAST(amount AS NUMERIC(12, 1)),
       CAST(duration AS INTEGER),
       CAST(payments AS NUMERIC(12, 1)),
       status,
       status IN ('B', 'D')
FROM mentah_loan;

CREATE TABLE kartu (
    id_kartu        INTEGER PRIMARY KEY,
    id_kepemilikan  INTEGER NOT NULL REFERENCES kepemilikan (id_kepemilikan),
    jenis           VARCHAR NOT NULL,
    tanggal_terbit  DATE NOT NULL
);

INSERT INTO kartu
SELECT CAST(card_id AS INTEGER),
       CAST(disp_id AS INTEGER),
       type,
       CAST('19' || substr(issued, 1, 2) || '-' || substr(issued, 3, 2) || '-' || substr(issued, 5, 2) AS DATE)
FROM mentah_card;

-- Saldo akhir setiap hari, dihitung ulang dari mutasi (bukan disalin dari kolom saldo).
-- Satu baris berlaku dari "tanggal" sampai sehari sebelum "berlaku_sampai".
CREATE TABLE saldo_harian AS
WITH mutasi AS (
    SELECT id_rekening,
           tanggal,
           SUM(CASE WHEN arah = 'MASUK' THEN nominal ELSE -nominal END) AS perubahan
    FROM transaksi
    GROUP BY id_rekening, tanggal
)
SELECT id_rekening,
       tanggal,
       SUM(perubahan) OVER (PARTITION BY id_rekening ORDER BY tanggal) AS saldo,
       LEAD(tanggal, 1, DATE '1999-01-01') OVER (PARTITION BY id_rekening ORDER BY tanggal) AS berlaku_sampai
FROM mutasi;
