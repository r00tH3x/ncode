# Ncode (Nusacode)

Editor kode untuk Android — terinspirasi Acode/VS Code, dengan **autocomplete
offline**, **Emmet**, **find & replace**, **quick open**, **pencarian seluruh
proyek**, **multi-proyek**, **template proyek**, **snippet buatan sendiri**,
**riwayat file**, **live preview**, **pohon proyek di dalam editor**,
**dukungan JSX/TSX**, **formatter seluruh proyek**, **terminal lokal**,
**plugin deklaratif** (bawaan maupun impor ZIP sendiri), **SQLite Studio**,
**SSH/SFTP client**, **FTP/FTPS/WebDAV client**, **Git lokal + remote dengan
clone dangkal dan Git LFS penuh**, **penampil gambar & file biner
heksadesimal**, **autocomplete semantik offline lintas file + ke definisi +
cari referensi & rename simbol**, **folder eksternal via SAF**, serta
**antarmuka dua bahasa** (Indonesia / English).

Dibangun dengan Flutter. Semua data disimpan lokal di penyimpanan aplikasi
(tidak butuh internet kecuali untuk preview lokal `127.0.0.1`, Dev Server
yang Anda nyalakan sendiri—termasuk akses LAN dan reverse proxy—request dari
HTTP client, operasi Git remote, serta koneksi SSH/SFTP dan FTP/FTPS/WebDAV
yang Anda jalankan sendiri).

> **Nama & paket:** nama tampilan **Ncode**, payung merek **Nusacode**,
> applicationId `com.nusacode.ncode`. Sebelum rilis publik, cek dulu
> ketersediaan nama/merek di Play Store dan pencarian merek.
>
> **English:** Ncode is an Android code editor inspired by Acode/VS Code with
> offline autocomplete (including JSX/TSX tags, attributes, snippets, and
> project-wide semantic suggestions such as cross-file symbols, import paths,
> member completion, CSS/HTML classes and IDs, plus go-to-definition),
> Emmet, find & replace, project-wide search and formatting, a local shell
> terminal, project templates, custom snippets, declarative plugins (themes,
> snippets, and templates), local file history, live
> preview, an HTTP/API client, large-file viewer, image viewer, hex binary
> viewer, an FTP/FTPS/WebDAV client, and an Indonesian/English UI. Local Git
> plus clone/fetch/pull/push (including shallow clone with full-history fetch and
> full Git LFS download/upload), branches, tags, and merge/conflict handling
> over HTTPS or SSH are built in. External folders can be added through the
system SAF folder picker: Ncode browses, opens, creates, and deletes files
via persisted folder permissions (no broad storage permission); files are
edited through a local working copy and saved back to the chosen folder,
and can be copied into the active internal project for Terminal, Git, Dev
Server, or ZIP extraction. Files stay on your device; the
> app only uses the network for the local `127.0.0.1` preview, the optional
> Dev Server you start yourself (including LAN access and reverse proxy),
> requests you send yourself from the HTTP client, and remote Git operations
> you start yourself. Switch the language in **Settings → App language**.

---

## Fitur

- **File manager + pohon proyek** — buat file/folder dengan dialog yang
  punya pilihan **Folder tujuan**, jadi item baru bisa langsung dibuat di
  dalam folder mana pun; ganti nama, hapus, serta **Pindah ke…** /
  **Salin ke…** untuk file maupun folder lewat tombol **⋮** atau tekan lama.
  Salinan folder rekursif dan memakai akhiran unik `(1)`, `(2)`, dst. bila
  nama sudah dipakai; pemindahan menolak menimpa item lain dan ikut
  memindahkan tab editor yang terbuka. Folder sistem (`.git`, `node_modules`,
  `build`, dll.) tidak ikut disalin, dan operasi ditolak bila tujuan di luar
  proyek atau berada di dalam folder itu sendiri. Di layar utama tampil
  penuh; di editor ada di panel samping (drawer di HP, panel permanen di
  tablet/landscape).
- **Multi-proyek** — simpan beberapa proyek sekaligus. Ketuk nama proyek di
  app bar beranda (atau **⋮ → Ganti proyek**) untuk berpindah, membuat proyek
  baru, mengganti nama, atau menghapusnya. Setiap proyek punya folder dan
  daftar tab sendiri, jadi tab proyek A tidak ikut terbuka di proyek B.
  Proyek bawaan tetap memakai folder lama supaya file pengguna tidak
  dipindahkan saat pembaruan. **Proyek dari folder** memilih folder lewat
  Storage Access Framework lalu menyalin isinya menjadi proyek baru (folder
  asli tidak diubah). **Clone dari remote** mengambil repositori Git HTTPS
  atau SSH menjadi proyek baru tanpa perlu aplikasi Git terpisah; aktifkan
  **Clone dangkal (depth 1)** di dialog clone untuk hanya mengambil commit
  terbaru dan melengkapi riwayatnya nanti.
- **Folder eksternal (SAF)** — di layar **Proyek** tambahkan folder dari
  penyimpanan HP lewat pemilih folder sistem (`ACTION_OPEN_DOCUMENT_TREE`).
  Ncode memakai izin folder persisten dari Android (tanpa izin storage luas)
  untuk menelusuri, membuka, membuat, dan menghapus file lewat content URI.
  File dibuka melalui salinan kerja lokal lalu disimpan balik ke folder asli;
  **Salin ke proyek aktif** menyalin file ke proyek internal. Terminal, Git,
  Dev Server, dan ekstrak ZIP tetap bekerja di proyek internal (gunakan
  salinan bila perlu).
- **Multi-tab** dengan indikator file belum tersimpan yang jelas, **geser
  urutan tab** (tekan lama lalu seret), serta pemulihan **kursor dan posisi
  scroll** tiap tab saat berpindah tab atau membuka aplikasi kembali.
- **Identitas Ncode** — ikon launcher adaptif (gradien biru→cyan), splash
  screen gelap dengan logo, dan kartu *Tentang* berlogo.
- **Dua bahasa** — antarmuka Indonesia dan Inggris. Pilih **Ikuti sistem**,
  **Bahasa Indonesia**, atau **English** di **Pengaturan → Bahasa aplikasi**;
  pilihan disimpan dan dipakai juga untuk waktu relatif di daftar file.
- **Pencarian Pengaturan** — kolom cari di layar Pengaturan menyaring semua
  bagian dan item (tema, bahasa, HTTP, SSH, FTP/WebDAV, Git, plugin, workspace, versi)
  dengan pencocokan kata tanpa peduli besar-kecil huruf, plus tombol hapus
  pencarian dan pesan bila tidak ada yang cocok.
- **Ikon tipe file** — logo/ikon khas (Python, JavaScript, HTML, CSS, Dart,
  PHP, Java, Go, Rust, Swift, Markdown, JSON, SQL, gambar, ZIP, dsb.) tampil
  di tab editor, judul editor, preview, pohon proyek, dan quick open.
- **Penampil gambar** — PNG, JPEG, GIF, WebP, BMP, ICO, dan AVIF tampil dengan
  zoom/geser, info format, dimensi, ukuran, dan waktu ubah, muat ulang, serta
  bagikan. SVG ditampilkan lewat WebView tanpa JavaScript dan tanpa navigasi
  jaringan (batas 4 MB), dengan opsi **Edit sebagai teks**. Gambar raster
  dibatasi 32 MB agar memori aman.
- **Penampil file biner** — file biner seperti APK, ZIP, PDF, SQLite, ELF,
  DEX, font, atau audio/video dibuka hanya-baca dalam tampilan heksadesimal
  per halaman 4 KB (8 byte/baris di layar sempit, 16 byte di layar lebar).
  Ada lompat ke offset desimal/heksadesimal (`0x1000` atau `4096`), salin
  halaman, bagikan, deteksi format dari header, dan **Buka sebagai teks**.
- **Auto-save** (debounce 900 ms) + tombol simpan manual.
- **Pratinjau di samping editor** — tombol *split* di app bar membuka preview
  HTML/Markdown/CSS/JS di samping (tablet/landscape) atau di bawah editor (HP).
  Preview ikut menyegarkan setiap file disimpan.
- **Viewport preview responsif** — pilih **Penuh**, **Ponsel 360 px**, atau
  **Tablet 768 px** dari menu viewport; halaman menyesuaikan tanpa reload.
- **Console JavaScript** — panel console di bawah preview menampilkan
  `console.log`, peringatan, dan error. Filter **Semua/Peringatan/Error**,
  hitung error, bersihkan, dan salin teks log (SelectableText).
- **Rapikan dokumen** — formatter lokal untuk HTML, CSS, SCSS, JSON,
  JavaScript, TypeScript, **JSX, dan TSX**. Indentasi + pemecahan baris
  dirapikan, isi string/komentar/template/regex, `<pre>`/`<script>`, tag dan
  ekspresi JSX (`{...}`) tetap aman, dan hasilnya bisa di-undo.
- **Rapikan seluruh proyek** — **Pengaturan → Workspace → Rapikan seluruh
  proyek** menampilkan konfirmasi, menyimpan perubahan yang tertunda,
  merapikan semua file yang didukung (maks. 512 KB per file), menulis tiap file
  lewat file sementara yang aman, lalu menampilkan ringkasan file yang
  dirapikan, sudah rapi, dilewati, atau gagal. File biner dan bahasa yang belum
  didukung otomatis dilewati; tab yang terbuka dimuat ulang.
- **Outline dokumen** — daftar heading, class, fungsi/metode, komponen JSX/TSX
  beserta pemakaian komponennya, selector CSS, id HTML, dan key JSON. Ketuk
  simbol untuk melompat ke barisnya.
- **Nomor baris** di tepi kiri editor (bisa dimatikan di Pengaturan).
- **Undo / redo** lewat toolbar editor (tanpa perlu keyboard fisik).
- **Find & replace dalam file** — cari, navigasi hasil sebelumnya/berikutnya,
  ganti satu, ganti semua, mode **case-sensitive** dan **regex** (termasuk
  penggantian grup `$1`).
- **Quick open** — ketuk ikon kaca pembesar, lalu cari nama file dengan
  pencocokan fuzzy (huruf berurutan, tanpa peduli posisi).
- **Pencarian seluruh proyek** — cari teks di semua file sekaligus, dengan
  dukungan **case-sensitive** dan **regex**, hasil dikelompokkan per file.
  Ketuk hasil untuk membuka file pada baris/kolom yang cocok.
- **Ganti di seluruh proyek** — dari layar pencarian, ketuk ikon
  **find_replace**, isi teks pengganti, lalu konfirmasi. Semua kemunculan di
  file yang cocok diganti sekaligus, baik teks biasa maupun **regex**
  (termasuk grup `$1`, `$2`). Bisa case-sensitive, file ditulis aman lewat
  file sementara, dan tab yang sedang terbuka dimuat ulang otomatis.
- **Workbench HTTP (.http) bergaya Postman** — buka file `.http` (atau
  contoh `api.http`) lalu kelola request langsung dari composer: pilih/simpan
  **method & URL**, tab **Params / Headers / Body / Auth**, tambah, duplikat,
  ganti nama, atau hapus request, dan simpan kembali ke file `.http` tanpa
  menghapus komentar maupun variabel `{{nama}}`. Environment dev/staging/prod
  bisa diganti dari layar request, variabel file tampil sebagai chip, dan Auth
  mendukung **Bearer token** serta **Basic auth** (variabel di username/password
  diselesaikan saat dikirim). Respons punya tab **Pretty / Raw / Headers /
  Request**, salin body, serta batas 1 MB agar ringan. Riwayat request
  tersimpan permanen (maksimal 50 entri, body dipotong 64 KB) dengan nilai
  rahasia environment dan header Authorization disamarkan.
- **Dynamic Dev Server** — jalankan proyek web langsung dari HP: serve file
  statis dengan MIME lengkap, redirect folder, **fallback SPA** untuk
  React/Vue, **CORS**, **Basic auth**, **reverse proxy HTTP/WebSocket** per
  prefix (mis. `/api` → server Express, `/ws` → server HMR/socket),
  **HTTPS lokal** dengan sertifikat PEM sendiri, dan
  **log request real-time** (status, durasi, ukuran, remote, target proxy).
  Profil server disimpan per proyek — tambah, duplikat, ganti nama, atau
  hapus profil. **Foreground service Android + notifikasi** menjaga server
  tetap hidup saat aplikasi di background; tombol **Hentikan** tersedia di
  notifikasi. URL localhost/LAN bisa disalin atau langsung dibuka di browser
  dalam aplikasi. Default bind `127.0.0.1` (hanya perangkat sendiri); **CORS**
  hanya mengatur header lintas origin, bukan akses LAN. Pilih **Jaringan lokal
  (0.0.0.0)** atau tombol **Buka ke jaringan lokal** di kartu status untuk
  menampilkan URL IP HP dan mengizinkan perangkat lain di Wi-Fi yang sama;
  akses LAN selalu dikonfirmasi.
- **Node.js tertanam (v1.46)** — profil Dev Server bisa memilih **Node.js
  tertanam** (Node.js Mobile 18.20.4, tanpa Termux/aplikasi tambahan) dan
  menjalankan entry `.js`/`.cjs`/`.mjs` proyek dengan `cwd` di folder kerja,
  `PORT`, `HOST`, `NODE_ENV=development`, dan `NCODE=1`. Proses Node berjalan
  di proses Android terpisah (`:node`) supaya crash/`process.exit` tidak
  mematikan UI; stdout/stderr tampil di tab **Log**, dan notifikasi foreground
  menyediakan tombol **Hentikan**. Butuh `node_modules` yang sudah ada di
  proyek (tidak ada `npm install` di HP); `child_process`, `cluster`, ICU/`intl`,
  debugger V8, dan addon native tidak didukung. Template bawaan **Server HTTP
  Node.js** memakai modul `node:http` tanpa dependensi sehingga langsung jalan
  offline. Mulai v1.46.2 log stdout/stderr ditulis langsung ke file (tidak
  hilang saat error/exit), crash native dicatat sebagai baris `Node.js crash:
  ...`, dan tersedia **Mode kompatibilitas (tanpa JIT)** yang menambahkan
  `--jitless`. PHP/Python/MySQL tetap dijalankan di PC lewat reverse proxy.
  Mulai v1.46.3 status `:node` disinkronkan lintas proses dan dipulihkan dari
  proses `:node` yang benar-benar hidup, sehingga UI tidak salah melaporkan
  "layanan Node.js tidak merespons" saat server masih melayani di browser.
  Mulai v1.46.4 start ulang setelah stop kembali bersih: proses `:node`
  selalu dibuat baru, start yang bersamaan dengan proses lama yang sedang
  berhenti ditunda/diulang otomatis, dan UI memulihkan diri bila layanan
  terlambat hidup.
