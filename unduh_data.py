"""Unduh tujuh file data bank Berka (69 MB) ke data/mentah/ dan pastikan isinya sama dengan yang dipakai di proyek ini."""
import hashlib
import sys
import urllib.error
import urllib.request
from pathlib import Path

TUJUAN = Path(__file__).resolve().parent / "data" / "mentah"
ALAMAT = "https://raw.githubusercontent.com/ldaniel/R_Bank_Berka/master/data/"
SIDIK_JARI = {
    "account.asc": "215f4bfcb2520ab8d41154f22b5b294050cc142bb0c7362b05ab6da4742432eb",
    "card.asc": "a4531f8d48f21ed54ba994701547170eac156260fe5c781ec8e2063e1976ba25",
    "client.asc": "2b2f5253f21418c4e1366051a988d5e184dd18d3f2159d28dd9fd086819c15e9",
    "disp.asc": "77e08c0988473998abe8b1802446c7c1c1eccb76841c34295baa9b9fdc98d4cc",
    "district.asc": "d5422aa7326fde860b7285adee5e454d914f70900b66c6411528b2b8893ba0ce",
    "loan.asc": "0cf9fbe7ec2ebb7a2547243d9af5f63f8c064e8f9982917cc000292bcee1fa1e",
    "trans.asc": "111c70dc6626411d1d6547245c318b507e0c2892093f092d579468b71619bd3e",
}


def sidik_jari(berkas):
    with open(berkas, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def main():
    TUJUAN.mkdir(parents=True, exist_ok=True)
    berbeda = []
    for nama, seharusnya in SIDIK_JARI.items():
        berkas = TUJUAN / nama
        if not berkas.exists():
            print(f"Mengunduh {nama}...")
            sementara = berkas.with_suffix(".sebagian")     # supaya unduhan yang putus tidak dikira selesai
            try:
                urllib.request.urlretrieve(ALAMAT + nama, sementara)
            except urllib.error.URLError as galat:
                sys.exit(f"Gagal mengunduh: {galat}. Coba lagi beberapa menit lagi, atau unduh manual lewat tautan di README.md.")
            sementara.replace(berkas)
        if sidik_jari(berkas) != seharusnya:
            berbeda.append(nama)
    if berbeda:
        sys.exit(f"Isi {', '.join(berbeda)} berbeda dari yang dipakai di proyek ini, jadi angkanya bisa ikut berbeda.")
    print(f"{len(SIDIK_JARI)} file cocok. Lanjutkan dengan: python jalankan.py")


if __name__ == "__main__":
    main()
