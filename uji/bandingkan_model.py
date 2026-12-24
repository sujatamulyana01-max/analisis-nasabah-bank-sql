"""Apakah machine learning jauh lebih baik daripada aturan sederhana?

Tiga model dilatih dengan semua sinyal dari pinjaman 1993-1996, lalu diadu dengan aturan di pinjaman 1997-1998.
Setiap model boleh meninjau pinjaman sebanyak yang ditinjau aturan, supaya adil. Tidak butuh data mentah:
yang dibaca hanya hasil/profil_pinjaman.csv.

    pip install pandas scikit-learn
    python uji/bandingkan_model.py
"""
from pathlib import Path

import pandas as pd
from sklearn.ensemble import GradientBoostingClassifier, RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import roc_auc_score
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

AKAR = Path(__file__).resolve().parent.parent
SINYAL = ["cadangan", "saldo_terendah_90_hari", "saldo_rata_90_hari", "saldo_terakhir", "pernah_minus", "beban_cicilan_persen",
          "uang_masuk_per_bulan", "cicilan", "jumlah", "tenor_bulan", "umur_rekening_hari", "jumlah_transaksi", "bayar_tagihan_rumah_tangga"]
MODEL = {
    "regresi logistik": make_pipeline(StandardScaler(), LogisticRegression(C=0.3, max_iter=5000)),
    "random forest": RandomForestClassifier(500, min_samples_leaf=5, random_state=0),
    "gradient boosting": GradientBoostingClassifier(n_estimators=120, max_depth=2, learning_rate=0.05, random_state=0),
}


def main():
    p = pd.read_csv(AKAR / "hasil" / "profil_pinjaman.csv", parse_dates=["tanggal"])
    x = p[SINYAL].astype(float)
    # Tanpa uang masuk, bebannya tak terhingga. Nilai ekstrem dipotong supaya tidak mendominasi regresi.
    x["beban_cicilan_persen"] = x["beban_cicilan_persen"].fillna(300).clip(upper=300)
    x["cadangan"] = x["cadangan"].clip(-5, 30)
    lama = p["tanggal"] < "1997-01-01"
    baru, buruk = ~lama, p["bermasalah"]

    aturan = p["pernah_minus"] | (p["cadangan"] < 2)
    jatah = int(aturan[baru].sum())
    muda = p["umur_rekening_hari"] < 365

    def tangkapan(cara, ditinjau):
        kena = ditinjau & buruk & baru
        return cara, int((ditinjau & baru).sum()), int(kena.sum()), int((kena & muda).sum()), int((kena & ~muda).sum())

    baris = [tangkapan("aturan: pernah minus, atau cadangan di bawah 2 kali cicilan", aturan)]
    for nama, model in MODEL.items():
        model.fit(x[lama], buruk[lama])
        nilai = pd.Series(model.predict_proba(x[baru])[:, 1], index=x.index[baru])
        baris.append(tangkapan(f"{nama}, {len(SINYAL)} sinyal", p.index.isin(nilai.nlargest(jatah).index)))
        print(f"  {nama:<18} daya pisah {100 * roc_auc_score(buruk[baru], nilai):.1f}")
    baris.append(tangkapan("semua pinjaman 1997-1998", baru))

    hasil = pd.DataFrame(baris, columns=["cara", "ditinjau", "bermasalah_tertangkap", "di_rekening_di_bawah_1_tahun", "di_rekening_1_tahun_atau_lebih"])
    hasil.to_csv(Path(__file__).with_suffix(".csv"), index=False)
    print("\n" + hasil.to_string(index=False))


if __name__ == "__main__":
    main()