- **Template Web CRUD Node.js + SQLite (v1.47.0)** — template siap coba untuk
  menguji **Dynamic Dev Server** dan **SQLite Studio** sekaligus. Isinya
  server Node.js tanpa dependensi (`node:http`), REST API `/api/catatan`, UI
  CRUD responsif, dan **SQLite WASM** (`sql.js`, lisensi MIT, dibundel di
  `vendor/`) sehingga tambah/ubah/hapus catatan langsung ditulis ke
  `database/catatan.db`. Tidak perlu `npm install` dan tetap offline; Node.js
  18 bawaan belum punya `node:sqlite`, jadi SQLite dijalankan lewat
  WebAssembly. Saat template dipakai, Ncode otomatis membuat dan mengaktifkan
  profil Dev Server (runtime Node.js, entry `server.js`, folder proyek
  template), jadi cukup buka **Dev Server → Mulai server**. Hentikan server
  dulu sebelum mengedit database yang sama dari **SQLite Studio**.
- **SQLite Studio** — buka file `.db`/`.sqlite`/`.sqlite3` di dalam proyek,
  impor database dari penyimpanan HP, atau buat database baru. Jelajah tabel
  dan view dengan paginasi, jalankan banyak perintah SQL sekaligus di tab
  **Query**, lihat hasil sebagai grid yang bisa digeser, salin hasil sebagai
  CSV, simpan hasil ke file **CSV/JSON/SQL** di folder database (nama
  `<database>-hasil.<ext>`, bernomor otomatis kalau sudah ada), dan buka
  **Riwayat** query per database untuk dipakai lagi. Edit/tambah/hapus baris
  (view dan tabel tanpa rowid/primary key tetap hanya-baca), dan periksa SQL
  skema di tab **Struktur**. Semua query berjalan di isolate terpisah supaya
  UI tidak membeku.
- **SSH / SFTP client** — simpan profil server (kata sandi atau kunci privat
  OpenSSH/RSA dengan passphrase opsional), verifikasi fingerprint host ala
  `known_hosts` dengan peringatan bila berubah, terminal interaktif berwarna
  ANSI lengkap dengan tombol `Ctrl+C`/`Tab`/`Esc`/panah, dan browser SFTP:
  jelajah folder, unduh ke proyek, unggah, buat folder, ganti nama, hapus,
  serta info file. File teks sampai 2 MB bisa **dibuka langsung di editor**;
  setiap penyimpanan otomatis diunggah balik ke server lewat SFTP. Koneksi
  tetap hidup saat berpindah layar. Kalau file di server berubah sejak terakhir
  dimuat, unggahan ditahan dan editor menawarkan **Timpa versi server** atau
  **Muat ulang dari server**. Transfer manual dibatasi 64 MB per file.
- **FTP / FTPS / WebDAV client** — simpan profil FTP, FTPS (TLS eksplisit),
  WebDAV, dan WebDAV HTTPS dengan pengguna/kata sandi Basic, folder awal atau
  prefix URL, serta opsi sertifikat self-signed untuk server pribadi. Browser
  remote mendukung jelajah folder, buat folder, unggah (dengan konfirmasi
  timpa), unduh ke proyek aktif dengan nama unik, ganti nama, dan hapus. FTP
  memakai PASV/EPSV dengan MLSD atau fallback LIST; transfer dibatasi 32 MB
  dan hanya berjalan saat Anda membuka profil dan menekan aksi. Kata sandi
  disimpan di preferensi privat aplikasi (opsional), bukan di file proyek.
- **Terminal lokal** — buka **⋮ → Terminal lokal** dari beranda atau editor,
  atau lewat tombol terminal di toolbar **pratinjau samping** editor, untuk
  menjalankan shell Android langsung di folder proyek. Prompt mengikuti folder
  aktif (`cd`), perintah mendukung pipe/redirect dan warna ANSI, dan riwayat
  perintah **persisten per proyek** bisa dipanggil lagi lintas sesi. Dengan
  keyboard fisik, `Tab` melengkapi nama perintah bawaan dan path file/folder.
  Perintah bawaan: `cd`, `pwd`, `clear`, `open <file>` (langsung membuka
  editor), `history`, dan `exit`. Perintah berjalan di sandbox aplikasi (bukan
  root); aplikasi layar penuh seperti `vim`/`htop` belum didukung karena
  terminal ini belum memakai PTY.
- **Git lokal + remote HTTPS/SSH** — inisialisasi repositori di dalam proyek,
  **stage per file**, commit hanya yang di-stage, branch lokal, amend, batalkan
  commit terakhir, riwayat, diff, dan pulihkan proyek ke commit lama.
  **Clone, fetch, pull (fast-forward atau merge tiga arah), dan push** lewat
  smart HTTP dengan token opsional, atau lewat SSH (`git@host:path` /
  `ssh://user@host/path`) memakai profil SSH yang sudah tersimpan beserta
  verifikasi fingerprint host; token dan ID profil SSH disimpan di penyimpanan
  privat aplikasi (per host), tidak pernah ditulis ke `.git/config` atau file
  proyek. Branch lain bisa digabung dari lembar Branch; merge tanpa konflik
  otomatis membuat commit dua parent, sedangkan konflik ditulis dengan penanda
  `<<<<<<<`/`=======`/`>>>>>>>` untuk diselesaikan lalu di-stage dan
  di-commit, atau dibatalkan. Tag baru ikut terambil saat fetch/clone dan tag
  lokal bisa di-push ke remote. Branch remote yang sudah di-fetch muncul di
  lembar Branch dan bisa diambil menjadi branch lokal sekali ketuk. Berjalan
  offline untuk operasi lokal tanpa binary Git; aturan
  `.gitignore`/`.git/info/exclude`, symlink, mode executable, dan objek pack
  lokal (`git gc`) ikut didukung, sehingga commit tetap kompatibel dengan Git
  biasa. **Deteksi rename** menampilkan file yang dipindah/diganti nama sebagai
  satu perubahan (`Renamed · from ...`) di status, staging, dan riwayat commit.
  **Clone dangkal (depth 1)** tersedia lewat pilihan di form clone, dan tombol
  **Ambil riwayat penuh** di layar Git melengkapi riwayat yang terlewat.
  **Git lanjutan** (v1.37): **stash** (simpan/terapkan/pop/hapus), **alur
  Pull/Merge Request GitHub/GitLab** lewat API dengan token tersimpan (aksi
  eksplisit), **Git LFS lock/unlock + prune** objek lokal, dan **grafik
  riwayat** branch/merge sederhana di tab Riwayat.
  **Git LFS penuh** (`filter=lfs` di `.gitattributes`): clean/smudge saat
  stage, status, diff, checkout, discard, dan restore; objek disimpan lokal
  di `.git/lfs/objects`; clone/pull mengunduh objek yang dirujuk lewat batch
  API dengan verifikasi ukuran + SHA-256, lalu mengganti pointer di working
  tree dengan isi asli; push/pushTag mengunggah objek LFS riwayat baru
  sebelum pack dikirim; kalau unduhan LFS gagal, clone/pull tetap selesai
  dengan pointer dan peringatan, dan banner editor menyediakan tombol
  **Unduh isi LFS** untuk mengunduh ulang. Konflik merge pada file LFS selalu
  ditandai konflik manual (pointer tidak digabung sebagai teks) supaya Anda
  memilih isinya. Token remote hanya dikirim ke endpoint batch LFS; URL
  unduh/unggah memakai header aksi dari server dan header sensitif dibuang
  saat redirect lintas host.
  Nama/email author bisa diatur dari layar Git.
- **Environment HTTP** — simpan base URL, token, dan variabel lain untuk
  **Development / Staging / Production**. Pilih environment dari layar HTTP
  client; nilainya menimpa variabel file tanpa mengedit `.http`. Variabel
  bertanda **Rahasia** disamarkan di UI, tidak ditulis ke file proyek, dan
  nilai aslinya tidak muncul di ringkasan request.
- **Template proyek** — HTML+CSS+JS, landing page, Markdown, Python, Server
  HTTP Node.js, dan aplikasi Flutter. Template membuat folder baru tanpa
  menimpa file yang sudah ada.
- **Snippet buatan sendiri** — simpan potongan kode dengan kata kunci, bahasa,
  dan penanda kursor `$0`. Snippet muncul di autocomplete bersama saran bawaan.
- **Plugin + perintah sandbox** — **Pengaturan → Plugin** punya katalog
  **Plugin tersedia** berisi plugin resmi bawaan Ncode (tema, snippet web,
  template proyek, perintah teks sandbox, dan **Alat API Ncode** yang memakai
  API host dengan izin) yang bisa dipasang dan dihapus
  kapan saja untuk dikembalikan ke katalog. Kamu juga tetap bisa **Impor
  plugin sendiri** berupa ZIP berisi `plugin.json` untuk menambah tema editor,
  snippet, template proyek, dan perintah **Ncode Script** (`.ncs`), atau
  mencampur keduanya. Plugin terpasang bisa dinonaktifkan, ditimpa, atau
  dihapus. Script berjalan di sandbox murni Dart tanpa akses jaringan atau
  proses; API host (`editor`, `ui`, `workspace` baca-saja, `clipboard`) hanya
  aktif sesuai izin yang diminta plugin di `permissions` dan ditampilkan di
  detail plugin. Plugin tidak menyentuh file proyek sampai kamu memilih
  template plugin atau menjalankan perintahnya.
- **Riwayat file lokal** — snapshot otomatis setiap kali file disimpan
  (maksimal tiap 45 detik, 20 snapshot per file). Menu **Riwayat file**
  menampilkan **diff** antara snapshot dan isi editor, lengkap dengan jumlah
  baris ditambah/dihapus, lalu bisa dipulihkan (tetap bisa di-undo).
- **Impor / ekspor proyek** — impor file, folder, atau ZIP ke workspace;
  ekspor seluruh workspace sebagai ZIP lalu bagikan lewat aplikasi lain.
  Kompresi berjalan di **latar** dengan progres per file dan tombol batal,
  jadi aplikasi tidak macet walau proyeknya besar. File `.git`,
  `node_modules`, `build`, dan folder sejenis dilewati.
- **Emmet-lite** — ketik `!` lalu pilih saran untuk boilerplate HTML5, atau
  `div.container`, `ul>li*3`, `a#home.link`, `input:text`, dan sejenisnya.
  Ada juga tombol **perluas Emmet** di toolbar HTML.
- **Baris tombol cepat** (`Tab`, panah kiri/kanan/atas/bawah, `{}`, `[]`,
  `< >`, `=`, `;`, kutip, dll) muncul otomatis saat keyboard terbuka — penting
  karena keyboard HP tidak punya tombol `Tab` atau panah.
- **Pintasan keyboard fisik** — dengan keyboard Bluetooth/USB: `Ctrl+S`
  simpan, `Ctrl+Z` / `Ctrl+Shift+Z` / `Ctrl+Y` undo/redo, `Ctrl+F` / `Ctrl+H`
  cari & ganti (fokus otomatis ke kolom cari), `F3` / `Shift+F3` hasil
  berikutnya/sebelumnya, `Esc` tutup pencarian, `Ctrl+P` quick open,
  `Ctrl+Shift+F` cari di proyek, `Ctrl+G` lompat ke baris, `Ctrl+D` duplikat
  baris, `Ctrl+Shift+K` hapus baris, `Alt+↑` / `Alt+↓` pindah baris,
  `Ctrl+Enter` / `Ctrl+Shift+Enter` sisipkan baris di bawah/atas, `Ctrl+/`
  komentar, `Alt+Shift+F` rapikan dokumen, `F12` ke definisi, `Shift+F12` cari
  referensi, `F2` ganti nama simbol, `Ctrl+Tab` /
  `Ctrl+Shift+Tab` pindah tab, `Ctrl+W` tutup tab, `Ctrl+=` / `Ctrl+-` /
  `Ctrl+0` ukuran font editor, dan `Alt+Z` word wrap. Pintasan edit hanya aktif saat fokus di
  editor supaya tidak mengganggu kolom cari. Menu **⋮ → Pintasan keyboard**
  menampilkan daftar lengkapnya.
- **Bilah status editor** — menampilkan baris/kolom kursor, jumlah karakter
  terpilih, jumlah baris dokumen, dan bahasa aktif; ikut berubah saat kursor
  bergerak atau seleksi berubah.
- **Syntax highlighting** untuk 20+ bahasa (HTML, CSS, SCSS, JS, JSX, TS,
  TSX, JSON, Dart, Python, Java, Kotlin, C#, C/C++, PHP, SQL, Shell, Markdown,
  YAML, Go, Rust, Swift, Ruby). Tag dan atribut JSX/TSX disorot terpisah dari
  kode sekitarnya.
