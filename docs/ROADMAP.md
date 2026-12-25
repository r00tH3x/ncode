# Roadmap & Rencana Monetisasi

Dokumen ini bukan janji pendapatan — ini peta jalan supaya fitur, lisensi, dan
Play Store tidak saling bertabrakan. Harga di bawah hanya kisaran pasar, bukan
patokan wajib.

---

## 1. Status sekarang (v1.48.0)

Sudah jalan di source:

- **Maksimalkan fitur yang ada (v1.48.0)**: **SQLite Studio** kini bisa
  menyimpan hasil query ke file CSV/JSON/SQL di folder database (nama unik
  `<db>-hasil.<ext>` + nomor kalau sudah ada) dan menyimpan **riwayat query**
  per database (ketuk untuk memakai lagi, bisa dihapus). **Preview server**
  dan **Dev Server** mendukung `HEAD` + `Range` untuk file statis/media
  (206/416, `Accept-Ranges: bytes`, streaming per potongan sehingga video/audio
  bisa di-seek tanpa memuat seluruh file ke memori); Preview juga menolak
  symlink yang keluar dari folder proyek.

- **Template CRUD SQLite WASM + profil Dev Server otomatis (v1.47.0)**:
  template **Web CRUD Node.js + SQLite** membuat server `node:http` tanpa
  dependensi, REST API `/api/catatan`, UI CRUD responsif, `database/schema.sql`,
  dan database `database/catatan.db` yang benar-benar dibaca/ditulis lewat
  SQLite WASM (`sql.js`, lisensi MIT, dibundel di `vendor/`) — tanpa
  `npm install` dan tanpa addon native. Setelah folder template dibuat, Ncode
  menambahkan profil Dev Server Node.js (entry `server.js`, root folder
  template) dan mengaktifkannya. Karena `sql.js` memuat database ke memori,
  SQLite Studio dipakai saat Dev Server berhenti agar perubahan tidak saling
  menimpa. Template ini pertama kali hadir di v1.46.7 dengan penyimpanan JSON.

- **FTP / FTPS / WebDAV client (v1.46.6)**: klien murni Dart tanpa dependensi
  baru untuk FTP (PASV/EPSV, MLSD + fallback LIST, RETR/STOR/MKD/RMD/DELE/
  RNFR/RNTO), FTPS (AUTH TLS eksplisit + proteksi data TLS), WebDAV, dan
  WebDAV HTTPS (PROPFIND/GET/PUT/MKCOL/MOVE/DELETE, Basic auth, opsi
  self-signed). Profil disimpan di preferensi privat aplikasi dengan opsi
  ingat kata sandi; browser remote mendukung jelajah, buat folder, unggah,
  unduh ke proyek dengan nama unik, ganti nama, dan hapus. Batas aman 32 MB
  per file dan 8 MB listing; koneksi hanya dibuka saat pengguna membuka profil
  dan ditutup saat layar ditutup. Tanpa transfer latar belakang.

- **WebSocket proxy (v1.46.5)**: aturan reverse proxy Dev Server kini ikut
  meneruskan upgrade WebSocket dua arah ke target (http→ws, https→wss),
  termasuk query, subprotocol, cookie, dan header non-hop-by-hop, dengan
  `X-Forwarded-For`/`Proto`/`Host`; Basic auth tetap berlaku, koneksi ditutup
  saat server dihentikan, dan log mencatat status `101` serta target `ws`.
  Tanpa aturan proxy yang cocok, upgrade ditolak `404`.

- **Perbaikan v1.46.4**: stop lalu start ulang Node.js kini bersih. Proses
  `:node` selalu dimatikan dan dibuat baru (tidak memanggil `node::Start`
  ulang di proses yang pernah dipakai), start baru menunggu proses lama
  selesai, intent start diulang otomatis bila `:node` belum hidup, status
  `starting` tidak salah memakai PID lama, dan UI tetap memantau pemulihan
  otomatis bila layanan terlambat hidup.

- **Perbaikan v1.46.3**: status layanan `:node` kini sinkron lintas proses
  (file lock + tulis atomik) sehingga status tidak macet di `starting`;
  permintaan start ganda saat Node sudah berjalan mempertahankan status
  `running`; deteksi proses `:node` lewat `ActivityManager` memulihkan status
  bila file sempat tertimpa dan tidak bergantung penuh pada `/proc`; batas
  waktu start diperpanjang ke 20 detik dengan petunjuk optimasi baterai.
  Pesan error layanan tidak merespons kini menyarankan mengizinkan Ncode
  berjalan di latar belakang.

- **Perbaikan v1.46.2**: stdout/stderr Node.js ditulis langsung ke file log
  (`O_APPEND`) sehingga pesan error terakhir tidak hilang saat Node keluar atau
  crash; handler sinyal native mencatat `Node.js crash: sinyal ...` beserta
  alamat/errno, `atexit` dan kode keluar `node::Start` ikut dicatat; layanan
  tidak membunuh proses `:node` setelah Node selesai normal. Ditambah **Mode
  kompatibilitas (tanpa JIT)** (`--jitless`) dan template **Server HTTP
  Node.js** berbasis `node:http` tanpa dependensi Express/npm. Pesan UI
  menampilkan detail crash atau modul yang tidak ditemukan.

- **Perbaikan v1.46.1**: argumen `argv` runtime Node.js disusun dalam satu blok
  memori kontigu sesuai syarat libuv/nodejs-mobile sehingga `node::Start` tidak
  crash dan proses `:node` tidak ditandai "process is bad"; kegagalan
  `startForeground`/pemuatan library ditangkap tanpa mematikan proses; tahap
  start dicatat ke log Node untuk diagnosis.

- **Node.js tertanam (v1.46)**: profil Dev Server bisa memilih runtime
  **Node.js Mobile 18.20.4** (fork Stremio, ELF 16 KB) tanpa Termux. Entry
  `.js`/`.cjs`/`.mjs` dijalankan dengan cwd folder kerja dan env `PORT`,
  `HOST`, `NODE_ENV=development`, `NCODE=1`; proses berjalan di proses Android
  `:node` terpisah, log stdout/stderr tampil di tab **Log**, dan foreground
  service menyediakan tombol **Hentikan**. Batas: tanpa `npm install` di HP,
  `child_process`/`cluster`/ICU/`intl`/debugger/addon native tidak didukung.
  PHP/Python/MySQL tetap lewat reverse proxy ke PC.

- **Perbaikan v1.45.1**: `SafFolderService` didaftarkan di `MultiProvider`
  aplikasi sehingga membuka layar Proyek/folder eksternal tidak lagi blank
  putih karena provider tidak ditemukan.

- **Folder eksternal via SAF**: pemilih folder sistem
  (`ACTION_OPEN_DOCUMENT_TREE`) dengan izin persisten, daftar folder
  tersimpan, penjelajah folder lewat content URI (`DocumentsContract`) untuk
  baca/tulis/buat/hapus file, salinan kerja lokal yang disinkronkan balik saat
  disimpan, dan opsi **Salin ke proyek aktif**. Tanpa izin storage luas;
  Terminal, Git, Dev Server, dan ekstrak ZIP tetap memakai proyek internal.

- **Cari referensi & rename simbol**: `findSymbolReferences` dan
  `buildRenamePlan` murni Dart di atas `ProjectIndex` — referensi identifier
  script (komentar/string diabaikan, batas kata utuh, override tab terbuka)
  serta selector CSS `.kelas`/`#id` dan atribut HTML/JSX/`<style>`; lembar
  **Referensi** dikelompokkan per file dengan lencana deklarasi dan lompat ke
  lokasi; **Ganti nama simbol** (`F2`/menu) dengan validasi nama, ringkasan
  file/kemunculan, rollback kegagalan tulis, pembaruan tab terbuka + indeks,
  dan snapshot **Riwayat file** sebelum perubahan.

- **Polish Plugin API**: plugin bawaan **Alat API Ncode**
  (`ncode.perintah.api`) dengan 4 perintah contoh (editor, `ui.confirm`,
  daftar file, isi README) dan dialog persetujuan izin saat perintah plugin
  berizin pertama kali dijalankan; persetujuan disimpan per plugin + rangkaian
  izin dan direset saat plugin diperbarui/dihapus.

- **Plugin API host v1**: plugin boleh meminta izin di `plugin.json`
  (`editor:write`, `ui:notify`, `workspace:read`, `clipboard:write`) untuk
  memakai `editor.*` (insert/replaceSelection/deleteSelection/setSelection/
  selectAll/lineAt), `ui.notify`/`ui.confirm` (dua tahap dengan dialog),
  `workspace.listFiles`/`readText` baca-saja file proyek (tanpa symlink/biner,
  maks. 128 KB per file, 24 panggilan), dan `clipboard.write`. Izin ditampilkan
  di detail plugin dan divalidasi saat impor; tanpa izin, API menolak dengan
  pesan jelas. Tetap tanpa jaringan/proses/file di luar proyek.

- **autocomplete semantik offline**: indeks simbol proyek untuk JS/TS/JSX/TSX,
  HTML, CSS/SCSS tanpa server atau type checker; saran lintas file dengan
  detail path/baris, pelengkapan path import relatif (ekstensi TS dilepas),
  member `obj.`/`this.` dari class/tipe/import/kamus bawaan, selector CSS dan
  atribut `class`/`className`/`id` HTML/JSX, **Ke definisi** lewat toolbar,
  menu `⋮`, atau `F12`, serta tab stop snippet (`$1`, `${1:nama}`, `$0`)
  dengan bilah navigasi dan tombol Tab di baris tombol cepat. Indeks dipindai
  dengan batas jumlah file/ukuran dan diperbarui bertahap saat file disimpan,
