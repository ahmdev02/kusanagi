<p align="center"><img src="docs/logo.png" width="220" alt="Logo Kusanagi"></p>

<h1 align="center">Kusanagi 草薙</h1>

Bar pencari efek untuk Adobe Premiere Pro di Mac. Tekan **Option+Space**, ketik nama efek, Enter. Langsung terpasang ke klip, tanpa buka tab Effects.

Isinya: efek, transisi, preset milikmu sendiri, custom efek ("jurus"), dan 22 perintah editing.

![Tampilan bar Kusanagi](docs/tampilan.png)

## Yang dibutuhkan

- Mac dengan macOS 14 atau lebih baru (Apple Silicon dan Intel). Belum mendukung Windows.
- Premiere Pro 2022 atau lebih baru. Diuji di versi 26.3.2.
- Aplikasi **Creative Cloud**, terbuka dan sudah login.
- **ZXP Installer** (gratis): https://aescripts.com/learn/zxp-installer/

## Cara install

1. Buka [halaman Releases](https://github.com/ahmdev02/kusanagi/releases/latest), lalu unduh file `Kusanagi-0.2.0.zxp`.
2. Tutup Premiere.
3. Buka **Creative Cloud** dan pastikan sudah login.
4. Buka **ZXP Installer**.
5. Seret file `.zxp` ke jendela ZXP Installer, atau pilih lewat **File → Open** (Cmd+O).
6. Tunggu sampai selesai, lalu buka Premiere.
7. Buka project, lalu tekan **Option+Space**. Kalau bar bertulisan K U S A N A G I muncul, berarti sudah terpasang.

### Kalau ada masalah

| Yang muncul | Solusinya |
|---|---|
| "No application compatible with Kusanagi" atau "The extension cannot be installed at the moment" | Buka Creative Cloud, login, lalu ulangi dari langkah 4 |
| macOS menahan aplikasi Kusanagi | Buka **System Settings → Privacy & Security**, klik **Open Anyway**, lalu buka ulang Premiere. Aplikasinya memang belum punya tanda tangan developer Apple |
| Option+Space membuka aplikasi lain | Ganti shortcut aplikasi itu, atau ganti hotkey Kusanagi (lihat bagian Setelan) |
| Bar tidak muncul sama sekali | Pastikan Premiere ada di depan, lalu tutup dan buka ulang Premiere |

## Cara pakai

### 1. Pasang efek

1. Klik satu klip atau lebih di timeline.
2. Tekan **Option+Space**.
3. Ketik nama efeknya, misalnya `gaussian blur`.
4. Tekan **Enter**.

Kalau tidak ada klip yang dipilih, efek masuk ke klip di bawah playhead.

Bisa juga pakai huruf depan saja: `z p` untuk Zoom Punch. Preset dari tab Effects dicari dengan cara yang sama.

### 2. Pasang transisi

Ketik nama transisinya. Tambahkan angka untuk durasi dalam frame, misalnya `cross dissolve 10`.

| Yang dipilih di timeline | Transisi masuk di |
|---|---|
| 2 klip atau lebih | semua potongan di antaranya |
| 1 klip, lalu Enter | awal klip |
| 1 klip, lalu Shift+Enter | akhir klip |
| tidak ada | potongan terdekat dari playhead |

### 3. Ubah nilai klip

| Ketik | Hasil |
|---|---|
| `scale 120` | scale jadi 120 |
| `scale +10` | scale ditambah 10 |
| `posisi 960 540` | pindah posisi |
| `rotasi 5` | putar 5 derajat |
| `opacity 50` | opacity 50% |
| `volume -6` | volume -6 dB |

### 4. Pindahkan playhead

| Ketik | Hasil |
|---|---|
| `+20` atau `-10` | maju 20 frame atau mundur 10 frame |
| `1:23:10` | ke menit 1, detik 23, frame 10 |

### 5. Perintah editing

- **Klip:** Penuhi Frame, Hapus Transisi, Hapus Semua Efek, Klip Mulai di Playhead, Klip Berakhir di Playhead, Potong Awal ke Playhead, Potong Akhir ke Playhead
- **Pilihan:** Pilih Klip Setelah Playhead, Pilih Klip Sebelum Playhead, Balik Pilihan
- **Track dan marker:** Solo Track, Tampilkan Semua Track, Marker di Playhead, Marker Sepanjang Klip
- **Sequence dan project:** Duplikat Sequence, Simpan Versi Baru, Ekspor Frame

### 6. Bikin custom efek sendiri (jurus)

1. Atur efek di satu klip sampai pas, termasuk keyframe-nya.
2. Pilih klip itu, lalu tekan **Option+Space**.
3. Ketik `simpan` lalu namanya, misalnya `simpan zoom gokil`, lalu Enter.
4. Sekarang `zoom gokil` bisa dicari dan dipasang ke klip lain.

Jurus bawaan: Zoom Punch, Zoom Pelan, Blur Masuk, Blur Keluar.

### 7. Pasang hotkey untuk satu perintah

1. Cari efek, jurus, atau perintahnya di bar.
2. Tekan **panah kanan**, lalu pilih **Pasang hotkey**.
3. Tekan kombinasi tombolnya. Harus memakai Control, Option, atau Command.

### Tombol di bar

| Tombol | Fungsi |
|---|---|
| Enter | pasang |
| Shift+Enter | pasang transisi di akhir klip |
| Panah atas / bawah | pindah pilihan. Panah bawah di bar kosong menampilkan yang sering dipakai |
| Panah kanan / kiri | buka / tutup pilihan lain |
| Esc | tutup |

## Setelan

Filenya ada di `~/Library/Application Support/Kusanagi/`.

- `setelan.json`: untuk mengganti hotkey bar, isi misalnya `{"hotkey": "control+option+space"}`, lalu buka ulang Premiere.
- `jurus.json`: daftar jurus.

## Batasan

- Preset Lumetri: slider ikut, tetapi LUT, kurva, dan color wheel tidak.
- Kelengkungan keyframe dari preset bisa sedikit berbeda.
- Preset dengan banyak efek bisa makan beberapa detik.
- Satu jurus mungkin butuh beberapa kali Cmd+Z untuk dibatalkan.

Coba dulu di duplikat sequence sebelum dipakai di project penting.

## Rakit sendiri

`./build.sh` merakit aplikasi bar (perlu Xcode Command Line Tools). `ZXPSIGN=/path/ke/ZXPSignCmd ./pack.sh` membuat file `.zxp`.