- **Autocomplete offline**:
  - tag HTML & atribut (sadar konteks: di dalam tag vs atribut),
  - tag, komponen, dan atribut JSX/TSX (`className`, `onClick`, `htmlFor`,
    `key`, `ref`, `style`, dan lainnya) beserta snippet komponen/hook,
  - properti CSS,
  - kata kunci + snippet setiap bahasa,
  - simbol yang sudah ada di dokumen,
  - **semantik offline lintas file**: indeks simbol proyek (fungsi, class,
    variabel, import, komponen JSX/TSX, selector CSS) tanpa server; simbol
    dari file lain muncul dengan detail path/baris,
  - **pelengkapan path import** relatif (`import ... from './uti`, `require`)
    dengan ekstensi `.ts`/`.tsx` dilepas otomatis sesuai bahasa,
  - **member `obj.` / `this.`** dari class lokal, variabel bertipe, import
    lintas file, dan kamus member bawaan (`console`, `document`, `window`,
    `Math`, `JSON`, `Promise`, `localStorage`, dll.),
  - **selector CSS** (`.kelas`, `#id`) serta atribut `class`/`className`/`id`
    di HTML/JSX/TSX disarankan dari selector dan pemakaian di proyek,
  - **Ke definisi** lewat tombol toolbar, menu **⋮ → Ke definisi**, atau
    `F12` dengan keyboard fisik (fungsi lokal/import/member/CSS),
  - **Cari referensi** lewat menu **⋮ → Cari referensi** atau `Shift+F12`:
    semua pemakaian simbol lintas file dikelompokkan per file dengan nomor
    baris/kolom dan lencana **Deklarasi**; ketuk untuk melompat,
  - **Ganti nama simbol** lewat menu **⋮ → Ganti nama simbol** atau `F2`:
    validasi nama, ringkasan jumlah file/kemunculan, lalu mengganti di semua
    file proyek (termasuk tab terbuka yang belum disimpan), memperbarui indeks,
    dan mencatat snapshot **Riwayat file** lebih dulu supaya bisa dipulihkan,
  - snippet dengan penanda kursor (`div`, `html5`, `flex-center`, `fetch`,
    `tryc`, `ifmain`, dll) dan **tab stop snippet** (`$1`, `${1:nama}`,
    `$0`) dengan bilah navigasi Tab/Berikutnya/Selesai di editor.
- **Live preview** lewat server HTTP lokal:
  - HTML dimuat apa adanya (CSS/JS/gambar relatif tetap jalan),
  - file JS dijalankan dengan panel **console output**,
  - panel **console** menangkap log halaman dan bisa difilter per level,
  - viewport bisa dipersempit ke 360 px / 768 px untuk cek layout HP/tablet,
  - CSS, JSON, dan teks punya halaman pratinjau sendiri,
  - **Markdown dirender** jadi HTML (heading, tabel, code block, kutipan),
  - **auto-reload** setiap file disimpan,
  - file statis/media mendukung **`HEAD` + `Range`** (`206`/`416`) dengan
    streaming, jadi video/audio bisa di-seek tanpa memuat seluruh file.
- **Tema editor** (Monokai, Atom One Dark, Dracula, Nord, Night Owl, dll),
  ukuran font, word wrap, tema terang/gelap.

### Pohon proyek saat mengedit

- Di HP: ketuk ikon **pohon** di kanan atas editor (atau geser dari tepi kiri)
  untuk membuka panel proyek.
- Di tablet/landscape (lebar ≥ 900 px): panel proyek tampil permanen di kiri.
- Ketuk file untuk membuka tab. Tombol **⋮** di setiap baris (atau tekan
  lama) membuka aksi item: **Ganti nama**, **File baru di folder ini** /
  **Folder baru di folder ini** (khusus folder), **Pindah ke…**,
  **Salin ke…**, dan **Hapus**.
- Tombol **File baru** / **Folder baru** di atas daftar juga membuka dialog
  dengan pilihan **Folder tujuan**, jadi file/folder baru bisa dibuat di
  folder mana pun tanpa keluar dari panel editor.

### Cari, ganti, dan Emmet

- **Quick open:** ikon kaca pembesar di app bar (beranda maupun editor), lalu
  ketik potongan nama file. Huruf tidak harus berurutan rapat.
- **Terakhir dibuka:** ikon jam di app bar beranda menampilkan 20 file terakhir
  beserta waktunya; ketuk untuk membuka lagi. Daftarnya bisa dibersihkan.
- **Lanjutkan sesi:** tab yang masih terbuka dipulihkan otomatis saat aplikasi
  dibuka lagi. Kartu "Lanjutkan sesi" di beranda membuka kembali editornya.
- **Lompat ke baris:** menu **⋮ → Lompat ke baris** di editor. Nomor baris
  divalidasi terhadap jumlah baris dokumen.
- **Ke definisi:** letakkan kursor pada simbol lalu ketuk tombol panah di
  toolbar, pilih **⋮ → Ke definisi**, atau tekan `F12` dengan keyboard fisik.
  Resolver offline mengikuti deklarasi lokal, import/member lintas file, dan
  class/id CSS dari atribut HTML/JSX; definisi di file lain dibuka pada posisi
  simbolnya.
- **Cari referensi:** letakkan kursor pada nama fungsi, variabel, member,
  class/id CSS, atau atribut `class`/`className`/`id`, lalu pilih
  **⋮ → Cari referensi** atau `Shift+F12`. Lembar referensi mengelompokkan
  kemunculan per file (komentar dan string diabaikan) dan menandai
  deklarasinya; ketuk salah satu untuk melompat tepat ke barisnya.
- **Ganti nama simbol:** pilih **⋮ → Ganti nama simbol** atau `F2`, isi nama
  baru, periksa ringkasan file/kemunculan, lalu konfirmasi. Ncode mengganti
  identifier script di semua file, atau selector CSS `.kelas`/`#id` beserta
  atribut HTML/JSX-nya, memperbarui tab yang terbuka dan indeks proyek, serta
  menyimpan snapshot sebelum perubahan ke **Riwayat file**. Rename bersifat
  heuristik (tanpa type checker): nama baru ditolak jika tidak valid, sama,
  atau sudah dipakai simbol lain.
- **Duplikat baris & komentar baris:** menu **⋮ → Duplikat baris** dan
  **Komentari / buka komentar baris**. Komentar mengikuti sintaks bahasa
  (`//`, `#`, `--`, atau `<!-- -->`), baris kosong dilewati, dan perubahan
  tetap bisa di-undo.
- **Ukuran font:** atur lewat slider **Pengaturan → Editor**.
- **Find & replace:** ikon `search` di toolbar editor. Ketik kata kunci, lalu
  gunakan panah atas/bawah, **Ganti**, atau **Semua**. Tombol **Aa** untuk
  case-sensitive dan **.*** untuk regex.
- **Emmet:** di file HTML, ketik `!` lalu pilih saran **Emmet: !** untuk
  boilerplate HTML5. Contoh lain: `div.container`, `ul>li*3`, `a#home.link`,
  `input:text`. Tombol **auto_fix** di toolbar juga bisa memperluas singkatan
  yang sudah diketik.

### Rapikan dokumen & proyek

- **Rapikan dokumen:** tombol format di toolbar editor merapikan HTML, CSS,
  SCSS, JSON, JavaScript, TypeScript, JSX, dan TSX. Formatter JSX/TSX
  mempertahankan teks, atribut, komentar, dan ekspresi `{...}`; operator
  perbandingan dan generic TypeScript tidak dianggap tag. Hasilnya bisa
  di-undo.
- **Rapikan seluruh proyek:** pilih **⋮ → Rapikan seluruh proyek** dari
  beranda atau editor. Setelah konfirmasi, perubahan editor disimpan lebih
  dulu, semua file yang didukung dirapikan, lalu ringkasan menampilkan daftar
  file yang berubah dan file yang gagal. File biner, file > 512 KB, dan bahasa
  yang belum didukung (mis. Python/Dart) dilewati tanpa diubah. Tab yang
  terbuka untuk file berubah dimuat ulang otomatis.

### Terminal lokal

- Buka **⋮ → Terminal lokal** dari beranda atau editor. Terminal mulai di akar
  proyek; gunakan `cd` untuk berpindah folder. Prompt dan judul layar
  menampilkan folder aktif.
- Perintah dijalankan lewat shell Android (`/system/bin/sh -c`) di dalam folder
  proyek, jadi `ls`, `cat`, `grep`, `find`, `cp`, `mv`, `rm`, script `.sh`,
  pipe (`|`), dan redirect (`>`, `>>`) bekerja selama utilitasnya tersedia di
  perangkat.
- Tombol **Hentikan** menghentikan perintah yang sedang berjalan. Tombol
  riwayat membuka daftar perintah sebelumnya; ketuk salah satu untuk mengisi
  kolom input lagi. Riwayat disimpan **persisten per folder proyek** (200
  perintah terakhir di preferensi privat aplikasi), jadi tetap ada setelah
  terminal ditutup atau aplikasi dibuka kembali.
- **Keyboard fisik**: `↑`/`↓` menelusuri riwayat, `Tab` melengkapi nama
  perintah bawaan atau path file/folder di folder aktif (folder ditampilkan
  lebih dulu; nama berisi spasi otomatis dikutip; kalau ada beberapa pilihan
  muncul daftar untuk dipilih), `Ctrl+C` menghentikan perintah/batalkan input,
  `Ctrl+L` membersihkan layar, dan `Ctrl+U` menghapus baris input. Menu **⋮**
  menyediakan salin semua output, bersihkan layar, riwayat, pintasan keyboard,
  dan kembali ke akar proyek.
- Di **pratinjau samping editor** (tombol split di app bar editor), toolbar
  pratinjau punya tombol **Terminal lokal** yang membuka terminal langsung di
  panel pratinjau. Sesi terminal tetap hidup saat berpindah kembali ke
  pratinjau. Tombol **Console** (ikon daftar) tetap khusus untuk log
  JavaScript. Di layar pratinjau penuh, tombol terminal membuka terminal layar
  penuh.
- `open <file>` membuka file langsung di editor. Saat dijalankan dari terminal
  panel, file dibuka di tab editor yang sama; dari terminal layar penuh, editor
  dibuka di layar baru. Perintah shell yang mengubah file akan menyimpan tab
  editor dulu, lalu memuat ulang tab lokal yang berubah dan menyegarkan pohon
  proyek.
- Terminal **bukan PTY penuh**. Python, Node.js, dan Git tidak disertakan
  Android; `vim`, `htop`, dan aplikasi layar penuh lain belum bisa dipakai.
  Perintah berjalan dengan izin sandbox aplikasi, bukan akses root.

### Multi-proyek

- Ketuk **nama proyek** di bawah judul Ncode pada app bar beranda, atau pilih
  **⋮ → Ganti proyek** / **Pengaturan → Proyek**.
- **Proyek baru** membuat folder baru di penyimpanan internal aplikasi dan
  langsung membukanya. Menu titik tiga pada setiap proyek bisa dipakai untuk
  **ganti nama**, **duplikat** (salinan cepat tanpa `.git`/`node_modules`),
  atau **hapus** (file ikut terhapus permanen).
- **Proyek dari folder** (ikon folder di layar Proyek) memilih folder dari
  penyimpanan HP lewat SAF, menyalin isinya dengan progres, lalu membuka
  proyek baru dengan nama folder tersebut. Folder sumber tidak diubah. Cocok
  untuk membawa proyek dari aplikasi lain; untuk proyek besar, lebih cepat
  memakai **Impor ZIP**.
- **Clone dari remote** (ikon awan di layar Proyek atau tombol di layar Git
  saat proyek belum punya repo) meng-clone repositori Git HTTPS menjadi proyek
  baru di folder internal aplikasi. Isi URL, username opsional (bawaan
  `x-access-token`), token opsional, dan nama proyek opsional; branch default
  langsung di-checkout. Kalau clone gagal, folder proyek dibersihkan lagi.
  Clone remote kosong tetap membuat repo lokal kosong tanpa file sambutan.
- Proyek bawaan bernama **Proyek utama**. Proyek ini tidak bisa dihapus dan
  tetap memakai folder `Ncode` lama, jadi memperbarui aplikasi tidak
  memindahkan atau menghilangkan file yang sudah ada.
- Tab yang terbuka disimpan per proyek. Saat berpindah proyek, perubahan
  yang belum tersimpan disimpan dulu, lalu tab proyek tujuan dipulihkan.
- Ingin memindahkan proyek ke perangkat lain? Buka proyek tersebut lalu
  gunakan **⋮ → Ekspor ZIP**.

### Proyek, template, impor, snippet, dan plugin

Menu **⋮** di beranda dan editor sekarang ringkas: aksi yang sering dipakai
untuk konteks saja (ganti proyek, cari di proyek, terminal lokal, riwayat file,
lompat ke baris, duplikat/komentar baris, perintah plugin, pintasan keyboard,
pengaturan, tutup semua tab). Alat proyek dan aksi proyek pindah ke
**Pengaturan**:

- **Alat proyek** di **Pengaturan → Alat proyek**: Git lokal, SQLite Studio,
  SSH / SFTP, Snippet saya, dan daftar file HTTP.
- **Aksi proyek** di **Pengaturan → Workspace**: Proyek (ganti proyek), Proyek
  dari template, Impor folder/file/ZIP, Ekspor ZIP, Rapikan seluruh proyek,
  dan Buat proyek contoh.
- **Cari di proyek** — ketik kata kunci; aktifkan **Aa** untuk case-sensitive
  atau ikon regex untuk pola. Ketuk hasil untuk langsung membuka file.
- **Ganti di proyek** — setelah hasil muncul, ketuk ikon **find_replace** di
  kanan atas. Isi teks pengganti (atau **pola pengganti** kalau mode regex
  aktif; gunakan `$1`, `$2`, dst. untuk grup), centang **Bedakan huruf
  besar/kecil** bila perlu, lalu **Ganti**. Dialog menjelaskan berapa
  file/hasil yang akan diubah; hasil pencarian yang dipotong akan diberi
  peringatan. File yang sedang terbuka disimpan dulu, lalu dimuat ulang dari
  disk agar isinya tidak menimpa hasil penggantian.
- **Proyek dari template** — **Pengaturan → Workspace → Proyek dari
  template**; pilih template; folder baru dibuat di workspace. Template
  **Web CRUD Node.js + SQLite** langsung membuat profil Dev Server Node.js
  yang aktif, jadi setelah folder dibuat cukup buka **Dev Server → Mulai
  server**. Database `database/catatan.db` dipakai langsung oleh CRUD (SQLite
  WASM) dan tetap bisa dibuka di **SQLite Studio** saat server dihentikan.