- **pindah/salin item & buat di folder mana pun**: dialog **File baru** /
  **Folder baru** punya pilihan **Folder tujuan**, tombol **⋮** di tiap baris
  membuka **Pindah ke…** / **Salin ke…** untuk file maupun folder (rekursif
  untuk folder, akhiran unik `(1)` saat salinan bentrok, tolak timpa saat
  pindah, tolak tujuan di luar proyek/di dalam folder sendiri, tab editor
  ikut pindah path, folder sistem tidak ikut disalin),
- **Dev Server LAN jelas**: CORS tidak lagi disalahpahami sebagai akses LAN;
  kartu status menjelaskan bind lokal vs LAN, menampilkan URL IP LAN saat
  bind `0.0.0.0`, dan tombol **Buka ke jaringan lokal** langsung mengubah
  bind + mulai ulang setelah konfirmasi,
- **penampil gambar** (PNG/JPEG/GIF/WebP/BMP/ICO/AVIF + SVG) dengan zoom,
  info format/dimensi/ukuran, muat ulang, bagikan, dan batas ukuran aman
  (raster 32 MB, SVG 4 MB); SVG tetap bisa dibuka sebagai teks dari penampil,
- **penampil file biner heksadesimal** hanya-baca: halaman 4 KB, 8 byte/baris
  di layar sempit atau 16 di layar lebar, lompat ke offset desimal/heks,
  salin halaman, bagikan, deteksi format dari header, dan buka sebagai teks,

- editor multi-tab + auto-save + undo/redo, urutan tab bisa diseret, dan
  kursor/scroll tiap tab dipulihkan,
- autocomplete offline + snippet bawaan + **snippet buatan pengguna**,
- **Emmet-lite** (`!`, `div.container`, `ul>li*3`, `input:text`, dll),
- **find & replace** dalam file (case-sensitive + regex, ganti satu/semua),
- **quick open** cari nama file dengan fuzzy matching,
- **pencarian teks seluruh proyek** (case-sensitive + regex, hasil per file),
- **template proyek** (HTML, landing page, Markdown, Python, Server HTTP
  Node.js, Web CRUD Node.js + SQLite, Flutter),
- **riwayat file lokal** (snapshot otomatis + pemulihan + diff),
- **impor file / folder / ZIP** dan **ekspor ZIP** + dialog berbagi,
- **preview Markdown** yang dirender,
- **nomor baris** (bisa dimatikan) + baris tombol cepat saat keyboard terbuka,
- syntax highlight 24 bahasa (termasuk JSX & TSX),
- pohon proyek (buat di folder mana pun / ganti nama / pindah / salin / hapus)
  di beranda dan panel editor,
- live preview HTML/CSS/JS/JSON lokal dengan auto-reload,
- **split preview** editor ↔ preview (samping di layar lebar, bawah di HP),
- **formatter lokal** HTML/CSS/SCSS/JSON/JS/TS/JSX/TSX (aman untuk string,
  `<pre>`, tag, dan ekspresi JSX; bisa di-undo),
- **rapikan seluruh proyek** dengan konfirmasi, simpan otomatis, reload tab,
  dan ringkasan file berubah/gagal/dilewati,
- **outline dokumen** dengan lompat ke simbol, termasuk komponen JSX/TSX,
- **dukungan JSX/TSX** — highlight tag/atribut/ekspresi, autocomplete
  tag/atribut/komponen/hook, dan outline komponen,
- **terminal lokal** — shell Android di folder proyek dengan `cd`, pipe,
  redirect, riwayat perintah persisten per proyek, pelengkapan path/perintah
  via `Tab`, warna ANSI, stop, dan `open <file>`; tanpa PTY dan tanpa binary
  tambahan,
- **pintasan keyboard fisik** — editor (`Ctrl+S`, undo/redo, cari/ganti + fokus
  otomatis, `F3`/`Shift+F3`, `Esc`, quick open, cari proyek, lompat baris,
  duplikat/hapus/pindah/sisip baris, komentar, format, pindah/tutup tab,
  ukuran font, word wrap) dan terminal (`Tab`, panah riwayat, `Ctrl+C/L/U`),
  lengkap dengan dialog daftar pintasan,
- **bilah status editor** — baris/kolom kursor, karakter terpilih, total
  baris, dan bahasa aktif; baris tombol cepat juga punya panah atas/bawah,
- **plugin deklaratif + sandbox script** — katalog plugin resmi bawaan Ncode
  yang bisa dipasang/uninstal kembali ke daftar tersedia, plus impor ZIP
  `plugin.json` sendiri untuk menambah tema, snippet, template proyek, dan
  perintah **Ncode Script** (`.ncs`) yang berjalan di sandbox dengan API host
  berizin (`editor`, `ui`, `workspace` baca-saja, `clipboard`), persetujuan
  izin saat perintah berizin pertama kali dijalankan, tanpa akses
  jaringan/proses/file di luar proyek; plugin bisa
  diaktifkan/nonaktifkan/dihapus,
- tema editor dan preferensi, plus **pencarian pengaturan** yang menyaring
  semua bagian/item,
- **ikon launcher adaptif + splash screen** dan kartu Tentang berlogo,
- **penampil file besar** (hanya-baca per halaman + pencarian) dan editor
  *mode ringan* otomatis untuk file kode berat (bukan hanya 1–5 MB),
- **penampil gambar & biner heksadesimal** — zoom gambar/SVG, paged hex
  4 KB dengan lompat offset, salin halaman, berbagi, dan deteksi format,
- **impor folder via SAF** — isi folder dan subfolder ikut tersalin, tanpa
  izin "semua file",
- **terakhir dibuka** (20 file terakhir, dengan waktu relatif) dan
  **pemulihan tab** otomatis saat aplikasi dibuka kembali,
- **lompat ke baris** dari menu ⋮ dan ubah **ukuran font editor** lewat
  slider di Pengaturan,
- **ganti teks di file raksasa** dari penampil halaman: pencarian dan
  penggantian dilakukan per potongan tanpa memuat seluruh file, hasil ditulis
  ke file sementara lalu ditukar dengan aman,
- **antarmuka dua bahasa (Indonesia / English)** — pilihan *Ikuti sistem*,
  *Bahasa Indonesia*, atau *English* di Pengaturan, tersimpan permanen, dan
  dipakai juga untuk waktu relatif,
- **duplikat baris & komentar baris** dari menu editor (sintaks `//`, `#`,
  `--`, `<!-- -->`; bisa di-undo),
- **ganti teks di seluruh proyek** — semua kemunculan di file hasil pencarian
  diganti sekaligus (literal atau regex dengan grup `$1`, case-sensitive
  opsional), tab terbuka dimuat ulang, dan setiap file ditulis lewat file
  sementara yang aman,
- **edit halaman di penampil file besar** — halaman aktif bisa diedit di layar
  penuh; hanya rentang byte halaman itu yang diganti, sisa file disalin apa
  adanya, dan penulisan memakai file sementara,
- **ekspor ZIP di latar** — kompresi berjalan di isolate terpisah dengan
  progres per file/ukuran dan tombol batal; UI tetap responsif, dan file
  setengah jadi dibersihkan saat gagal atau dibatalkan,
- **workbench HTTP (.http) bergaya Postman** — composer method/URL dengan tab
  Params/Headers/Body/Auth, kelola request (tambah, duplikat, ganti nama,
  hapus), simpan balik ke file dengan komentar & `{{variabel}}` tetap utuh,
  konfirmasi perubahan belum tersimpan, Auth Bearer/Basic (variabel
  diselesaikan saat kirim), environment selector/chip, panel respons
  Pretty/Raw/Headers/Request + salin body, riwayat persisten (50 entri, body
  64 KB, rahasia & Authorization disamarkan), dan batas body respons 1 MB,
- **environment HTTP** — dev/staging/prod dengan base URL dan variabel
  sendiri, dipilih dari layar request dan menimpa variabel file; variabel
  rahasia disamarkan di UI dan riwayat, tidak masuk file proyek, dan disimpan
  di preferensi privat aplikasi,
- **dynamic dev server** — serve file statis dengan MIME lengkap, redirect
  folder, fallback SPA untuk React/Vue, CORS + preflight `OPTIONS`, Basic
  auth, reverse proxy per prefix terpanjang (method/path/query/header/body
  diteruskan, `X-Forwarded-*` ditambahkan), HTTPS lokal dengan sertifikat PEM
  pengguna, dan log request real-time (status, durasi, ukuran, remote,
  user-agent, target proxy). Profil server disimpan per proyek (tambah,
  duplikat, ganti nama, hapus), default bind `127.0.0.1`, akses LAN wajib
  dikonfirmasi, dan foreground service Android menjaga server tetap hidup
  dengan tombol Hentikan di notifikasi. File/folder tersembunyi, traversal,
  dan symlink keluar proyek ditolak,
- **multi-proyek** — beberapa proyek dalam satu aplikasi dengan pemilih
  proyek, folder terpisah, dan daftar tab per proyek; proyek bawaan tetap
  memakai folder lama agar aman saat pembaruan,
- **proyek dari folder** — memilih folder lewat SAF lalu menyalin isinya
  menjadi proyek baru dengan dialog progres; folder sumber tidak diubah dan
  sisa impor yang terputus dibersihkan saat aplikasi dibuka lagi,
- **duplikat proyek** — menyalin seluruh proyek ke proyek baru tanpa
  `.git`/`node_modules`/`build`, berguna untuk eksperimen atau cadangan cepat,
