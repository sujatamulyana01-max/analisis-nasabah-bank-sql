"""Gambar grafik README dan PROSES dari file di folder hasil/. Jalankan setelah jalankan.py.

gambar/halaman.png tidak dibuat di sini, karena itu tangkapan layar halaman di web/.
"""
import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager

AKAR = Path(__file__).resolve().parent
LATAR, HITAM, PUTIH = "#ff9dba", "#000000", "#ffffff"     # hitam = yang perlu dilihat, putih = sisanya

terpasang = {f.name for f in font_manager.fontManager.ttflist}
plt.rcParams.update({
    "font.family": next((f for f in ("Archivo", "Arial") if f in terpasang), "DejaVu Sans"),
    "text.color": HITAM, "axes.edgecolor": HITAM, "xtick.color": HITAM, "ytick.color": HITAM,
})


def baca(nama):
    with open(AKAR / "hasil" / f"{nama}.csv", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def persen(angka):
    return f"{float(angka):.1f}%".replace(".", ",")


def bidang(judul, keterangan, tinggi=5.0, **tepi):
    """Bidang gambar berwarna dengan judul dan keterangan di atasnya. Letaknya dihitung dalam inci dari atas."""
    gambar, ax = plt.subplots(figsize=(8, tinggi), dpi=200)
    gambar.subplots_adjust(**{"left": 0.05, "right": 0.95, "top": 1 - 1.5 / tinggi, "bottom": 0.7 / tinggi, **tepi})
    gambar.text(0.05, 1 - 0.4 / tinggi, judul, fontsize=19, fontweight="bold", va="center")
    gambar.text(0.05, 1 - 0.7 / tinggi, keterangan, fontsize=10.5, va="top", linespacing=1.5)
    ax.set_facecolor("none")
    ax.spines[["top", "right", "left", "bottom"]].set_visible(False)
    ax.tick_params(length=0, labelsize=10.5, pad=7)
    return gambar, ax


def batang_tegak(nama_file, judul, keterangan, label, nilai, ditonjolkan):
    """Batang tanpa sumbu tegak: angkanya sudah tertulis di atas batang."""
    gambar, ax = bidang(judul, keterangan)
    for i, n in enumerate(nilai):
        ax.bar(i, n, width=0.86, color=HITAM if ditonjolkan[i] else PUTIH)
        ax.text(i - 0.43, n + max(nilai) * 0.025, persen(n), fontsize=17, fontweight="bold", va="bottom")
    ax.axhline(0, color=HITAM, linewidth=1.5)
    ax.set_xlim(-0.5, len(nilai) - 0.5)
    ax.set_ylim(0, max(nilai) * 1.14)
    ax.set_xticks(range(len(label)), label)
    ax.set_yticks([])
    gambar.savefig(AKAR / "gambar" / f"{nama_file}.png", facecolor=LATAR)


def grafik_cadangan():
    data = [b for b in baca("risiko_pinjaman") if b["sinyal"] == "cadangan saldo, dalam kali cicilan"]
    batang_tegak("cadangan", "Makin tipis cadangan, makin sering bermasalah",
                 "Persen pinjaman bermasalah menurut cadangan saldo, dalam kali cicilan.\nBatang hitam berada di bawah batas dua kali cicilan.",
                 [f"{b['kelompok']}\n{b['bermasalah']} dari {b['pinjaman']}" for b in data],
                 [float(b["persen_bermasalah"]) for b in data], [i < 2 for i in range(len(data))])


def grafik_beban_cicilan():
    data = [b for b in baca("risiko_pinjaman") if b["sinyal"] == "cicilan dibanding uang masuk" and b["kelompok"] != "tidak ada uang masuk"]
    batang_tegak("beban-cicilan", "Beban cicilan baru terasa di atas 40%",
                 "Persen pinjaman bermasalah menurut besar cicilan dibanding uang masuk per bulan.\nBatang hitam melewati patokan umum 30%.",
                 [f"{b['kelompok']}\n{b['bermasalah']} dari {b['pinjaman']}" for b in data],
                 [float(b["persen_bermasalah"]) for b in data], [i > 2 for i in range(len(data))])


def grafik_kartu():
    data = baca("kartu_per_saldo")
    ribu = lambda b, k: f"{float(b[k]) / 1000:.0f}"
    label = [f"di bawah {ribu(data[0], 'saldo_sampai')} ribu"]
    label += [f"{ribu(b, 'saldo_dari')}-{ribu(b, 'saldo_sampai')} ribu" for b in data[1:-1]]
    label += [f"di atas {ribu(data[-1], 'saldo_dari')} ribu"]
    batang_tegak("kartu-per-saldo", "Makin besar saldo, makin sering punya kartu",
                 "Persen rekening yang punya kartu menurut saldo rata-rata Juli-Desember 1998.\nSaldo dalam koruna, 900 rekening per kelompok.",
                 label, [float(b["persen_punya_kartu"]) for b in data], [True] * len(data))


def grafik_sinyal():
    data = sorted(baca("sinyal_pinjaman"), key=lambda b: -float(b["daya_pisah_1997_1998"]))
    pendek = [b["sinyal"].split(" (")[0] for b in data]
    gambar, ax = bidang(f"{pendek[0]} paling tajam dari {len(data)} sinyal",
                        "Seberapa sering sinyal ini benar saat memilih mana yang bermasalah dari dua pinjaman.\n"
                        "Diuji di pinjaman 1997-1998. Garis di kiri adalah 50%, sama dengan melempar koin.", tinggi=6.6, left=0.41, bottom=0.03)
    for i, b in enumerate(data):
        nilai = float(b["daya_pisah_1997_1998"])
        ax.barh(-i, nilai - 50, height=0.74, color=PUTIH if i else HITAM)
        ax.text(-0.7, -i, pendek[i], ha="right", va="center", fontsize=11, fontweight="normal" if i else "bold")
        ax.text(nilai - 50 + 0.6, -i, persen(nilai), va="center", fontsize=12.5, fontweight="bold")
    ax.axvline(0, color=HITAM, linewidth=1.5)
    ax.set_xlim(0, 44)
    ax.set_ylim(-len(data) + 0.4, 0.6)
    ax.set_xticks([])
    ax.set_yticks([])
    gambar.savefig(AKAR / "gambar" / "sinyal.png", facecolor=LATAR)


if __name__ == "__main__":
    (AKAR / "gambar").mkdir(exist_ok=True)
    grafik_cadangan()
    grafik_sinyal()
    grafik_beban_cicilan()
    grafik_kartu()
    print("Grafik disimpan di gambar/")