- **Snippet saya** — **Pengaturan → Alat proyek → Snippet saya** untuk
  menambah, mengedit, atau menghapus snippet. Contoh: kata kunci `logx`, isi
  `console.log($0);`.
- **Kelola plugin** — **Pengaturan → Plugin → Kelola plugin**. Di layar plugin
  ada bagian **Plugin tersedia** (plugin resmi bawaan Ncode: tema, snippet,
  template, perintah teks, dan **Alat API Ncode**) dengan tombol **Pasang**,
  serta bagian **Plugin
  terpasang** untuk menonaktifkan, menghapus/uninstal, atau melihat detail.
  Plugin bawaan yang dihapus akan kembali muncul di daftar tersedia tanpa perlu
  internet. Ketuk **Impor plugin** untuk memakai ZIP buatan sendiri yang
  berisi `plugin.json` di akar atau di dalam satu folder pembungkus. Format
  singkat:

  ```json
  {
    "id": "com.contoh.senja",
    "name": "Paket Senja",
    "version": "1.0.0",
    "author": "Nama Anda",
    "permissions": ["editor:write", "ui:notify"],
    "contributes": {
      "themes": ["themes/senja.json"],
      "snippets": ["snippets/contoh.json"],
      "templates": ["templates/starter.json"]
    }
  }
  ```

  Tema memakai warna `#RRGGBB`/`#AARRGGBB` di `background`, `foreground`, dan
  `styles` (mis. `keyword`, `string`, `comment`); snippet berisi daftar
  `label`/`body`/`language`; template berisi `id`/`name`/`folderName`/`files`.
  Contoh lengkap muncul di dialog **Format plugin** dalam aplikasi. Plugin
  tema langsung masuk daftar **Tema editor**, snippet masuk autocomplete dan
  daftar snippet, dan template masuk **Proyek dari template**.

  Izin yang dikenal (opsional, tampil di detail plugin):

  | Izin | Kemampuan |
  |---|---|
  | `editor:write` | `editor.insert`, `replaceSelection`, `deleteSelection`, `setSelection`, `selectAll`, `lineAt`, baca `editor.text`/`selection*`/`length` |
  | `ui:notify` | `ui.notify(pesan)` (maks. 20 pesan) |
  | `workspace:read` | `workspace.listFiles()` dan `workspace.readText(path)` (hanya file proyek, baca-saja, tanpa symlink/biner, maks. 128 KB per file dan 24 panggilan) |
  | `clipboard:write` | `clipboard.write(teks)` (maks. 256 KB) |

  `ui.confirm(pesan)` tidak butuh izin: script dijeda, host menampilkan dialog
  konfirmasi, lalu menjalankan ulang script dengan jawaban `true` bila kamu
  menyetujui (atau membatalkan perintah bila tidak). Izin yang tidak dikenal
  ditolak saat impor.

  Saat perintah dari plugin berizin pertama kali dijalankan, Ncode meminta
  persetujuan lewat dialog **Izinkan plugin "…"?** yang mendaftar izinnya;
  persetujuan disimpan per plugin + rangkaian izin, jadi tidak ditanya berulang
  kali. Plugin yang diperbarui, dihapus, atau diminta izinnya berubah akan
  ditanya lagi. Plugin bawaan **Alat API Ncode** (`ncode.perintah.api`) adalah
  contoh siap pakai: urutkan baris via `editor`, balik urutan baris dengan
  `ui.confirm`, salin daftar file proyek, dan salin isi `README.md`.

- **Perintah plugin (Ncode Script)** — tambahkan `commands` di
  `contributes`:

  ```json
  "commands": [
    {
      "id": "urutkan-baris",
      "name": "Urutkan baris",
      "description": "Urutkan baris dokumen A-Z",
      "script": "scripts/urutkan.ncs"
    }
  ]
  ```

  Contoh `scripts/urutkan.ncs`:

  ```js
  let lines = text.lines();
  lines.sort();
  return { text: lines.join("\n"), message: "Baris diurutkan." };
  ```

  Dengan API host (butuh izin di `permissions`):

  ```js
  // "permissions": ["editor:write", "ui:notify"]
  let lines = editor.text.lines();
  lines.sort();
  editor.selectAll();
  editor.replaceSelection(lines.join("\n"));
  ui.notify("Baris diurutkan.");
  ```

  Perintah aktif muncul di **⋮ → Perintah plugin** saat editor terbuka.
  Script menerima variabel `text`, `selection`, `selectionStart`,
  `selectionEnd`, `language`, dan `fileName`; boleh memakai `let`/`const`,
  `if`/`else`, `while`, `for`, `for-of`, fungsi + rekursi, array, objek,
  operator umum, metode teks/daftar/objek (`split`, `trim`, `slice`,
  `replaceAll`, `push`, `sort`, `map`, `filter`, `join`, dll.), serta builtin
  `len`, `lines`, `range`, `str`, `fail`. Kembalikan string (mengganti seluruh
  teks) atau objek `{ text, message }`; hasil edit dari `editor.*` dipakai
  otomatis bila script tidak mengembalikan apa pun. Perubahan teks bisa
  di-undo. Batas sandbox: 200.000 langkah, 750 ms, kedalaman fungsi 64, teks
  2 juta karakter, tanpa `eval`/import/akses jaringan/proses, dan akses
  workspace hanya baca file proyek sesuai izin `workspace:read`.
- **Riwayat file** (khusus editor) — pilih snapshot untuk melihat **diff**
  baris per baris terhadap isi editor, lalu **Pulihkan**. Pemulihan tetap
  bisa di-undo.
- **Impor folder / Impor file / Impor ZIP** — menyalin proyek ke workspace.
  Impor folder memakai **Storage Access Framework (SAF)**, jadi seluruh isi
  folder (termasuk subfolder) ikut tersalin di Android 11+ tanpa izin
  "semua file".
- **Ekspor ZIP** — membuat ZIP workspace di isolate latar (progres file +
  ukuran, bisa dibatalkan) lalu membuka dialog berbagi. File setengah jadi
  dihapus otomatis kalau ekspor gagal atau dibatalkan.
- **HTTP client / workbench** — buka **⋮ → HTTP client** untuk memilih file
  `.http`, atau buka file `.http` di editor lalu pilih **⋮ → HTTP request**.
  Contoh isi:

  ```http
  @baseUrl = https://jsonplaceholder.typicode.com

  ### Ambil posting
  GET {{baseUrl}}/posts?_limit=3
  Accept: application/json

  ### Buat posting
  POST {{baseUrl}}/posts
  Content-Type: application/json

  { "title": "Halo", "userId": 1 }
  ```

  Dari composer, pilih request lewat dropdown di atas (ikon **+** menambah
  request, menu **⋮** untuk duplikat, ganti nama, atau hapus). Edit method,
  URL, **Params**, **Headers**, **Body** (termasuk **Rapikan JSON**), dan
  **Auth** (Tanpa auth, Bearer token, atau Basic auth). URL dan parameter
  tersinkron dua arah, dan perubahan disimpan balik ke file `.http` dengan
  tombol **Simpan**; variabel `{{nama}}`, komentar, serta deklarasi `@var`
  tetap utuh di file, sedangkan nilai environment/rahasia tidak ikut tertulis.
  Sebelum keluar dengan perubahan belum tersimpan, aplikasi menawarkan
  **Simpan / Buang perubahan / Batal**.

  Pilih environment dari dropdown/chip di layar; variabel file yang sudah
  ditimpa environment tampil sebagai chip. Tekan **Kirim request**; panel
  respons menampilkan status, durasi, ukuran, dan tab **Pretty / Raw /
  Headers / Request** (body JSON dirapikan otomatis, body bisa disalin, dan
  request yang dikirim menampilkan URL, environment, header, serta body).
  Setiap request tersimpan ke **riwayat persisten** di penyimpanan privat
  aplikasi (maksimal 50 entri; body respons dibatasi 64 KB; nilai rahasia
  environment dan header Authorization disamarkan); riwayat bisa dibuka,
  dihapus satu per satu, atau dibersihkan semua. Body respons dibatasi 1 MB.
  **File .http baru** (ikon dokumen di kanan atas) membuat file request
  sendiri dengan nama dan isi awal pilihan: GET sederhana, POST JSON, atau
  kerangka kosong. Tombol **Buat contoh api.http** tetap tersedia kalau
  workspace belum punya file `.http`.
- **Dynamic Dev Server** — buka **⋮ → Dev server** (atau **Pengaturan →
  Server**). Layar ini punya dua tab: **Server** untuk konfigurasi dan **Log**
  untuk request yang masuk.

  1. Pilih atau buat **profil server**. Setiap proyek punya daftar profil
     sendiri; menu **⋮** di samping dropdown bisa menambah, menduplikasi,
     mengganti nama, atau menghapus profil.
  2. Atur **Port** (bawaan 8080), **Folder root** relatif proyek (`.`,
     `public`, atau `dist`), dan **Alamat bind**:
     **Lokal (127.0.0.1)**, **Jaringan lokal (0.0.0.0)**, atau **Alamat
     kustom**. Akses non-localhost menampilkan peringatan keamanan sebelum
     server dinyalakan. Untuk dibuka dari HP/perangkat lain di Wi-Fi yang
     sama, pilih **Jaringan lokal (0.0.0.0)** — bukan CORS.
  3. Nyalakan **Fallback SPA** agar path tanpa ekstensi (mis.
     `/dashboard/pengguna`) diarahkan ke `index.html` untuk React/Vue.
     Aktifkan **CORS** bila frontend dan API berbeda origin; preflight
     `OPTIONS` dijawab otomatis. CORS tidak membuka server ke perangkat lain;
     atur **Alamat bind** untuk itu. Aktifkan **Basic auth** untuk mewajibkan
     username/password pada semua request.
  4. **Reverse proxy**: tambahkan aturan prefix path → URL target. Contoh
     `/api` → `http://127.0.0.1:3000` dengan **Buang prefix path** aktif
     membuat `/api/users` diteruskan sebagai `/users`; kalau dimatikan,
     path `/api/users` dipertahankan. Aturan dengan prefix paling spesifik
     menang. Header `X-Forwarded-For`, `X-Forwarded-Proto`, dan
     `X-Forwarded-Host` ikut dikirim. Upgrade **WebSocket** (`ws://`/`wss://`)
     pada prefix yang cocok juga diteruskan dua arah, termasuk subprotocol,
     query, cookie, dan header non-hop-by-hop; target `http` menjadi `ws` dan
     target `https` menjadi `wss`.
  5. **HTTPS lokal (opsional)**: isi path sertifikat dan private key PEM
     relatif terhadap folder proyek (mis. `certs/dev-cert.pem` dan
     `certs/dev-key.pem`). Biarkan kosong untuk HTTP biasa. Ncode tidak
     membuat sertifikat sendiri.
  6. Tekan **Mulai server**. Kartu status menampilkan URL localhost dan semua
     alamat IPv4 LAN yang terdeteksi saat bind ke jaringan lokal; kalau masih
     lokal, tersedia tombol **Buka ke jaringan lokal** untuk berpindah bind
     dan mulai ulang. Ketuk ikon salin per URL, **Salin semua URL**, atau
     **Buka di browser** untuk membuka server di WebView dalam
     aplikasi. Browser in-app punya kolom URL, jadi path seperti
     `/dashboard` atau `/api/posts/1` bisa dibuka langsung.
  7. Setelah mengubah konfigurasi, tekan **Mulai ulang** di kartu status untuk
     menerapkan perubahan tanpa berhenti lalu mulai manual.
  8. Buka tab **Log** untuk melihat request terbaru (maksimal 200): method,
     path, status, durasi, ukuran, remote, user-agent, dan target proxy. Ketuk
     baris untuk detail, lalu **Salin log** atau **Salin URL**. Tombol
     **Bersihkan** menghapus log di sesi itu.

  **Mode Node.js tertanam (v1.46)**: ubah **Jenis server** menjadi **Node.js
  tertanam**, lalu isi **Folder kerja** (cwd, mis. `.` atau `backend`), **Entry
  Node** (`server.js`, `src/index.js`, dst.), dan **Argumen Node** opsional.
  Aplikasi Node sebaiknya membaca `process.env.PORT` dan `process.env.HOST`
  karena Ncode mengisi `PORT`, `HOST`, `NODE_ENV=development`, dan `NCODE=1`.
  Pastikan `node_modules` sudah ada di proyek — Ncode tidak menjalankan `npm
  install` di HP. Template bawaan **Server HTTP Node.js** hanya memakai modul
  `node:http` sehingga bisa langsung dijalankan tanpa dependensi. Template
  **Web CRUD Node.js + SQLite** menambahkan UI CRUD + REST API, otomatis
  menyiapkan profil Dev Server, dan menjalankan SQLite lewat WebAssembly
  (`sql.js`) sehingga CRUD langsung menulis ke `database/catatan.db` meski
  Node.js 18 belum punya `node:sqlite`. Opsi khusus
  file statis (fallback SPA, CORS, Basic auth, HTTPS, reverse proxy) tidak
  dipakai di mode ini. Tab **Log** berubah menjadi konsol Node (stdout/stderr);
  stdout/stderr ditulis langsung ke file log sehingga pesan error terakhir tetap
  tersimpan saat Node keluar atau crash, dan crash native ditandai baris
  `Node.js crash: ...`. Proses berjalan di proses Android `:node` terpisah
  sehingga `process.exit()` atau crash tidak mematikan editor. Jika Node
  langsung berhenti/crash di perangkat tertentu, aktifkan **Mode kompatibilitas
  (tanpa JIT)** yang menambahkan flag `--jitless`. Batasan nodejs-mobile:
  `child_process`, `cluster`, `intl`/ICU, debugger V8, dan addon native tidak
  tersedia; modul npm murni JavaScript yang sudah terpasang tetap bisa dipakai.

  Saat server berjalan, notifikasi **Ncode Dev Server** muncul (Android 13+
  meminta izin notifikasi). Tombol **Hentikan** di notifikasi mematikan
  server. Jika aplikasi ditutup paksa oleh sistem, foreground service
  membantu menjaga proses tetap hidup; tetap matikan server lewat tombol
  **Hentikan** bila sudah selesai agar baterai tidak terpakai.

  File tersembunyi dan folder seperti `.git`, `.env`, `.dart_tool`, dan
  `.vscode` tidak pernah disajikan. Symlink yang mengarah keluar folder
  proyek juga ditolak, dan URL traversal `..` diblokir. Ini bukan pengganti
  server produksi: jangan memakai Basic auth dengan password yang sama
  seperti akun penting, dan jangan membuka server ke internet publik.