- **Git lokal + remote HTTPS/SSH** — inisialisasi repositori, staging per
  file, commit hanya yang di-stage, branch lokal, amend, undo commit, riwayat,
  diff, restore proyek, dan identitas author. **Clone, fetch, pull
  (fast-forward atau merge tiga arah), dan push** lewat smart HTTP v0
  (`git-upload-pack`/`git-receive-pack`) dengan token Basic opsional, atau
  lewat SSH (`ssh://user@host/path` dan `git@host:path`) memakai profil SSH
  yang sudah ada beserta verifikasi fingerprint host-nya. **Clone dangkal
  (depth 1)** didukung lewat `.git/shallow`, traversal berhenti di batas
  dangkal, dan tombol **Ambil riwayat penuh** (deepen/unshallow) melengkapi
  riwayat lagi. **Git LFS penuh** (`filter=lfs` di `.gitattributes` akar/
  subfolder, termasuk negasi dan pola glob) melakukan clean/smudge saat stage,
  status, diff, checkout, discard, dan restore; objek tersimpan di
  `.git/lfs/objects`; clone/pull mengunduh objek lewat batch API HTTP(S)
  dengan verifikasi ukuran + SHA-256 (fallback pointer + peringatan bila
  gagal, bisa diunduh ulang lewat tombol **Unduh isi LFS** di editor);
  push/pushTag mengunggah objek LFS riwayat baru sebelum pack; konflik merge
  file LFS ditandai manual; header sensitif dibuang saat redirect lintas host.
  Token dan ID profil
  SSH disimpan per host di preferensi privat aplikasi, tidak pernah ditulis ke
  `.git/config` atau file proyek. Branch remote bisa diambil menjadi branch
  lokal dari lembar Branch. Tag lokal (ringan/beranotasi) bisa dibuat,
  dilihat, dihapus, dan di-push dari lembar Branch atau detail commit; fetch
  dan clone otomatis mengambil tag baru dari remote tanpa menimpa tag lokal.
  Branch lain bisa digabung ke branch aktif; merge tanpa konflik membuat commit
  dua parent, konflik ditulis dengan penanda `<<<<<<<`/`=======`/`>>>>>>>`
  untuk diselesaikan lalu di-commit atau dibatalkan. Inti Git ditulis murni di
  Dart (objek lepas + index v2) supaya operasi lokal tetap offline tanpa
  binary Git; aturan `.gitignore`/`.git/info/exclude`, symlink, mode
  executable, checkout file↔folder, proteksi collision, dan pembacaan pack
  lokal (`git gc`) sudah didukung, sementara pack ber-delta
  (`OFS_DELTA`/`REF_DELTA` + thin pack) dibaca saat fetch/clone.
- **SQLite Studio** — pindai/buat/impor database, jelajah tabel & view,
  query multi-perintah di isolate, edit baris, inspeksi skema, salin CSV,
  ekspor hasil query ke file CSV/JSON/SQL, dan riwayat query per database,
- **SSH/SFTP client** — profil server dengan kata sandi atau kunci privat,
  verifikasi fingerprint host, terminal ANSI interaktif (tombol Ctrl/Tab/Esc/
  panah), browser SFTP untuk unduh/unggah/buat folder/ganti nama/hapus
  (maksimal 64 MB per transfer), dan **edit file remote langsung** sampai
  2 MB dengan auto-upload ke server saat disimpan. Sebelum menimpa, cap waktu
  dan ukuran file server dibandingkan dengan patokan terakhir; kalau file
  server berubah, unggahan otomatis ditahan dan pengguna bisa memilih **Timpa
  versi server** atau **Muat ulang dari server**,
- **signing key development tetap** — CI dan build lokal memakai
  `android_src/ncode-dev.p12` sehingga update APK antar build punya signature
  sama. Workflow juga siap memakai keystore produksi dari GitHub Secrets bila
  `NC_KEYSTORE_BASE64` diisi.
- **polish Dev Server** — browser dalam aplikasi punya kolom URL untuk
  navigasi path apa pun, dan server yang sedang berjalan bisa dimulai ulang
  dari kartu status tanpa harus berhenti dulu.

Belum ada: keystore Play Store, kebijakan privasi, in-app purchase, telemetri,
pemilih folder eksternal, SSH agent, Git LFS lock/prune, dan runtime PHP.

---

## 2. Nama & merek

- Nama tampilan: **Ncode**. Payung merek: **Nusacode**.
- applicationId: `com.nusacode.ncode` (dibuat oleh `tool/bootstrap.sh` / CI).
- Sebelum rilis publik, cek apakah nama **Ncode** sudah dipakai produk lain di
  Play Store dan daftar merek. Kalau bentrok, ganti sebelum listing pertama.
- Catatan riset (Des 2026): **HexCode** sudah dipakai agen coding AI
  (`hexcode.sh`), **NusaCode** sudah dipakai coding agent CLI open source, dan
  **NCode** dipakai editor kode AI di GitHub. Jadi rebranding ke HexCode tidak
  otomatis lebih aman; nama yang benar-benar unik masih perlu dicari atau
  dipertahankan **Ncode** sampai listing Play Store.

Kalau mau rebranding lagi:

1. edit `lib/core/app_info.dart` (`kAppName`, `kAppTagline`),
2. ganti label Android di `tool/bootstrap.sh` dan
   `.github/workflows/build-apk.yml`,
3. ganti `--project-name` / `--org` kalau applicationId ikut berubah,
4. ganti nama repo/artifact.

---

## 3. Model bisnis yang realistis

Prinsip: **fitur inti gratis** supaya ulasan/traction bagus, ambil uang di
fitur yang butuh biaya server atau dipakai "power user". Jangan memagari
find & replace, Emmet, atau quick open — itu fitur dasar yang dicari pengguna.

### Gratis (selamanya)
- editor, autocomplete, Emmet, find & replace, quick open
- **pencarian seluruh proyek**, template proyek, snippet manager
- **riwayat file lokal**, impor file/ZIP, ekspor ZIP + share
- live preview + console + preview Markdown
- pohon proyek + CRUD file
- 1 workspace lokal
- 4–5 tema editor

### Pro (sekali bayar)
Kisaran **Rp 39.000–59.000** (promo launch Rp 29.000):
- semua tema + tema kustom
- multi-workspace + impor folder SAF native
- **ganti massal di seluruh proyek** (bukan cuma cari)
- Git lanjutan (stash, alur PR, Git LFS lock/prune, grafik riwayat)
- plugin deklaratif (tema/snippet/template)

### Pro+ / Langganan (fitur server)
Kisaran **Rp 19.000–29.000/bulan**:
- AI completion & chat (biaya API ditanggung kamu)
- sinkronisasi workspace (opsional, butuh backend)
- Git cloud integration dengan kuota
- prioritas dukungan

Alternatif: **BYO API key** (gratis, user bawa key sendiri) untuk menghindari
biaya server; langganan hanya untuk yang malas setting.

### Yang sebaiknya TIDAK dijual
- menyimpan file / membuka file (bikin marah + melanggar ekspektasi),
- menghapus iklan yang tidak ada,
- "unlock" yang cuma ganti warna tombol.

---

## 4. Roadmap fitur

### v1.1 — Produktivitas (inti selesai)
- [x] Find & replace dalam file (case, regex, replace all)
- [x] Pencarian nama file (quick open, fuzzy)
- [x] Emmet-lite (`!`, `div.container`, `ul>li*3`)
- [x] Nomor baris + toggle di Pengaturan
- [x] Toolbar simbol cepat di atas keyboard (`< > { } ( ) ; " ' = /` + panah)
- [x] Pencarian teks seluruh proyek (grep, regex, hasil per file)
- [ ] Reorder tab (drag) + tutup tab lain
- [ ] Recent files
- [ ] Go to line
- [x] Ikon aplikasi kustom + splash

### v1.2 — Proyek (inti selesai)
- [x] Template proyek + "New from template"
- [x] Ekspor ZIP + dialog berbagi
- [x] Impor file / folder / ZIP (folder via SAF di Android 11+)
- [x] Snippet manager (snippet buatan pengguna)
- [x] Riwayat file lokal (snapshot + pemulihan + diff)
- [x] Preview Markdown
- [x] Multi-workspace internal (proyek terpisah + tab per proyek)
- [ ] Pemilih folder proyek sendiri lewat SAF
- [ ] Deteksi `.gitignore` saat menampilkan pohon
- [ ] Pengaturan per-proyek (indentasi, tab size)

### v1.3 — Preview & editor (inti selesai)
- [x] Split view editor ↔ preview (samping di tablet, bawah di HP)
- [x] Cari simbol dokumen (outline)
- [x] Format dokumen sederhana (HTML/CSS/SCSS/JSON/JS/TS)
- [x] Panel console terpisah untuk JS (filter log/error)
- [x] Preview responsif (pilih lebar viewport 360/768/penuh)
- [x] Diff sederhana di riwayat file (Myers + pelipatan konteks)

### v1.4 — File besar & impor folder (selesai)
- [x] Penampil file besar (halaman, pencarian, salin/bagikan)
- [x] Mode ringan editor untuk file 1–5 MB
- [x] Impor folder via SAF (`SafImportBridge.kt`)
- [x] Batas ukuran terpusat di `lib/core/large_file.dart`

### v1.5 — Kenyamanan editor (selesai)
- [x] Riwayat "Terakhir dibuka" + bottom sheet berisi 20 file terakhir
- [x] Pemulihan tab + tab aktif saat aplikasi dibuka kembali
- [x] Kartu "Lanjutkan sesi" di beranda
- [x] "Lompat ke baris" dengan validasi nomor baris
- [x] Perbesar/perkecil font editor dari menu editor
- [x] Logika baris/offset dan riwayat file diuji unit test

