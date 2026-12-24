-- Versi PostgreSQL: muat data mentah lalu jalankan file SQL yang sama.
-- Jalankan dari folder utama repo, dengan file .asc di data/mentah/ :
--   createdb bank
--   psql -d bank -f postgres/jalankan.sql

\set ON_ERROR_STOP on
SET client_min_messages = warning;

DROP TABLE IF EXISTS mentah_account, mentah_card, mentah_client, mentah_disp, mentah_district, mentah_loan, mentah_trans;

CREATE TABLE mentah_account  (account_id text, district_id text, frequency text, date text);
CREATE TABLE mentah_card     (card_id text, disp_id text, type text, issued text);
CREATE TABLE mentah_client   (client_id text, birth_number text, district_id text);
CREATE TABLE mentah_disp     (disp_id text, client_id text, account_id text, type text);
CREATE TABLE mentah_district (a1 text, a2 text, a3 text, a4 text, a5 text, a6 text, a7 text, a8 text,
                              a9 text, a10 text, a11 text, a12 text, a13 text, a14 text, a15 text, a16 text);
CREATE TABLE mentah_loan     (loan_id text, account_id text, date text, amount text, duration text, payments text, status text);
CREATE TABLE mentah_trans    (trans_id text, account_id text, date text, type text, operation text, amount text,
                              balance text, k_symbol text, bank text, account text);

\copy mentah_account  FROM 'data/mentah/account.asc'  WITH (FORMAT csv, HEADER, DELIMITER ';')
\copy mentah_card     FROM 'data/mentah/card.asc'     WITH (FORMAT csv, HEADER, DELIMITER ';')
\copy mentah_client   FROM 'data/mentah/client.asc'   WITH (FORMAT csv, HEADER, DELIMITER ';')
\copy mentah_disp     FROM 'data/mentah/disp.asc'     WITH (FORMAT csv, HEADER, DELIMITER ';')
\copy mentah_district FROM 'data/mentah/district.asc' WITH (FORMAT csv, HEADER, DELIMITER ';')
\copy mentah_loan     FROM 'data/mentah/loan.asc'     WITH (FORMAT csv, HEADER, DELIMITER ';')
\copy mentah_trans    FROM 'data/mentah/trans.asc'    WITH (FORMAT csv, HEADER, DELIMITER ';')

\ir ../sql/01_tabel.sql
\ir ../sql/02_cek_data.sql
\ir ../sql/03_aktivitas_dan_dana.sql
\ir ../sql/04_risiko_pinjaman.sql
\ir ../sql/05_aturan_peninjauan.sql
\ir ../sql/06_calon_kartu.sql

SELECT status, pemeriksaan, bermasalah, diperiksa FROM hasil_cek_data ORDER BY no;
