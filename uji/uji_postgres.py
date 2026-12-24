"""Jalankan SQL yang sama di PostgreSQL, lalu bandingkan setiap sel dengan hasil DuckDB di folder hasil/.

Butuh server PostgreSQL yang menyala, database kosong, dan program psql:
    createdb bank
    python uji/uji_postgres.py --db bank
"""
import argparse
import io
import subprocess
import sys
from pathlib import Path

import numpy as np
import pandas as pd

AKAR = Path(__file__).resolve().parent.parent


def psql(db, *perintah):
    return subprocess.run(["psql", "-d", db, "-q", *perintah], cwd=AKAR, check=True, capture_output=True, text=True).stdout


def jumlah_beda(a, b):
    if list(a.columns) != list(b.columns) or a.shape != b.shape:
        return b.size
    a, b = (t.sort_values(list(b.columns)).reset_index(drop=True) for t in (a, b))
    beda = 0
    for kolom in b:
        if pd.api.types.is_bool_dtype(b[kolom]):                       # PostgreSQL menulis t dan f, DuckDB true dan false
            beda += int((a[kolom].eq("t") != b[kolom]).sum())
        elif pd.api.types.is_numeric_dtype(b[kolom]):
            beda += int((~np.isclose(a[kolom].astype(float), b[kolom].astype(float), equal_nan=True)).sum())
        else:
            beda += int((a[kolom].astype(str) != b[kolom].astype(str)).sum())
    return beda


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--db", default="bank")
    db = parser.parse_args().db
    print("PostgreSQL " + psql(db, "-Atc", "SHOW server_version").strip())
    psql(db, "-f", "postgres/jalankan.sql")
    total = beda = 0
    for berkas in sorted((AKAR / "hasil").glob("*.csv")):
        duck = pd.read_csv(berkas)
        pg = pd.read_csv(io.StringIO(psql(db, "-c", f"COPY hasil_{berkas.stem} TO STDOUT WITH (FORMAT csv, HEADER)")))
        n = jumlah_beda(pg, duck)
        total, beda = total + duck.size, beda + n
        print(f"  {'LOLOS' if n == 0 else 'GAGAL'}  {berkas.stem}: {duck.size:,} sel, {n} beda")
    print(f"\n{total:,} sel dibandingkan, {beda} beda")
    sys.exit(1 if beda else 0)


if __name__ == "__main__":
    main()