- **Git lokal** — buka **Pengaturan → Alat proyek → Git lokal**. Tekan **Inisialisasi Git** sekali
  per proyek; Ncode membuat `.git` dengan branch `main` dan `.gitignore`
  awal.

  Alur hariannya seperti Git biasa:

  1. File baru muncul di **Belum dilacak**; file yang berubah di
     **Belum di-stage**.
  2. Ketuk ikon **+** pada file, atau **Stage semua**, untuk memasukkannya ke
     staging area. File ter-stage muncul di bagian **Ter-stage**.
  3. Isi **Pesan commit**, lalu **Commit N file**. Hanya isi staging area
     yang masuk commit; file lain tetap belum di-stage.
  4. Ketuk file untuk melihat **diff**: file di disk dibanding index, atau
     index dibanding commit terakhir.
  5. **Unstage** mengeluarkan file dari staging tanpa mengubah isinya.
     **Buang perubahan** mengembalikan file ke versi index; file yang belum
     dilacak bisa dihapus.

  Fitur lanjutan:

  - Ketuk nama branch di judul (atau ikon cabang) untuk **pindah branch**,
    **buat branch**, **gabungkan branch lain ke branch aktif** (ikon merge),
    dan **hapus branch**. Branch yang belum digabung butuh konfirmasi hapus
    paksa. Checkout aman: perubahan pada file terlacak diblokir, file
    untracked boleh ikut selama tidak bentrok, file yang diabaikan tidak
    tertimpa, dan perpindahan file ↔ folder ditangani dengan benar.
    **Branch remote** yang sudah di-fetch tampil di lembar yang sama; ketuk
    untuk membuat branch lokal lalu berpindah ke sana (tab editor ditutup
    supaya tidak menimpa file baru).
  - **Merge & konflik**: branch yang digabung tanpa konflik langsung menjadi
    merge commit dua parent. Kalau ada konflik, kartu **Merge belum selesai**
    muncul di tab Perubahan, file teks berkonflik ditulis dengan penanda Git
    standar (`<<<<<<< HEAD`, `=======`, `>>>>>>> nama-branch`), dan pesan
    commit terisi otomatis. Edit file lewat menu file/editor, kembali ke Git,
    lalu ketuk **Tandai selesai** pada file tersebut (atau **Stage semua**);
    ulangi untuk semua konflik sampai tombol **Selesaikan merge** aktif, lalu
    commit untuk membuat merge commit. **Batalkan merge** mengembalikan file
    dan index ke commit terakhir. Tab editor ditutup saat merge mengubah file
    supaya isi lama tidak menimpa hasil merge.
  - Di lembar yang sama ada bagian **Tag** untuk melihat tag lokal, membuat
    **tag ringan** atau **tag beranotasi** (dengan pesan), serta menghapus tag.
    Tag juga bisa dibuat langsung dari commit tertentu di tab **Riwayat**;
    nama tag yang menempel tampil di bawah commit tersebut. Fetch/pull/clone
    otomatis mengambil tag baru dari remote tanpa menimpa tag lokal bernama
    sama; ketuk ikon **awan** di samping tag untuk mengirim tag ke remote
    (tag dengan nama sama tetapi isi berbeda ditolak kecuali push paksa).
  - Git lokal menghormati `.gitignore` dan `.git/info/exclude`, termasuk
    negasi `!`, pola folder, serta `*`/`?`/`**`/`[...]`; file yang sudah
    dilacak tetap aman walau cocok dengan pola ignore. Symlink dan mode
    executable dipertahankan, checksum/index rusak ditolak tanpa merusak file
    kerja, dan objek dari pack lokal (`git gc`) bisa dibaca.
  - Menu **⋮** berisi **Stage semua**, **Unstage semua**, **Amend commit
    terakhir**, **Batalkan commit terakhir** (perubahan tetap di file dan
    kembali belum di-stage), **Simpan ke stash…**, **Daftar stash**,
    **Buat Pull Request…**, dan **Identitas Git** (nama/email author).
  - **Stash** menyimpan perubahan ter-stage dan working tree (opsional ikut
    file belum dilacak) lalu mengembalikan proyek ke commit terakhir. Entri
    stash bisa diterapkan, di-pop (terapkan + hapus), dihapus, atau dibersihkan
    semua dari lembar **Stash**. Format commit stash mengikuti Git asli
    (dua induk: HEAD dan index) sehingga tetap terbaca oleh `git stash` di
    komputer; menerapkan stash mensyaratkan working tree bersih.
  - Di tab **Riwayat**, setiap commit punya **grafik jalur** sederhana: jalur
    utama dan cabang samping/merge digambar di kiri daftar (sampai 80 commit
    terbaru dari HEAD, branch lokal, dan tag). Ketuk commit untuk melihat file
    yang berubah dan diff antar-commit. Tombol **Pulihkan proyek ke commit
    ini** menyamakan seluruh file dengan commit lama lalu menyimpannya sebagai
    commit baru, jadi riwayat tidak hilang.
  - **Pull/Merge Request**: pada remote GitHub/GitLab (termasuk instance
    mandiri yang nama host-nya mengandung `github` atau `gitlab`), menu
    **Buat Pull Request…** membuka formulir judul, deskripsi,
    branch tujuan, dan opsi draft (GitHub). Permintaan dikirim lewat API
    hosting memakai token remote yang tersimpan hanya saat Anda menekan
    **Kirim**; tautan hasilnya bisa disalin. Belum ada operasi jaringan
    latar belakang.
  - **Git LFS lock/prune**: kartu **Git LFS** menampilkan file LFS di commit
    terakhir. **Kunci file LFS** mengunci path di remote, **Kunci di remote**
    menampilkan daftar kunci beserta pemilik dengan aksi **Buka kunci** atau
    **Buka paksa**, dan **Bersihkan objek LFS** menghapus objek lokal yang
    tidak lagi dirujuk riwayat/tag atau file ter-stage. Semua aksi remote
    hanya berjalan dari tekanan tombol Anda.

  **Remote Git (HTTPS + token atau SSH + profil SSH):**

  - Setelah repo diinisialisasi, buka tab **Perubahan** atau lembar **Branch**;
    kartu/tile **Remote Git** menampilkan URL remote (ketuk ikon gear untuk
    **Pengaturan remote**). Isi URL HTTPS seperti
    `https://github.com/user/repo` (akhiran `.git` ditambahkan otomatis),
    username opsional (bawaan `x-access-token`), dan token akses opsional.
    Token disimpan per host di penyimpanan privat aplikasi dan hanya dikirim
    sebagai header HTTP Basic; token tidak ditulis ke `.git/config` atau folder
    proyek. URL remote disimpan di `.git/config`.
  - Untuk **SSH**, isi URL seperti `git@github.com:user/repo.git` atau
    `ssh://git@example.com:2222/team/app.git`, lalu pilih **profil SSH** yang
    host:port-nya cocok. Autentikasi memakai kata sandi/kunci privat profil
    tersebut; fingerprint host harus sudah dipercaya lewat menu **SSH / SFTP**
    (buka sesi ke host yang sama dulu). Hanya ID profil yang disimpan di
    preferensi aplikasi, bukan di URL atau folder proyek.
  - **Fetch** mengambil objek dan branch remote lalu memperbarui
    `refs/remotes/origin/*` serta symref `origin/HEAD` tanpa mengubah file
    proyek. Branch remote yang belum ada secara lokal muncul di lembar
    **Branch**; ketuk untuk mengambilnya sebagai branch lokal dan berpindah.
    **Pull** menjalankan fetch lalu memajukan branch aktif dengan
    **fast-forward** bila bisa. Kalau branch lokal dan remote sudah berbeda
    (ada commit di kedua sisi), pull menggabungkannya dengan **merge tiga
    arah**: perubahan yang tidak bentrok digabung otomatis dan merge commit
    dibuat; konflik ditandai di file dan ditampilkan di kartu merge untuk
    diselesaikan manual. Perubahan pada file terlacak atau file untracked
    yang bentrok memblokir pull, dan tab editor ditutup setelah file berubah.
    **Push** mengirim commit branch aktif ke remote; kalau remote punya commit
    yang belum digabung, push ditolak dan aplikasi menawarkan **Push paksa**
    dengan peringatan. Pull dan push ditolak selama merge yang tertunda belum
    diselesaikan atau dibatalkan.
  - Remote memakai protokol smart v0 (`git-upload-pack` dan
    `git-receive-pack`): lewat `dart:io HttpClient` untuk HTTP(S), atau kanal
    exec `dartssh2` untuk SSH. Dengan begitu clone dari GitHub/GitLab (yang
    biasanya mengirim pack ber-delta) tetap bekerja — pack diterima, delta
    diselesaikan, lalu objek disimpan sebagai objek lepas lokal.
  - Operasi lokal tetap berjalan offline dan tidak butuh akun. Commit ditulis
    sebagai objek Git asli plus index v2, sehingga `git log`, `git status`,
    `git diff`, dan `git fsck` di komputer tetap bisa membacanya.

- **Environment** — pilih **Development**, **Staging**, **Production**, atau
  **Tanpa environment** dari dropdown di layar HTTP client. Variabel
  environment menimpa variabel file, jadi satu file `.http` yang sama bisa
  diarahkan ke server berbeda. Tombol **tune** (atau **Pengaturan →
  Environment HTTP**) membuka editor environment: tambah/ubah variabel,
  tandai **Rahasia** untuk token, dan sembunyikan/tampilkan nilainya saat
  mengedit. Environment disimpan di preferensi privat aplikasi, bukan di file
  proyek, sehingga token tidak ikut ter-commit.
- **Penampil file besar** — file **≥ 5 MB** dibuka per halaman (256 KB)
  dengan pencarian seluruh file, slider posisi, salin halaman, bagikan, dan
  **Edit halaman**: tombol pensil membuka halaman aktif di editor layar penuh,
  lalu hanya rentang halaman itu yang ditulis ulang (sisa file disalin apa
  adanya lewat file sementara). Dari hasil pencarian, **Ganti…** bisa
  mengganti semua kemunculan langsung di file tanpa memuat seluruh isinya
  (aman untuk file puluhan MB). File **1–5 MB** dibuka di editor *mode
  ringan* (highlight & autocomplete dimatikan) supaya tetap lancar dan tidak
  kehabisan memori. File 1–5 MB yang berisi **satu baris sangat panjang**
  (mis. JavaScript hasil minify) juga diarahkan ke penampil halaman agar
  editor tidak macet. Jadi file 1–5 MB **masih bisa diedit** (mode ringan);
  file ≥ 5 MB diedit **satu halaman sekaligus** supaya aplikasi tidak
  kehabisan memori, dan teksnya bisa dicari serta **diganti massal** lewat
  tombol Ganti… di hasil pencarian. Mulai v1.21, file kode yang lebih kecil
  tetapi tetap berat (lebih dari 48 KB, lebih dari 1000 baris, atau punya
  baris > 4000 karakter) juga otomatis memakai mode ringan supaya membuka
  file hasil clone repo tidak terasa membeku; file dengan satu baris
  > 50.000 karakter langsung dibuka di penampil halaman.

---

## Push ke GitHub

Jalankan dari folder project:

```bash
git init -b main
git add .
git commit -m "Ncode: editor kode Android"

# Buat repo KOSONG di github.com (jangan centang README/gitignore),
# lalu ganti USERNAME dan NAMA-REPO:
git remote add origin https://github.com/USERNAME/NAMA-REPO.git
git push -u origin main
```

Kalau pakai GitHub CLI:

```bash
gh auth login
gh repo create ncode --private --source=. --remote=origin --push
```

Setiap push ke `main`/`master` otomatis menjalankan workflow **Build APK**.
Buka tab **Actions** untuk melihat progres, lalu unduh artifact **`ncode-apk`**.

> `.gitignore` sudah mengecualikan `android/`, `build/`, dan `.dart_tool/`,
> jadi yang di-push hanya source Dart + konfigurasi.

---

## Bahasa aplikasi

Terjemahan memakai katalog ringan bawaan (tanpa paket tambahan):

- `lib/core/i18n.dart` — `AppStrings`, `AppStringsScope`, `context.tr()`,
  deteksi bahasa perangkat, dan fallback ke teks Indonesia.
- `lib/core/i18n_en.dart` — kamus Inggris dengan kunci berupa teks Indonesia.
- Preferensi `language` di `SettingsService` menyimpan `system`, `id`, atau
  `en`. Mode `system` memakai bahasa perangkat; kalau bukan Indonesia, UI
  memakai Inggris.

Menambah teks baru: tulis `context.tr('Teks Indonesia')`, lalu tambahkan
pasangan Inggrisnya di `i18n_en.dart`. Test `test/i18n_test.dart` memeriksa
agar tidak ada teks yang lupa diterjemahkan.

---

## Build

Butuh **Flutter 3.22+** dan **JDK 17**. Folder `android/` sengaja tidak
di-commit — dibuat otomatis oleh skrip/CI.

### Opsi A — GitHub Actions (tanpa install Flutter)

1. Push project ini ke GitHub (lihat bagian di atas).
2. Buka tab **Actions** → **Build APK** → **Run workflow**.
3. Setelah selesai, unduh artifact **`ncode-apk`**.
4. Di dalamnya ada APK per-ABI. Untuk HP Android modern pilih
   **`ncode-arm64-v8a-release.apk`** (HP lama 32-bit: `armeabi-v7a`).
