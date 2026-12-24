"""Hitung ulang hasil utama dengan pandas, langsung dari file .asc, lalu cocokkan dengan folder hasil/.

Tidak ada SQL dari folder sql/ yang dipakai di sini, dan caranya sengaja dibuat berbeda supaya kesalahan
di sana tidak ikut terbawa. Contohnya, saldo dibaca dari tabel hari demi hari, dan daya pisah sinyal dihitung
dengan mengadu setiap pinjaman bermasalah dengan setiap pinjaman lancar, bukan lewat peringkat.

    pip install pandas
    python uji/uji_hasil.py
"""
import argparse
import sys
from pathlib import Path

import numpy as np
import pandas as pd

AKAR = Path(__file__).resolve().parent.parent
OLEH_BANK = ["UROK", "SANKC. UROK", "SLUZBY"]        # bunga, denda, biaya admin


def tanggal(kolom):
    return pd.to_datetime("19" + kolom.astype(str).str[:6], format="%Y%m%d")


def muat(folder):
    baca = lambda nama: pd.read_csv(folder / f"{nama}.asc", sep=";", low_memory=False)
    trans, akun, pinjaman, kartu, milik = (baca(n) for n in ("trans", "account", "loan", "card", "disp"))
    for t in (trans, akun, pinjaman):
        t["tgl"] = tanggal(t["date"])
    trans["masuk"] = trans["type"].eq("PRIJEM")
    trans["k_symbol"] = trans["k_symbol"].fillna("").str.strip()
    trans["nasabah"] = ~trans["k_symbol"].isin(OLEH_BANK)
    trans["mutasi"] = trans["amount"].where(trans["masuk"], -trans["amount"])
    pinjaman["buruk"] = pinjaman["status"].isin(["B", "D"])
    return trans, akun, pinjaman, kartu.merge(milik, on="disp_id", suffixes=("_kartu", "")), milik


def saldo_per_hari(trans):
    """Tabel saldo akhir: satu baris per hari, satu kolom per rekening."""
    hari = pd.date_range("1993-01-01", "1998-12-31")
    return trans.pivot_table(index="tgl", columns="account_id", values="mutasi", aggfunc="sum").reindex(hari).fillna(0).cumsum().round(1)


def aktivitas(trans, akun, saldo):
    akhir = pd.date_range("1993-01-31", "1998-12-31", freq="ME")
    aktif = trans[trans["nasabah"]].groupby(trans["tgl"].dt.to_period("M"))["account_id"].nunique()
    s = saldo.loc[akhir]
    return pd.DataFrame({
        "rekening_terbuka": [(akun["tgl"] <= a).sum() for a in akhir], "rekening_aktif": aktif.to_numpy(),
        "total_dana_juta": (s.clip(lower=0).sum(axis=1) / 1e6).round(1).to_numpy(), "rekening_minus": (s < 0).sum(axis=1).to_numpy()})


def profil_pinjaman(trans, akun, pinjaman, milik, saldo):
    """Ciri setiap pinjaman, dihitung satu per satu dari hari-hari sebelum pinjaman cair."""
    buka, per_rekening = akun.set_index("account_id")["tgl"], dict(tuple(trans.groupby("account_id")))
    berdua = set(milik.loc[milik["type"].eq("DISPONENT"), "account_id"])
    baris = {}
    for p in pinjaman.itertuples():
        t = per_rekening[p.account_id]
        t = t[t["tgl"] < p.tgl]
        akhir, awal = p.tgl - pd.Timedelta(days=1), p.tgl - pd.Timedelta(days=90)
        s, t90 = saldo.loc[awal:akhir, p.account_id], t[(t["tgl"] >= awal) & t["nasabah"]]
        masuk = t90.loc[t90["masuk"], "amount"].sum() / 3
        baris[p.loan_id] = {
            "bermasalah": p.buruk, "pernah_minus": t["balance"].min() < 0, "cadangan": s.min() / p.payments,
            "saldo_terendah_90_hari": s.min(), "saldo_rata_90_hari": s.mean(), "saldo_terakhir": s.iloc[-1], "uang_masuk_per_bulan": masuk,
            "beban_cicilan_persen": 100 * p.payments / masuk if masuk else np.nan, "cicilan": p.payments, "jumlah": p.amount,
            "tenor_bulan": p.duration, "umur_rekening_hari": (p.tgl - buka[p.account_id]).days, "jumlah_transaksi": len(t90),
            "bayar_tagihan_rumah_tangga": t90["k_symbol"].eq("SIPO").any(), "ada_pengguna_kedua": p.account_id in berdua,
            "tanggal": p.tgl, "selesai": p.status in ("A", "B"), "cadangan_60": s.iloc[-60:].min() / p.payments, "cadangan_30": s.iloc[-30:].min() / p.payments}
    return pd.DataFrame.from_dict(baris, orient="index").sort_index()