### v1.6 — Edit file raksasa (sebagian selesai)
- [x] Ganti teks di file besar tanpa memuat seluruh file (streaming ke file
      sementara, lalu tukar nama dengan aman)
- [ ] Edit satu halaman penampil (opsional, dengan peringatan)
- [ ] Cari & ganti di seluruh proyek (bukan hanya cari)

### v1.18 — Git remote (selesai)
- [x] Status, diff, stage, commit, branch lokal, amend, undo, restore
- [x] Clone/fetch/pull fast-forward/push via HTTPS + token
- [x] Tracking ref `refs/remotes/origin/*` dan symref `origin/HEAD`
- [x] Pack decoder dengan delta (`OFS_DELTA`/`REF_DELTA`) dan thin pack
- [x] Konflik/merge: minimal tampilkan penanda dan selesaikan manual (v1.28)
- [x] Tag local UI (lightweight & annotated, create/delete, tampil di riwayat)
- [x] Tag remote sync (fetch mengambil tag baru; push per tag dari UI)

Catatan: tidak memakai shell `git` (Android tidak menyediakannya). Protokol
smart HTTP v0 dan packfile diimplementasikan langsung di Dart; operasi lokal
memakai objek lepas + index v2. Pull memakai fast-forward bila memungkinkan;
kalau divergen, perubahan digabung dengan merge tiga arah dan konflik
diselesaikan manual (v1.28).

### v1.19 — Workbench HTTP & Git lebih andal (selesai)
- [x] Composer HTTP bergaya Postman (method/URL, Params/Headers/Body/Auth,
      tambah/duplikat/ganti nama/hapus request, simpan balik ke `.http`,
      konfirmasi perubahan belum tersimpan)
- [x] Auth Bearer/Basic dengan resolusi variabel saat kirim, environment
      selector/chip, serta panel respons Pretty/Raw/Headers/Request
- [x] Riwayat request persisten (maksimal 50 entri, body 64 KB) dengan
      penyamaran nilai rahasia environment dan header Authorization
- [x] Editor `.http` disinkronkan: buka composer menyimpan dokumen dulu, dan
      kembali dari composer memuat ulang file dari disk
- [x] Git: dukungan `.gitignore`/`.git/info/exclude` (negasi, folder, glob),
      symlink/mode executable, checkout file↔folder, proteksi file
      untracked/ignored, checksum/index v2, dan pack lokal hasil `git gc`
- [x] Git: daftar branch remote + ambil branch remote menjadi branch lokal,
      pesan exception Git diterjemahkan (ID/EN)
- [x] Test baru untuk `git_ignore`, `git_repository`, `http_document`,
      `http_history`, dan exception ber-placeholder
- [x] UI tag lokal (ringan/beranotasi)
- [x] Sinkronisasi tag remote (fetch + push per tag)
- [x] Konflik/merge (selesai di v1.28)

### v1.20 — Dynamic Dev Server (selesai)
- [x] Serve file statis + MIME, HEAD, redirect folder, dan proteksi
      file/folder tersembunyi, traversal, serta symlink keluar proyek
- [x] `Range` request (206/416, `Accept-Ranges`, streaming) untuk file
      statis/media di Dev Server dan Preview server (v1.48.0)
- [x] Fallback SPA (`index.html`) hanya untuk navigasi HTML tanpa ekstensi
- [x] CORS + preflight `OPTIONS`, Basic auth, dan validasi konfigurasi yang
      bisa diterjemahkan
- [x] Reverse proxy prefix terpanjang dengan streaming request/response,
      `X-Forwarded-For`/`Proto`/`Host`, dan opsi buang prefix
- [x] HTTPS lokal opsional lewat sertifikat + private key PEM pengguna
- [x] Log request real-time (maks. 200) dengan detail, salin log, dan salin URL
- [x] Profil server per proyek (tambah, duplikat, ganti nama, hapus) dan
      konfirmasi perubahan belum tersimpan
- [x] Foreground service Android + notifikasi dengan tombol Hentikan dan
      fallback aman bila channel native tidak tersedia
- [x] Layar Dev server (tab Server/Log), pratinjau WebView, dan entri menu
      beranda + Pengaturan
- [x] Test murni untuk codec profil, static/SPA, traversal, CORS, auth,
      proxy, log, dan error konfigurasi
- [x] **SQLite Studio** — pindai `.db`/`.sqlite`/`.sqlite3`, buat/impor/hapus
      database, jelajah tabel & view dengan paginasi, query banyak perintah,
      edit/tambah/hapus baris, grid hasil + salin CSV, dan inspeksi skema
- [x] Inisialisasi Git langsung tanpa isolate + bagian opsional yang gagal
      tidak membatalkan seluruh layar
- [x] Deteksi file kode berat (baris banyak/baris raksasa) untuk mode editor
      ringan dan penampil halaman
- [x] WebSocket proxy dua arah untuk aturan reverse proxy (v1.46.5)
- [x] FTP/FTPS/WebDAV client dengan browser remote dan transfer manual
      (v1.46.6)
- [x] Template Web CRUD Node.js + SQLite dengan profil Dev Server otomatis
      dan database contoh untuk SQLite Studio (v1.46.7)
- [x] Upgrade template CRUD ke SQLite WASM (`sql.js`): baca/tulis langsung
      `database/catatan.db` tanpa addon native, aset di-gzip di source
      template (v1.47.0)
- [x] Ekspor hasil query SQLite ke file CSV/JSON/SQL dan riwayat query per
      database (v1.48.0)
- [x] `Range` + `HEAD` + streaming file statis di Preview server dan
      Dev Server, plus proteksi symlink Preview (v1.48.0)
- [ ] PHP/MySQL/SSH server (ditunda; fokus maksimalkan fitur yang ada)

### v1.23 — Edit file remote langsung (selesai)
- [x] Buka file teks SFTP di editor tanpa unduh manual; salinan cermin disimpan
      di folder cache aplikasi, bukan di folder proyek
- [x] Auto-upload ke server setiap file disimpan, dengan penggabungan unggahan
      agar hanya isi terbaru yang dikirim
- [x] Koneksi SSH/SFTP tetap hidup saat layar sesi ditutup dan dipakai ulang
      oleh editor maupun sesi berikutnya (tanpa autentikasi ulang)
- [x] Indikator awan di toolbar editor: status tersambung/mengunggah/error,
      **Simpan sekarang**, **Muat ulang dari server**, dan **Buka sesi SSH**
      untuk menyambung lagi
- [x] Tab file remote ikut dipulihkan setelah aplikasi dibuka lagi; perubahan
      tetap aman di cache lokal walau server sedang tidak terjangkau
- [x] Batas aman 2 MB untuk edit langsung, deteksi file biner, dan tes murni
      untuk pemetaan path remote
- [x] Deteksi konflik bila file di server diubah proses lain saat tab masih
      terbuka (lihat v1.24)