5. Install APK ke HP (aktifkan "Install dari sumber tidak dikenal").

### Opsi B — build lokal

```bash
bash tool/bootstrap.sh
```

Skrip itu akan:

1. membuat scaffold `android/` dari template Flutter,
2. menambahkan izin `INTERNET`, `FOREGROUND_SERVICE`,
   `FOREGROUND_SERVICE_DATA_SYNC`, dan `POST_NOTIFICATIONS`, plus
   `usesCleartextTraffic` untuk preview/dev server lokal,
3. memasang jembatan native SAF dan `DevServerService` (foreground service),
4. memasang **signing key development tetap** (`android_src/ncode-dev.p12`)
   supaya update APK antar build punya signature yang sama,
5. menaikkan `minSdk` ke 21,
6. menjalankan `flutter pub get`, `flutter analyze`, dan build APK.

Hasil: `build/app/outputs/flutter-apk/ncode-release.apk`.

### Manual (kalau tidak mau pakai skrip)

```bash
flutter create --no-pub --platforms=android --project-name=ncode --org com.nusacode /tmp/scaffold
cp -R /tmp/scaffold/android ./android
```

Lalu edit `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />

<application
    android:usesCleartextTraffic="true"
    android:label="Ncode"
    ... >
    <service
        android:name=".DevServerService"
        android:exported="false"
        android:foregroundServiceType="dataSync" />
</application>
```

Salin juga `android_src/MainActivity.kt`, `SafImportBridge.kt`, dan
`DevServerService.kt` dari folder `android_src/` ke
`android/app/src/main/kotlin/com/nusacode/ncode/`. Lalu pasang signing key
development tetap:

```bash
cp android_src/ncode-dev.p12 android/app/ncode-release.p12
python3 tool/patch_signing.py android/app/build.gradle
export NC_STORE_PASSWORD=ncode-dev-2026
export NC_KEY_ALIAS=ncode
export NC_KEY_PASSWORD=ncode-dev-2026
export NC_STORE_TYPE=PKCS12
flutter pub get
flutter build apk --release
```

> `usesCleartextTraffic` dipakai untuk `http://127.0.0.1` (preview/dev server
> lokal), bukan untuk membuka situs HTTP luar.

### Signing APK

CI memakai `android_src/ncode-dev.p12` (PKCS12, alias `ncode`) sebagai
**development signing key** agar APK dari build berbeda bisa saling update
tanpa uninstall. Skrip `tool/patch_signing.py` mengarahkan build release ke
keystore itu. Ini **bukan kunci Play Store** dan password-nya memang ada di
repo karena hanya untuk build pengembangan.

Untuk rilis produksi, buat keystore privat lalu simpan sebagai GitHub
Secrets:

- `NC_KEYSTORE_BASE64` — isi file keystore yang sudah di-base64,
- `NC_KEYSTORE_PASSWORD`,
- `NC_KEY_ALIAS`,
- `NC_KEY_PASSWORD` (opsional; memakai password keystore kalau kosong),
- `NC_STORE_TYPE` (opsional; `PKCS12` atau `JKS`, default `PKCS12`).

Kalau secret `NC_KEYSTORE_BASE64` diisi, workflow otomatis memakai keystore
tersebut dan mengabaikan development key. Jangan commit keystore produksi ke
dalam repo.

> Transisi dari APK lama yang ditandatangani debug key acak ke v1.20.1 masih
> butuh satu kali uninstall. Setelah v1.20.1, update berikutnya bisa dipasang
> langsung di atas versi lama selama memakai keystore yang sama.

### SQLite Studio

Buka **⋮ → SQLite Studio** dari beranda atau editor. Layar ini memindai file
database di folder proyek (cek header SQLite, jadi file `.db` palsu tidak
ditampilkan), dan menyediakan **Impor database**, **Buat database baru**, dan
**Muat ulang**.

1. Ketuk database untuk membuka tiga tab: **Tabel**, **Query**, dan
   **Struktur**.
2. **Tabel** menampilkan jumlah baris/kolom. Ketuk satu tabel untuk melihat
   datanya; gunakan panah halaman untuk berpindah 100 baris. Ketuk baris untuk
   **Edit**, **Hapus**, atau **Salin baris**. Tombol **Tambah baris** tersedia
   untuk tabel biasa; view dan tabel `WITHOUT ROWID` tanpa primary key bersifat
   hanya-baca.
3. **Query** menerima beberapa perintah sekaligus (dipisah `;`). Pilih batas
   hasil 100/300/1000 baris, tekan **Jalankan**, lalu salin hasil sebagai CSV.
   Waktu eksekusi dan jumlah baris terpengaruh ditampilkan di bawah grid.
4. **Struktur** menampilkan SQL pembuat tabel, index, trigger, dan view.

Database baru dibuat dengan ekstensi `.db` di akar proyek; impor menyalin file
ke proyek dengan nama unik supaya file lama tidak tertimpa. Menghapus database
dari menu juga membersihkan file `-wal`, `-shm`, dan `-journal`.

> SQLite Studio tidak membutuhkan server atau internet. File database tetap di
> perangkat dan ikut terbawa saat proyek diekspor sebagai ZIP. Mulai v1.21.1,
> library SQLite dimuat lebih dulu saat aplikasi dibuka supaya tetap jalan di
> Android lama yang loader native library-nya bermasalah.

### SSH / SFTP

Buka **⋮ → SSH / SFTP** dari beranda atau editor, lalu **Tambah koneksi**:

1. Isi nama (opsional), host, pengguna, dan port (default 22).
2. Pilih autentikasi **Kata sandi** atau **Kunci privat**. Untuk kunci,
   tempel isi file PEM (OpenSSH atau RSA) atau tekan **Impor dari file**;
   isi passphrase bila kuncinya terenkripsi. Kata sandi bisa disimpan di
   perangkat atau ditanyakan setiap kali terhubung.
3. Saat pertama terhubung, aplikasi menampilkan **fingerprint host**. Cocokkan
   dengan hasil `ssh-keygen -lf /etc/ssh/ssh_host_*_key.pub` di server sebelum
   menekan **Percayai & simpan**. Kalau fingerprint berubah di koneksi
   berikutnya, aplikasi memperingatkan dan tidak langsung menerimanya.
4. Tab **Terminal** mengirim perintah baris demi baris; tombol cepat mengirim
   `Ctrl+C`, `Ctrl+D`, `Ctrl+L`, `Tab`, `Esc`, dan panah. Output berwarna
   ditampilkan apa adanya; aplikasi layar penuh seperti `vim`/`htop` belum
   didukung.
5. Tab **SFTP** mulai di folder home server. Ketuk folder untuk masuk, tombol
   panah atas untuk kembali, dan menu ⋮ untuk **Unggah file**, **Folder
   baru**, atau **Lompat ke folder**. Ketuk file untuk **Unduh ke proyek**
   (nama file bisa diubah), ganti nama, hapus, atau lihat info. File yang
   diunduh bisa langsung dibuka dari snackbar.
6. Ketuk file teks lalu **Buka di editor** untuk mengeditnya tanpa unduh
   manual. Ncode menyimpan salinan di cache aplikasi; auto-save mengunggah
   perubahan ke server. Ikon awan di toolbar menunjukkan status koneksi:
   ketuk untuk **Simpan sekarang**, **Muat ulang dari server**, atau membuka
   kembali sesi SSH bila koneksi terputus. Batas edit langsung 2 MB. File
   gambar dan biner dikenali lewat ekstensi/header lalu dibuka di penampil
   hanya-baca memakai salinan cache sementara (maksimal 32 MB, tanpa
   sinkronisasi balik ke server).

> Kata sandi, kunci privat, dan fingerprint host disimpan di preferensi privat
> aplikasi (bukan di file proyek), tetapi belum memakai Android Keystore.
> Jangan pakai perangkat bersama untuk kunci produksi. Koneksi memakai TCP
> langsung ke server; tidak ada server perantara Ncode.

### FTP / FTPS / WebDAV

Buka **⋮ → FTP / WebDAV** dari beranda, editor, atau **Pengaturan**, lalu
**Tambah koneksi**:

1. Isi nama (opsional), pilih protokol **FTP**, **FTPS (TLS eksplisit)**,
   **WebDAV**, atau **WebDAV HTTPS**, lalu host dan port (default 21/21/80/443;
   FTPS memakai AUTH TLS di port kontrol yang sama, default 21). Untuk WebDAV,
   isi **Folder awal / prefix URL** bila server melayani di subpath (mis.
   `/dav`).
2. Isi pengguna dan kata sandi. Kosongkan pengguna untuk mode anonim pada FTP.
   **Simpan kata sandi di perangkat** bisa dimatikan agar kata sandi
   ditanyakan setiap kali terhubung.
3. Aktifkan **Izinkan sertifikat self-signed** hanya untuk server pribadi yang
   Anda percaya; opsi ini tersedia untuk FTPS dan WebDAV HTTPS.
4. Buka profil untuk terhubung. Jelajah folder dengan ketuk, tombol panah atas,
   atau **Muat ulang**. Menu ⋮ menyediakan **Folder baru** dan **Unggah file**
   (maksimal 32 MB, konfirmasi bila file sudah ada). Ketuk file untuk
   **Unduh ke proyek** (otomatis memakai akhiran `(1)`, `(2)`, … bila nama
   sudah dipakai), **Ubah nama**, atau **Hapus**.

FTP mendukung PASV dan EPSV (untuk IPv6/NAT), MLSD dengan fallback LIST,
serta FTPS dengan proteksi data TLS. WebDAV memakai PROPFIND/GET/PUT/MKCOL/
MOVE/DELETE dengan autentikasi Basic. Ncode tidak membuka koneksi latar
belakang atau transfer otomatis: koneksi hanya hidup selama layar browser
remote terbuka dan ditutup saat layar ditutup.

> Kata sandi FTP/WebDAV disimpan di preferensi privat aplikasi, bukan di file
> proyek atau folder cadangan. Koneksi langsung ke server yang Anda isi; tidak
> ada server perantara Ncode. Transfer file besar atau sinkronisasi folder
> otomatis belum didukung.

---

## Struktur project

```
lib/
├── main.dart                    # bootstrap: settings, workspace, session, snippet, history
├── app.dart                     # MaterialApp + provider
├── theme/app_theme.dart         # tema UI (Material 3)
├── autocomplete/
│   ├── engine.dart              # saran: prefix, skor, scope HTML
│   ├── emmet.dart               # Emmet-lite: !, div.container, ul>li*3
│   ├── models.dart              # CompletionItem, LanguageSpec
│   └── specs.dart               # kata kunci, tag, atribut, snippet
├── core/
│   ├── app_info.dart            # nama & versi tampilan (rebranding)
│   ├── plugin.dart              # model + validasi plugin + izin + commands
│   ├── plugin_script.dart       # interpreter sandbox Ncode Script + API host
│   ├── plugin_workspace.dart    # normalisasi path workspace plugin
│   ├── dev_server.dart          # server HTTP statis/SPA/proxy/auth/log
│   ├── dev_server_config.dart   # profil + konfigurasi server per proyek
│   ├── editor_theme.dart        # daftar tema syntax highlight
│   ├── language_registry.dart   # ekstensi file -> mode highlight + spec
│   ├── text_diff.dart           # diff baris (Myers) + pelipatan konteks
│   ├── console_log.dart         # model + filter pesan console
│   ├── preview_viewport.dart    # preset lebar preview (HP/tablet)
│   ├── sqlite_studio.dart       # inti SQLite: pindai, skema, query, CRUD
│   ├── ansi_terminal.dart       # parser ANSI + buffer terminal SSH
│   ├── ssh_profile.dart         # profil SSH, known-hosts, validasi
│   ├── remote_storage.dart      # profil FTP/FTPS/WebDAV + path + URI
│   ├── remote_storage_client.dart # klien FTP/FTPS/WebDAV tanpa dependensi
│   ├── sftp_path.dart           # normalisasi path remote SFTP
│   ├── remote_file.dart         # referensi file remote + path cache
│   ├── git_merge.dart           # merge teks tiga arah + penanda konflik
│   ├── large_file.dart          # batas ukuran + heuristik file berat
│   └── file_utils.dart          # helper nama file, ukuran, indentasi
├── models/
│   ├── editor_document.dart     # satu tab editor
│   └── workspace_entry.dart     # node pohon file/folder
├── services/
│   ├── workspace_service.dart   # folder kerja + CRUD + migrasi Ncode
│   ├── editor_session.dart      # tab, auto-save, undo/redo
│   ├── settings_service.dart    # preferensi (tema, font, nomor baris)
│   ├── project_search_service.dart  # pencarian teks seluruh proyek
│   ├── project_io_service.dart  # impor file/folder/ZIP + ekspor + share
│   ├── template_service.dart    # template proyek bawaan
│   ├── snippet_service.dart     # snippet buatan pengguna
│   ├── plugin_service.dart      # pasang/aktifkan/hapus plugin + perintah
│   ├── plugin_workspace_access.dart # akses baca workspace read-only plugin
│   ├── terminal_history_store.dart  # riwayat terminal persisten per proyek
│   ├── local_history_service.dart   # snapshot file untuk pemulihan
│   ├── dev_server_service.dart  # start/stop, profil, URL, log server
│   ├── dev_server_foreground.dart   # jembatan foreground service Android
│   ├── sqlite_studio_service.dart   # operasi SQLite di isolate
│   ├── ssh_service.dart         # profil SSH + fingerprint host
│   ├── remote_storage_service.dart # profil FTP/FTPS/WebDAV di preferensi
│   ├── remote_edit_service.dart # koneksi hidup + unggah file remote
│   ├── git_worker.dart          # operasi Git di isolate (argumen aman)
│   └── preview_server.dart      # HTTP lokal + auto-reload
├── widgets/
│   ├── file_explorer.dart       # pohon proyek + CRUD (dipakai home & editor)
│   ├── find_replace_bar.dart    # cari & ganti dalam file
│   ├── quick_open_sheet.dart    # pencarian cepat nama file
│   ├── history_sheet.dart       # daftar snapshot + aksi pulihkan
│   ├── history_diff_sheet.dart  # tampilan diff snapshot vs editor
│   ├── sqlite_data_grid.dart    # grid hasil query / data tabel
│   ├── sftp_browser.dart        # jelajah + transfer file SFTP
│   ├── remote_status_button.dart # status file remote di toolbar editor
│   ├── plugin_commands_sheet.dart # daftar perintah plugin aktif
│   ├── shortcuts_dialog.dart    # dialog daftar pintasan keyboard
│   └── completion_bar.dart      # bar saran di atas keyboard
└── screens/
    ├── home_screen.dart         # beranda: pohon proyek + menu alat
    ├── editor_screen.dart       # tab, toolbar, panel proyek, autocomplete
    ├── preview_screen.dart      # WebView live preview + console + viewport
    ├── dev_server_screen.dart   # konfigurasi server, log, browser in-app
    ├── project_search_screen.dart  # cari di seluruh proyek
    ├── template_picker_screen.dart # pilih template proyek
    ├── snippet_manager_screen.dart # kelola snippet
    ├── plugin_manager_screen.dart  # impor/aktifkan/hapus plugin
    ├── sqlite_studio_screen.dart   # daftar database proyek
    ├── sqlite_database_screen.dart # tab Tabel/Query/Struktur
    ├── sqlite_table_screen.dart    # penjelajah + edit baris
    ├── ssh_connections_screen.dart # daftar + form profil SSH
    ├── ssh_session_screen.dart     # tab Terminal & SFTP
    └── settings_screen.dart     # pengaturan

android_src/
├── MainActivity.kt              # kanal SAF + dev server + izin notifikasi
├── SafImportBridge.kt           # impor folder lewat SAF
├── DevServerService.kt          # foreground service + notifikasi Hentikan
└── ncode-dev.p12                # development signing key (bukan Play Store)

tool/
├── bootstrap.sh                 # scaffold + build APK lokal
└── patch_signing.py             # arahkan build release ke keystore stabil

docs/
└── ROADMAP.md                   # rencana fitur & monetisasi Play Store
```

