"""Muat data bank Berka, jalankan semua file SQL, lalu simpan hasilnya ke folder hasil/ dan web/.

Pemakaian:
    python jalankan.py                      # data di data/mentah/
    python jalankan.py --data folder/lain   # lokasi data berbeda
"""
import argparse
import json
import sys
import time
from pathlib import Path

import duckdb

AKAR = Path(__file__).resolve().parent
TABEL = ["account", "card", "client", "disp", "district", "loan", "trans"]


def muat_data(kon, folder):
    """Salin setiap file .asc ke tabel mentah_* apa adanya (semua kolom sebagai teks)."""
    hilang = [f"{nama}.asc" for nama in TABEL if not (folder / f"{nama}.asc").exists()]
    if hilang:
        sys.exit(f"File tidak ditemukan di {folder}: {', '.join(hilang)}\nCara mengunduhnya ada di README.md.")
    for nama in TABEL:
        kon.execute(
            f"CREATE TABLE mentah_{nama} AS "
            "SELECT * FROM read_csv(?, delim=';', header=true, quote='\"', all_varchar=true)",
            [str(folder / f"{nama}.asc")],
        )


def jalankan_sql(kon):
    for berkas in sorted((AKAR / "sql").glob("*.sql")):
        mulai = time.perf_counter()
        kon.execute(berkas.read_text(encoding="utf-8"))
        print(f"  {berkas.name:<32} {time.perf_counter() - mulai:5.1f} detik")


def simpan_hasil(kon):
    """Setiap tabel berawalan hasil_ menjadi satu file CSV."""
    tujuan = AKAR / "hasil"
    tujuan.mkdir(exist_ok=True)
    nama_tabel = [baris[0] for baris in kon.execute(
        "SELECT table_name FROM information_schema.tables WHERE table_name LIKE 'hasil_%' ORDER BY 1").fetchall()]
    for nama in nama_tabel:
        berkas = tujuan / f"{nama.removeprefix('hasil_')}.csv"
        kon.execute(f"COPY {nama} TO '{berkas.as_posix()}' (FORMAT csv, HEADER)")
    print(f"\n{len(nama_tabel)} file hasil disimpan di {tujuan.name}/")


def tulis_web(kon):
    """Data untuk halaman interaktif di web/: satu baris per pinjaman, dan ringkasan yang ditampilkan di bawahnya."""
    ambil = lambda sql: [list(baris) for baris in kon.execute(sql).fetchall()]
    isi = {
        "pinjaman": ambil("""SELECT CAST(cadangan AS DOUBLE), CAST(pernah_minus AS INT), CAST(bermasalah AS INT), CAST(jumlah AS INT),
                                    CAST(cicilan AS INT), CAST(ROUND(saldo_terendah_90_hari, 0) AS INT)
                             FROM hasil_profil_pinjaman ORDER BY cadangan, id_pinjaman"""),
        "sinyal": ambil("""SELECT sinyal, CAST(daya_pisah_1993_1996 AS DOUBLE), CAST(daya_pisah_1997_1998 AS DOUBLE)
                           FROM hasil_sinyal_pinjaman ORDER BY urutan"""),
        "aturan": ambil("SELECT aturan, ditinjau, bermasalah_tertangkap, lancar_ikut_tertahan FROM hasil_aturan_dibandingkan WHERE no <= 4 ORDER BY no"),
        "umur": ambil("SELECT umur_rekening, bermasalah, bermasalah_tertangkap FROM hasil_aturan_per_umur_rekening ORDER BY bermasalah DESC"),
    }
    tujuan = AKAR / "web" / "data.json"
    tujuan.parent.mkdir(exist_ok=True)
    tujuan.write_text(json.dumps(isi, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"Data halaman interaktif disimpan di web/{tujuan.name}")


def tampilkan_cek(kon):
    print("\nPemeriksaan data")
    for _, nama, diperiksa, masalah, status in kon.execute("SELECT * FROM hasil_cek_data ORDER BY no").fetchall():
        print(f"  {status:<11} {nama} ({masalah:,} dari {diperiksa:,})")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--data", type=Path, default=AKAR / "data" / "mentah", help="folder berisi file .asc")
    folder = parser.parse_args().data

    kon = duckdb.connect()
    print("Memuat data...")
    muat_data(kon, folder)
    print("Menjalankan SQL...")
    jalankan_sql(kon)
    tampilkan_cek(kon)
    simpan_hasil(kon)
    tulis_web(kon)


if __name__ == "__main__":
    main()