def daya_pisah(nilai, buruk):
    """Berapa persen dari semua pasangan (bermasalah, lancar) yang ditunjuk benar. Nilai sama dihitung setengah."""
    x, y = nilai[buruk].to_numpy(float)[:, None], nilai[~buruk].to_numpy(float)[None, :]
    return 100 * ((x > y).mean() + (x == y).mean() / 2)


def tangkapan(p, ditinjau):
    kena, buruk = ditinjau & p["bermasalah"], p["bermasalah"]
    return {"ditinjau": ditinjau.sum(), "bermasalah": buruk.sum(), "bermasalah_tertangkap": kena.sum(), "lancar_ikut_tertahan": (ditinjau & ~buruk).sum(),
            "persen_tertangkap": round(100 * kena.sum() / buruk.sum(), 1), "persen_tepat": round(100 * kena.sum() / ditinjau.sum(), 1),
            "persen_nilai_tertangkap": round(100 * p.loc[kena, "jumlah"].sum() / p.loc[buruk, "jumlah"].sum(), 1)}


def profil_kartu(trans, pinjaman, kartu, saldo):
    """Saldo rata-rata harian Juli-Desember 1998, dihitung dari saldo setiap hari satu per satu."""
    mulai = saldo.loc["1998-07-01":]
    r = pd.DataFrame({"saldo": mulai.mean(), "minus": mulai.min() < 0})
    masuk = trans[(trans["tgl"] >= "1998-07-01") & trans["masuk"] & trans["nasabah"]].groupby("account_id")["amount"].sum() / 6
    r["masuk"] = masuk.reindex(r.index).fillna(0)
    r["kartu"] = r.index.isin(kartu["account_id"])
    r["buruk"] = r.index.isin(pinjaman.loc[pinjaman["buruk"], "account_id"])
    punya = r[r["kartu"]]
    r["layak"] = ~r["minus"] & ~r["buruk"] & (r["saldo"] >= punya["saldo"].median()) & (r["masuk"] >= punya["masuk"].median())
    return r


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--data", type=Path, default=AKAR / "data" / "mentah")
    trans, akun, pinjaman, kartu, milik = muat(parser.parse_args().data)
    saldo = saldo_per_hari(trans)
    hasil = lambda nama: pd.read_csv(AKAR / "hasil" / f"{nama}.csv")
    semua = gagal = 0

    def cocokkan(nama, hitungan, tersimpan, batas=0.0501):           # 0,05 = pembulatan satu desimal
        nonlocal semua, gagal
        a, b = np.asarray(hitungan, dtype=float), np.asarray(tersimpan, dtype=float)
        beda = b.size if a.shape != b.shape else int((~np.isclose(a, b, rtol=0, atol=batas, equal_nan=True)).sum())
        semua, gagal = semua + b.size, gagal + beda
        print(f"  {'LOLOS' if beda == 0 else 'GAGAL'}  {nama}: {b.size:,} angka, {beda} beda")

    kolom = ["rekening_terbuka", "rekening_aktif", "total_dana_juta", "rekening_minus"]
    cocokkan("Aktivitas dan dana per bulan", aktivitas(trans, akun, saldo)[kolom], hasil("aktivitas_bulanan")[kolom])

    p, tersimpan = profil_pinjaman(trans, akun, pinjaman, milik, saldo), hasil("profil_pinjaman").set_index("id_pinjaman").sort_index()
    kolom = [k for k in tersimpan if k not in ("tanggal", "cadangan")]
    cocokkan("Ciri setiap pinjaman", p[kolom], tersimpan[kolom])
    cocokkan("Cadangan saldo setiap pinjaman", p["cadangan"], tersimpan["cadangan"], batas=0.0000501)

    searah = {"Cadangan saldo (saldo terendah 90 hari dibagi cicilan)": -p["cadangan"], "Saldo terendah 90 hari": -p["saldo_terendah_90_hari"],
              "Saldo rata-rata 90 hari": -p["saldo_rata_90_hari"], "Saldo sehari sebelum pinjaman": -p["saldo_terakhir"], "Pernah minus": p["pernah_minus"],
              "Beban cicilan (cicilan dibagi uang masuk)": p["beban_cicilan_persen"].fillna(np.inf), "Uang masuk per bulan": -p["uang_masuk_per_bulan"],
              "Besar cicilan": p["cicilan"], "Jumlah pinjaman": p["jumlah"], "Tenor": p["tenor_bulan"], "Umur rekening": -p["umur_rekening_hari"],
              "Jumlah transaksi 90 hari": -p["jumlah_transaksi"], "Tidak membayar tagihan rumah tangga": ~p["bayar_tagihan_rumah_tangga"]}
    lama, sinyal = p["tanggal"] < "1997-01-01", hasil("sinyal_pinjaman")
    cocokkan("Daya pisah 13 sinyal", [[daya_pisah(searah[s][k], p.loc[k, "bermasalah"]) for k in (lama, ~lama)] for s in sinyal["sinyal"]],
             sinyal[["daya_pisah_1993_1996", "daya_pisah_1997_1998"]])

    c, b, n, u = p["cadangan"], p["beban_cicilan_persen"], p["pernah_minus"], p["ada_pengguna_kedua"]
    kelompok = [n, ~n, c < 1, c.between(1, 2, "left"), c.between(2, 3, "left"), c.between(3, 5, "left"), c >= 5, b <= 10, b.between(10, 20, "right"),
                b.between(20, 30, "right"), b.between(30, 40, "right"), b > 40, b.isna(), u, ~u]
    cocokkan("Pinjaman bermasalah per kelompok", [[k.sum(), p.loc[k, "bermasalah"].sum()] for k in kelompok], hasil("risiko_pinjaman")[["pinjaman", "bermasalah"]])

    berat = b.isna() | (b > 30)
    aturan = [berat, n | berat, c < 2, n | (c < 2), n | (p["cadangan_60"] < 2), n | (p["cadangan_30"] < 2)]
    kolom = ["ditinjau", "bermasalah_tertangkap", "lancar_ikut_tertahan", "persen_tertangkap", "persen_tepat", "persen_nilai_tertangkap"]
    cocokkan("Enam aturan dibandingkan", pd.DataFrame([tangkapan(p, a) for a in aturan])[kolom], hasil("aturan_dibandingkan")[kolom])

    batas = hasil("aturan_per_batas")
    kolom = ["ditinjau", "bermasalah_tertangkap", "lancar_ikut_tertahan", "persen_tertangkap", "persen_nilai_tertangkap"]
    cocokkan("Aturan di enam batas cadangan", pd.DataFrame([tangkapan(p, n | (c < x)) for x in batas["batas_cadangan"]])[kolom], batas[kolom])

    kolom, muda = ["bermasalah", "ditinjau", "bermasalah_tertangkap", "persen_tertangkap"], p["umur_rekening_hari"] < 365
    per = lambda daftar: pd.DataFrame([tangkapan(p[k], (n | (c < 2))[k]) for k in daftar])[kolom]
    cocokkan("Aturan per periode", per([lama, ~lama, p["selesai"]]), hasil("aturan_per_periode")[kolom])
    cocokkan("Aturan per umur rekening", per([muda, ~muda]), hasil("aturan_per_umur_rekening")[kolom])

    r = profil_kartu(trans, pinjaman, kartu, saldo)
    kelima = pd.qcut(r["saldo"].rank(method="first"), 5)
    cocokkan("Pemegang kartu per kelompok saldo", r.groupby(kelima, observed=True)["kartu"].sum(), hasil("kartu_per_saldo")["punya_kartu"])
    calon = r.index[r["layak"] & ~r["kartu"]]
    cocokkan("Daftar calon pemegang kartu (nomor rekening)", sorted(calon), sorted(hasil("calon_kartu")["id_rekening"]))
    print(f"\n{semua:,} angka dibandingkan, {gagal} beda")
    sys.exit(1 if gagal else 0)


if __name__ == "__main__":
    main()