---

## Cara kerja autocomplete

1. Setiap perubahan teks/kursor, `AutocompleteEngine` mengambil **prefix**
   (kata sebelum kursor).
2. Kandidat diambil dari: **snippet pengguna** (paling atas), snippet bahasa,
   tag/atribut HTML, kata kunci bahasa, lalu simbol unik di dokumen.
3. Skor: cocok persis > `startsWith` > `contains`; snippet diberi bobot lebih.
4. Untuk HTML, engine mendeteksi apakah kursor berada di dalam `<tag` atau di
   area atribut, jadi saran yang muncul relevan. Emmet otomatis nonaktif di
   dalam blok `<style>`/`<script>`.
5. Saat item dipilih, prefix diganti dengan teks snippet; `$0` menentukan
   posisi kursor terakhir, dan indentasi baris otomatis dipertahankan.

Menambah bahasa/snippet bawaan: cukup edit `lib/autocomplete/specs.dart` dan
daftarkan ekstensinya di `lib/core/language_registry.dart`. Snippet pribadi
tidak perlu mengubah kode — buat lewat menu **Snippet saya**.

---

## Cara kerja live preview

`PreviewServer` menjalankan `HttpServer` di `127.0.0.1` dengan port acak, lalu
WebView membuka `http://127.0.0.1:<port>/...`.

- File HTML disajikan dengan tambahan script kecil yang mem-poll
  `/__ncode/version`.
- Setiap kali editor menyimpan file, versi dinaikkan → halaman auto-reload.
- File JS dibungkus halaman yang menangkap `console.log`, error, dan promise
  rejection. WebView juga meneruskan pesan console ke panel console Flutter.
- Preview bisa dibatasi selebar 360 px (ponsel) atau 768 px (tablet); kalau
  layar lebih sempit, lebar dipangkas otomatis agar tidak terpotong.
- File Markdown dirender dengan `package:markdown` (GitHub-flavored) di dalam
  tema gelap yang konsisten.
- File statis mendukung `HEAD` dan `Range` (`206 Partial Content`, `416` untuk
  rentang di luar file); isi file dialirkan per potongan, tidak dimuat penuh ke
  memori. HTML tetap disajikan utuh dengan script auto-reload.
- Server hanya melayani file di dalam folder workspace (path traversal dan
  symlink yang keluar folder diblokir).

---

## Keterbatasan saat ini

- Hanya scaffold **Android** (iOS/desktop belum disiapkan).
- Git sudah mendukung staging, branch, amend, undo, restore, pemilih branch
  remote, **tag lokal (ringan dan beranotasi) beserta sinkronisasi tag
  remote**, **merge tiga arah dengan penanda konflik dan pembatalan merge**,
  serta **clone/fetch/pull/push remote HTTPS dan SSH** (termasuk clone dangkal
  dan **Git LFS penuh**). Merge teks berbasis baris untuk file UTF-8 sampai
  2 MB; file biner/lebih besar, konflik hapus/ubah, dan semua file LFS
  dipertahankan salah satu sisinya dan ditandai konflik untuk dipilih manual.
  Deteksi rename menampilkan file yang dipindah sebagai satu perubahan, dan
  riwayat mengikuti jalur utama (first-parent) setelah merge. Commit baru
  ditulis sebagai objek lepas (objek pack lokal dari `git gc` tetap bisa
  dibaca), dan submodule dilewati saat checkout.
- Multi-proyek memakai folder internal aplikasi. **Proyek dari folder**
  menyalin folder pilihan (bukan menautkannya), jadi perubahan pada folder
  asli tidak otomatis masuk ke proyek. Untuk memindahkan proyek, gunakan
  impor/ekspor ZIP.
- Autocomplete berbasis kamus/snippet, **bukan** Language Server (LSP) — jadi
  belum ada go-to-definition atau type checking. Formatter JSX/TSX bersifat
  heuristik lokal (bukan Prettier), dan **Rapikan seluruh proyek** hanya
  memproses file yang didukung formatter lokal berukuran sampai 512 KB.
- **Terminal lokal** belum memakai PTY dan tidak membawa binary tambahan.
  Hanya utilitas yang tersedia di Android yang bisa dipakai; Python, Node.js,
  Git, `vim`, `htop`, dan aplikasi layar penuh belum didukung. Perintah
  berjalan di sandbox aplikasi, dan `cd` dibatasi ke dalam folder proyek.
  Pelengkapan `Tab` hanya melengkapi perintah bawaan dan path di dalam proyek
  (bukan executable di `PATH`), serta membutuhkan keyboard fisik. Riwayat
  persisten disimpan di preferensi privat aplikasi (belum terenkripsi).
- **Plugin** berisi JSON (tema, snippet, template) dan opsional perintah
  **Ncode Script** (`.ncs`) yang dijalankan interpreter sandbox murni Dart —
  bukan QuickJS/WASM/JavaScript penuh dan bukan Dart arbitrer. Script menerima
  teks/pilihan/nama file plus API host terbatas (`editor`, `ui`, `workspace`
  baca-saja, `clipboard`) yang wajib diminta lewat `permissions`, serta
  dibatasi langkah, waktu, kedalaman fungsi, ukuran, jumlah baca workspace,
  dan jumlah pesan; tidak ada akses jaringan, proses, atau file di luar proyek.
  Plugin disimpan di folder privat aplikasi dan divalidasi ketat (ID, path,
  izin, sintaks script, ukuran, jumlah file); plugin rusak ditandai dan bisa
  dihapus dari layar plugin.
- File biner dan gambar tidak diedit di penampil: gambar dibuka di penampil
  zoom (raster maks. 32 MB, SVG maks. 4 MB) dan file biner dibuka di penampil
  heksadesimal per halaman 4 KB yang hanya-baca. SVG dan file biner tetap bisa
  dipaksa ke editor lewat **Edit/Buka sebagai teks** bila perlu. File teks
  ≥ 5 MB tidak bisa diedit penuh: dibuka di penampil halaman hanya-baca; file
  kode berat dan file 1–5 MB memakai mode ringan tanpa highlight, dan file
  dengan baris > 50.000 karakter juga masuk penampil.
- Mengedit file besar secara penuh (seperti Acode) belum didukung — penampil
  halaman adalah kompromi agar aplikasi tidak kehabisan memori.
- **Impor folder** memakai SAF dan menyalin isi folder ke penyimpanan aplikasi
  (bukan menautkannya). Folder sangat besar bisa memakan waktu dan ruang.
  Fitur ini tidak meminta izin "semua file" agar tetap aman di Play Store.
- **Git lokal** selalu mengabaikan `.git`, `.dart_tool`, `.idea`, `.vscode`,
  `.gradle`, `node_modules`, dan `build` dari status/commit, ditambah pola
  `.gitignore` dan `.git/info/exclude` di akar proyek. Checkout branch, ambil
  branch remote, pull fast-forward, dan restore proyek menutup tab yang
  terbuka agar isi editor tidak menimpa versi baru. Submodule (gitlink)
  dilewati saat checkout. `.gitattributes` didukung untuk `filter=lfs`
  (termasuk aturan di subfolder, negasi `-filter`, dan pola glob); filter
  atribut lain (mis. `filter=encrypt`) belum dijalankan. Objek LFS disimpan
  di `.git/lfs/objects` di dalam folder proyek.
- **HTTP client** menyimpan environment dan riwayat request di preferensi
  privat aplikasi (belum memakai keystore/terenkripsi). Nilai rahasia
  environment dan header Authorization disamarkan di riwayat, tetapi body
  request/respons lain yang memuat rahasia literal di luar environment tetap
  tersimpan apa adanya—bersihkan riwayat bila menguji token pribadi.
- **Dynamic Dev Server** menyajikan file statis/SPA dan meneruskan proxy
  HTTP/HTTPS; mode **Node.js tertanam** menjalankan aplikasi Node proyek di
  proses Android `:node`, tetapi **tidak menyertakan `npm`, PHP, Python,
  MySQL, atau SSH**. Jalankan backend tersebut di komputer/server lain lalu
  arahkan reverse proxy ke sana. Node tertanam memakai nodejs-mobile 18.20.4:
  `child_process`, `cluster`, `intl`/ICU, debugger V8, dan addon native tidak
  didukung, dan `node_modules` harus sudah ada di proyek. Runtime Node
  menambah ukuran APK puluhan MB per ABI. Upgrade WebSocket diteruskan untuk
  aturan proxy yang cocok (subprotocol dinegosiasikan), tetapi rewrite path
  lanjutan dan verifikasi sertifikat target kustom belum didukung. HTTPS membutuhkan file
  sertifikat dan private key PEM milik pengguna (tidak ada pembuatan
  sertifikat otomatis). Password Basic auth disimpan di preferensi privat
  aplikasi, belum di keystore. Foreground service bisa dihentikan sistem pada
  mode hemat baterai ekstrem; notifikasi Android 13+ butuh izin.
- **Remote Git** mendukung HTTP(S) dengan token Basic (disarankan HTTPS; HTTP
  hanya untuk server lokal/tepercaya) dan SSH memakai profil SSH aplikasi yang
  host:port-nya cocok. Clone dangkal (depth 1), **Ambil riwayat penuh**, dan
  **Git LFS penuh** (batch API HTTP(S), unduh/unggah terverifikasi SHA-256,
  clean/smudge, tombol unduh ulang di editor) sudah ada; **SSH agent belum
  didukung**. Remote SSH memakai host HTTPS yang sama untuk endpoint LFS
  (port SSH tidak dipakai), dan clone/pull tetap selesai dengan pointer +
  peringatan bila server LFS gagal/tidak menyediakan batch API. `git lfs
  lock`/unlock dan prune objek lokal ada di kartu **Git LFS**, alur PR/MR
  mendukung GitHub dan GitLab (termasuk instance mandiri), dan stash mengikuti
  format commit Git asli. Filter `.gitattributes` selain `filter=lfs` belum
  didukung. Konflik merge (termasuk file LFS) diselesaikan manual di layar
  Git (lihat keterbatasan merge di atas). Tag yang sudah ada di remote dengan
  nama sama tetapi isi berbeda tidak ditimpa otomatis saat fetch; hapus ubah
  manual atau push paksa lewat alur terpisah. Token dan ID profil SSH disimpan
  di preferensi aplikasi per host, jadi jangan gunakan perangkat bersama untuk
  repositori privat.
- Riwayat file disimpan di penyimpanan aplikasi (bukan di workspace), maksimal
  20 snapshot per file, dan tidak ikut saat ekspor ZIP.
- APK release memakai **development signing key tetap** di
  `android_src/ncode-dev.p12` supaya update antar build tidak bentrok
  signature. Key ini bukan untuk Play Store; untuk distribusi publik, isi
  GitHub Secrets `NC_KEYSTORE_BASE64` dan kawan-kawan seperti di bagian
  **Signing APK**.

---

## Ide pengembangan lanjutan

- **SQLite Studio lanjutan** — impor CSV/SQL ke tabel, buat tabel dari form,
  dan opsional endpoint REST lokal (ekspor hasil query ke CSV/JSON/SQL sudah
  ada di v1.48).
- **Terminal PTY penuh** — native bridge + emulator layar penuh untuk
  `vim`/`htop`; proyek terpisah karena butuh NDK dan pengujian perangkat.
- Runtime **Node.js tertanam** sudah ada (v1.46, nodejs-mobile 18.20.4);
  **PHP/Python** opsional menyusul. MySQL/MariaDB tidak dijalankan di HP —
  pakai SQLite atau server MySQL di PC lewat reverse proxy.
- Edit folder eksternal langsung lewat SAF (tanpa menyalin) dengan virtual
  filesystem, termasuk pencarian, preview, dan ekspor.
