/* Sebaran 682 pinjaman dengan garis batas yang bisa digeser, dan tabel di bawahnya.
   data.json ditulis oleh jalankan.py dari tabel hasil SQL. */
(() => {
  const cari = selektor => document.querySelector(selektor);
  const isi = (kunci, teks) => { cari(`[data-isi="${kunci}"]`).textContent = teks; };
  const angka = (nilai, desimal = 0) => nilai.toLocaleString('id-ID', { minimumFractionDigits: desimal, maximumFractionDigits: desimal });
  const kali = batas => `${batas.toLocaleString('id-ID')} kali cicilan`;
  const buat = (nama, atribut = {}, teks) => {
    const elemen = document.createElementNS('http://www.w3.org/2000/svg', nama);
    for (const kunci in atribut) elemen.setAttribute(kunci, atribut[kunci]);
    if (teks !== undefined) elemen.textContent = teks;
    return elemen;
  };

  const gambar = cari('.titik');
  const penggeser = cari('#batas');
  const tip = cari('.tip');
  const TERJAUH = 10;                    // batas tertinggi yang bisa dipilih
  const UJUNG = 40;                      // cadangan di atas ini digambar di ujung kanan
  const JEMPOL = 30;                     // lebar pegangan penggeser, sama dengan di gaya.css
  // Skala rapat ke kanan: selisih 1 dan 2 kali cicilan jauh lebih penting daripada 20 dan 21.
  const skala = cadangan => Math.log2(1 + Math.min(Math.max(cadangan, 0), UJUNG));

  let data, letak, bidang, garis, labelKiri, labelKanan, titik = [], disorot;
  let batas = 2;

  /** Tumpuk titik ke atas tanpa saling menutupi. Yang bermasalah didahulukan supaya berada paling dekat sumbu,
      sisanya ditaruh dengan urutan acak yang tetap, seperti butiran pasir, supaya tumpukannya tidak miring. */
  function tumpuk(pinjaman, jarak) {
    const terpasang = [];
    [...pinjaman].sort((a, b) => b.buruk - a.buruk || a.acak - b.acak).forEach(p => {
      const halangan = terpasang.filter(q => Math.abs(q.x - p.x) < jarak)
        .map(q => { const r = Math.sqrt(jarak ** 2 - (q.x - p.x) ** 2); return [q.y - r, q.y + r]; }).sort((a, b) => a[0] - b[0]);
      p.y = 0;
      for (const [bawah, atas] of halangan) if (p.y > bawah && p.y < atas) p.y = atas;
      terpasang.push(p);
    });
    return Math.max(...terpasang.map(p => p.y));
  }

  function gambarUlang() {
    const lebar = gambar.clientWidth;
    const kecil = lebar < 640;
    const jarak = Math.min(15, Math.max(6.6, lebar / 88));
    const kolomMinus = kecil ? 5 : 4;
    const awal = Math.max(kolomMinus * jarak + 26, kecil ? 62 : 92);
    const kananUjung = lebar - jarak / 2 - 1;
    const akhir = kananUjung - 4.6 * jarak;                // empat kolom paling kanan untuk cadangan 40 kali ke atas
    const x = cadangan => awal + skala(cadangan) / skala(UJUNG) * (akhir - awal);

    const minus = data.pinjaman.filter(p => p.minus);
    const lain = data.pinjaman.filter(p => !p.minus);
    minus.forEach((p, i) => { p.x = jarak / 2 + (i % kolomMinus) * jarak; p.y = Math.floor(i / kolomMinus) * jarak; });
    let diUjung = 0;
    lain.forEach(p => { p.x = p.cadangan >= UJUNG ? kananUjung - (diUjung++ % 4) * jarak : Math.max(x(p.cadangan), awal + jarak / 2); });
    const tertinggi = Math.max(tumpuk(lain, jarak), ...minus.map(p => p.y));

    const atas = 50;
    const dasar = atas + tertinggi + jarak + 26;           // letak sumbu, disisakan ruang untuk pegangan penggeser
    letak = { x, awal, dasar, atas, lebar, jarak };
    gambar.setAttribute('viewBox', `0 0 ${lebar} ${dasar + 58}`);
    gambar.style.height = `${dasar + 58}px`;
    gambar.replaceChildren();
    bidang = buat('rect', { class: 'ditinjau', x: 0, y: atas - 8, height: dasar - atas + 8 });
    garis = buat('line', { class: 'garis', y1: 0, y2: dasar });
    const label = (nama, jangkar) => {
      const teks = buat('text', { y: 14, 'text-anchor': jangkar });
      teks.append(buat('tspan', { class: 'tebal' }, nama), buat('tspan', { dy: 19 }));
      return teks;
    };
    labelKiri = label(kecil ? 'Ditinjau' : 'Ditinjau petugas', 'end');
    labelKanan = label('Langsung cair', 'start');
    gambar.append(bidang);
    titik = data.pinjaman.map(p => {
      const lingkaran = buat('circle', { cx: p.x.toFixed(1), cy: (dasar - 26 - jarak / 2 - p.y).toFixed(1), r: (jarak / 2 - (kecil ? 0.5 : 1)).toFixed(1), class: p.buruk ? 'buruk' : 'lancar' });
      gambar.append(lingkaran);
      return lingkaran;
    });
    gambar.append(buat('line', { class: 'sumbu', x1: awal, x2: lebar, y1: dasar, y2: dasar }), garis, labelKiri, labelKanan);
    (kecil ? [0, 1, 2, 3, 5, 10, 20] : [0, 1, 2, 3, 4, 5, 7, 10, 15, 20, 30]).forEach(t =>
      gambar.append(buat('text', { x: x(t).toFixed(1), y: dasar + 32, 'text-anchor': 'middle' }, t)));
    gambar.append(buat('text', { x: kananUjung - 1.5 * jarak, y: dasar + 32, 'text-anchor': 'middle' }, `${UJUNG}+`),
      buat('text', { x: lebar, y: dasar + 54, 'text-anchor': 'end' }, kecil ? 'Cadangan, dalam kali cicilan' : 'Cadangan saldo, dalam kali cicilan'),
      buat('text', { x: 0, y: dasar + 14 }, 'Pernah'), buat('text', { x: 0, y: dasar + 32 }, 'minus'));

    // Jalur penggeser ditaruh tepat di atas sumbu, sehingga pegangannya selalu berada di ujung bawah garis batas.
    penggeser.max = skala(TERJAUH);
    penggeser.style.left = `${x(0) - JEMPOL / 2}px`;
    penggeser.style.width = `${x(TERJAUH) - x(0) + JEMPOL}px`;
    penggeser.style.top = `${dasar - 22}px`;
    perbarui();
  }

  const hitung = b => {
    const ditinjau = data.pinjaman.filter(p => p.minus || p.cadangan < b);
    return { ditinjau: ditinjau.length, tertangkap: ditinjau.filter(p => p.buruk).length };
  };

  /** Dua label mengapit garis. Kalau garisnya terlalu dekat ke tepi, label digeser dan garisnya dipendekkan. */
  function aturLabel(x, bagianKiri, bagianKanan) {
    labelKiri.children[1].textContent = `${angka(100 * bagianKiri)}% bermasalah`;
    labelKanan.children[1].textContent = `${angka(100 * bagianKanan)}% bermasalah`;
    const [lebarKiri, lebarKanan] = [labelKiri, labelKanan].map(teks => Math.max(...[...teks.children].map(baris => baris.getComputedTextLength())));
    const kiri = Math.max(lebarKiri, Math.min(x - 10, letak.lebar - lebarKanan - 18));
    const kanan = Math.min(letak.lebar - lebarKanan, Math.max(x + 10, lebarKiri + 18));
    for (const baris of labelKiri.children) baris.setAttribute('x', kiri);
    for (const baris of labelKanan.children) baris.setAttribute('x', kanan);
    garis.setAttribute('y1', kiri > x - 10 || kanan < x + 10 ? letak.atas - 8 : 0);
  }

  function perbarui() {
    const semua = data.pinjaman.length;
    const buruk = data.pinjaman.filter(p => p.buruk).length;
    const { ditinjau, tertangkap } = hitung(batas);
    const x = letak.x(batas);
    bidang.setAttribute('width', x);
    garis.setAttribute('x1', x);
    garis.setAttribute('x2', x);
    aturLabel(x, tertangkap / ditinjau, (buruk - tertangkap) / (semua - ditinjau));
    penggeser.value = skala(batas);
    penggeser.setAttribute('aria-valuetext', kali(batas));
    cari('.batas output').textContent = kali(batas);
    isi('ditinjau', `${ditinjau} dari ${semua}`);
    isi('tertangkap', `${tertangkap} dari ${buruk}`);
    isi('tertahan', ditinjau - tertangkap);
    isi('acak', `Kalau ${ditinjau} pinjaman itu dipilih acak, hanya sekitar ${Math.round(ditinjau * buruk / semua)} yang bermasalah akan tertangkap.`);
  }

  function pilih(nilai) {
    batas = Math.min(TERJAUH, Math.max(0, Math.round(nilai * 4) / 4));     // kelipatan seperempat
    perbarui();
    clearTimeout(pilih.jeda);
    pilih.jeda = setTimeout(() => isi('ringkas', `Batas ${kali(batas)}: ${cari('[data-isi="ditinjau"]').textContent} ditinjau, ${cari('[data-isi="tertangkap"]').textContent} yang bermasalah tertangkap.`), 500);
  }
  penggeser.addEventListener('input', () => pilih(2 ** penggeser.value - 1));
  penggeser.addEventListener('keydown', e => {
    const langkah = { ArrowRight: 0.25, ArrowUp: 0.25, ArrowLeft: -0.25, ArrowDown: -0.25, PageUp: 1, PageDown: -1 }[e.key];
    if (langkah) { e.preventDefault(); pilih(batas + langkah); }
  });

  function sorot(urutan) {
    if (disorot !== undefined) titik[disorot].classList.remove('disorot');
    disorot = urutan;
    tip.hidden = urutan === undefined;
    if (urutan === undefined) return;
    const p = data.pinjaman[urutan];
    titik[urutan].classList.add('disorot');
    tip.children[0].textContent = p.buruk ? 'Bermasalah' : 'Lancar';
    tip.children[1].textContent = `Pinjaman ${angka(p.jumlah)} koruna, cicilan ${angka(p.cicilan)}. Saldo terendah ${angka(p.terendah).replace('-', '\u2212')}.`;
    const setengah = tip.offsetWidth / 2;
    tip.style.left = `${Math.min(Math.max(p.x, setengah), letak.lebar - setengah)}px`;
    tip.style.top = `${titik[urutan].getAttribute('cy')}px`;
  }
  gambar.addEventListener('pointermove', e => {
    const kotak = gambar.getBoundingClientRect();
    const [px, py] = [e.clientX - kotak.left, e.clientY - kotak.top];
    let terdekat, dekat = 14 ** 2;
    data?.pinjaman.forEach((p, i) => {
      const d = (p.x - px) ** 2 + (titik[i].getAttribute('cy') - py) ** 2;
      if (d < dekat) { dekat = d; terdekat = i; }
    });
    if (terdekat !== disorot) sorot(terdekat);
  });
  gambar.addEventListener('pointerleave', () => sorot(undefined));

  const baris = (tabel, sel, dipakai) => {
    const tr = document.createElement('tr');
    if (dipakai) tr.className = 'dipakai';
    sel.forEach((teks, i) => {
      const kotak = document.createElement(i ? 'td' : 'th');
      if (!i) kotak.scope = 'row';
      kotak.textContent = teks;
      tr.append(kotak);
    });
    cari(`${tabel} tbody`).append(tr);
    return tr;
  };

  function isiTabel() {
    [1, 1.5, 2, 2.5, 3, 4].forEach(b => {
      const { ditinjau, tertangkap } = hitung(b);
      baris('.semua-batas', [kali(b), ditinjau, tertangkap, ditinjau - tertangkap], b === 2);
    });
    data.sinyal.forEach(([nama, lama, baru], i) => {
      const batang = document.createElement('span');
      batang.className = 'batang';
      batang.style.width = `${(lama - 50) * 2}%`;
      baris('.sinyal', [nama, `${angka(lama, 1)}%`, `${angka(baru, 1)}%`], i === 0).firstChild.append(batang);
    });
    data.aturan.forEach(([nama, ...nilai], i) => baris('.aturan', [nama, ...nilai], i === data.aturan.length - 1));
    data.umur.forEach(([nama, buruk, tertangkap]) => {
      const kelompok = document.createElement('div');
      const judul = document.createElement('b');
      judul.textContent = `Rekening ${nama}: ${tertangkap} dari ${buruk} tertangkap`;
      const deret = document.createElement('div');
      deret.className = 'deret';
      deret.setAttribute('aria-hidden', 'true');
      for (let i = 0; i < buruk; i++) deret.append(Object.assign(document.createElement('i'), { className: i < tertangkap ? 'kena' : '' }));
      kelompok.append(judul, deret);
      cari('.umur').append(kelompok);
    });
  }

  fetch('data.json').then(jawaban => jawaban.json()).then(semua => {
    data = semua;
    data.pinjaman = data.pinjaman.map(([cadangan, minus, buruk, jumlah, cicilan, terendah], i) =>
      ({ cadangan, minus, buruk, jumlah, cicilan, terendah, acak: (i * 0.6180339887) % 1 }));
    isiTabel();
    gambarUlang();
    let lebar = gambar.clientWidth;
    new ResizeObserver(() => { if (gambar.clientWidth !== lebar) { lebar = gambar.clientWidth; sorot(undefined); gambarUlang(); } }).observe(gambar);
  }).catch(() => {
    cari('.kotak').textContent = location.protocol === 'file:'
      ? 'Browser melarang halaman yang dibuka langsung dari folder membaca file datanya. Jalankan "python -m http.server -d web" dari folder proyek, lalu buka http://localhost:8000.'
      : 'Data gagal dimuat. Coba muat ulang halaman ini.';
  });
})();