**v1.23.1** menutup channel shell yang telanjur terbuka kalau layar sesi
ditinggalkan tepat saat koneksi masih menyambung. **v1.23.2** memindahkan semua
operasi Git ke `GitWorker` statis supaya closure isolate tidak lagi membawa
`GitScreenState`/`WidgetsFlutterBinding` (error "Illegal argument in isolate
message").

### v1.24 — Deteksi konflik edit remote (selesai)
- [x] Simpan cap waktu (`modifyTime`) + ukuran file remote terakhir yang sinkron
      ke `remote_edit_state.json` di folder dukungan aplikasi
- [x] Sebelum unggah, bandingkan `stat` server dengan patokan; kalau berubah,
      unggahan ditahan dan file ditandai konflik (tanpa menimpa versi server)
- [x] Indikator awan berubah menjadi `sync_problem` dan dialog file remote
      menawarkan **Timpa versi server** atau **Muat ulang dari server**
- [x] `EditorSession.save(forceRemote: true)` mengunggah ulang walau teks lokal
      sudah sama dengan salinan cermin
- [x] Tes murni untuk `RemoteFileStamp` / `remoteFileStampChanged`

### v1.25 — Git over SSH (selesai)
- [x] Normalisasi URL remote `ssh://user@host[:port]/path` dan gaya SCP
      `user@host:path` (akhiran `.git` otomatis, path relatif dipertahankan)
- [x] Transport smart protocol v0 lewat kanal exec SSH `git-upload-pack` /
      `git-receive-pack`, dengan pembacaan iklan ref bertahap dan aliran
      request/pack dua arah
- [x] Autentikasi memakai profil SSH yang sudah ada (kata sandi atau kunci
      privat); fingerprint host wajib sudah diverifikasi lewat menu SSH/SFTP
- [x] Dialog remote/clone menampilkan pilihan profil SSH yang cocok dengan
      host:port URL; ID profil disimpan per host di penyimpanan aplikasi
- [x] Operasi SSH berjalan di `GitWorker` dengan argumen plain-data; tes murni
      untuk parsing URL SSH, kutipan argumen shell, dan nama proyek

**v1.25.1** menganggap stderr sebagai error hanya saat exit code server tidak
tersedia, dan menormalkan path gaya SCP `git@host:~/repo`.

### v1.26 — Tag lokal (selesai)
- [x] `GitRepository.tags()`, `createTag()` (ringan/beranotasi), `deleteTag()`
      dengan validasi nama tag dan objek tag sesuai format Git
- [x] Operasi tag lewat `GitWorker` statis (aman isolate)
- [x] Bagian Tag di lembar Branch: daftar tag, buat tag baru, hapus dengan
      konfirmasi, penanda beranotasi/ringan
- [x] Buat tag dari commit tertentu di detail Riwayat; nama tag tampil di
      daftar commit
- [x] Tes repositori untuk tag ringan, tag beranotasi, validasi, dan hapus

### v1.27 — Sinkronisasi tag remote (selesai)
- [x] `GitRefAdvertisement.tags` membaca ref `refs/tags/*` (tanpa baris peeled)
- [x] Fetch/clone meminta objek tag remote yang belum ada, menulis ref tag
      baru secara lokal, dan tidak menimpa tag lokal yang sudah ada
- [x] `GitRemote.pushTag()` mengirim tag ringan/beranotasi beserta objek yang
      dibutuhkan lewat `receive-pack`, mendeteksi tag yang sudah sama, dan
      menolak timpaan tag remote yang isinya berbeda kecuali push paksa
- [x] `GitWorker.pushTag()` statis; tombol push pada setiap tag di lembar
      Branch; pesan fetch menyebut tag baru yang terambil
- [x] Tes protokol, fetch tag, konflik tag lokal, push tag ringan/beranotasi,
      dan push paksa

### v1.28 — Merge & konflik Git (selesai)
- [x] `mergeTextThreeWay` berbasis baris (diff3) menggabungkan perubahan tidak
      tumpang tindih dan menulis penanda `<<<<<<< HEAD` / `=======` /
      `>>>>>>>` untuk bagian yang bertabrakan, termasuk konflik seluruh file
- [x] `GitRepository.merge()`: deteksi merge-base, fast-forward bila mungkin,
      merge commit dua parent untuk merge bersih, simpan status merge di
      `.git/NCODE_MERGE.json`, `commitParents()`, `mergeState()`, dan
      `abortMerge()` yang mengembalikan file/index ke HEAD
- [x] Konflik hapus/ubah, symlink, biner, dan file >2 MB ditandai agar
      diselesaikan manual; `commitStaged()` ditolak selama konflik tersisa,
      lalu membuat commit dua parent setelah semua konflik di-stage
- [x] Pull divergen memakai merge tiga arah (mengembalikan `merged`,
      `conflicted`, `conflicts`), dan pull/push ditolak saat merge tertunda
- [x] UI: kartu merge dengan daftar konflik dan tombol **Tandai selesai**,
      tombol **Selesaikan merge** / **Batalkan merge**, penanda konflik di
      daftar perubahan, pesan commit terisi otomatis, serta ikon merge branch
      di lembar Branch
- [x] Tes murni: merge teks, merge repo bersih/konflik/abort/hapus-ubah/dirty/
      fast-forward, dan pull remote divergen bersih maupun berkonflik

### v1.29 — JSX/TSX & rapikan seluruh proyek (selesai)
- [x] Bahasa `jsx` dan `tsx` terpisah di registry, highlight tag/atribut/
      fragmen/ekspresi memakai mode kustom di atas mode JS/TS
- [x] Autocomplete konteks JSX/TSX: tag & komponen, atribut (`className`,
      `onClick`, `htmlFor`, `key`, `ref`, `style`, dll), serta snippet komponen
      dan hook React
- [x] Outline JSX/TSX: deklarasi fungsi, komponen panah/`memo`/`forwardRef`,
      dan pemakaian komponen `<Nama>`
- [x] Formatter aman untuk JSX/TSX (tag, fragmen, teks, atribut, komentar,
      ekspresi `{...}`, generic TS, operator perbandingan) dan hasil
      idempoten
- [x] **Rapikan seluruh proyek** (`lib/core/project_format.dart`): filter
      ekstensi/biner/ukuran 512 KB, penulisan atomik via `spliceLargeFile`,
      dan ringkasan file berubah/sudah rapi/dilewati/gagal
- [x] UI konfirmasi + progres + simpan semua + muat ulang tab + dialog
      ringkasan, tersedia dari menu ⋮ beranda dan editor
- [x] Tes murni: highlight JSX/TSX, registry, autocomplete, outline,
      formatter, dan format proyek

### v1.30 — Terminal lokal tahap 1 (selesai)
- [x] Layar terminal dari beranda dan editor, mulai di akar proyek dengan
      prompt folder aktif
- [x] Shell Android (`/system/bin/sh -c`) dengan pipe/redirect, environment
      terminal (`TERM`, `COLORTERM`, `HOME`, `PWD`), dan warna ANSI
- [x] Perintah bawaan `cd`, `pwd`, `clear`, `open <file>`, `history`, dan
      `exit`; `cd` dibatasi di dalam folder proyek
- [x] Riwayat perintah dengan navigasi atas/bawah dan bottom sheet; salin
      semua output, bersihkan layar, kembali ke akar proyek
- [x] Tombol **Hentikan** untuk mematikan proses; output streaming dengan
      pembaruan UI yang dibatasi agar tidak membeku
- [x] Simpan tab editor sebelum perintah shell, muat ulang tab lokal yang
      berubah, dan segarkan pohon proyek setelah perintah selesai
- [x] Panel terminal di pratinjau samping editor (v1.30.1): toolbar pratinjau
      membuka terminal di panel yang sama, sesi tetap hidup saat berpindah
      preview/terminal, dan tombol Console dibedakan ikonnya
- [x] Tes murni untuk parsing perintah, resolusi path, riwayat, stdout/stderr,
      kode keluar, dan penghentian proses
- [ ] Tahap 2: PTY native, job control, dan aplikasi layar penuh (belum)

### v1.31 — Plugin deklaratif tahap 1 (selesai)
- [x] Format plugin JSON: `plugin.json` (id, nama, versi, author, contributes)
      dengan tema, snippet, dan template; validasi ketat ID, path aman, batas
      ukuran/jumlah file, dan penolakan path traversal
- [x] Impor ZIP (plugin.json di akar atau satu folder pembungkus), timpa versi
      lama, aktif/nonaktif, hapus, dan laporan folder plugin rusak
- [x] Tema plugin muncul di Pengaturan dan editor; menonaktifkan/menghapus
      plugin mengembalikan tema ke bawaan bila sedang dipakai
- [x] Snippet plugin masuk autocomplete dan daftar snippet; template plugin
      masuk pemilih template proyek
- [x] Plugin disimpan di folder privat aplikasi, tidak menjalankan Dart/JS,
      dan hanya menulis file proyek saat pengguna memilih template plugin
- [x] Tes murni: parsing manifest/tema/snippet/template, ZIP, dan penolakan
      path berbahaya
- [x] Tahap 2 (v1.32): interpreter **Ncode Script** murni Dart untuk perintah
      plugin (`.ncs`) dengan batas langkah/waktu/kedalaman/ukuran, tanpa akses
      file, jaringan, proses, atau pustaka Dart; lihat bagian v1.32
- [x] Tahap 3 awal (v1.42): API host v1 (`editor`, `ui`, `workspace`;
      lihat bagian v1.42) dengan izin eksplisit
- [ ] Tahap 3 lanjut: mesin QuickJS/WASM untuk script JS/WASM (ditunda)

### v1.32 — Sandbox script plugin tahap 2 (selesai)
- [x] Interpreter Ncode Script murni Dart (`lib/core/plugin_script.dart`):
      variabel, `if`/`else`, `while`, `for`, `for-of`, fungsi + rekursi,
      array, objek, string/array/map methods, serta builtin `len`, `lines`,
      `range`, `str`, `fail`
- [x] Batas keamanan: maks. 200.000 langkah, 750 ms, kedalaman fungsi 64,
      panjang teks 2 juta karakter, ukuran daftar/objek dan keluaran; tidak ada
      akses file, jaringan, proses, `eval`, atau import pustaka
- [x] `contributes.commands` di `plugin.json` (objek inline atau file JSON
      deskriptor) merujuk script `.ncs`; sintaks divalidasi saat plugin
      dipasang/dimuat sehingga plugin rusak langsung dilaporkan
- [x] Menu **⋮ → Perintah plugin** di editor menampilkan daftar perintah
      plugin aktif; script menerima `text`, `selection`, `selectionStart`,
      `selectionEnd`, `language`, `fileName` dan mengembalikan teks baru atau
      `{ text, message }`; hasil bisa di-undo
- [x] Detail plugin menampilkan daftar perintah; dialog **Format plugin**
      memuat contoh `commands` dan `.ncs`; plugin tanpa kontribusi tetap
      ditolak dan plugin nonaktif tidak menjalankan perintah
- [x] Tes murni: parser/interpreter (operator, kontrol alur, fungsi, metode,
      objek), penolakan akses terlarang, batas langkah/waktu/rekursi/output,
      serta validasi manifest `commands` dan path script

### v1.33 — Pintasan keyboard & terminal persisten (selesai)
- [x] Perbaikan v1.33.1: input terminal memakai mode `readOnly` saat perintah
      berjalan sehingga fokus tidak hilang dan `Ctrl+C` tetap menghentikan
      perintah; pelengkapan `Tab` diberi penjaga agar tidak balapan saat
      tombol ditahan atau ditekan berulang
- [x] Perbaikan v1.33.2: `Ctrl+F` saat fokus di CodeField diambil alih lewat
      handler `HardwareKeyboard` sehingga membuka panel cari & ganti Ncode
      (bukan search bawaan library); pelengkapan path memilih kutip tunggal
      atau escape kutip ganda untuk karakter shell berbahaya dan menutup kutip
      folder sehingga `Enter` bisa langsung dijalankan
- [x] Pintasan keyboard fisik di editor lewat `CallbackShortcuts` + fokus
      otomatis: `Ctrl+S` simpan, `Ctrl+Z` / `Ctrl+Shift+Z` / `Ctrl+Y`
      undo/redo, `Ctrl+F` / `Ctrl+H` cari & ganti, `Ctrl+P` quick open,
      `Ctrl+Shift+F` cari di proyek, `Ctrl+D` duplikat baris, `Ctrl+/`
      komentar, `Alt+Shift+F` rapikan dokumen, `Ctrl+Tab` /
      `Ctrl+Shift+Tab` pindah tab
- [x] Terminal lokal: `Tab` melengkapi perintah bawaan dan path relatif di
      dalam proyek (folder lebih dulu, prefix case-sensitive, dotfile
      disembunyikan kecuali prefix diawali titik, kutip otomatis untuk nama
      berisi spasi/karakter shell, bottom sheet bila saran lebih dari satu);
      `↑`/`↓` riwayat, `Ctrl+C` hentikan/batalkan input, `Ctrl+L` bersihkan
      layar, `Ctrl+U` hapus baris input
- [x] Riwayat perintah terminal **persisten per folder proyek** di
      SharedPreferences (maks. 200 entri, kunci base64 URL dari path proyek);
      dimuat saat terminal dibuka dan ditulis berurutan agar tidak balapan
- [x] Dialog **⋮ → Pintasan keyboard** di editor dan terminal; bagian bantuan
      terminal dan README menjelaskan pintasan serta pelengkapan
- [x] Tes murni untuk parsing token/kutip, pelengkapan perintah & path
      (urutan folder/file, dotfile, prefix, nested), penerapan kutip/slash,
      dan pemuatan riwayat awal

### v1.22 — SSH/SFTP client (selesai)
- [x] Profil koneksi (kata sandi / kunci privat PEM + passphrase), tersimpan di
      preferensi privat aplikasi
- [x] Verifikasi fingerprint host ala `known_hosts`, peringatan saat kunci
      berubah, dan opsi lupakan kunci
- [x] Terminal interaktif dengan parser ANSI (warna 16/256/RGB, carriage
      return, erase line/display), scrollback terbatas, tombol Ctrl/Tab/Esc/
      panah, salin output, dan bersihkan layar
- [x] Browser SFTP: jelajah folder, lompat path, unduh ke proyek dengan
      konfirmasi timpa, unggah dari penyimpanan, buat folder, ganti nama,
      hapus, dan info file (batas 64 MB per transfer)
- [x] `dartssh2` 2.11 (kompatibel dengan Flutter 3.24 / `meta` 1.15) dan tes
      murni untuk ANSI terminal, profil SSH, known-hosts, dan path SFTP
- [ ] Terminal penuh untuk aplikasi layar penuh (vim/htop), port forwarding,
      dan agent/keystore Android

### v1.21 — SQLite Studio & perbaikan editor/Git (selesai)
- [x] Pindai database SQLite di folder proyek dengan validasi header 16 byte
- [x] Buat database baru, impor dari penyimpanan HP (nama unik), hapus database
      beserta file `-wal`/`-shm`/`-journal`
- [x] Tab **Tabel** dengan jumlah baris/kolom, paginasi 100 baris, dan status
      hanya-baca untuk view / tabel tanpa rowid & primary key
- [x] Tab **Query** multi-perintah, batas 100/300/1000 baris, grid hasil yang
      bisa digeser, ringkasan waktu/baris, dan salin CSV
- [x] Simpan hasil query ke file CSV/JSON/SQL (v1.48.0) dan riwayat query per
      database (v1.48.0)
- [x] Tab **Struktur** untuk SQL tabel, index, trigger, dan view
- [x] Tambah/edit/hapus baris dengan dialog kolom (dukungan NULL, primary key,
      dan BLOB hanya-baca di editor baris)
- [x] Semua operasi database berjalan di isolate supaya UI tidak membeku
- [x] `sqlite3` 2.4.7 + `sqlite3_flutter_libs` 0.5.31, compileSdk plugin
      dipatch di CI
- [x] Tombol **Inisialisasi** Git menjalankan `repo.init()` langsung, guard
      `_working`, dan reload bagian opsional yang toleran error
- [x] Deteksi file kode berat: file kode > 48 KB, > 1000 baris, atau baris
      > 4000 karakter otomatis memakai mode ringan; baris sangat panjang
      dibuka di penampil halaman; pemulihan tab melewati file ekstrem
- [x] Test murni baru untuk SQLite (split SQL, skema, query, CRUD, CSV, impor,
      pemindaian) dan heuristik file berat
- [ ] Impor CSV/SQL ke tabel, form buat tabel, endpoint REST lokal

### v1.21.1 — Patch loader SQLite Android lama (selesai)
- [x] Muat `libsqlite3.so` lewat `sqlite3_flutter_libs` sebelum SQLite Studio
      dipakai, dengan fallback aman supaya kegagalan loader tidak
      menggagalkan startup

### v1.20.1 — Signing tetap & polish (selesai)
- [x] Development signing key PKCS12 tetap (`android_src/ncode-dev.p12`) dan
      `tool/patch_signing.py` untuk mengarahkan build release ke keystore itu
- [x] Workflow CI memakai keystore produksi dari `NC_KEYSTORE_BASE64` +
      `NC_KEYSTORE_PASSWORD`/`NC_KEY_ALIAS`/`NC_KEY_PASSWORD` bila tersedia,
      dan fallback ke development key bila tidak
- [x] Build lokal `tool/bootstrap.sh` ikut memakai signing key tetap
- [x] Kolom URL di browser Dev Server untuk navigasi ke path/URL mana pun
- [x] Tombol **Mulai ulang** pada server yang sedang berjalan
- [x] Dokumentasi signing, transisi satu kali dari build lama, dan
      troubleshooting `App not installed`
- [ ] Keystore produksi Play Store (isi GitHub Secrets sebelum publikasi)

### v2.1 — Sistem plugin (tahap 1 & 2 selesai di v1.31–v1.32)
Plugin **deklaratif** (tema, snippet, template) sudah dikirim di v1.31,
disusul perintah script sandbox **Ncode Script** di v1.32 dan API host v1
dengan izin eksplisit di v1.42 (`editor`, `ui`, `workspace` baca-saja,
`clipboard`). Tetap tanpa akses jaringan/proses/file di luar proyek dan belum
ada QuickJS/WASM.

Struktur usulan:

```
plugins/<id>/
├── plugin.json      # id, nama, versi, author, contributes
├── themes/*.json
├── snippets/*.json
└── templates/*
```

`plugin.json`:

```json
{
  "id": "com.contoh.tema",
  "name": "Tema Senja",
  "version": "1.0.0",
  "type": "theme",
  "contributes": {
    "themes": ["themes/senja.json"]
  }
}
```

Lalu di aplikasi:
- `PluginService` membaca folder plugin privat aplikasi + validasi skema
  (`lib/core/plugin.dart`),
- plugin tema masuk ke daftar tema editor (`allEditorThemes`/`editorThemeById`),
- plugin snippet masuk autocomplete dan daftar snippet,
- plugin template masuk ke menu "New from template",
- plugin perintah menjalankan `.ncs` lewat interpreter sandbox
  (`lib/core/plugin_script.dart`) dengan batas langkah/waktu dan API host
  terbatas menurut `permissions` (editor, ui, workspace baca-saja, clipboard),
  tanpa akses jaringan/proses/file di luar proyek,
- plugin tidak menyentuh file proyek kecuali saat template plugin dipilih
  pengguna; perubahan teks dari perintah plugin bisa di-undo.

Kalau nanti mau plugin berupa kode: pakai sandbox (QuickJS/WASM) dengan API
terbatas. Jangan jalankan Dart/JS bebas dengan akses `dart:io` — risiko
keamanan dan melanggar kebijakan Play kalau bisa mencuri data.

### v2.2 — Terminal PTY penuh (proyek terpisah, ditunda)
- Tahap 1 (v1.30) sudah menyediakan shell Android tanpa PTY; cukup untuk
  perintah file, pipe, redirect, dan script, plus riwayat persisten,
  pelengkapan Tab, dan tombol Hentikan.
- PTY native + shell binary ala Termux dibutuhkan untuk `vim`/`htop`/job
  control; bukan sekadar polish: perlu native bridge (`forkpty` via NDK),
  emulator layar penuh (cursor addressing/alternate screen), dan pengujian
  perangkat. Ukuran APK naik dan kompleksitas NDK bertambah.
- Kebijakan Play sensitif terhadap eksekusi kode; dokumentasikan jelas.
- Prioritas berikutnya tetap fitur yang lebih aman dan sering diminta:
  polish editor, Git lanjutan, dan plugin deklaratif.

### v3.0 — AI
- Completion/chat dengan endpoint sendiri,
- mode "BYO key" gratis + mode langganan,
- riwayat percakapan lokal,
- tombol "jelaskan error" dari console preview.

---

## 5. Ide fitur dengan daya jual tinggi

Diurutkan dari yang paling cepat terasa dan paling sering diminta pengguna
editor Android. Kolom "effort" kasar untuk satu orang.

| Fitur | Kenapa laku | Effort | Status |
| --- | --- | --- | --- |
| **Impor folder (SAF)** | Pengguna ingin membuka proyek dari Download/Drive, bukan menyalin manual | Sedang | Best-effort; ZIP/file sudah ada |
| **Pencarian seluruh proyek** | Fitur wajib editor "serius"; sangat terasa di proyek banyak file | Sedang | ✅ |
| **Template proyek** | Onboarding kilat: HTML, landing page, Flutter, Server Node.js, Python | Rendah | ✅ |
| **Snippet manager** | Pengguna menyimpan potongan kode sendiri; bikin betah | Rendah | ✅ |
| **Local history** | "File saya rusak" → bisa kembali ke versi sebelumnya | Sedang | ✅ |
| **Markdown editor + preview** | Menarik penulis dokumentasi, bukan cuma programmer | Rendah | ✅ |
| **Ekspor ZIP / share file** | Kebutuhan nyata saat pindah proyek | Rendah | ✅ |
| **Split preview + viewport** | Tablet makin umum; terasa seperti IDE | Sedang | ✅ |
| **Console preview** | Debug JS tanpa buka browser desktop | Sedang | ✅ |
| **Formatter (HTML/CSS/JSON/JS/TS/JSX/TSX)** | Hasil rapi tanpa buka web formatter | Sedang | ✅ |
| **HTTP/API client (.http)** | Workbench ala Postman: edit kode + uji endpoint + environment + riwayat di satu app | Sedang-tinggi | ✅ |
| **Git lokal + remote** | Staging/branch/amend/restore, clone/fetch/pull/push HTTPS/SSH, clone dangkal + riwayat penuh, Git LFS penuh, branch remote, tag lokal + sinkronisasi tag, merge tiga arah + konflik/abort, ignore/pack | Tinggi | ✅ |
| **Terminal lokal** | Shell langsung di folder proyek; banyak diminta pengguna editor Android | Sedang | ✅ (tanpa PTY) |
| **AI BYO key** | Nilai jual besar tanpa biaya server | Sedang | Nanti |
| **Tema & ikon marketplace** | Monetisasi konten, bukan cuma fitur | Sedang | Ide |
| **FTP/WebDAV/SFTP** | Ceruk hosting statis; sedikit pesaing | Tinggi | Ide |

Fitur yang **jangan** dijadikan prioritas: terminal, multi-cursor penuh,
debugger, LSP lengkap, dan emulator. Biaya teknisnya besar, pengguna HP jarang
memakainya.

### Urutan rilis yang disarankan

1. **v1.2 "Proyek" (rilis ini)** — template, impor/ekspor, snippet, riwayat,
   pencarian proyek, preview Markdown.
2. **v1.3 "Preview & rapikan" (rilis ini)** — split view, viewport responsif,
   formatter HTML/CSS/JSON/JS/TS, console filter, diff riwayat. Dukungan
   JSX/TSX dan rapikan seluruh proyek selesai di v1.29.
3. **v1.4 "File besar & impor folder"** — penampil halaman, SAF, mode ringan.
4. **v1.5 "Kenyamanan editor"** — pemulihan tab, terakhir dibuka, lompat baris.
5. **v1.6 "Edit file raksasa"** — ganti teks per potongan di penampil halaman.
6. **v1.7 "Go global"** — antarmuka Indonesia/English, perintah baris editor.
7. **v1.8 "Ganti seluruh proyek"** — find & replace lintas file dengan
   penulisan aman dan pemuatan ulang tab.
8. **v1.9 "Edit halaman file besar"** — edit satu halaman di penampil file
   besar tanpa memuat seluruh file.
9. **v1.10 "Ganti regex seluruh proyek"** — penggantian regex dengan grup,
   memakai penulisan aman yang sama.
10. **v1.11 "Ekspor ZIP anti-beku"** — kompresi di isolate latar, progres,
    dan pembatalan.
11. **v1.12 "HTTP client (.http)"** — uji endpoint langsung dari editor:
    variabel, beberapa request per file, header/body, riwayat sesi.
12. **v1.13 "Environment HTTP"** — dev/staging/prod, variabel rahasia yang
    disamarkan, dan pemilihan environment dari layar request.
13. **v1.14 "Multi-proyek"** — beberapa proyek dalam satu aplikasi, pemilih
    proyek, tab terpisah per proyek, dan proyek bawaan yang tetap memakai
    folder lama agar aman saat pembaruan.
14. **v1.15 "Proyek dari folder"** — pilih folder lewat SAF, salin isinya
    menjadi proyek baru dengan progres, lalu buka otomatis.
15. **v1.16 "Git lokal"** — inisialisasi repositori, status, commit,
    riwayat, diff, dan restore file tanpa binary Git.
16. **v1.17 "Git lokal lengkap"** — staging per file, commit terpilih,
    branch/checkout, amend, undo commit, restore proyek, dan identitas author.
17. **v1.18 "Git remote"** — clone, fetch, pull fast-forward, dan push lewat
    HTTPS + token; pack ber-delta, tracking branch remote, clone jadi proyek
    baru, dan token tersimpan aman di perangkat.
18. **v1.19 "Workbench HTTP & Git andal"** — composer HTTP ala
    Postman dengan auth/environment/riwayat persisten, branch remote picker,
    dukungan `.gitignore`, mode file, proteksi checkout, dan pack lokal.
19. **v1.20 "Dynamic Dev Server"** — server statis/SPA, reverse proxy,
    CORS, Basic auth, HTTPS lokal, log request, profil per proyek, dan
    foreground service Android dengan notifikasi Hentikan.
20. **v1.20.1 "Signing tetap & polish"** — APK antar build memakai
    signature yang sama, kolom URL di browser Dev Server, dan tombol mulai
    ulang server.
21. **v1.21 "SQLite Studio"** — buka `.db`, jelajah tabel & view,
    query multi-perintah, edit baris, inspeksi skema, impor/buat/hapus
    database, dan salin hasil CSV. Sekaligus memperbaiki inisialisasi Git dan
    mode ringan untuk file kode berat. **v1.21.1** menambahkan loader SQLite
    yang aman untuk Android lama (rilis ini).
22. **v1.22 "SSH/SFTP client"** — koneksi remote dengan kata sandi/kunci
    privat, verifikasi fingerprint host, terminal ANSI interaktif, dan browser
    SFTP untuk unduh/unggah/kelola file.
23. **v1.23 "Edit file remote"** — buka file SFTP di editor, simpan otomatis
    ke server, koneksi tetap hidup antar layar, dan pemulihan tab remote.
    **v1.24** menambahkan deteksi konflik lewat cap waktu/ukuran server dengan
    pilihan timpa atau muat ulang.
24. **v1.25 "Git over SSH"** — clone/fetch/pull/push remote `git@host:path`
    dan `ssh://` memakai profil SSH yang sudah ada, termasuk verifikasi host.
    **v1.26** menambah tag lokal (ringan/beranotasi) di lembar Branch dan
    detail commit. **v1.27** menyinkronkan tag remote saat fetch/clone dan
    menambah push tag dari UI. **v1.28** menambah merge tiga arah, penanda
    konflik, penyelesaian manual, dan pembatalan merge. **v1.29** menambah
    dukungan JSX/TSX (highlight, autocomplete, outline, formatter) dan
    **rapikan seluruh proyek**.
25. **v1.30 "Terminal lokal"** — shell Android di folder proyek dengan
    riwayat, ANSI, stop, dan `open <file>`; PTY penuh menyusul.
26. **v1.31 "Plugin deklaratif"** — impor ZIP plugin untuk tema, snippet, dan
    template proyek.
27. **v1.32 "Sandbox script plugin"** — perintah plugin `.ncs` lewat
    interpreter sandbox murni Dart dengan batas ketat; tanpa QuickJS/WASM.
28. **v1.33 "Pintasan keyboard & terminal persisten"** — pintasan keyboard
    fisik untuk editor dan terminal, riwayat terminal persisten per proyek,
    dan pelengkapan perintah/path dengan `Tab`.
29. **v1.34 "Menu rapi, plugin bawaan, rename Git"** — menu ⋮ dirampingkan
    dengan memindahkan alat/aksi proyek ke Pengaturan, katalog plugin resmi
    bawaan yang bisa dipasang/uninstal di samping impor ZIP sendiri, dan
    deteksi rename di status/staging/riwayat Git.
30. **v1.35 "Clone dangkal, LFS, tab & cari Pengaturan"** — shallow clone
    depth 1 + "Ambil riwayat penuh", deteksi/peringatan pointer Git LFS,
    tab editor bisa diseret + indikator belum tersimpan + pemulihan
    kursor/scroll per tab, dan pencarian di layar Pengaturan.
31. **v1.36 "Git LFS penuh"** — clean/smudge via `.gitattributes`, penyimpanan
    objek `.git/lfs/objects`, batch API unduh/unggah/verifikasi (SHA-256),
    unduh ulang dari editor, integrasi clone/pull/push/tag, konflik merge LFS
    manual, dan proteksi header saat redirect lintas host.
32. **v1.37 "Git lanjutan"** — stash (simpan/terapkan/pop/hapus), alur
    Pull/Merge Request GitHub/GitLab lewat API dengan token tersimpan, Git LFS
    lock/unlock + prune objek lokal, dan grafik riwayat branch/merge sederhana.
    SSH agent tetap ditunda karena tidak praktis di Android.
33. **v1.38 "Pintasan fisik & polish editor"** — pintasan keyboard tambahan
    (hapus/pindah/sisip baris, lompat baris, `F3`/`Esc`, tutup tab, ukuran
    font, word wrap), pintasan edit hanya saat fokus di editor, fokus ulang
    kolom cari, bilah status baris/kolom/seleksi/bahasa, dan panah atas/bawah
    di baris tombol cepat.
34. **v1.39 "Penampil gambar & file biner"** — penampil gambar lokal/remote
    dengan zoom, info, bagikan, dan SVG aman lewat WebView tanpa JavaScript;
    penampil heksadesimal hanya-baca per halaman 4 KB untuk file biner
    (lompat offset, salin halaman, deteksi format, buka sebagai teks); file
    biner/gambar SFTP sampai 32 MB dibuka lewat salinan cache sementara.
35. **v1.40 "Kelola file & Dev Server LAN"** — buat file/folder langsung di
    folder tujuan pilihan, pindah/salin file & folder lewat menu `⋮`/tekan
    lama dengan validasi path dan salinan rekursif berakhiran unik; kartu
    status Dev Server menjelaskan CORS vs bind LAN, menampilkan semua URL IP
    LAN saat bind `0.0.0.0`, dan tombol **Buka ke jaringan lokal**.
36. **v1.41 "Offline semantic"** — autocomplete semantik lintas file murni
    Dart: indeks simbol proyek (JS/TS/JSX/TSX, HTML, CSS/SCSS), saran simbol
    dari file lain, path import relatif, member `obj.`/`this.`, selector CSS
    dan atribut class/id HTML/JSX, **Ke definisi** via toolbar/menu/`F12`,
    serta tab stop snippet (`$1`, `${1:nama}`, `$0`). Tanpa LSP, server, atau
    pemeriksaan tipe.
37. **v1.42 "Plugin API v1"** — izin plugin di `plugin.json`
    (`editor:write`, `ui:notify`, `workspace:read`, `clipboard:write`),
    namespace host `editor` (insert/replaceSelection/deleteSelection/
    setSelection/selectAll/lineAt), `ui.notify` + `ui.confirm` dua tahap,
    `workspace.listFiles`/`readText` baca-saja file proyek dengan batas,
    `clipboard.write`, dan tampilan izin di detail plugin. QuickJS/WASM tetap
    ditunda sampai API ini cukup.
38. **v1.43 "Polish Plugin API"** — plugin bawaan contoh **Alat API Ncode**
    (`editor`, `ui.confirm`, `workspace.listFiles`/`readText`, clipboard),
    dialog persetujuan izin sekali per plugin + rangkaian izin (disimpan di
    preferensi, direset saat plugin diperbarui/dihapus), dan deskripsi izin di
    lembar perintah plugin.
39. **v1.44 "Cari referensi & rename simbol"** — pencarian referensi lintas
    file lewat `Shift+F12`/menu dengan lembar per file + lencana deklarasi, dan
    rename simbol `F2`/menu untuk identifier JS/TS/JSX/TSX serta class/id
    CSS/HTML/JSX (validasi nama, ringkasan, rollback, perbarui tab & indeks,
    snapshot Riwayat file). Tetap heuristik tanpa LSP/type checker.
40. **v1.45 "Folder eksternal via SAF"** — pemilih folder sistem
    (`ACTION_OPEN_DOCUMENT_TREE`), izin persisten tanpa izin storage luas,
    penjelajah folder berbasis content URI (daftar/buka/buat/hapus/salin ke
    proyek internal), salinan kerja lokal yang ditulis balik ke SAF saat
    menyimpan, dan penjelasan batas SAF (Terminal/Git/Dev Server/ZIP tetap
    di proyek internal). Perbaikan v1.45.1: provider `SafFolderService`
    didaftarkan di root aplikasi.
41. **v1.46 "Node.js tertanam"** — runtime Node.js Mobile 18.20.4 (fork
    Stremio, 16 KB) di APK tanpa Termux, profil Dev Server memilih
    **File statis** atau **Node.js tertanam**, entry/cwd/argumen tervalidasi,
    env `PORT`/`HOST`/`NODE_ENV`/`NCODE`, proses Android `:node` terpisah,
    konsol stdout/stderr di tab Log, foreground service + notifikasi, dan CI
    memverifikasi `libnode.so` serta `zipalign -P 16`. Batas: tanpa npm di HP,
    `child_process`/`cluster`/ICU/`intl`/debugger/addon native tidak didukung.
    Perbaikan v1.46.1: `argv` kontigu untuk libuv/nodejs-mobile, penanganan
    error foreground service/library, dan log tahap start. Perbaikan v1.46.2:
    log stdout/stderr langsung ke file, pencatatan crash native + kode keluar,
    mode kompatibilitas `--jitless`, dan template Server HTTP Node.js tanpa
    dependensi eksternal. Perbaikan v1.46.3: sinkronisasi status lintas
    proses, pemulihan status `running` saat start ganda/proses `:node` aktif,
    dan batas waktu start yang lebih toleran terhadap optimasi baterai.
    Perbaikan v1.46.4: restart setelah stop memakai proses `:node` baru,
    menunggu proses lama benar-benar berhenti, mengulang start yang hilang,
    dan memulihkan UI bila layanan mulai terlambat. v1.46.5 menambahkan
    WebSocket proxy dua arah di reverse proxy Dev Server. v1.46.6 menambahkan
    klien FTP/FTPS/WebDAV dengan browser remote dan transfer manual. v1.46.7
    menambahkan template Web CRUD Node.js + SQLite yang otomatis menyiapkan
    profil Dev Server Node.js dan menyertakan database contoh untuk SQLite
    Studio. v1.47.0 meng-upgrade template tersebut ke SQLite WASM (`sql.js`
    yang dibundel offline) sehingga CRUD benar-benar membaca/menulis
    `database/catatan.db` tanpa addon native. v1.48.0 memaksimalkan fitur
    yang ada: ekspor hasil query SQLite ke file CSV/JSON/SQL + riwayat query,
    serta `Range`/`HEAD`/streaming file statis di Preview dan Dev Server.
42. **v2.0 "Rilis publik"** — persiapan Play Store dan plugin tahap lanjut.
43. **v3.0 "AI"** — BYO key dulu, langganan belakangan.

---

## 6. Checklist Play Store

1. **Nama & merek** — selesaikan dulu (lihat bagian 2).
2. **Application ID final** — sekarang `com.nusacode.ncode`; kalau mau ganti
   (mis. setelah memilih nama HexCode/Nusakode), lakukan sebelum rilis
   pertama — applicationId tidak bisa diubah setelah publish.
3. **Signing** — development key di repo hanya untuk build pengujian. Buat
   keystore produksi, simpan base64-nya di GitHub Secrets
   (`NC_KEYSTORE_BASE64`, `NC_KEYSTORE_PASSWORD`, `NC_KEY_ALIAS`,
   `NC_KEY_PASSWORD`); workflow otomatis memakainya. Jangan pernah memakai
   `android_src/ncode-dev.p12` untuk Play Store.
4. **Versioning** — `version: 1.48.0+75` di `pubspec.yaml`; naikkan `+build`
   setiap upload.
5. **Target SDK** — ikuti syarat Play (saat ini minimal target 34/35).
6. **Ikon & screenshot** — ikon 512×512, feature graphic, minimal 4 screenshot
   (HP), deskripsi Indonesia + Inggris.
7. **Kebijakan privasi** — wajib kalau ada INTERNET/IAP. Jelaskan: file tetap
   di perangkat, preview hanya `127.0.0.1`, AI mengirim kode ke endpoint user.
8. **Data safety** — deklarasikan data yang dikumpulkan (kemungkinan: tidak
   ada, kecuali crash reporting/AI).
9. **Content rating** — isi kuesioner; aplikasi editor biasanya "Everyone".
10. **Closed testing** — akun developer personal baru biasanya butuh 20 tester
    selama 14 hari sebelum produksi.
11. **In-app purchase** — gunakan **Google Play Billing**, jangan tautan
    pembayaran eksternal untuk konten digital.
12. **Kebijakan plugin** — kalau plugin bisa mengeksekusi kode, jelaskan
    risikonya; lebih aman mulai dari plugin deklaratif.

---

## 7. Urutan eksekusi yang disarankan

30 hari pertama:

1. Ikon + splash + nama final (Ncode/Nusacode).
2. ~~Find & replace, quick open, Emmet, pencarian proyek, template, snippet,
   riwayat file, impor/ekspor~~ (sudah).
3. ~~Multi-workspace internal~~ + ~~proyek dari folder (salin via SAF)~~ (sudah);
   lanjut ke folder eksternal langsung (VFS) setelah rilis stabil.
4. ~~Viewport preview responsif + formatter JS/TS~~ (sudah).
5. Rapikan signing + CI + rilis **closed testing**.
6. Kumpulkan feedback, baru tentukan fitur Pro.

Kalau sudah ada 100+ penguji aktif, baru masuk AI dan plugin tahap lanjut.
SSH agent tetap ditunda; alur PR dan Git LFS lock/prune sudah tersedia
sejak v1.37. Membangun plugin system sebelum ada pengguna biasanya membuang
waktu.

---

## 8. Utang teknis yang perlu dibereskan

- Test widget untuk alur buka file → edit → simpan → find & replace.
- Test integrasi untuk pencarian proyek, template, snippet, dan riwayat file.
- Test `WorkspaceService` dengan folder sementara (butuh injeksi path).
- Ganti `MediaQuery.sizeOf(context)` breakpoint dengan layout adaptif yang
  diuji di tablet.
- (Selesai di v1.48.0) Preview server mendukung `HEAD`, `Range` untuk video,
  streaming file statis, dan header MIME tambahan.
- Autocomplete: batasi pemindaian simbol dengan cache per-dokumen.
- Find & replace: tampilkan highlight semua hasil (sekarang hanya seleksi
  hasil aktif).
- Impor folder: pindahkan ke plugin SAF native supaya andal di Android 11+.
- Riwayat file: tambahkan pengaturan batas ukuran/umur, diff antar snapshot
  sudah ada; berikutnya bisa diff dua snapshot sekaligus.
- Tambahkan crash reporting opt-in (mis. Sentry) sebelum rilis publik.
- Signing config + `key.properties` (jangan commit).