- Breadcrumb file dan go to line.
- SSH agent (ditunda; alur PR, Git LFS lock/unlock + prune, dan stash sudah ada).
- AI completion opsional (endpoint sendiri + API key).
- Plugin: API host v1 (`editor`, `ui`, `workspace` baca-saja, `clipboard`)
  sudah ada; runtime QuickJS/WASM ditunda sampai API ini terbukti cukup.

---

## Troubleshooting

| Masalah | Solusi |
| --- | --- |
| `minSdkVersion` error saat build | pastikan `minSdk` di `android/app/build.gradle(.kts)` = 21 |
| Preview kosong / "Preview gagal dimuat" | cek izin `INTERNET` di manifest, lalu rebuild |
| Halaman preview tidak auto-reload | pastikan `usesCleartextTraffic="true"` ada |
| Dev server gagal mulai: port dipakai | ganti **Port** (mis. 8080 → 8081) atau hentikan proses lain yang memakai port itu |
| Node.js gagal dijalankan: entry tidak ditemukan | isi **Entry Node** relatif terhadap **Folder kerja** (mis. `server.js` atau `src/index.js`) dan pastikan file benar-benar ada |
| `Gagal menjalankan Node.js: ... process is bad` | proses `:node` sempat crash sebelum v1.46.1; perbarui ke versi terbaru (argumen `argv` kontigu, log langsung ke file, dan pencatatan crash native sejak v1.46.2). Jika masih muncul, tutup paksa Ncode atau restart HP lalu mulai lagi, dan periksa tab **Log** |
| Node.js berhenti dengan kode atau tanpa kode keluar | buka tab **Log** untuk melihat stdout/stderr dan kode keluar. Cek `node_modules` sudah ada, hindari `child_process`/`cluster`/addon native, dan pastikan aplikasi membaca `process.env.PORT`/`process.env.HOST`. Jika log menampilkan `Node.js crash: sinyal ...` atau Node langsung berhenti, coba aktifkan **Mode kompatibilitas (tanpa JIT)** di profil Node |
| Node.js tidak bisa `require`/`import` modul | Ncode tidak menjalankan `npm install` di HP. Gunakan modul bawaan Node (mis. `node:http` seperti template **Server HTTP Node.js**), atau salin folder `node_modules` dari PC dan pastikan modul hanya JavaScript murni (bukan addon native) |
| Template **Web CRUD Node.js + SQLite** tidak jalan setelah dibuat | buka **Dev Server**, pilih profil **Web CRUD Node.js + SQLite**, pastikan **Jenis server → Node.js tertanam**, **Folder kerja** = nama folder template, dan **Entry Node** `server.js`, lalu **Mulai server**. Profil ini biasanya sudah dibuat otomatis; kalau belum ada, buat profil baru dengan pengaturan tersebut |
| CRUD template berjalan, tetapi perubahan tidak terlihat di SQLite Studio | hentikan Dev Server dulu, lalu buka `database/catatan.db` di SQLite Studio. CRUD menulis ke file yang sama lewat SQLite WASM; `sql.js` memuat database ke memori, jadi perubahan dari SQLite Studio saat server masih berjalan bisa tertimpa saat web menyimpan perubahan berikutnya |
| File hasil ekspor query SQLite ada di mana? | di folder yang sama dengan file database: `<nama>-hasil.csv`, `-hasil.json`, atau `-hasil.sql`. Kalau nama itu sudah ada, Ncode memakai akhiran `(1)`, `(2)`, dst. supaya file lama tidak tertimpa |
| Template CRUD gagal memuat SQLite WASM (`sql-wasm.cjs`/`.wasm`) | pastikan folder `vendor/` ikut tersalin dan tidak terhapus; buat ulang folder dari template v1.47.0 bila aset hilang |
| Pesan "Layanan Node.js tidak merespons" padahal notifikasi Dev Server masih muncul dan halaman di browser tetap jalan | mulai v1.46.3 status proses `:node` disinkronkan dan dipulihkan otomatis; perbarui APK. Jika layanan benar-benar tidak mulai (tidak ada notifikasi), buka **Pengaturan baterai → Ncode → Tanpa batasan / Izinkan aktivitas latar belakang**, lalu tekan **Mulai server** lagi |
| Setelah **Hentikan** lalu **Mulai server** langsung gagal/tidak merespons | mulai v1.46.4 proses `:node` lama ditunggu selesai sebelum start baru, intent start diulang otomatis, dan UI memantau pemulihan hingga layanan hidup; perbarui APK dan coba lagi tanpa menunggu |
| Dev server hanya menampilkan `127.0.0.1` / tidak bisa dibuka dari HP lain | menyalakan **CORS** tidak membuka akses LAN. Pilih **Jaringan lokal (0.0.0.0)** di **Alamat bind** atau tekan **Buka ke jaringan lokal** di kartu status, pastikan HP dan perangkat lain di Wi-Fi yang sama, lalu buka URL IP HP yang muncul di kartu status. Cek juga firewall/router |
| Gagal memindahkan: "Nama sudah dipakai di folder tujuan" | ganti nama dulu lewat **Ganti nama**, atau pakai **Salin ke…** yang otomatis memberi akhiran unik `(1)`, `(2)`, dst. |
| Proxy dev server menghasilkan 502 | pastikan URL target benar, backend hidup, dan target bisa diakses dari HP (untuk backend di komputer, jangan bind ke `127.0.0.1` komputer) |
| Notifikasi Dev server tidak muncul | izinkan notifikasi untuk Ncode di pengaturan Android (Android 13+) |
| SQLite Studio gagal membuka database di Android lama | mulai v1.21.1 libsqlite3 dimuat lewat platform channel saat startup; perbarui ke APK terbaru |
| File kode besar terasa lambat dibuka | mulai v1.21 file kode berat otomatis memakai mode ringan (tanpa highlight) dan file dengan baris sangat panjang dibuka di penampil halaman |
| Rapikan seluruh proyek tidak mengubah file tertentu | fitur ini hanya memproses bahasa yang didukung formatter (HTML/CSS/SCSS/JSON/JS/TS/JSX/TSX) dengan ukuran hingga 512 KB. File biner, file besar, Python/Dart, dan bahasa lain sengaja dilewati |
| Terminal lokal: `python`, `node`, `git`, `vim` tidak ditemukan | terminal hanya memakai utilitas bawaan Android. Python/Node/Git tidak disertakan, dan aplikasi layar penuh butuh PTY yang belum didukung |
| Perintah terminal tidak bisa `cd` ke luar proyek | ini disengaja agar terminal tetap di folder proyek. Path absolut di luar proyek ditolak |
| SSH gagal terhubung | cek host, port, pengguna, dan metode autentikasi; pesan error menampilkan detail dari server. Pastikan server mengizinkan password/`publickey` dan HP bisa menjangkau port SSH |
| Peringatan "Kunci host berubah" | cocokkan fingerprint baru lewat `ssh-keygen -lf` di server. Kalau server memang dipasang ulang, pilih **Tetap percayai**; kalau tidak, tolak dan periksa jaringan |
| SFTP tidak bisa dibuka padahal terminal jalan | server mungkin menonaktifkan subsistem SFTP (`Subsystem sftp` di `sshd_config`). Terminal tetap bisa dipakai |
| Ikon awan merah di file remote / gagal simpan | koneksi SSH terputus. Ketuk ikon awan → **Buka sesi SSH**, tunggu tersambung, lalu **Simpan sekarang**. Perubahan tetap tersimpan di cache lokal, jadi tidak hilang |
| File di server berubah saat tab remote dibuka | ikon awan berubah menjadi tanda sinkronisasi bermasalah. Ketuk ikon → pilih **Muat ulang dari server** untuk mengambil versi server, atau **Timpa versi server** untuk memakai isi editor |
| Remote SSH menolak / "Profil SSH ... tidak cocok" | pastikan URL memakai host:port yang sama dengan profil SSH di menu SSH / SFTP dan kunci host sudah diverifikasi dengan membuka sesi ke host itu sekali. Profil dengan kunci privat harus berisi kunci + passphrase yang benar |
| File remote tidak mau dibuka di editor | file teks hanya sampai 2 MB; gambar/biner sampai 32 MB dibuka di penampil lewat salinan cache sementara. File lebih besar silakan **Unduh ke proyek** lalu buka dari pohon proyek atau SFTP |
| Gambar gagal ditampilkan / "Gambar terlalu besar" | gambar raster dibatasi 32 MB dan SVG 4 MB agar memori aman. Perkecil gambar, atau untuk SVG pilih **Edit sebagai teks** |
| File biner tampil sebagai teks acak di penampil hex | itu memang isi byte-mentahnya; gunakan **Info** untuk melihat format hasil deteksi header, atau **Buka sebagai teks** untuk membuka editor biasa |
| Pull atau merge menghasilkan konflik | buka file yang ditandai di kartu **Merge belum selesai**, selesaikan bagian `<<<<<<<` / `=======` / `>>>>>>>`, lalu ketuk **Tandai selesai** (atau **Stage semua**). Setelah semua konflik ditandai selesai, tekan **Selesaikan merge** untuk membuat merge commit. Untuk membatalkan seluruh merge, tekan **Batalkan merge** |
| Tombol Selesaikan merge tidak aktif | masih ada file konflik yang belum di-stage/ditandai selesai. Selesaikan semuanya lalu ketuk **Tandai selesai** pada tiap file atau **Stage semua**. File biner/file >2 MB tidak punya penanda: pilih versi yang diinginkan di file, atau hapus file untuk memilih sisi yang menghapus, lalu stage |
| Pull/push ditolak karena merge belum selesai | selesaikan konflik lalu commit, atau tekan **Batalkan merge**, sebelum pull/push berikutnya |
| "Gagal membuka Git: Illegal argument in isolate message" | sudah diperbaiki di v1.23.2: operasi Git kini memakai `GitWorker` statis yang hanya mengirim argumen primitif ke isolate; perbarui APK |
| Git tidak bisa diinisialisasi / error saat menekan Inisialisasi | mulai v1.21 inisialisasi berjalan langsung tanpa isolate dan bagian opsional yang gagal tidak lagi membatalkan seluruh layar; coba lagi setelah memastikan folder proyek bisa ditulis |
| Update APK ditolak "App not installed" | signature APK lama berbeda. Ekspor ZIP proyek, uninstall sekali, install APK baru, lalu impor. Mulai v1.20.1 signing key stabil sehingga update berikutnya tidak perlu uninstall |
| Impor folder ditolak / "Folder tidak bisa dibaca" | izinkan akses folder saat diminta; kalau penyedia memblokir, pakai **Impor ZIP** atau **Impor file** |
| File 63 MB tidak bisa diedit | memang hanya-baca: Ncode membuka penampil halaman agar tidak OOM. Pecah file atau gunakan Acode untuk edit file sebesar itu |
| Snippet tidak muncul | pastikan bahasa snippet `any` atau sesuai file, dan kata kunci diketik sebagai awalan |
| Plugin gagal diimpor | pastikan ZIP berisi `plugin.json` yang valid di akar atau dalam satu folder, rujukan file tema/snippet/template ada di dalam ZIP, path tidak memakai `..`, dan ukuran ZIP di bawah 4 MB. Pesan kesalahan di layar plugin menyebutkan bagian yang bermasalah |
| Tema plugin hilang setelah plugin dinonaktifkan | tema plugin hanya tersedia saat plugin aktif; aplikasi otomatis kembali ke Monokai Sublime bila tema itu sedang dipakai |
| Perintah plugin tidak muncul di menu | pastikan plugin aktif di **Pengaturan → Plugin**, file `.ncs` lolos validasi saat impor, dan sudah ada dokumen yang terbuka di editor |
| Perintah plugin gagal dijalankan | periksa pesan kesalahan di bawah layar: batas langkah/waktu/ukuran atau kesalahan script. Perbaiki `.ncs` lalu impor ulang ZIP plugin |
| Plugin error "Izin plugin tidak mencukupi" | tambahkan izin yang dibutuhkan di `permissions` pada `plugin.json` (mis. `editor:write`, `ui:notify`, `workspace:read`, `clipboard:write`), lalu impor ulang ZIP plugin |
| Pintasan keyboard tidak bereaksi | pintasan membutuhkan keyboard fisik (Bluetooth/USB); pastikan editor/terminal punya fokus, lalu cek daftar di **⋮ → Pintasan keyboard** |
| `Tab` di terminal tidak melengkapi | pelengkapan hanya untuk perintah bawaan dan path di dalam proyek aktif; ketik minimal beberapa huruf path relatif terhadap folder aktif |
| Riwayat kosong | snapshot dibuat saat file disimpan; tunggu auto-save atau tekan simpan |
| `flutter analyze` banyak warning | warning deprecation dari Flutter baru, tidak menggagalkan build |
| Build gagal di dalam `flutter_code_editor` | pakai Flutter **3.24.x** (versi yang dipakai CI); package editor ini belum diperbarui untuk Flutter terbaru |
| Ingin ganti nama app | ubah `lib/core/app_info.dart` **dan** label di `tool/bootstrap.sh` / `.github/workflows/build-apk.yml` |
| Ingin ganti applicationId | ubah `--project-name` / `--org` di `tool/bootstrap.sh` dan workflow CI **sebelum rilis pertama** |

---

## Kredit & lisensi

- Aset merek (ikon launcher, splash, logo) dibuat ulang secara deterministik
  oleh `tool/branding/make_branding.py` (butuh Pillow); hasilnya disimpan di
  `android_res/` dan `assets/branding/`, lalu dipasang CI ke scaffold Android.
- Ikon merek bahasa/framework memakai **Font Awesome Free**
  (`font_awesome_flutter`) — ikon CC BY 4.0, font SIL OFL 1.1, kode MIT.
  Lisensi paket otomatis ikut di halaman lisensi aplikasi.
- Editor inti memakai `flutter_code_editor`, `highlight`, dan ekosistem
  Flutter/Dart (BSD-3-Clause).

---

Dibuat untuk belajar dan dipakai sendiri. Silakan modifikasi sesuai kebutuhan.
