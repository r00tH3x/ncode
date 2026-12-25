/// Terjemahan bahasa Inggris.
///
/// Kunci = teks Indonesia asli (termasuk placeholder `{...}`).
/// Teks yang belum ada di sini otomatis tampil dalam bahasa Indonesia.
const Map<String, String> kEnglishText = <String, String>{
  // Umum
  'Batal': 'Cancel',
  'Simpan': 'Save',
  'Hapus': 'Delete',
  'Buka': 'Open',
  'Tutup': 'Close',
  'Ganti': 'Replace',
  'Cari': 'Search',
  'Muat ulang': 'Reload',
  'Pengaturan': 'Settings',
  'Ikuti sistem': 'Follow system',
  'Terang': 'Light',
  'Gelap': 'Dark',
  'Tema gelap': 'Dark theme',
  'Tema terang': 'Light theme',
  'Bahasa': 'Language',
  'Bahasa aplikasi': 'App language',
  'Ikuti bahasa perangkat': 'Follow device language',

  // Beranda
  'Cari file (quick open)': 'Find file (quick open)',
  'Cari di proyek': 'Search in project',
  'Terakhir dibuka': 'Recently opened',
  'Proyek dari template': 'Project from template',
  'Snippet saya': 'My snippets',
  'Impor folder': 'Import folder',
  'Impor file': 'Import files',
  'Impor ZIP': 'Import ZIP',
  'Ekspor ZIP': 'Export ZIP',
  'Tutup semua tab sesi': 'Close all session tabs',
  '{count} tab dari sesi terakhir': 'Last session: {count} tab(s)',
  '{title} · {count} tab dari sesi terakhir':
      '{title} · {count} tab(s) from last session',
  'Buat proyek contoh': 'Create sample project',
  'Proyek contoh berhasil dibuat': 'Sample project created',
  'Folder "{name}" dibuat dari template':
      'Folder "{name}" created from template',
  'Gagal membuat template: {error}': 'Could not create the template: {error}',
  '1 file diimpor ke "{folder}"': '1 file imported into "{folder}"',
  '{count} file diimpor ke "{folder}"':
      '{count} files imported into "{folder}"',
  'Gagal mengimpor folder: {error}': 'Could not import the folder: {error}',
  'Gagal mengimpor file: {error}': 'Could not import the files: {error}',
  'Gagal mengimpor ZIP: {error}': 'Could not import the ZIP: {error}',
  'ZIP proyek siap dibagikan ({name})':
      'Project ZIP is ready to share ({name})',
  'Gagal mengekspor ZIP: {error}': 'Could not export the ZIP: {error}',
  'Mengekspor ZIP': 'Exporting ZIP',
  'Menyiapkan daftar file…': 'Preparing the file list…',
  'Mengompres {done} dari {total} file': 'Compressing {done} of {total} files',
  'Menyelesaikan ZIP…': 'Finishing the ZIP…',
  'Membatalkan…': 'Cancelling…',
  'Ekspor ZIP dibatalkan': 'ZIP export cancelled',
  // HTTP client
  'HTTP client': 'HTTP client',
  'HTTP request': 'HTTP request',
  'Pilih file request': 'Choose a request file',
  'Belum ada file .http': 'No .http files yet',
  'Buat file contoh berisi request GET dan POST, lalu jalankan langsung dari sini.':
      'Create a sample file with GET and POST requests, then run it right here.',
  'Buat contoh api.http': 'Create an api.http sample',
  'Gagal membuat file contoh: {error}':
      'Could not create the sample file: {error}',
  'File .http berisi request; pisahkan dengan ###.':
      'A .http file contains requests; separate them with ###.',
  'Belum ada request di {name}': 'No requests in {name}',
  'Tulis request seperti contoh di atas, pisahkan antar request dengan ###.':
      'Write requests like the example above and separate them with ###.',
  'Variabel': 'Variables',
  'Request': 'Request',
  'Body': 'Body',
  'Headers': 'Headers',
  'Kirim request': 'Send request',
  'Mengirim…': 'Sending…',
  'Menunggu respons…': 'Waiting for the response…',
  'Salin body': 'Copy body',
  'Body disalin': 'Body copied',
  'Respons biner tidak ditampilkan ({size})':
      'Binary response not shown ({size})',
  'Respons dipotong agar aplikasi tetap ringan ({size} ditampilkan)':
      'Response truncated to keep the app light ({size} shown)',
  'Riwayat sesi ({count})': 'Session history ({count})',
  // HTTP environment
  'Environment': 'Environment',
  'Environment HTTP': 'HTTP environments',
  'Tanpa environment': 'No environment',
  'Hanya pakai variabel dari file .http':
      'Use only variables from the .http file',
  'Environment menimpa variabel file': 'Environment overrides file variables',
  'Kelola environment': 'Manage environments',
  'Variabel environment': 'Environment variables',
  'Variabel file': 'File variables',
  'Belum ada environment': 'No environments yet',
  'Buat environment dev/staging/prod': 'Create dev/staging/prod environments',
  'Tambahkan contoh dev/staging/prod': 'Add dev/staging/prod samples',
  'Environment baru': 'New environment',
  'Environment menyimpan base URL, token, dan variabel lain di luar file .http.':
      'Environments keep the base URL, tokens, and other variables outside the '
          '.http file.',
  'Environment disimpan lokal di aplikasi, bukan di file proyek. Nilai rahasia tidak ditampilkan di ringkasan request.':
      'Environments are stored locally in the app, not in project files. '
          'Secret values are hidden from request summaries.',
  'Jadikan aktif': 'Make active',
  'Duplikat': 'Duplicate',
  '{name} (salinan)': '{name} (copy)',
  'Hapus environment "{name}"?': 'Delete environment "{name}"?',
  'Nama environment': 'Environment name',
  'Nama environment wajib diisi': 'Environment name is required',
  'Edit environment': 'Edit environment',
  'Simpan environment': 'Save environment',
  'Nama variabel': 'Variable name',
  'Nama variabel wajib diisi': 'Variable name is required',
  'Nama variabel tidak boleh sama: {name}': 'Duplicate variable name: {name}',
  'Nilai': 'Value',
  'Rahasia': 'Secret',
  'Hapus variabel': 'Delete variable',
  'Tambah variabel': 'Add variable',
  'Nilai disamarkan di UI': 'Value is masked in the UI',
  'Variabel rahasia disamarkan di UI dan tidak ditulis ke file proyek. Environment disimpan di preferensi privat aplikasi.':
      'Secret variables are masked in the UI and are never written to project '
          'files. Environments are stored in the app private preferences.',
  'Gagal menyimpan environment: {error}':
      'Could not save the environment: {error}',
  '{count} variabel · {secrets} rahasia':
      '{count} variables · {secrets} secret(s)',
  'Base URL dan token untuk dev/staging/prod':
      'Base URL and tokens for dev/staging/prod',
  '(kosong)': '(empty)',
  'Mengimpor folder…': 'Importing folder…',
  'Cari nama file...': 'Search file name...',
  '{count} file': '{count} files',
  'huruf apa pun, urutan bebas': 'any letters, any order',
  'Tidak ada file yang cocok': 'No matching files',
  'Tutup saran': 'Dismiss suggestions',
  'Bersihkan': 'Clear',
  'Hapus riwayat': 'Clear history',
  'Belum ada riwayat. Snapshot dibuat otomatis saat file disimpan (maksimal setiap 45 detik).':
      'No history yet. Snapshots are created automatically when you save '
          '(at most every 45 seconds).',
  '{size} · ketuk untuk bandingkan': '{size} · tap to compare',
  'Gagal membaca riwayat: {error}': 'Could not read history: {error}',
  'Snapshot dipulihkan': 'Snapshot restored',
  'Pola regex tidak valid': 'Invalid regex pattern',
  'Cari di file...': 'Search in file...',
  'Hasil sebelumnya': 'Previous match',
  'Hasil berikutnya': 'Next match',
  'Tutup pencarian': 'Close search',
  'Ganti dengan...': 'Replace with...',
  'Semua': 'All',
  'Bedakan huruf besar/kecil': 'Match case',
  'Mode regex': 'Regex mode',
  'Bandingkan snapshot': 'Compare snapshot',
  '{title} · {time} → sekarang': '{title} · {time} → now',
  'Pulihkan akan mengganti isi editor dengan snapshot ini. Perubahan masih bisa di-undo.':
      'Restoring replaces the editor content with this snapshot. You can '
          'still undo it.',
  'Pulihkan': 'Restore',
  'Tidak ada perbedaan': 'No differences',
  '+{count} baris': '+{count} lines',
  '−{count} baris': '−{count} lines',
  '{count} baris sama': '{count} identical lines',
  'Isi editor sama dengan snapshot ini':
      'The editor content matches this snapshot',
  'Tidak ada baris yang ditambah atau dihapus.':
      'No lines were added or removed.',
  'Pola regex tidak valid: {message}': 'Invalid regex pattern: {message}',
  'Pencarian gagal: {error}': 'Search failed: {error}',
  'Kata kunci di semua file': 'Keyword across all files',
  'Mencari…': 'Searching…',
  'Ketik untuk mencari di seluruh proyek': 'Type to search the whole project',
  'Tidak ada hasil': 'No results',
  'Mode regex aktif. Gunakan \$1, \$2, dst. untuk grup.':
      'Regex mode is on. Use \$1, \$2, etc. for groups.',
  'Pola pengganti': 'Replacement pattern',
  'Tidak ada hasil untuk diganti.': 'There are no results to replace.',
  'Ganti di proyek': 'Replace in project',
  '{files} file, {count} hasil. Semua kemunculan di file yang cocok akan diganti dan langsung disimpan.':
      '{files} files, {count} results. Every occurrence in matching files '
          'will be replaced and saved immediately.',
  'Hasil pencarian dipotong; hanya file yang terlihat yang akan diganti.':
      'Search results are truncated; only the visible files will be replaced.',
  'Ganti massal gagal: {error}': 'Project replace failed: {error}',
  '{count} teks diganti, {failed} file gagal.':
      '{count} occurrences replaced, {failed} files failed.',
  '{count} teks diganti di {files} file':
      '{count} occurrences replaced in {files} files',
  'Console': 'Console',
  'Live preview': 'Live preview',
  'Error': 'Error',
  'HTML + CSS + JS': 'HTML + CSS + JS',
  'Landing page': 'Landing page',
  'Hasil dipotong. Persempit kata kunci untuk melihat sisanya.':
      'Results truncated. Narrow your keyword to see the rest.',
  '{count} hasil di {files} file': '{count} results in {files} files',
  'Proyek baru dari template': 'New project from template',
  'Template membuat folder baru di dalam workspace. File yang ada tidak akan tertimpa.':
      'Templates create a new folder inside the workspace. Existing files '
          'are never overwritten.',
  'Halaman web dasar dengan file terpisah':
      'Basic web page with separate files',
  'Satu halaman promosi yang responsif': 'A responsive single-page promo',
  'Dokumen Markdown': 'Markdown document',
  'README dan panduan dengan preview': 'README and guide with preview',
  'Skrip Python': 'Python script',
  'Program Python sederhana dengan argparse':
      'Simple Python program using argparse',
  'Server HTTP Node.js': 'Node.js HTTP server',
  'Server Node.js tanpa dependensi eksternal (siap offline)':
      'Node.js server with no external dependencies (works offline)',
  'Web CRUD Node.js + SQLite': 'Node.js CRUD web + SQLite',
  'CRUD dinamis + database SQLite via WASM':
      'Dynamic CRUD + SQLite database via WASM',
  'Folder "{folder}" dibuat. Profil Dev Server "{profile}" aktif; '
          'buka Dev Server lalu tekan Mulai server.':
      'Folder "{folder}" created. Dev Server profile "{profile}" is active; '
          'open Dev Server and press Start server.',
  'Aplikasi Flutter': 'Flutter app',
  'Struktur awal aplikasi Flutter': 'Starter structure for a Flutter app',
  'Snippet baru': 'New snippet',
  'Belum ada snippet': 'No snippets yet',
  'Snippet muncul di autocomplete saat kamu mengetik kata kuncinya. Gunakan \$0 untuk menandai posisi kursor.':
      'Snippets appear in autocomplete when you type their keyword. Use \$0 '
          'to mark the cursor position.',
  'Buat snippet': 'Create snippet',
  'Edit snippet': 'Edit snippet',
  'Edit': 'Edit',
  'Kata kunci': 'Keyword',
  'mis. logx': 'e.g. logx',
  'Keterangan (opsional)': 'Description (optional)',
  'Isi snippet': 'Snippet body',
  'Kata kunci tidak boleh kosong': 'Keyword cannot be empty',
  'Kata kunci tanpa spasi': 'Keyword must not contain spaces',
  'Isi snippet tidak boleh kosong': 'Snippet body cannot be empty',
  'Tambah': 'Add',
  'Tidak ada teks yang diganti': 'No text was replaced',
  'Mengganti teks…': 'Replacing text…',
  '{count} teks diganti di file ini':
      '{count} occurrences replaced in this file',
  'Gagal mengganti teks: {error}': 'Could not replace text: {error}',
  'Halaman ini disalin': 'Page copied',
  'File dari Ncode': 'File from Ncode',
  'Gagal membagikan file: {error}': 'Could not share the file: {error}',
  '{size} · penampil file besar': '{size} · large file viewer',
  'Cari di file': 'Search in file',
  'Salin halaman': 'Copy page',
  'Bagikan file': 'Share file',
  'Hanya baca — dimuat per halaman agar file besar tidak membuat aplikasi keluar.':
      'Read-only — loaded page by page so large files cannot crash the app.',
  'Halaman sebelumnya': 'Previous page',
  'Halaman ini bukan teks UTF-8 yang valid, jadi belum bisa diedit.':
      'This page is not valid UTF-8 text, so it cannot be edited yet.',
  'Gagal membaca halaman: {error}': 'Could not read the page: {error}',
  'Edit halaman': 'Edit page',
  'Isi halaman': 'Page content',
  'Perubahan langsung disimpan ke file saat kamu menekan Simpan.':
      'Changes are written straight to the file when you tap Save.',
  'Halaman disimpan ({size})': 'Page saved ({size})',
  'Gagal menyimpan halaman: {error}': 'Could not save the page: {error}',
  'Dimuat per halaman agar file besar tidak membuat aplikasi keluar. Edit satu halaman lewat tombol pensil.':
      'Loaded page by page so large files cannot crash the app. Edit one page '
          'with the pencil button.',
  'Halaman berikutnya': 'Next page',
  'Gagal membaca file: {error}': 'Could not read the file: {error}',
  'Coba lagi': 'Try again',
  'Duplikat baris': 'Duplicate line',
  'Hapus baris': 'Delete line',
  'Pindah baris ke atas / ke bawah': 'Move line up / down',
  'Sisipkan baris di bawah / di atas': 'Insert line below / above',
  'Hasil berikutnya / sebelumnya': 'Next / previous match',
  '{count} karakter dipilih': '{count} characters selected',
  '{count} baris total': '{count} lines total',

  'Komentari / buka komentar baris': 'Comment / uncomment line',
  'Bahasa ini belum mendukung komentar baris.':
      'This language does not support line comments yet.',
  'File kosong atau tidak bisa ditampilkan':
      'The file is empty or cannot be displayed',
  'Cari di file besar': 'Search in large file',
  'Bedakan besar/kecil huruf': 'Case-sensitive',
  'Tidak ada hasil untuk "{term}"': 'No results for "{term}"',
  '{count} hasil untuk "{term}"': '{count} results for "{term}"',
  'Ganti…': 'Replace…',
  'Ketik kata kunci untuk mencari di file ini.':
      'Type a keyword to search this file.',
  '(baris kosong)': '(empty line)',
  'Byte {offset}': 'Byte {offset}',
  '{percent}% dari file': '{percent}% of file',
  'Ganti teks': 'Replace text',
  '{count} kemunculan "{term}" akan diganti.\nPerubahan langsung disimpan ke file.':
      '{count} occurrences of "{term}" will be replaced.\nChanges are saved '
          'directly to the file.',
  'Teks pengganti': 'Replacement text',
  'Kosongkan untuk menghapus teks': 'Leave empty to delete the text',
  'Ganti semua': 'Replace all',
  'Halaman terlalu lama dimuat. Coba muat ulang.':
      'The page took too long to load. Try reloading.',
  'Muat ulang preview': 'Reload preview',
  'kosong': 'empty',
  '{count} pesan': '{count} messages',
  '{count} error': '{count} error(s)',
  'Filter console': 'Filter console',
  'Bersihkan console': 'Clear console',
  'Tutup console': 'Close console',
  'Belum ada pesan. Panggil console.log() dari halaman untuk melihat hasilnya di sini.':
      'No messages yet. Call console.log() from the page to see output here.',
  'Tidak ada pesan untuk filter ini.': 'No messages for this filter.',
  'Ukuran viewport': 'Viewport size',
  'Penuh (100%)': 'Full (100%)',
  'Ponsel · 360 px': 'Phone · 360 px',
  'Tablet · 768 px': 'Tablet · 768 px',
  'Peringatan': 'Warnings',
  'Preview gagal dimuat': 'Preview failed to load',
  'Pastikan izin INTERNET ada di AndroidManifest.xml (jalankan tool/bootstrap.sh sekali).':
      'Make sure the INTERNET permission is present in AndroidManifest.xml '
          '(run tool/bootstrap.sh once).',
  'File biner tidak bisa dibuka': 'Binary files cannot be opened',
  'Gagal membuka file: {error}': 'Could not open the file: {error}',
  'File berisi baris sangat panjang — dibuka di penampil halaman':
      'The file has an extremely long line — opened in the page viewer',
  'Mode ringan: {size} — highlight dan autocomplete dimatikan supaya tetap lancar':
      'Light mode: {size} — highlighting and autocomplete are off to stay smooth',
  'Workspace belum siap': 'Workspace is not ready',
  'Folder gagal diimpor: {error}': 'Could not import the folder: {error}',
  'Pilih folder proyek': 'Choose project folder',
  'Folder tidak bisa dibaca': 'The folder cannot be read',
  'Folder tidak bisa dibaca. Android membatasi akses folder dari penyimpanan bersama; coba Impor ZIP atau salin foldernya ke penyimpanan aplikasi.':
      'The folder cannot be read. Android restricts shared-storage access; '
          'try Import ZIP or copy the folder into app storage.',
  'Pilih file untuk diimpor': 'Choose files to import',
  'Pilih file ZIP proyek': 'Choose project ZIP file',
  'File ZIP tidak bisa dibaca': 'The ZIP file cannot be read',
  'Proyek dari Ncode': 'Project from Ncode',
  'Preview error: {error}': 'Preview error: {error}',
  '404 - File tidak ditemukan': '404 - File not found',
  'Teks': 'Text',
  'Promise ditolak: ': 'Unhandled promise: ',
  '{name} · {count} simbol': '{name} · {count} symbols',
  'Baris {line}': 'Line {line}',
  'Ketuk simbol untuk melompat ke barisnya.':
      'Tap a symbol to jump to its line.',
  'Belum ada simbol yang terdeteksi': 'No symbols detected',
  'Outline membaca heading, class, fungsi, selector CSS, dan key JSON dari dokumen ini.':
      'The outline reads headings, classes, functions, CSS selectors, and '
          'JSON keys from this document.',
  'Belum ada file yang dibuka.\nFile yang Anda buka akan muncul di sini.':
      'No file opened yet.\nFiles you open will show up here.',

  // Pengaturan
  'Tampilan aplikasi': 'App appearance',
  'Editor': 'Editor',
  'Autocomplete': 'Autocomplete',
  'Saran kata kunci, tag HTML, dan snippet saat mengetik':
      'Keyword, HTML tag, and snippet suggestions while typing',
  'Nomor baris': 'Line numbers',
  'Tampilkan nomor baris di tepi kiri editor':
      'Show line numbers on the left edge of the editor',
  'Word wrap': 'Word wrap',
  'Baris panjang turun ke baris berikutnya':
      'Long lines wrap onto the next line',
  'Ukuran font: {size} pt': 'Font size: {size} pt',
  'Tema editor': 'Editor theme',
  'Workspace': 'Workspace',
  'Tentang': 'About',
  'Versi {version}': 'Version {version}',
  'Nusacode · Editor kode & proyek di Android':
      'Nusacode · Code & project editor for Android',

  // Pohon proyek
  'File baru': 'New file',
  'Folder baru': 'New folder',
  'Belum ada file di workspace': 'No files in the workspace yet',
  'File biner belum bisa dibuka di editor':
      'Binary files cannot be opened in the editor',
  'Folder Baru': 'New Folder',
  'Nama folder': 'Folder name',
  'contoh: app.js': 'example: app.js',
  'Nama tidak boleh kosong': 'Name cannot be empty',
  'Folder dibuat': 'Folder created',
  'File dibuat': 'File created',
  'Gagal membuat: {error}': 'Could not create: {error}',
  'Ganti nama': 'Rename',
  'File baru di folder ini': 'New file in this folder',
  'Folder baru di folder ini': 'New folder in this folder',
  'Nama baru': 'New name',
  'Gagal mengganti nama: {error}': 'Could not rename: {error}',
  'Hapus item?': 'Delete item?',
  '"{name}" akan dihapus permanen.': '"{name}" will be permanently deleted.',
  'Dihapus: {name}': 'Deleted: {name}',
  'Gagal menghapus: {error}': 'Could not delete: {error}',
  // Editor
  'Tutup pratinjau samping': 'Close split preview',
  'Pratinjau di samping': 'Side-by-side preview',
  'Pohon proyek': 'Project tree',
  'Riwayat file': 'File history',
  'Lompat ke baris': 'Go to line',
  'Perbesar / perkecil ukuran font editor':
      'Increase / decrease editor font size',
  'Kembalikan ukuran font editor': 'Reset editor font size',
  'Alihkan word wrap': 'Toggle word wrap',

  'Perbesar font editor': 'Increase editor font',
  'Perkecil font editor': 'Decrease editor font',
  'Tutup semua tab': 'Close all tabs',
  'Urungkan': 'Undo',
  'Ulangi': 'Redo',
  'Cari & ganti (dalam file)': 'Find & replace (in file)',
  'Rapikan dokumen': 'Format document',
  'Outline dokumen': 'Document outline',
  'Perluas Emmet (mis. ! atau div.container)':
      'Expand Emmet (e.g. ! or div.container)',
  'Belum ada file yang dibuka': 'No file open',
  'Tutup tab': 'Close tab',
  'Perluas singkatan': 'Expand abbreviation',
  'Mode ringan: file besar — highlight & autocomplete dimatikan':
      'Light mode: large file — highlighting & autocomplete are off',
  'Lompat': 'Go',
  'Masukkan angka': 'Enter a number',
  'Baris harus antara 1 dan {max}': 'Line must be between 1 and {max}',
  'Baris {line} tidak ditemukan': 'Line {line} was not found',
  'Dokumen gagal dirapikan.': 'The document could not be formatted.',
  'Dokumen sudah rapi.': 'The document is already formatted.',
  'Dokumen dirapikan.': 'Document formatted.',
  'File biner tidak bisa di-preview': 'Binary files cannot be previewed',
  // Multi-proyek
  'Proyek': 'Projects',
  'Ganti proyek': 'Switch project',
  'Proyek baru': 'New project',
  'Nama proyek': 'Project name',
  'Contoh: Blog pribadi': 'Example: Personal blog',
  'Ganti nama proyek': 'Rename project',
  'Hapus proyek': 'Delete project',
  'Hapus proyek "{name}"? Semua file di folder proyek ini akan dihapus permanen.':
      'Delete project "{name}"? Every file in this project folder will be '
          'permanently deleted.',
  'Proyek "{name}" dibuat': 'Project "{name}" created',
  'Gagal membuat proyek: {error}': 'Could not create the project: {error}',
  'Proyek dihapus': 'Project deleted',
  'Gagal menghapus proyek': 'Could not delete the project',
  'Sedang dibuka': 'Currently open',
  'Proyek bawaan · ketuk untuk membuka': 'Default project · tap to open',
  'Ketuk untuk membuka': 'Tap to open',
  'Aktif: {name}': 'Active: {name}',
  'Setiap proyek punya folder dan tab sendiri. Proyek disimpan di penyimpanan internal aplikasi; ekspor ZIP untuk memindahkannya ke perangkat lain. Fitur Proyek dari folder menyalin folder dari penyimpanan HP menjadi proyek baru tanpa mengubah folder aslinya.':
      'Every project has its own folder and tabs. Projects are stored in the '
          'app internal storage; export a ZIP to move them to another device. '
          'Project from folder copies a folder from device storage into a new '
          'project without changing the original folder.',
  'Proyek dari folder': 'Project from folder',
  'Duplikat proyek': 'Duplicate project',
  'Menduplikasi proyek…': 'Duplicating project…',
  'Proyek "{name}" diduplikasi': 'Project "{name}" duplicated',
  'Gagal menduplikasi proyek': 'Could not duplicate the project',
  'Gagal menduplikasi proyek: {error}':
      'Could not duplicate the project: {error}',
  'Pilih folder lalu salin jadi proyek…':
      'Pick a folder and copy it as a new project…',
  'Impor folder dibatalkan': 'Folder import cancelled',
  'Proyek "{name}" dibuat dari folder': 'Project "{name}" created from folder',
  'Git lokal': 'Local Git',
  'Belum ada repositori Git': 'No Git repository yet',
  'Inisialisasi Git': 'Initialize Git',
  'Git lokal berjalan sepenuhnya offline di dalam proyek. Buat commit untuk menyimpan titik pulih, lihat diff, dan kembalikan file ke versi sebelumnya. Tidak perlu akun.':
      'Local Git runs fully offline inside the project. Create commits to save '
          'restore points, view diffs, and revert files to earlier versions. '
          'No account needed.',
  'Repositori dibuat dengan branch main dan commit pertama berisi seluruh file proyek.':
      'The repository is created with the main branch and a first commit '
          'containing every project file.',
  'Perubahan': 'Changes',
  'Riwayat': 'History',
  'Tidak ada perubahan': 'No changes',
  '{count} file berubah': '{count} files changed',
  'Pesan commit': 'Commit message',
  'Ringkas perubahan yang dibuat': 'Summarize the changes you made',
  'Commit semua perubahan': 'Commit all changes',
  'Menyimpan commit…': 'Saving commit…',
  'Commit {hash} dibuat': 'Commit {hash} created',
  'Tidak ada perubahan untuk di-commit': 'Nothing to commit',
  'Pesan commit masih kosong': 'Commit message is still empty',
  'Gagal membuat commit: {error}': 'Could not create the commit: {error}',
  'Gagal membuka Git: {error}': 'Could not open Git: {error}',
  'Memuat status Git terlalu lama. Coba muat ulang.':
      'Loading Git status took too long. Try reloading.',
  'Gagal menginisialisasi Git: {error}': 'Could not initialize Git: {error}',
  'Gagal membaca commit: {error}': 'Could not read the commit: {error}',
  'Gagal membaca diff: {error}': 'Could not read the diff: {error}',
  'Gagal mengembalikan file: {error}': 'Could not restore the file: {error}',
  'Diubah': 'Modified',
  'Dihapus': 'Deleted',
  'Commit ini tidak mengubah file': 'This commit did not change any files',
  'Belum ada commit': 'No commits yet',
  'Diff Git': 'Git diff',
  '… {count} baris sama': '… {count} unchanged lines',
  'File biner — pratinjau teks tidak tersedia':
      'Binary file — text preview is not available',
  'Kembalikan file?': 'Restore file?',
  'Perubahan pada "{path}" akan dibuang dan diganti isi dari commit terakhir.':
      'Changes to "{path}" will be discarded and replaced with the latest '
          'commit version.',
  'Kembalikan': 'Restore',
  'Kembalikan dari commit terakhir': 'Restore from latest commit',
  'Working tree bersih. Semua perubahan sudah tersimpan di commit terakhir.':
      'The working tree is clean. Every change is saved in the latest commit.',
  'File .http baru': 'New .http file',
  'Nama file': 'File name',
  'Isi awal': 'Starting content',
  'Buat file': 'Create file',
  'Gagal membuat file: {error}': 'Could not create the file: {error}',
  'GET sederhana': 'Simple GET',
  'POST JSON': 'POST JSON',
  'Kosong': 'Empty',
  'File .http berisi request; pisahkan dengan ###. Buat file sendiri lewat ikon dokumen di kanan atas.':
      'A .http file contains requests; separate them with ###. Create your own '
          'file with the document icon in the top right.',
  'Ter-stage': 'Staged',
  'Belum di-stage': 'Not staged',
  'Belum dilacak': 'Untracked',
  'Ter-stage: {state}': 'Staged: {state}',
  'Stage file': 'Stage file',
  'Keluarkan dari stage': 'Unstage file',
  'Buang perubahan': 'Discard changes',
  'Stage semua': 'Stage all',
  'Stage semua file': 'Stage all files',
  'Unstage semua': 'Unstage all',
  'Unstage semua file': 'Unstage all files',
  'Commit file ter-stage': 'Commit staged files',
  'Commit {count} file': 'Commit {count} files',
  'Stage dulu file yang ingin di-commit':
      'Stage the files you want to commit first',
  'Memproses Git…': 'Processing Git…',
  'Men-stage semua file…': 'Staging all files…',
  'Memulihkan proyek…': 'Restoring project…',
  'Berpindah branch…': 'Switching branch…',
  'Branch': 'Branches',
  'Branch lokal di proyek ini': 'Local branches in this project',
  'Belum ada branch': 'No branches yet',
  'Branch baru': 'New branch',
  'Nama branch': 'Branch name',
  'Pindah ke branch baru': 'Switch to the new branch',
  'Buat branch': 'Create branch',
  'Nama branch tidak valid: {error}': 'Invalid branch name: {error}',
  'Hapus branch': 'Delete branch',
  'Hapus branch?': 'Delete branch?',
  'Hapus paksa': 'Force delete',
  'Branch "{name}" akan dihapus. Commit di branch lain tidak terpengaruh.':
      'Branch "{name}" will be deleted. Commits on other branches are not '
          'affected.',
  'Branch "{name}" punya commit yang belum digabung. Menghapusnya bisa membuat commit itu sulit ditemukan.':
      'Branch "{name}" has commits that are not merged. Deleting it may make '
          'those commits hard to find.',
  'Branch itu punya commit yang belum digabung ke branch aktif.':
      'That branch has commits that are not merged into the active branch.',
  'Working tree masih kotor. Commit atau buang perubahan dulu.':
      'The working tree is still dirty. Commit or discard the changes first.',
  'Commit atau buang perubahan dulu sebelum memulihkan':
      'Commit or discard the changes before restoring',
  'Amend': 'Amend',
  'Amend commit terakhir': 'Amend latest commit',
  'Isi staging area akan digabung ke commit terakhir. Riwayat tidak bertambah.':
      'The staging area will be merged into the latest commit. History does '
          'not grow.',
  'Commit {hash} diperbarui': 'Commit {hash} updated',
  'Batalkan commit terakhir': 'Undo latest commit',
  'Batalkan commit terakhir?': 'Undo latest commit?',
  'Batalkan commit': 'Undo commit',
  'Commit "{message}" akan dihapus dari riwayat. Semua perubahannya tetap ada di file dan kembali belum di-stage.':
      'Commit "{message}" will be removed from history. All of its changes '
          'stay in the files and become unstaged again.',
  'Pulihkan proyek ke commit ini': 'Restore project to this commit',
  'Pulihkan proyek?': 'Restore project?',
  'Semua file akan disamakan dengan commit {hash} lalu disimpan sebagai commit baru. Riwayat lama tetap ada.':
      'Every file will match commit {hash} and be saved as a new commit. The '
          'old history is kept.',
  'Proyek dipulihkan ke {hash}': 'Project restored to {hash}',
  'Index dibanding commit terakhir': 'Index compared to latest commit',
  'File di disk dibanding index': 'File on disk compared to index',
  'Perubahan pada commit ini': 'Changes in this commit',
  'File "{path}" belum dilacak Git dan akan dihapus permanen.':
      'File "{path}" is not tracked by Git and will be deleted permanently.',
  'Perubahan pada "{path}" yang belum di-stage akan dibuang.':
      'Unstaged changes to "{path}" will be discarded.',
  'Hapus file': 'Delete file',
  'Buang': 'Discard',
  'Git lokal berjalan sepenuhnya offline di dalam proyek. Stage file, buat commit, pindah branch, dan pulihkan versi lama tanpa akun atau server.':
      'Local Git runs fully offline inside the project. Stage files, create '
          'commits, switch branches, and restore old versions without an '
          'account or server.',
  'Identitas Git': 'Git identity',
  'Nama': 'Name',
  'Email': 'Email',
  'Nama dan email ini dipakai sebagai author pada commit baru. Disimpan di .git/config proyek.':
      'This name and email are used as the author on new commits. They are '
          'stored in the project .git/config.',
  'Identitas Git disimpan': 'Git identity saved',
  'File terlalu besar untuk diff teks': 'File is too large for a text diff',
  'Letakkan kursor setelah singkatan Emmet, misalnya ! atau div.container':
      'Place the cursor after an Emmet abbreviation, e.g. ! or div.container',
  'Ambil commit dan branch tanpa mengubah file':
      'Fetch commits and branches without changing files',
  'Atur URL repositori Git remote. Token disimpan di perangkat, bukan di folder proyek.':
      'Set the remote Git repository URL. The token is stored on this device, not in the project folder.',
  'Belum diatur': 'Not configured',
  'Branch lokal lebih maju dari remote. Gunakan Push untuk mengirim commit.':
      'The local branch is ahead of the remote. Use Push to send commits.',
  'Branch sudah paling baru': 'The branch is already up to date',
  'Branch {branch} dibuat di remote ({count} objek dikirim)':
      'Branch {branch} created on the remote ({count} objects sent)',
  'Clone': 'Clone',
  'Clone dari remote': 'Clone from remote',
  'Clone repositori Git lewat HTTPS lalu buka sebagai proyek baru.':
      'Clone a Git repository over HTTPS and open it as a new project.',
  'Contoh: https://github.com/user/repo':
      'Example: https://github.com/user/repo',
  'Disimpan di penyimpanan privat aplikasi, tidak ditulis ke proyek.':
      'Stored in the app\'s private storage, never written to the project.',
  'Fetch': 'Fetch',
  'Fetch dari remote': 'Fetch from remote',
  'Fetch selesai: {count} objek baru dari remote':
      'Fetch complete: {count} new objects from the remote',
  'Gagal clone dari remote: {error}': 'Failed to clone from remote: {error}',
  'Git lokal berjalan offline di dalam proyek. Stage file, buat commit, pindah branch, dan pulihkan versi lama tanpa akun atau server. Untuk sinkronisasi, atur remote HTTPS setelah inisialisasi.':
      'Local Git runs offline inside the project. Stage files, create commits, switch branches, and restore old versions without an account or server. For syncing, configure an HTTPS remote after initialization.',
  'Kirim commit branch aktif ke remote':
      'Send commits from the active branch to the remote',
  'Kosongkan untuk memakai nama dari URL.':
      'Leave empty to use the name from the URL.',
  'Menarik perubahan dari remote…': 'Pulling changes from remote…',
  'Meng-clone repositori…': 'Cloning repository…',
  'Mengambil data dari remote…': 'Fetching data from remote…',
  'Mengirim commit ke remote…': 'Sending commits to remote…',
  'Nama proyek (opsional)': 'Project name (optional)',
  'Pengaturan remote': 'Remote settings',
  'Proyek "{name}" di-clone dari remote': 'Project "{name}" cloned from remote',
  'Pull': 'Pull',
  'Pull dari remote': 'Pull from remote',
  'Pull selesai: branch {branch} maju ke {hash}':
      'Pull complete: branch {branch} fast-forwarded to {hash}',
  'Push': 'Push',
  'Push ke remote': 'Push to remote',
  'Push paksa': 'Force push',
  'Push paksa akan menimpa riwayat branch "{branch}" di remote dengan commit lokal. Perubahan remote yang belum ditarik bisa hilang.':
      'Force push will overwrite the remote history of branch "{branch}" with local commits. Remote changes that have not been pulled may be lost.',
  'Push paksa ke remote…': 'Force pushing to remote…',
  'Push paksa selesai: {count} objek dikirim':
      'Force push complete: {count} objects sent',
  'Push paksa?': 'Force push?',
  'Push selesai: {count} objek dikirim': 'Push complete: {count} objects sent',
  'Remote Git': 'Git remote',
  'Remote disimpan': 'Remote saved',
  'Remote sudah paling baru': 'Remote is already up to date',
  'Remote sudah sinkron dengan perangkat ini':
      'Remote is already in sync with this device',
  'Sembunyikan token': 'Hide token',
  'Setiap proyek punya folder dan tab sendiri. Proyek disimpan di penyimpanan internal aplikasi; ekspor ZIP untuk memindahkannya ke perangkat lain. Fitur Proyek dari folder menyalin folder dari penyimpanan HP menjadi proyek baru tanpa mengubah folder aslinya. Clone dari remote mengambil repositori Git HTTPS menjadi proyek baru.':
      'Each project has its own folder and tabs. Projects are stored in the app\'s internal storage; export a ZIP to move them to another device. Project from folder copies a folder from phone storage into a new project without changing the original folder. Clone from remote fetches a Git HTTPS repository as a new project.',
  'Tampilkan token': 'Show token',
  'Tanpa token': 'No token',
  'Tarik perubahan dengan fast-forward aman':
      'Pull changes with a safe fast-forward',
  'Token akses (opsional)': 'Access token (optional)',
  'Token tersimpan di perangkat': 'Token stored on this device',
  'URL remote (HTTPS)': 'Remote URL (HTTPS)',
  'Username (opsional)': 'Username (optional)',
  'Akses ke remote ditolak. Pastikan token punya izin untuk repositori ini.':
      'Access to the remote was denied. Make sure the token has permission for this repository.',
  'Autentikasi remote gagal. Periksa username dan token.':
      'Remote authentication failed. Check the username and token.',
  'Balasan Git tidak valid: {detail}': 'Invalid Git response: {detail}',
  'Balasan remote kosong': 'The remote returned an empty response',
  'Balasan remote terlalu besar untuk diproses.':
      'The remote response is too large to process.',
  'Balasan remote tidak dikenal: {detail}': 'Unknown remote response: {detail}',
  'Branch {branch} berbeda dari remote {remote}: ada commit di kedua sisi. Pull cepat tidak bisa; selesaikan manual atau push branch lain.':
      'Branch {branch} has diverged from remote {remote}: there are commits on both sides. A fast-forward pull is not possible; resolve it manually or push another branch.',
  'Branch {branch} tidak ada di remote {remote}.':
      'Branch {branch} does not exist on remote {remote}.',
  'Buat commit pertama sebelum push.': 'Create a first commit before pushing.',
  'Data pack Git rusak: {detail}': 'Corrupt Git pack data: {detail}',
  'Folder tujuan clone tidak kosong.':
      'The clone destination folder is not empty.',
  'HEAD sedang terlepas. Pindah ke branch lokal dulu sebelum pull.':
      'HEAD is detached. Switch to a local branch before pulling.',
  'HEAD sedang terlepas. Pindah ke branch lokal dulu sebelum push.':
      'HEAD is detached. Switch to a local branch before pushing.',
  'Jangan menaruh username atau token di URL. Gunakan kolom token.':
      'Do not put a username or token in the URL. Use the token field instead.',
  'Komunikasi dengan remote gagal: {detail}':
      'Communication with the remote failed: {detail}',
  'Koneksi aman ke remote gagal: {detail}':
      'Secure connection to the remote failed: {detail}',
  'Koneksi ke remote habis waktu. Periksa jaringan lalu coba lagi.':
      'The connection to the remote timed out. Check your network and try again.',
  'Layanan remote tidak sesuai: {detail}':
      'Unexpected remote service: {detail}',
  'Objek delta Git rusak: {detail}': 'Corrupt Git delta object: {detail}',
  'Paket sideband tidak dikenal: {detail}': 'Unknown sideband packet: {detail}',
  'Push ditolak: remote sudah punya commit baru yang belum digabung. Pull dulu atau lakukan push paksa.':
      'Push rejected: the remote has new commits that are not merged yet. Pull first or use force push.',
  'Remote gagal membuka pack: {reason}':
      'The remote failed to unpack the pack: {reason}',
  'Remote mengalihkan permintaan tanpa alamat tujuan (HTTP {status}).':
      'The remote redirected the request without a destination (HTTP {status}).',
  'Remote mengembalikan HTTP {status}.': 'The remote returned HTTP {status}.',
  'Remote mengembalikan kesalahan: {detail}':
      'The remote returned an error: {detail}',
  'Remote mengirim kesalahan: {reason}': 'The remote sent an error: {reason}',
  'Remote menolak data karena ukurannya terlalu besar.':
      'The remote rejected the data because it is too large.',
  'Remote menolak permintaan: {reason}':
      'The remote rejected the request: {reason}',
  'Remote menolak push: {reason}': 'The remote rejected the push: {reason}',
  'Remote menolak update {ref}: {reason}':
      'The remote rejected update {ref}: {reason}',
  'Remote terlalu sering mengalihkan permintaan.':
      'The remote redirected too many times.',
  'Remote tidak mengonfirmasi update {ref}':
      'The remote did not confirm update {ref}',
  'Remote {remote} belum diatur. Atur URL dan token dulu.':
      'Remote {remote} is not configured yet. Set the URL and token first.',
  'Remote {remote} punya commit yang belum ada di perangkat ini. Jalankan Pull dulu sebelum Push.':
      'Remote {remote} has commits that are not on this device yet. Run Pull before Push.',
  'Repositori remote tidak ditemukan. Periksa URL dan izin akses.':
      'Remote repository not found. Check the URL and access permissions.',
  'Tidak dapat terhubung ke remote: {detail}':
      'Unable to connect to the remote: {detail}',
  'Tipe objek Git tidak dikenal: {type}': 'Unknown Git object type: {type}',
  'URL remote belum memuat nama repositori.':
      'The remote URL does not contain a repository name.',
  'URL remote harus diawali https:// atau http://':
      'The remote URL must start with https:// or http://',
  'URL remote tidak boleh kosong': 'The remote URL cannot be empty',

  // HTTP workbench dan Git exception tambahan
  'Ambil branch': 'Checkout branch',
  'Berpindah ke branch remote…': 'Switching to remote branch…',
  'Branch "{branch}" akan dibuat sebagai branch lokal lalu proyek dipindah ke sana. Tab editor yang terbuka akan ditutup.':
      'Branch "{branch}" will be created as a local branch and the project will switch to it. Open editor tabs will be closed.',
  'Branch remote': 'Remote branches',
  'Ketuk untuk mengambil dan berpindah ke branch':
      'Tap to fetch and switch to the branch',
  'Pindah ke branch remote?': 'Switch to remote branch?',
  'Auth': 'Auth',
  'Basic auth': 'Basic auth',
  'Bearer token': 'Bearer token',
  'Belum ada header.': 'No headers yet.',
  'Belum ada parameter query.': 'No query parameters yet.',
  'Belum ada riwayat request.': 'No request history yet.',
  'Dikirim sebagai Authorization: Basic (base64). Variabel {{nama}} di username/password diselesaikan saat dikirim.':
      'Sent as Authorization: Basic (base64). {{nama}} variables in username/password are resolved when sending.',
  'Dikirim sebagai Authorization: Bearer …': 'Sent as Authorization: Bearer …',
  'Duplikat request': 'Duplicate request',
  'Environment: {name}': 'Environment: {name}',
  'Gagal': 'Failed',
  'Gagal menyimpan file: {error}': 'Could not save the file: {error}',
  'Ganti nama request': 'Rename request',
  'Hapus request': 'Delete request',
  'Hapus request "{name}"?': 'Delete request "{name}"?',
  'Hapus semua riwayat request?': 'Delete all request history?',
  'Header': 'Header',
  'Header Authorization manual tetap dipakai dari tab Headers.':
      'The manual Authorization header from the Headers tab is still used.',
  'Kelola request': 'Manage requests',
  'Key': 'Key',
  'Method': 'Method',
  'Nama request': 'Request name',
  'Nilai rahasia disamarkan di riwayat request.':
      'Secret values are masked in request history.',
  'Params': 'Params',
  'Password': 'Password',
  'Perubahan request belum disimpan ke file .http.':
      'Request changes have not been saved to the .http file.',
  'Pretty': 'Pretty',
  'Rapikan JSON': 'Prettify JSON',
  'Raw': 'Raw',
  'Request akan dihapus dari file .http.':
      'The request will be removed from the .http file.',
  'Request baru': 'New request',
  'Request disimpan': 'Request saved',
  'Request yang dikirim akan tersimpan di sini.':
      'Requests you send will be stored here.',
  'Riwayat request ({count})': 'Request history ({count})',
  'Semua riwayat request dan respons yang tersimpan akan dihapus.':
      'All saved request and response history will be deleted.',
  'Simpan file': 'Save file',
  'Simpan perubahan?': 'Save changes?',
  'Tambah header': 'Add header',
  'Tambah parameter': 'Add parameter',
  'Tanpa auth': 'No auth',
  'Tidak memakai Authorization.': 'No Authorization header is used.',
  'Token': 'Token',
  'URL': 'URL',
  'Username': 'Username',
  'Value': 'Value',
  'File index Git rusak': 'The Git index file is corrupt',
  'File index Git rusak (checksum)':
      'The Git index file is corrupt (checksum mismatch)',
  'Index Git versi 4 belum didukung; jalankan git reset di repo lain':
      'Git index version 4 is not supported yet; run git reset in another repository tool',
  'Index Git versi {version} belum didukung; jalankan git reset di repo lain':
      'Git index version {version} is not supported yet; run git reset in another repository tool',
  'Index Git memakai extended flag yang belum didukung; jalankan git reset di repo lain':
      'The Git index uses unsupported extended flags; run git reset in another repository tool',
  'Index Git sedang konflik merge; selesaikan konflik di komputer dulu':
      'The Git index has merge conflicts; resolve them on a computer first',
  'Path adalah folder, bukan file: {path}':
      'Path is a folder, not a file: {path}',
  'Pesan commit tidak boleh kosong': 'Commit message cannot be empty',
  'Belum ada commit untuk di-amend': 'There is no commit to amend yet',
  'Belum ada commit untuk dibatalkan': 'There is no commit to undo yet',
  'Objek {hash} bukan commit': 'Object {hash} is not a commit',
  'Objek {hash} bukan tree': 'Object {hash} is not a tree',
  'Commit {hash} tidak punya tree': 'Commit {hash} has no tree',
  'Pack Git rusak ({name}): {detail}': 'Corrupt Git pack ({name}): {detail}',
  'Branch remote "{name}" tidak ditemukan':
      'Remote branch "{name}" was not found',
  'Branch "{name}" sudah ada': 'Branch "{name}" already exists',
  'Buat commit pertama dulu sebelum membuat branch':
      'Create a first commit before creating a branch',
  'Branch "{name}" tidak ditemukan': 'Branch "{name}" was not found',
  'Branch aktif tidak bisa dihapus': 'The active branch cannot be deleted',
  'Branch "{name}" punya commit yang belum digabung':
      'Branch "{name}" has commits that are not merged yet',
  'Nama dan email Git tidak valid': 'Git name and email are not valid',
  'Nama remote tidak valid: {name}': 'Invalid remote name: {name}',
  'Hash tidak valid: {hash}': 'Invalid hash: {hash}',
  'Nama ref tidak valid: {ref}': 'Invalid ref name: {ref}',
  'Nama branch tidak boleh kosong': 'Branch name cannot be empty',
  'Nama branch tidak boleh diawali - atau .':
      'Branch name cannot start with - or .',
  'Nama branch tidak boleh berakhir /, ., atau .lock':
      'Branch name cannot end with /, ., or .lock',
  'Nama branch mengandung karakter yang tidak diizinkan':
      'Branch name contains characters that are not allowed',
  'HEAD sedang terlepas': 'HEAD is detached',
  'Objek {hash} tidak ditemukan': 'Object {hash} was not found',
  'Objek {hash} rusak': 'Object {hash} is corrupt',
  'Header objek {hash} rusak': 'Object header {hash} is corrupt',
  'Path tidak valid: {path}': 'Invalid path: {path}',
  'Commit atau buang perubahan pada file yang dilacak dulu':
      'Commit or discard changes to tracked files first',
  'File "{path}" belum dilacak dan akan tertimpa checkout':
      'File "{path}" is not tracked yet and would be overwritten by checkout',
  'Folder "{path}" berisi file yang belum dilacak dan akan tertimpa checkout':
      'Folder "{path}" contains untracked files and would be overwritten by checkout',
  'File "{path}" belum dilacak dan menghalangi checkout':
      'File "{path}" is not tracked yet and blocks checkout',
  'Folder "{path}" berisi file lain dan menghalangi checkout':
      'Folder "{path}" contains other files and blocks checkout',
  '1-65535; port 8080 sering dipakai': '1-65535; port 8080 is commonly used',
  'Aksi profil': 'Profile actions',
  'Alamat IP kustom': 'Custom IP address',
  'Alamat bind': 'Bind address',
  'Alamat kustom': 'Custom address',
  'Atur profil lalu tekan Mulai server.':
      'Configure a profile, then press Start server.',
  'Aturan {n}': 'Rule {n}',
  'Belum ada aturan proxy.': 'No proxy rules yet.',
  'Belum ada request masuk. Jalankan server lalu buka URL-nya.':
      'No requests yet. Start the server and open its URL.',
  'Buang perubahan profil?': 'Discard profile changes?',
  'Buang prefix path': 'Strip path prefix',
  'Buka di browser': 'Open in browser',
  'Buka server ke jaringan?': 'Expose server to the network?',
  'CORS': 'CORS',
  'Contoh: /api/users → /users di target':
      'Example: /api/users → /users on target',
  'Dev server': 'Dev server',
  '{count} baris log terbaru': '{count} latest log lines',
  'Server statis menyajikan file dan mendukung fallback SPA, proxy, CORS, Basic auth, dan HTTPS.':
      'The static server serves files and supports SPA fallback, proxy, CORS, Basic auth, and HTTPS.',
  'Server statis menyajikan file dan mendukung fallback SPA, proxy HTTP/WebSocket, CORS, Basic auth, dan HTTPS.':
      'The static server serves files and supports SPA fallback, HTTP/WebSocket proxy, CORS, Basic auth, and HTTPS.',
  'Semua log disalin': 'All logs copied',
  'Salin semua': 'Copy all',
  'Runtime Node.js tidak tersedia untuk perangkat ini':
      'The Node.js runtime is not available for this device',
  'Runtime Node.js hanya tersedia di Android':
      'The Node.js runtime is only available on Android',
  'Profil bukan mode Node.js': 'Profile is not in Node.js mode',
  'Perangkat lain di jaringan yang sama bisa mengakses server Node.js lewat alamat yang ditampilkan. Pastikan aplikasi Node Anda memakai process.env.HOST dan tidak membuka data sensitif.':
      'Other devices on the same network can reach the Node.js server via the displayed addresses. Make sure your Node app uses process.env.HOST and does not expose sensitive data.',
  'Path entry Node harus berada di dalam folder kerja proyek':
      'Node entry path must stay inside the project working folder',
  'Pastikan node_modules sudah ada di proyek. Ncode tidak bisa menjalankan npm install di HP.':
      'Make sure node_modules already exists in the project. Ncode cannot run npm install on the phone.',
  'Node.js {version} tertanam di Ncode tanpa Termux atau aplikasi tambahan.':
      'Node.js {version} is embedded in Ncode without Termux or extra apps.',
  'Node.js {version} tertanam': 'Node.js {version} embedded',
  'Node.js tertanam': 'Embedded Node.js',
  'Node.js gagal dijalankan: {error}': 'Node.js failed to start: {error}',
  'Node.js berhenti tanpa kode keluar (process.exit atau crash).':
      'Node.js stopped without an exit code (process.exit or crash).',
  'Node.js crash: {detail}': 'Node.js crash: {detail}',
  'Node.js berhenti dengan kode {code}.': 'Node.js exited with code {code}.',
  'Node.js berhenti.': 'Node.js stopped.',
  'Modul Node.js tidak ditemukan. Pastikan node_modules ada atau gunakan modul bawaan Node.':
      'Node.js module not found. Make sure node_modules exists or use Node built-in modules.',
  'Mode kompatibilitas (tanpa JIT)': 'Compatibility mode (no JIT)',
  'Nonaktifkan JIT V8 bila Node.js langsung berhenti atau crash di perangkat tertentu. Lebih lambat, tetapi lebih stabil.':
      'Disable V8 JIT if Node.js exits or crashes immediately on certain devices. Slower, but more stable.',
  'Layanan Node.js tidak merespons': 'The Node.js service is not responding',
  'Layanan Node.js tidak merespons. Izinkan Ncode berjalan di latar belakang (hapus optimasi baterai) lalu coba lagi.':
      'The Node.js service is not responding. Allow Ncode to run in the background (remove battery optimization) and try again.',
  'Jenis server': 'Server type',
  'Gagal menjalankan Node.js: {error}': 'Failed to run Node.js: {error}',
  'Fitur khusus file statis (fallback SPA, CORS, Basic auth, HTTPS, reverse proxy) tidak dipakai saat mode Node.js.':
      'Static-only features (SPA fallback, CORS, Basic auth, HTTPS, reverse proxy) are not used in Node.js mode.',
  'Folder kerja "{root}" tidak ditemukan atau bukan folder':
      'Working folder "{root}" was not found or is not a folder',
  'Folder kerja harus berada di dalam proyek':
      'Working folder must be inside the project',
  'Folder kerja (relatif proyek)': 'Working folder (relative to project)',
  'File statis (SPA)': 'Static files (SPA)',
  'File .js/.cjs/.mjs yang dijalankan, mis. server.js atau src/index.js':
      'JavaScript file to run (.js/.cjs/.mjs), e.g. server.js or src/index.js',
  'Entry Node "{entry}" tidak ditemukan': 'Node entry "{entry}" was not found',
  'Entry Node wajib diisi (mis. server.js)':
      'Node entry is required (e.g. server.js)',
  'Entry Node harus berupa file .js, .cjs, atau .mjs':
      'Node entry must be a .js, .cjs, or .mjs file',
  'Entry Node harus berada di dalam folder kerja proyek':
      'Node entry must stay inside the project working folder',
  'Entry Node (relatif folder kerja)':
      'Node entry (relative to working folder)',
  'Direktori kerja Node (cwd), mis. . atau backend':
      'Node working directory (cwd), e.g. . or backend',
  'Belum ada output Node.js. Jalankan server untuk melihat stdout/stderr.':
      'No Node.js output yet. Start the server to see stdout/stderr.',
  'Batasan nodejs-mobile: child_process, cluster, modul intl/ICU, debugger V8, dan addon native tidak didukung. Modul npm murni JavaScript yang sudah ada di node_modules tetap bisa dipakai.':
      'nodejs-mobile limitations: child_process, cluster, intl/ICU, the V8 debugger, and native addons are not supported. Pure JavaScript npm modules already present in node_modules still work.',
  'Aplikasi Node harus membaca process.env.PORT dan process.env.HOST. Ncode mengisi PORT, HOST, NODE_ENV=development, dan NCODE=1.':
      'Your Node app should read process.env.PORT and process.env.HOST. Ncode sets PORT, HOST, NODE_ENV=development, and NCODE=1.',
  'Argumen Node tidak valid: escape di akhir':
      'Invalid Node arguments: trailing escape',
  'Argumen Node tidak valid: tanda kutip belum ditutup':
      'Invalid Node arguments: unterminated quote',
  'Argumen Node tidak valid: berisi karakter NUL':
      'Invalid Node arguments: contains a NUL character',
  'Argumen dipisah spasi; gunakan tanda kutip untuk nilai berspasi':
      'Arguments are separated by spaces; use quotes for values with spaces',
  'Argumen Node (opsional)': 'Node arguments (optional)',
  'Dev server berjalan': 'Dev server is running',
  'Dev server dihentikan': 'Dev server stopped',
  'Duplikat profil': 'Duplicate profile',
  'Durasi': 'Duration',
  'Dynamic dev server': 'Dynamic dev server',
  'Fallback SPA (index.html)': 'SPA fallback (index.html)',
  'Folder root (relatif proyek)': 'Root folder (relative to project)',
  'Folder yang di-serve, mis. . atau dist': 'Folder to serve, e.g. . or dist',
  'Gagal menyimpan profil: {error}': 'Failed to save profile: {error}',
  'Ganti nama profil': 'Rename profile',
  'Halaman gagal dimuat': 'Page failed to load',
  'Hapus aturan': 'Remove rule',
  'Hapus profil': 'Delete profile',
  'Hapus profil "{name}"?': 'Delete profile "{name}"?',
  'Hentikan': 'Stop',
  'Isi path sertifikat dan kunci privat PEM (relatif terhadap folder proyek) untuk melayani HTTPS. Biarkan kosong untuk HTTP biasa.':
      'Enter PEM certificate and private key paths (relative to the project folder) to serve HTTPS. Leave empty for plain HTTP.',
  'Izinkan request lintas origin dan preflight OPTIONS':
      'Allow cross-origin requests and OPTIONS preflight',
  'Jaringan lokal (0.0.0.0)': 'Local network (0.0.0.0)',
  'Konfigurasi profil ini akan dihapus dari proyek.':
      'This profile configuration will be removed from the project.',
  'Kunci privat PEM': 'PEM private key',
  'Log ({count})': 'Logs ({count})',
  'Log disalin': 'Log copied',
  'Lokal (127.0.0.1)': 'Local (127.0.0.1)',
  'Memulai...': 'Starting...',
  'Minta username dan password untuk semua request':
      'Require username and password for all requests',
  'Mulai server': 'Start server',
  'Nama profil': 'Profile name',
  'Path tanpa ekstensi diarahkan ke index.html untuk React/Vue':
      'Extensionless paths fall back to index.html for React/Vue',
  'Perangkat lain di jaringan yang sama bisa mengakses server ini lewat alamat yang ditampilkan. Aktifkan Basic auth kalau tidak ingin sembarang orang bisa membuka file proyek.':
      'Other devices on the same network can access this server via the displayed addresses. Enable Basic auth if you do not want anyone to open your project files.',
  'Perubahan konfigurasi server belum disimpan ke profil.':
      'Server configuration changes have not been saved to the profile.',
  'Perubahan konfigurasi server yang belum disimpan akan hilang.':
      'Unsaved server configuration changes will be lost.',
  'Port harus berupa angka 1-65535': 'Port must be a number from 1 to 65535',
  'Prefix path': 'Path prefix',
  'Profil baru': 'New profile',
  'Profil server': 'Server profile',
  'Profil server baru': 'New server profile',
  'Profil server disimpan': 'Server profile saved',
  'Profil {n}': 'Profile {n}',
  'Proxy': 'Proxy',
  'Remote': 'Remote',
  'Salin URL': 'Copy URL',
  'Salin log': 'Copy log',
  'Salin semua URL': 'Copy all URLs',
  'Sembunyikan password': 'Hide password',
  'Semua URL disalin': 'All URLs copied',
  'Sertifikat PEM': 'PEM certificate',
  'Serve proyek, fallback SPA, reverse proxy, auth, log request':
      'Serve projects, SPA fallback, reverse proxy, auth, request logs',
  'Server': 'Server',
  'Server berhenti': 'Server stopped',
  'Server berjalan': 'Server running',
  'Server proyek lain sedang berjalan': 'Another project server is running',
  'Simpan perubahan server?': 'Save server changes?',
  'Simpan profil': 'Save profile',
  'Status': 'Status',
  'Tambah aturan proxy': 'Add proxy rule',
  'Tampilkan password': 'Show password',
  'Terjadi kesalahan: {error}': 'Something went wrong: {error}',
  'Teruskan prefix path tertentu ke backend lain, misalnya /api ke server Express di port 3000.':
      'Forward a path prefix to another backend, for example /api to an Express server on port 3000.',
  'Teruskan prefix path tertentu ke backend lain, misalnya /api ke server Express di port 3000. Upgrade WebSocket (ws/wss) juga ikut diteruskan.':
      'Forward a path prefix to another backend, for example /api to an Express server on port 3000. WebSocket upgrades (ws/wss) are forwarded too.',
  'Tetap mulai': 'Start anyway',
  'URL disalin': 'URL copied',
  'URL target': 'Target URL',
  'Ukuran': 'Size',
  'Waktu': 'Time',
  '{count} request terbaru': '{count} recent requests',
  '{project} ({profile}) sedang aktif. Tekan Mulai server untuk menghentikannya dan menjalankan profil ini.':
      '{project} ({profile}) is active. Press Start server to stop it and run this profile.',
  'Folder root "{root}" tidak ditemukan atau bukan folder':
      'Root folder "{root}" was not found or is not a directory',
  'Username dan password Basic auth tidak boleh kosong':
      'Basic auth username and password cannot be empty',
  'Sertifikat dan kunci HTTPS harus diisi keduanya':
      'Both HTTPS certificate and key must be provided',
  'File sertifikat atau kunci HTTPS tidak ditemukan':
      'HTTPS certificate or key file was not found',
  'Gagal memuat sertifikat HTTPS: {error}':
      'Failed to load HTTPS certificate: {error}',
  'Port {port} tidak valid': 'Invalid port: {port}',
  'Gagal memulai server di port {port}: {error}':
      'Failed to start server on port {port}: {error}',
  'Alamat bind kustom tidak boleh kosong':
      'Custom bind address cannot be empty',
  'Alamat bind kustom tidak valid: {host}':
      'Invalid custom bind address: {host}',
  'Aturan proxy "{prefix}" butuh URL target http/https yang valid':
      'Proxy rule "{prefix}" needs a valid http/https target URL',
  'Folder root harus berada di dalam proyek':
      'Root folder must be inside the project',
  'Path {label} harus berada di dalam proyek':
      '{label} path must be inside the project',
  'Browser dalam aplikasi bisa menolak sertifikat self-signed; gunakan browser eksternal untuk sertifikat seperti itu.':
      'The in-app browser may reject self-signed certificates; use an external browser for those certificates.',
  'Alamat URL': 'URL address',
  'URL tidak valid': 'Invalid URL',
  'Mulai ulang': 'Restart',

  // SQLite Studio
  'SQLite Studio': 'SQLite Studio',
  'Tabel': 'Tables',
  'Query': 'Query',
  'Struktur': 'Schema',
  'View': 'View',
  'Primary key': 'Primary key',
  'Wajib diisi': 'Required',
  'Maks': 'Max',
  'baris': 'rows',
  'Contoh': 'Example',
  'Jalankan': 'Run',
  'Salin': 'Copy',
  'Salin CSV': 'Copy CSV',
  'Salin SQL': 'Copy SQL',
  'Salin baris': 'Copy row',
  'Perbarui': 'Update',
  'Tambah baris': 'Add row',
  'Edit baris': 'Edit row',
  'Buat': 'Create',
  'Buat database': 'Create database',
  'Buat database baru': 'Create new database',
  'Database baru': 'New database',
  'Impor database': 'Import database',
  'Hapus database': 'Delete database',
  'Hapus database?': 'Delete database?',
  'Hapus baris?': 'Delete row?',
  'Nilai disalin': 'Value copied',
  'Baris disalin': 'Row copied',
  'Baris dihapus': 'Row deleted',
  'Baris ditambahkan': 'Row added',
  'Baris diperbarui': 'Row updated',
  'Database dibuat': 'Database created',
  'Database dihapus': 'Database deleted',
  'Database "{name}" diimpor': 'Database "{name}" imported',
  'File dengan nama itu sudah ada': 'A file with that name already exists',
  'Nama file tidak valid': 'Invalid file name',
  'Hasil disalin sebagai CSV': 'Result copied as CSV',
  'SQL skema disalin': 'Schema SQL copied',
  'Jumlah baris tidak diketahui': 'Row count unknown',
  'Tidak ada baris': 'No rows',
  'Tidak ada kolom': 'No columns',
  'Tidak ada kolom yang bisa diedit': 'No editable columns',
  'Tidak ada SQL untuk objek ini': 'No SQL for this object',
  'Tabel ini belum punya baris': 'This table has no rows yet',
  'Tabel ini tidak punya rowid atau primary key, jadi hanya bisa dibaca.':
      'This table has no rowid or primary key, so it is read-only.',
  'Tampilan (view) hanya bisa dibaca. Ubah lewat Query SQL.':
      'A view is read-only. Modify data through a SQL query.',
  'Belum ada database SQLite': 'No SQLite databases yet',
  'Belum ada tabel di database ini': 'No tables in this database yet',
  'Belum ada objek skema di database ini':
      'No schema objects in this database yet',
  'Buka Query SQL': 'Open SQL Query',
  'Buka tab Query untuk membuat tabel dengan perintah SQL.':
      'Open the Query tab to create tables with SQL statements.',
  'Ketuk tabel atau view untuk melihat datanya.':
      'Tap a table or view to see its data.',
  'Ketuk baris untuk mengubah atau menghapus. Geser tabel ke samping untuk melihat kolom lain.':
      'Tap a row to edit or delete it. Swipe the table sideways to see other columns.',
  'Letakkan file .db / .sqlite di folder proyek, impor dari penyimpanan HP, atau buat database baru. Semua data tetap di perangkat ini.':
      'Place a .db / .sqlite file in the project folder, import one from phone storage, or create a new database. All data stays on this device.',
  'File disimpan di folder proyek. Gunakan akhiran .db, .sqlite, atau .sqlite3.':
      'The file is stored in the project folder. Use the .db, .sqlite, or .sqlite3 suffix.',
  'File database akan dihapus permanen dari proyek. Tindakan ini tidak bisa dibatalkan.':
      'The database file will be permanently deleted from the project. This cannot be undone.',
  'Baris ini akan dihapus permanen dari database.':
      'This row will be permanently deleted from the database.',
  'SQL pembuat tabel, index, dan trigger. Ketuk untuk membuka.':
      'SQL that creates tables, indexes, and triggers. Tap to expand.',
  'Tulis SQL di sini, misalnya SELECT * FROM users LIMIT 20;':
      'Write SQL here, for example SELECT * FROM users LIMIT 20;',
  'Hasil query akan muncul di sini. Tekan Jalankan untuk mengeksekusi SQL.':
      'Query results appear here. Press Run to execute the SQL.',
  'Query berhasil, tidak ada baris yang dikembalikan':
      'Query succeeded, no rows returned',
  'Gagal memuat data: {error}': 'Failed to load data: {error}',
  'Gagal memuat database: {error}': 'Failed to load databases: {error}',
  'Gagal membuka database: {error}': 'Failed to open database: {error}',
  'Query gagal: {error}': 'Query failed: {error}',
  'Baris {number}': 'Row {number}',
  '{count} baris': '{count} rows',
  '{count} baris (dibatasi {max})': '{count} rows (limited to {max})',
  '{count} baris terpengaruh': '{count} rows affected',
  '{count} kolom': '{count} columns',
  '{count} tabel/view': '{count} tables/views',
  '{count} ms': '{count} ms',
  '{count} perintah': '{count} statements',
  '{count} database ditemukan. Ketuk untuk membuka tabel dan menjalankan SQL.':
      '{count} databases found. Tap one to browse tables and run SQL.',
  '{start}–{end} dari {total}': '{start}–{end} of {total}',
  'Error SQLite: {error}': 'SQLite error: {error}',
  'Database dengan nama itu sudah ada.':
      'A database with that name already exists.',
  'File database tidak ditemukan.': 'Database file not found.',
  'File yang dipilih bukan database SQLite yang valid.':
      'The selected file is not a valid SQLite database.',
  'Pilih file database SQLite': 'Choose an SQLite database file',
  'File database tidak bisa dibaca dari pemilih file.':
      'The database file could not be read from the file picker.',
  'Folder proyek belum siap. Coba buka ulang proyek.':
      'The project folder is not ready yet. Try reopening the project.',
  'Database tidak ditemukan.': 'Database not found.',
  'Tabel "{name}" tidak ditemukan.': 'Table "{name}" not found.',
  'Tampilan (view) hanya bisa dibaca, tidak bisa diubah.':
      'A view is read-only and cannot be modified.',
  'Rowid tabel tidak dikenali.': 'Unrecognized table rowid.',
  'Identitas baris tidak lengkap.': 'Incomplete row identity.',
  'Tidak ada perintah SQL untuk dijalankan.': 'No SQL statement to run.',

  // SSH / SFTP
  'Kunci privat': 'Private key',
  'Kata sandi': 'Password',
  'Host': 'Host',
  'Pengguna': 'Username',
  'Port': 'Port',
  'Info': 'Info',
  'Kirim': 'Send',
  'Masuk': 'Sign in',
  'Lanjut': 'Continue',
  'Unduh': 'Download',
  'Tolak': 'Reject',
  'Lupakan': 'Forget',
  'Tersimpan': 'Stored',
  'Timpa': 'Overwrite',
  'Tipe kunci': 'Key type',
  'Aksi SFTP': 'SFTP actions',
  'Aksi file': 'File actions',
  'Aksi koneksi': 'Connection actions',
  'Belum ada koneksi SSH': 'No SSH connections yet',
  'Bersihkan layar': 'Clear screen',
  'Diubah: {time}': 'Modified: {time}',
  'Diunduh ke {path}': 'Downloaded to {path}',
  'Diunggah: {name}': 'Uploaded: {name}',
  'Edit koneksi SSH': 'Edit SSH connection',
  'File remote akan dihapus permanen.':
      'The remote file will be permanently deleted.',
  'File terlalu besar untuk diunduh di HP (maksimal 64 MB).':
      'File is too large to download on a phone (64 MB max).',
  'File terlalu besar untuk diunggah (maksimal 64 MB).':
      'File is too large to upload (64 MB max).',
  'File tidak bisa dibaca dari penyimpanan.':
      'The file cannot be read from storage.',
  'Fingerprint SHA256': 'SHA256 fingerprint',
  'Folder dibuat: {name}': 'Folder created: {name}',
  'Folder harus kosong untuk bisa dihapus.':
      'The folder must be empty before it can be deleted.',
  'Folder induk': 'Parent folder',
  'Folder kosong.': 'Folder is empty.',
  'Frasa sandi kunci (opsional)': 'Key passphrase (optional)',
  'Gagal membaca file kunci: {error}': 'Failed to read key file: {error}',
  'Gagal membaca folder: {error}': 'Failed to read folder: {error}',
  'Gagal membuka SFTP: {error}': 'Failed to open SFTP: {error}',
  'Gagal terhubung: {error}': 'Failed to connect: {error}',
  'Host wajib diisi.': 'Host is required.',
  'Hubungkan ulang': 'Reconnect',
  'Impor dari file': 'Import from file',
  'Izin: {mode}': 'Permissions: {mode}',
  'Kalau dimatikan, aplikasi menanyakan kata sandi setiap kali terhubung.':
      'When disabled, the app asks for the password on every connection.',
  'Kata sandi & kunci disimpan di preferensi privat aplikasi, bukan di file proyek.':
      "Passwords & keys are stored in the app's private preferences, not in project files.",
  'Kata sandi SSH': 'SSH password',
  'Ketik perintah lalu Enter…': 'Type a command and press Enter…',
  'Koneksi SSH baru': 'New SSH connection',
  'Koneksi SSH tidak ditemukan.': 'SSH connection not found.',
  'Koneksi berikutnya ke {host} akan meminta verifikasi fingerprint lagi.':
      'The next connection to {host} will ask for fingerprint verification again.',
  'Koneksi dibatalkan.': 'Connection cancelled.',
  'Koneksi diputuskan.': 'Connection closed.',
  'Koneksi tersimpan.': 'Connection saved.',
  'Kunci host berubah!': 'Host key changed!',
  'Kunci host dilupakan.': 'Host key forgotten.',
  'Kunci host ditolak. Koneksi dibatalkan.':
      'Host key rejected. Connection cancelled.',
  'Kunci host tidak sama dengan yang tersimpan. Bisa jadi server dipasang ulang, atau koneksi sedang dicegat.':
      'The host key differs from the stored one. The server may have been reinstalled, or the connection is being intercepted.',
  'Kunci privat (PEM)': 'Private key (PEM)',
  'Kunci privat belum diisi untuk koneksi ini.':
      'No private key is set for this connection.',
  'Kunci privat tidak bisa dibaca: {error}':
      'Private key cannot be read: {error}',
  'Kunci privat wajib diisi untuk metode ini.':
      'A private key is required for this method.',
  'Lompat ke folder': 'Jump to folder',
  'Lupakan kunci host': 'Forget host key',
  'Lupakan kunci host?': 'Forget host key?',
  'Menghubungkan…': 'Connecting…',
  'Metode autentikasi': 'Authentication method',
  'Nama diubah menjadi {name}': 'Renamed to {name}',
  'Nama file di proyek': 'File name in project',
  'Nama file tidak valid.': 'Invalid file name.',
  'Nama koneksi (opsional)': 'Connection name (optional)',
  'Operasi SFTP gagal: {error}': 'SFTP operation failed: {error}',
  'Output disalin ke clipboard.': 'Output copied to clipboard.',
  'Path remote': 'Remote path',
  'Path: {path}': 'Path: {path}',
  'Pengguna wajib diisi.': 'Username is required.',
  'Percayai & simpan': 'Trust & save',
  'Pertama kali terhubung ke server ini. Periksa fingerprint di server sebelum mempercayainya.':
      'Connecting to this server for the first time. Verify the fingerprint on the server before trusting it.',
  'Port harus angka 1–65535.': 'Port must be a number between 1 and 65535.',
  'Profil dan kata sandi tersimpan akan dihapus dari perangkat.':
      'The profile and saved password will be removed from this device.',
  'Putuskan': 'Disconnect',
  'Salin semua output': 'Copy all output',
  'Sesi berakhir': 'Session ended',
  'Sesi shell berakhir. Tab SFTP masih bisa dipakai.':
      'The shell session has ended. The SFTP tab is still available.',
  'Sesi shell sudah berakhir': 'The shell session has ended',
  'Simpan host, kunci, atau kata sandi untuk server yang sering dipakai. Semua data disimpan lokal di perangkat, bukan di file proyek.':
      'Save hosts, keys, or passwords for servers you use often. All data stays on this device, not in project files.',
  'Simpan kata sandi di perangkat': 'Save password on this device',
  'Tambah koneksi': 'Add connection',
  'Tambah koneksi pertama': 'Add your first connection',
  'Tetap percayai': 'Trust anyway',
  'Timpa file remote?': 'Overwrite remote file?',
  'Timpa file?': 'Overwrite file?',
  'Ukuran: {size}': 'Size: {size}',
  'Unduh ke proyek': 'Download to project',
  'Unggah file': 'Upload file',
  'Verifikasi kunci host': 'Verify host key',
  'mis. 192.168.1.10 atau domain.com': 'e.g. 192.168.1.10 or domain.com',
  'mis. server-produksi': 'e.g. production-server',
  '"{name}" sudah ada di folder ini.':
      '"{name}" already exists in this folder.',
  'File "{name}" sudah ada di proyek.':
      'File "{name}" already exists in the project.',
  'Hapus "{name}"?': 'Delete "{name}"?',
  'Hapus koneksi "{name}"?': 'Delete connection "{name}"?',
  'SSH / SFTP': 'SSH / SFTP',
  'Folder proyek tidak tersedia.': 'Project folder is unavailable.',

  // Edit file remote (v1.23)
  'Buka di editor': 'Open in editor',
  'Buka sesi SSH': 'Open SSH session',
  'Dimuat ulang dari server: {path}': 'Reloaded from server: {path}',
  'File berisi baris sangat panjang — tidak bisa diedit langsung':
      'File contains a very long line — cannot be edited directly',
  'File di server berubah sejak terakhir dimuat. Simpan paksa akan menimpa versi server, atau muat ulang untuk mengambil versi server.':
      'The file on the server changed since it was last loaded. Force save overwrites the server version, or reload to take the server version.',
  'File di server masih berbeda. Muat ulang atau timpa versi server.':
      'The file on the server still differs. Reload or overwrite the server version.',
  'File remote': 'Remote file',
  'File remote: {target}': 'Remote file: {target}',
  'File terlalu besar untuk diedit langsung (maksimal 2 MB).':
      'File is too large to edit directly (2 MB max).',
  'Gagal memuat dari server: {error}': 'Failed to load from server: {error}',
  'Gagal menyimpan ke server: {error}': 'Failed to save to server: {error}',
  'Koneksi SSH tidak aktif. File tetap aman di salinan lokal sampai tersambung lagi.':
      'The SSH connection is inactive. Your file stays safe in the local copy until you reconnect.',
  'Mengunggah ke server…': 'Uploading to server…',
  'Muat ulang dari server': 'Reload from server',
  'Muat ulang dari server?': 'Reload from server?',
  'Perubahan yang belum tersimpan di editor akan hilang.':
      'Unsaved editor changes will be lost.',
  'Simpan sekarang': 'Save now',
  'Timpa versi server': 'Overwrite server version',
  'Tersambung ke server.': 'Connected to server.',
  'Tersimpan ke server: {path}': 'Saved to server: {path}',
  'Koneksi SSH tidak aktif. Buka SSH / SFTP untuk menyambung lagi.':
      'The SSH connection is inactive. Open SSH / SFTP to reconnect.',
  'Folder cache file remote belum siap.':
      'The remote file cache folder is not ready.',
  'Atur URL repositori Git remote. Token atau profil SSH disimpan di perangkat, bukan di folder proyek.':
      'Set the remote Git repository URL. Tokens or SSH profiles are stored on the device, not in the project folder.',
  'Autentikasi remote SSH memakai profil yang dipilih.':
      'SSH remote authentication uses the selected profile.',
  'Belum ada profil SSH untuk {host}. Tambahkan dulu lewat menu SSH / SFTP.':
      'No SSH profile for {host} yet. Add one first from the SSH / SFTP menu.',
  'Clone repositori Git lewat HTTPS atau SSH lalu buka sebagai proyek baru.':
      'Clone a Git repository over HTTPS or SSH and open it as a new project.',
  'Contoh: https://github.com/user/repo atau git@github.com:user/repo.git':
      'Example: https://github.com/user/repo or git@github.com:user/repo.git',
  'Git lokal berjalan offline di dalam proyek. Stage file, buat commit, pindah branch, dan pulihkan versi lama tanpa akun atau server. Untuk sinkronisasi, atur remote HTTPS atau SSH setelah inisialisasi.':
      'Local Git runs offline inside the project. Stage files, commit, switch branches, and restore old versions without an account or server. To sync, configure an HTTPS or SSH remote after initialization.',
  'Pilih profil SSH untuk remote ini.':
      'Select an SSH profile for this remote.',
  'Profil SSH (autentikasi)': 'SSH profile (authentication)',
  'Profil SSH: {name}': 'SSH profile: {name}',
  'Tanpa kredensial': 'No credentials',
  'URL remote (HTTPS atau SSH)': 'Remote URL (HTTPS or SSH)',
  'Host remote tidak valid.': 'Invalid remote host.',
  'Jangan menaruh kata sandi di URL SSH. Gunakan profil SSH.':
      'Do not put a password in the SSH URL. Use an SSH profile.',
  'Koneksi SSH ke remote gagal: {detail}':
      'SSH connection to the remote failed: {detail}',
  'Gagal menjalankan git di server SSH: {detail}':
      'Failed to run git on the SSH server: {detail}',
  'Kunci host {host} belum diverifikasi. Buka SSH / SFTP ke host itu dulu dan setujui kuncinya sebelum memakai remote SSH.':
      'The host key for {host} has not been verified. Open SSH / SFTP to that host first and accept its key before using an SSH remote.',
  'Kunci privat profil SSH "{profile}" kosong.':
      'The SSH profile "{profile}" has an empty private key.',
  'Kunci privat SSH tidak bisa dibaca: {detail}':
      'The SSH private key cannot be read: {detail}',
  'Perintah Git di server SSH gagal (kode {code}): {detail}':
      'Git command on the SSH server failed (code {code}): {detail}',
  'Profil SSH "{profile}" ({target}) tidak cocok dengan host remote {host}:{port}.':
      'SSH profile "{profile}" ({target}) does not match the remote host {host}:{port}.',
  'Profil SSH "{profile}" belum menyimpan kata sandi. Simpan ulang profil dengan kata sandi, atau gunakan kunci privat.':
      'SSH profile "{profile}" has no saved password. Save the profile again with a password, or use a private key.',
  'Profil SSH untuk remote ini tidak ditemukan. Atur ulang remote dan pilih profil SSH.':
      'The SSH profile for this remote was not found. Reconfigure the remote and select an SSH profile.',
  'Remote Git SSH gagal: {detail}': 'SSH Git remote failed: {detail}',
  'Remote Git SSH menolak permintaan: {detail}':
      'The SSH Git remote rejected the request: {detail}',
  'Remote Git SSH tidak mengirim iklan ref.':
      'The SSH Git remote did not send a ref advertisement.',
  'Remote SSH butuh profil SSH. Atur remote lalu pilih profil SSH.':
      'An SSH remote needs an SSH profile. Configure the remote and select an SSH profile.',
  'Sesi SSH Git belum siap untuk permintaan ini.':
      'The SSH Git session is not ready for this request.',
  'Sesi SSH Git tidak sesuai dengan layanan remote.':
      'The SSH Git session does not match the remote service.',
  'URL remote SSH tidak lengkap.': 'Incomplete SSH remote URL.',
  'URL remote bukan alamat SSH.': 'The remote URL is not an SSH address.',
  'URL remote memuat karakter tidak valid.':
      'The remote URL contains invalid characters.',
  'URL remote harus diawali https://, ssh://, atau user@host:path':
      'The remote URL must start with https://, ssh://, or user@host:path',
  'Belum ada tag': 'No tags yet',
  'Beranotasi': 'Annotated',
  'Buat tag': 'Create tag',
  'Buat tag di commit ini': 'Create tag at this commit',
  'Contoh: v1.0.0': 'Example: v1.0.0',
  'Hapus tag': 'Delete tag',
  'Hapus tag?': 'Delete tag?',
  'Isi pesan untuk membuat tag beranotasi.':
      'Fill in a message to create an annotated tag.',
  'Nama tag': 'Tag name',
  'Pesan tag (opsional)': 'Tag message (optional)',
  'Ringan': 'Lightweight',
  'Tag': 'Tags',
  'Tag "{name}" akan dihapus dari repositori lokal.':
      'Tag "{name}" will be deleted from the local repository.',
  'Tag "{name}" dibuat': 'Tag "{name}" created',
  'Tag baru': 'New tag',
  'Tag dibuat di commit terakhir branch aktif.':
      'The tag is created at the latest commit of the active branch.',
  'Tag dibuat di commit {hash}.': 'The tag is created at commit {hash}.',
  'Tag lokal di proyek ini': 'Local tags in this project',
  'Tag: {names}': 'Tag: {names}',
  'Fetch selesai: tag baru {names}': 'Fetch complete: new tags {names}',
  'Fetch selesai: {count} objek baru, tag baru {names}':
      'Fetch complete: {count} new objects, new tags {names}',
  'Mengirim tag ke remote…': 'Pushing tag to remote…',
  'Push tag ke remote': 'Push tag to remote',
  'Push tag ditolak: tag "{name}" sudah ada di remote dengan isi berbeda. Hapus tag lama di remote dulu atau gunakan push paksa.':
      'Tag push rejected: tag "{name}" already exists on the remote with different contents. Delete the old remote tag first or use force push.',
  'Tag "{name}" tidak ditemukan': 'Tag "{name}" not found',
  'Tag {name} berhasil di-push ({count} objek)':
      'Tag {name} pushed ({count} objects)',
  'Tag {name} sudah ada di remote': 'Tag {name} already exists on the remote',
  'Batalkan merge': 'Abort merge',
  'Batalkan merge?': 'Abort merge?',
  'Branch "{name}" akan digabung ke branch aktif. Konflik (bila ada) ditandai agar bisa diselesaikan manual.':
      'Branch "{name}" will be merged into the active branch. Conflicts (if any) will be marked so they can be resolved manually.',
  'Branch {name} digabung ke branch aktif ({hash})':
      'Branch {name} merged into the active branch ({hash})',
  'Branch {name} sudah tergabung': 'Branch {name} is already merged',
  'Gabungkan': 'Merge',
  'Gabungkan branch?': 'Merge branch?',
  'Gabungkan ke branch aktif': 'Merge into active branch',
  'Konflik — selesaikan lalu stage': 'Conflict — resolve then stage',
  'Masih ada merge yang belum diselesaikan. Selesaikan konflik lalu commit, atau batalkan merge dulu.':
      'A merge is still in progress. Resolve the conflicts and commit, or abort the merge first.',
  'Masih ada merge yang belum diselesaikan. Selesaikan konflik lalu commit, atau batalkan merge dulu sebelum pull.':
      'A merge is still in progress. Resolve the conflicts and commit, or abort the merge before pulling.',
  'Masih ada merge yang belum diselesaikan. Selesaikan konflik lalu commit, atau batalkan merge dulu sebelum push.':
      'A merge is still in progress. Resolve the conflicts and commit, or abort the merge before pushing.',
  'Masih ada {count} file konflik. Selesaikan lalu stage file tersebut dulu.':
      'There are still {count} conflicted files. Resolve them and stage those files first.',
  'Menggabungkan branch {name}…': 'Merging branch {name}…',
  'Merge belum selesai': 'Merge not finished',
  'Merge menunggu diselesaikan': 'Merge waiting to be finished',
  'Merge dibatalkan': 'Merge aborted',
  'Merge menghasilkan konflik di {count} file. Selesaikan penanda konflik lalu commit.':
      'Merge produced conflicts in {count} files. Resolve the conflict markers then commit.',
  'Pull menghasilkan konflik di {count} file. Selesaikan penanda konflik lalu commit.':
      'Pull produced conflicts in {count} files. Resolve the conflict markers then commit.',
  'Pull selesai: merge commit {hash} dibuat':
      'Pull complete: merge commit {hash} created',
  'Selesaikan merge': 'Finish merge',
  'Selesaikan atau batalkan merge dulu sebelum amend commit.':
      'Finish or abort the merge before amending a commit.',
  'Selesaikan atau batalkan merge dulu sebelum membatalkan commit.':
      'Finish or abort the merge before undoing a commit.',
  'Semua konflik sudah di-stage. Commit untuk menyelesaikan merge.':
      'All conflicts are staged. Commit to finish the merge.',
  'Semua perubahan hasil merge dan konflik akan dibuang. File kembali ke commit terakhir.':
      'All merge changes and conflicts will be discarded. Files return to the last commit.',
  'Stage semua & tandai selesai': 'Stage all & mark resolved',
  'Status merge Git rusak': 'Git merge state is corrupted',
  'Tandai selesai': 'Mark resolved',
  'Tarik perubahan; konflik ditandai untuk diselesaikan':
      'Pull changes; conflicts are marked for resolution',
  'Tidak': 'No',
  'Tidak ada merge yang sedang berjalan': 'No merge is in progress',
  '{count} file konflik perlu diselesaikan. Edit file bertanda <<<<<<< / ======= / >>>>>>>, lalu stage file tersebut.':
      '{count} conflicted files need resolution. Edit files with <<<<<<< / ======= / >>>>>>> markers, then stage them.',
  // Formatter proyek (v1.29)
  'Rapikan': 'Format',
  'Rapikan seluruh proyek': 'Format entire project',
  'Formatter lokal akan merapikan {count} file yang didukung di proyek "{project}". File biner, file besar, dan bahasa yang belum didukung dilewati. Perubahan yang belum disimpan akan disimpan dulu.':
      'The local formatter will format {count} supported files in project "{project}". Binary files, large files, and unsupported languages are skipped. Unsaved changes will be saved first.',
  'Tidak ada file yang bisa dirapikan di proyek ini.':
      'There are no files that can be formatted in this project.',
  'Merapikan seluruh proyek…': 'Formatting entire project…',
  'Gagal merapikan proyek: {error}': 'Failed to format project: {error}',
  'Semua file sudah rapi.': 'All files are already formatted.',
  'Semua file sudah rapi. {skipped} file dilewati.':
      'All files are already formatted. {skipped} files skipped.',
  'Selesai merapikan proyek': 'Project formatting complete',
  'File yang dirapikan': 'Formatted files',
  'Gagal dirapikan': 'Failed to format',
  '{changed} file dirapikan, {unchanged} sudah rapi, {skipped} dilewati.':
      '{changed} files formatted, {unchanged} already formatted, {skipped} skipped.',
  '{changed} file dirapikan, {failed} file gagal.':
      '{changed} files formatted, {failed} failed.',
  '{failed} file gagal dirapikan.': '{failed} files failed to format.',
  // Outline JSX/TSX (v1.29)
  'Komponen': 'Component',
  'Komponen JSX': 'JSX component',
  // Terminal lokal (v1.30)
  'Terminal': 'Terminal',
  'Terminal lokal': 'Local terminal',
  'Kembali ke preview': 'Back to preview',
  'Folder proyek': 'Project folder',
  'Perintah berjalan di sandbox aplikasi, bukan sebagai root.':
      'Commands run in the app sandbox, not as root.',
  'Ketik `help` untuk bantuan. Aplikasi layar penuh seperti vim/htop belum didukung.':
      'Type `help` for help. Full-screen apps such as vim/htop are not supported yet.',
  'Riwayat perintah': 'Command history',
  'Belum ada riwayat perintah.': 'No command history yet.',
  'Belum ada folder sebelumnya.': 'There is no previous folder.',
  'Belum ada output untuk disalin.': 'There is no output to copy.',
  'Output disalin.': 'Output copied.',
  'Membuka {path}…': 'Opening {path}…',
  'Folder tidak ditemukan: {path}': 'Folder not found: {path}',
  'File tidak ditemukan: {path}': 'File not found: {path}',
  'Bukan file: {path}': 'Not a file: {path}',
  'Gunakan: open <file>': 'Usage: open <file>',
  'Hanya ~ dan ~/... yang didukung.': 'Only ~ and ~/... are supported.',
  'Path di luar proyek tidak diizinkan.':
      'Paths outside the project are not allowed.',
  'Perintah dihentikan.': 'Command stopped.',
  'Perintah selesai dengan kode {code}.': 'Command finished with code {code}.',
  'Gagal menjalankan perintah: {error}': 'Failed to run command: {error}',
  'Hentikan perintah': 'Stop command',
  'Jalankan perintah': 'Run command',
  'Kembali ke akar proyek': 'Back to project root',
  'Tunggu perintah selesai atau tekan Hentikan.':
      'Wait for the command to finish or press Stop.',
  'Menjalankan…': 'Running…',
  'Terminal sedang menjalankan perintah lain.':
      'The terminal is already running another command.',
  'Perintah bawaan:\n'
      '  cd <folder>   pindah folder di dalam proyek\n'
      '  pwd           tampilkan folder aktif\n'
      '  clear         bersihkan layar\n'
      '  open <file>   buka file di editor\n'
      '  history       tampilkan riwayat perintah\n'
      '  exit          tutup terminal\n'
      '\nDengan keyboard fisik: Tab melengkapi perintah/path, '
      'panah atas/bawah membuka riwayat persisten, Ctrl+C menghentikan '
      'perintah, Ctrl+L membersihkan layar.\n'
      'Perintah lain dijalankan lewat shell Android '
      '(pipe dan redirect didukung).\n': 'Built-in commands:\n'
      '  cd <folder>   change folder inside the project\n'
      '  pwd           show the active folder\n'
      '  clear         clear the screen\n'
      '  open <file>   open a file in the editor\n'
      '  history       show command history\n'
      '  exit          close the terminal\n'
      '\nWith a physical keyboard: Tab completes commands/paths, '
      'up/down opens persistent history, Ctrl+C stops a command, Ctrl+L '
      'clears the screen.\n'
      'Other commands run through the Android shell '
      '(pipes and redirects are supported).\n',
  'Pintasan keyboard': 'Keyboard shortcuts',
  'Berlaku saat keyboard fisik (Bluetooth/USB) terhubung.':
      'Available when a physical keyboard (Bluetooth/USB) is connected.',
  'Riwayat perintah sebelumnya/berikutnya': 'Previous/next command history',
  'Lengkapi nama perintah atau path': 'Complete a command name or path',
  'Hentikan perintah yang berjalan atau batalkan input':
      'Stop the running command or cancel the input',
  'Bersihkan layar terminal': 'Clear the terminal screen',
  'Hapus baris input': 'Clear the input line',
  'Pelengkapan perintah & path': 'Command & path completion',
  'Tidak ada saran pelengkapan.': 'No completion suggestions.',
  'Cari / cari & ganti dalam file': 'Find / find & replace in file',
  'Urungkan / ulangi': 'Undo / redo',
  'Tandai/hapus komentar': 'Toggle line comment',
  'Tab berikutnya / sebelumnya': 'Next / previous tab',

  // Plugin deklaratif
  'Plugin': 'Plugins',
  'Kelola plugin': 'Manage plugins',
  'Plugin terpasang': 'Installed plugins',
  'Plugin bermasalah': 'Plugin problems',
  'Belum ada plugin': 'No plugins yet',
  'Impor plugin': 'Import plugin',
  'Impor ZIP berisi tema, snippet, template, atau perintah script sandbox untuk menambah isi Ncode.':
      'Import a ZIP containing themes, snippets, templates, or sandboxed '
          'script commands to add content to Ncode.',
  'Lihat format plugin': 'View plugin format',
  'Format plugin': 'Plugin format',
  'Plugin berisi JSON dan script sandbox Ncode Script (.ncs). Script hanya menerima teks, pilihan, bahasa, dan nama file; tidak ada akses file, jaringan, atau perintah sistem. Impor sebagai ZIP berisi plugin.json di akar atau dalam satu folder.':
      'Plugins contain JSON and sandboxed Ncode Script (.ncs) files. Scripts '
          'only receive the document text, selection, language, and file name; '
          'there is no file, network, or system command access. Import a ZIP with '
          'plugin.json at the root or inside a single folder.',
  'Pilih file ZIP plugin': 'Choose plugin ZIP file',
  'Gagal memasang plugin: {error}': 'Failed to install plugin: {error}',
  'Plugin "{name}" terpasang.': 'Plugin "{name}" installed.',
  'Timpa plugin?': 'Overwrite plugin?',
  'Plugin "{name}" sudah terpasang. Versi lama akan diganti.':
      'Plugin "{name}" is already installed. The older version will be '
          'replaced.',
  'Hapus plugin "{name}"?': 'Remove plugin "{name}"?',
  'Tema, snippet, dan template dari plugin ini akan dilepas. File proyek tidak terpengaruh.':
      'Themes, snippets, and templates from this plugin will be removed. '
          'Project files are not affected.',
  'Plugin "{name}" dihapus.': 'Plugin "{name}" removed.',
  'Hapus folder plugin "{folder}"?': 'Remove plugin folder "{folder}"?',
  'Folder plugin rusak akan dihapus dari penyimpanan aplikasi.':
      'The broken plugin folder will be removed from app storage.',
  'Detail': 'Details',
  'Nonaktif': 'Disabled',
  'Versi': 'Version',
  'Penulis': 'Author',
  'Tema plugin dikembalikan ke bawaan.': 'Plugin theme reset to the default.',
  'Snippet plugin': 'Plugin snippets',
  '{count} plugin aktif': '{count} active plugins',
  '{count} tema': '{count} themes',
  '{count} snippet': '{count} snippets',
  '{count} template': '{count} templates',
  '{count} perintah plugin': '{count} commands',
  'Tema': 'Theme',
  'Snippet': 'Snippet',
  'Template': 'Template',
  'Perintah': 'Commands',
  'Perintah plugin': 'Plugin commands',
  'Perintah plugin dijalankan.': 'Plugin command ran.',
  'Tidak ada perintah plugin aktif.': 'No active plugin commands.',
  'Tidak ada perubahan dari perintah plugin.':
      'The plugin command made no changes.',
  'Dijalankan di sandbox tanpa jaringan; file proyek hanya '
          'bisa dibaca bila plugin diizinkan.':
      'Runs in a sandbox without network; project files can only be read '
          'when the plugin is permitted.',
  'Gagal menjalankan perintah plugin: {error}':
      'Failed to run plugin command: {error}',
  'Konfirmasi perintah plugin': 'Confirm plugin command',
  'Perintah plugin dibatalkan.': 'Plugin command cancelled.',
  'Izinkan plugin "{name}"?': 'Allow plugin "{name}"?',
  'Izinkan': 'Allow',
  'Perintah "{command}" meminta izin:\n\n{permissions}\n\nIzin tetap '
          'tanpa akses jaringan atau proses, dan diminta ulang bila plugin '
          'diperbarui atau dihapus.':
      'The command "{command}" requests permissions:\n\n{permissions}\n\n'
          'Permissions still grant no network or process access, and are '
          'requested again when the plugin is updated or removed.',
  'Lanjutkan': 'Continue',
  'Izin': 'Permissions',
  'Ubah isi editor': 'Edit editor content',
  'Baca file proyek': 'Read project files',
  'Tulis clipboard': 'Write clipboard',
  'Tampilkan notifikasi': 'Show notifications',
  'Plugin berisi JSON dan script sandbox Ncode Script (.ncs). '
          'Script menerima teks, pilihan, bahasa, dan nama file. '
          'API host (editor, ui, workspace, clipboard) hanya aktif '
          'sesuai izin di "permissions": editor:write, workspace:read, '
          'clipboard:write, ui:notify. Tidak ada akses jaringan, '
          'proses, atau file di luar proyek. Impor sebagai ZIP berisi '
          'plugin.json di akar atau dalam satu folder.':
      'Plugins contain JSON and Ncode Script (.ncs) sandbox scripts. '
          'Scripts receive text, selection, language, and file name. '
          'Host APIs (editor, ui, workspace, clipboard) are only active '
          'according to the "permissions" list: editor:write, workspace:read, '
          'clipboard:write, ui:notify. There is no network, process, or '
          'outside-project file access. Import as a ZIP with plugin.json at '
          'the root or inside one folder.',

  // Pesan kesalahan plugin
  'Izin plugin tidak mencukupi.': 'Plugin permission is insufficient.',
  'Izin plugin tidak dikenal.': 'Unknown plugin permission.',
  'Izin plugin tidak valid.': 'Plugin permissions are not valid.',
  'Akses workspace tidak tersedia.': 'Workspace access is not available.',
  'ZIP plugin rusak.': 'Plugin ZIP is corrupted.',
  'File plugin terlalu besar.': 'Plugin file is too large.',
  'Terlalu banyak file di plugin.': 'Too many files in the plugin.',
  'Path file plugin tidak valid.': 'Invalid plugin file path.',
  'File plugin rusak.': 'Plugin file is corrupted.',
  'File plugin.json tidak ditemukan.': 'plugin.json file not found.',
  'Plugin.json rusak.': 'plugin.json is corrupted.',
  'Plugin.json tidak valid.': 'plugin.json is not valid.',
  'ID plugin tidak valid.': 'Invalid plugin ID.',
  'Tema plugin tidak valid.': 'Plugin theme is not valid.',
  'ID tema plugin tidak valid.': 'Invalid plugin theme ID.',
  'File tema plugin rusak.': 'Plugin theme file is corrupted.',
  'Warna tema tidak valid.': 'Invalid theme color.',
  'File snippet plugin rusak.': 'Plugin snippet file is corrupted.',
  'Snippet plugin tidak valid.': 'Plugin snippet is not valid.',
  'File template plugin rusak.': 'Plugin template file is corrupted.',
  'Template plugin tidak valid.': 'Plugin template is not valid.',
  'Template berisi path file yang tidak aman.':
      'Template contains an unsafe file path.',
  'File yang dirujuk plugin tidak ditemukan.':
      'A file referenced by the plugin was not found.',
  'Plugin tidak memiliki tema, snippet, template, atau perintah.':
      'The plugin has no themes, snippets, templates, or commands.',
  'Perintah plugin tidak valid.': 'Plugin command is not valid.',
  'ID perintah plugin tidak valid.': 'Invalid plugin command ID.',
  'Script plugin tidak valid.': 'Plugin script is not valid.',
  'Script plugin gagal dijalankan.': 'Plugin script failed to run.',
  'Batas eksekusi script terlampaui.': 'Script execution limit exceeded.',
  'Pemanggilan fungsi script terlalu dalam.':
      'Script function call depth exceeded.',
  'Waktu eksekusi script habis.': 'Script execution timed out.',
  'Hasil script tidak valid.': 'Script result is not valid.',
  'Hasil script terlalu besar.': 'Script result is too large.',
  'ID plugin sudah dipakai.': 'Plugin ID is already in use.',
  'Folder plugin belum siap.': 'Plugin folder is not ready.',
  'Plugin tidak bisa dibaca.': 'Plugin cannot be read.',
  // Alat & pengaturan baru
  'Daftar file HTTP': 'HTTP files',
  'Buka dan jalankan file .http di proyek':
      'Open and run .http files in the project',
  'Alat proyek': 'Project tools',
  'Lihat dan ubah database SQLite di proyek':
      'Browse and edit SQLite databases in the project',
  'Kelola koneksi dan profil SSH / SFTP':
      'Manage SSH / SFTP connections and profiles',
  'Kelola snippet pribadi untuk autocomplete':
      'Manage personal snippets for autocomplete',
  'Buat proyek baru dari template bawaan atau plugin':
      'Create a new project from a built-in or plugin template',
  'Format file proyek yang didukung sekaligus':
      'Format supported project files at once',
  // Katalog plugin bawaan
  'Bawaan': 'Built-in',
  'Uninstal': 'Uninstall',
  'Pasang': 'Install',
  'Belum ada plugin terpasang': 'No plugins installed yet',
  'Impor plugin sendiri': 'Import your own plugin',
  'Plugin tersedia': 'Available plugins',
  'Plugin resmi Ncode. Pasang yang kamu butuhkan, lalu hapus kapan saja untuk mengembalikannya ke daftar tersedia.':
      'Official Ncode plugins. Install what you need, then remove it any '
          'time to return it to the available list.',
  'Pilih plugin bawaan di bawah, atau impor ZIP plugin buatan sendiri. Semua plugin bisa dinonaktifkan dan dihapus tanpa mengubah file proyek.':
      'Pick a built-in plugin below, or import your own plugin ZIP. Every '
          'plugin can be disabled and removed without touching project files.',
  'Tema Resmi Ncode': 'Ncode Official Themes',
  'Tiga tema editor tambahan: Senja, Samudra, dan Hutan.':
      'Three extra editor themes: Senja, Samudra, and Hutan.',
  'Snippet Web Ncode': 'Ncode Web Snippets',
  'Snippet HTML, CSS, JavaScript, Python, SQL, dan Dart untuk mengetik lebih cepat.':
      'HTML, CSS, JavaScript, Python, SQL, and Dart snippets for faster typing.',
  'Template Proyek Ncode': 'Ncode Project Templates',
  'Dua template siap pakai: portofolio pribadi dan dashboard admin.':
      'Two ready-to-use templates: a personal portfolio and an admin dashboard.',
  'Perintah Teks Ncode': 'Ncode Text Commands',
  'Perintah sandbox untuk merapikan teks: urutkan baris, hapus duplikat, nomor baris, dan lainnya.':
      'Sandbox commands to tidy text: sort lines, remove duplicates, number '
          'lines, and more.',
  'Urutkan baris A-Z': 'Sort lines A-Z',
  'Urutkan seluruh baris dokumen dari A ke Z':
      'Sort every line in the document from A to Z',
  'Baris diurutkan A-Z.': 'Lines sorted A-Z.',
  'Balik urutan baris': 'Reverse line order',
  'Balik urutan baris dari bawah ke atas': 'Reverse lines from bottom to top',
  'Urutan baris dibalik.': 'Line order reversed.',
  'Hapus baris kosong': 'Remove blank lines',
  'Buang baris yang hanya berisi spasi': 'Drop lines that contain only spaces',
  'Baris kosong dihapus.': 'Blank lines removed.',
  'Hapus baris duplikat': 'Remove duplicate lines',
  'Simpan hanya kemunculan pertama setiap baris':
      'Keep only the first occurrence of each line',
  'Baris duplikat dihapus.': 'Duplicate lines removed.',
  'Rapikan spasi': 'Tidy whitespace',
  'Potong spasi tepi dan ganti spasi ganda menjadi satu':
      'Trim edge spaces and collapse double spaces into one',
  'Spasi baris dirapikan.': 'Line whitespace tidied.',
  'Beri nomor baris': 'Number lines',
  'Tambahkan nomor urut di awal setiap baris':
      'Add a sequence number at the start of every line',
  'Nomor baris ditambahkan.': 'Line numbers added.',
  'Ubah ke huruf besar': 'Convert to uppercase',
  'Ubah seluruh teks menjadi huruf besar': 'Convert all text to uppercase',
  'Teks diubah ke huruf besar.': 'Text converted to uppercase.',
  'Ubah ke huruf kecil': 'Convert to lowercase',
  'Ubah seluruh teks menjadi huruf kecil': 'Convert all text to lowercase',
  'Teks diubah ke huruf kecil.': 'Text converted to lowercase.',
  'Portofolio Pribadi': 'Personal Portfolio',
  'Halaman portofolio satu layar dengan proyek dan kontak':
      'A one-page portfolio with projects and contact details',
  'Dashboard Admin': 'Admin Dashboard',
  'Dashboard gelap dengan kartu statistik dan tabel':
      'A dark dashboard with stat cards and a table',
  // Git rename
  'Diganti nama': 'Renamed',
  '{state} · dari {path}': '{state} · from {path}',
  // v1.35: clone dangkal, riwayat penuh, LFS, tab, cari pengaturan
  'Kedalaman clone harus lebih dari 0.': 'Clone depth must be greater than 0.',
  'Clone dangkal (depth 1)': 'Shallow clone (depth 1)',
  'Hanya ambil commit terbaru. Riwayat penuh bisa diambil nanti dari layar Git.':
      'Fetch only the latest commit. Full history can be fetched later from '
          'the Git screen.',
  'Clone dangkal': 'Shallow clone',
  'Riwayat lama dibatasi di {count} commit batas. Ambil riwayat penuh untuk melihat dan menggabungkan riwayat sebelumnya.':
      'Older history is limited at {count} boundary commits. Fetch full '
          'history to view and merge earlier history.',
  'Ambil riwayat penuh': 'Fetch full history',
  'Ambil riwayat penuh?': 'Fetch full history?',
  'Ncode akan mengunduh commit dan file di balik batas clone dangkal. Riwayat proyek akan menjadi lengkap.':
      'Ncode will download commits and files beyond the shallow clone '
          'boundary. Project history will become complete.',
  'Ambil': 'Fetch',
  'Mengambil riwayat penuh…': 'Fetching full history…',
  'Lengkapi riwayat clone dangkal ({count} batas)':
      'Complete shallow clone history ({count} boundaries)',
  'Riwayat diperdalam: {count} batas dangkal tersisa':
      'History deepened: {count} shallow boundaries remain',
  'Riwayat penuh diambil: {count} objek baru':
      'Full history fetched: {count} new objects',
  'Belum disimpan': 'Unsaved',
  'Ini pointer Git LFS untuk file {size} ({oid}). Isi asli tidak diunduh oleh Ncode; jangan edit pointer ini kecuali kamu mengelola LFS.':
      'This is a Git LFS pointer for a {size} file ({oid}). The actual '
          'content is not downloaded by Ncode; do not edit this pointer '
          'unless you manage LFS.',
  'Diff ini memuat pointer Git LFS, bukan isi file asli. Ncode belum mengunduh objek LFS.':
      'This diff contains a Git LFS pointer, not the actual file content. '
          'Ncode does not download LFS objects yet.',
  'Cari pengaturan…': 'Search settings…',
  'Hapus pencarian': 'Clear search',
  'Tidak ada pengaturan yang cocok': 'No matching settings',
  'Commit terakhir adalah batas clone dangkal. Ambil riwayat penuh dulu sebelum membatalkan commit.':
      'The last commit is the shallow clone boundary. Fetch full history '
          'before undoing the commit.',
  // v1.36: Git LFS penuh
  'Ini pointer Git LFS untuk file {size} ({oid}). Ketuk Unduh isi LFS untuk mengambil isi asli dari remote.':
      'This is a Git LFS pointer for a {size} file ({oid}). Tap Download LFS '
          'content to fetch the actual content from the remote.',
  'Unduh isi LFS': 'Download LFS content',
  'Isi LFS diunduh ({count} objek)': 'LFS content downloaded ({count} objects)',
  'Isi LFS sudah tersedia di perangkat':
      'LFS content is already available on this device',
  'Gagal mengunduh isi LFS: {error}': 'Failed to download LFS content: {error}',
  'File ini berada di luar proyek sehingga isi LFS tidak bisa diunduh dari layar ini.':
      'This file is outside the project, so its LFS content cannot be '
          'downloaded from this screen.',
  'Diff ini memuat pointer Git LFS, bukan isi file asli. Unduh isi LFS dari editor atau clone/pull ulang untuk mengambil objeknya.':
      'This diff contains a Git LFS pointer, not the actual file content. '
          'Download LFS content from the editor or clone/pull again to fetch '
          'the object.',
  ', {count} objek LFS diunggah': ', {count} LFS objects uploaded',
  ', {count} objek LFS diunduh': ', {count} LFS objects downloaded',
  ' · peringatan LFS: {error}': ' · LFS warning: {error}',
  'Remote ini tidak mendukung Git LFS lewat HTTP(S).':
      'This remote does not support Git LFS over HTTP(S).',
  'Server Git LFS tidak mengembalikan aksi untuk objek {oid}.':
      'The Git LFS server did not return an action for object {oid}.',
  'Server Git LFS tidak menyediakan aksi unduh untuk objek {oid}.':
      'The Git LFS server did not provide a download action for object {oid}.',
  'Ukuran objek LFS {oid} tidak cocok saat diunduh ({actual} != {expected}).':
      'The size of LFS object {oid} did not match during download '
          '({actual} != {expected}).',
  'Hash objek LFS {oid} tidak cocok setelah diunduh.':
      'The hash of LFS object {oid} did not match after download.',
  'Objek LFS {oid} belum ada di perangkat. Pull atau unduh isi LFS dulu sebelum push.':
      'LFS object {oid} is not available on this device yet. Pull or download '
          'the LFS content before pushing.',
  'Verifikasi objek LFS {oid} ditolak server: {detail}':
      'The server rejected verification of LFS object {oid}: {detail}',
  'Balasan batch Git LFS tidak valid.':
      'The Git LFS batch response is invalid.',
  'Server Git LFS menolak permintaan: {detail}':
      'The Git LFS server rejected the request: {detail}',
  'Balasan batch Git LFS tidak memuat daftar objek.':
      'The Git LFS batch response does not contain an objects list.',
  'Objek LFS {oid} ditolak server ({code}): {detail}':
      'The server rejected LFS object {oid} ({code}): {detail}',
  'Server Git LFS mengembalikan URL aksi tidak valid: {href}':
      'The Git LFS server returned an invalid action URL: {href}',
  'Balasan server Git LFS bukan JSON yang valid.':
      'The Git LFS server response is not valid JSON.',
  'Server Git LFS mengalihkan permintaan tanpa alamat tujuan (HTTP {status}).':
      'The Git LFS server redirected the request without a destination '
          '(HTTP {status}).',
  'Server Git LFS terlalu sering mengalihkan permintaan.':
      'The Git LFS server redirected the request too many times.',
  'Koneksi ke server Git LFS habis waktu. Periksa jaringan lalu coba lagi.':
      'The connection to the Git LFS server timed out. Check your network and '
          'try again.',
  'Koneksi aman ke server Git LFS gagal: {detail}':
      'The secure connection to the Git LFS server failed: {detail}',
  'Tidak dapat terhubung ke server Git LFS: {detail}':
      'Could not connect to the Git LFS server: {detail}',
  'Komunikasi dengan server Git LFS gagal: {detail}':
      'Communication with the Git LFS server failed: {detail}',
  'Autentikasi Git LFS gagal (HTTP {status}). Periksa username dan token untuk remote ini.':
      'Git LFS authentication failed (HTTP {status}). Check the username and '
          'token for this remote.',
  'Objek atau endpoint Git LFS tidak ditemukan di remote (HTTP 404).':
      'The Git LFS object or endpoint was not found on the remote (HTTP 404).',
  'Server Git LFS menolak objek karena ukurannya terlalu besar.':
      'The Git LFS server rejected the object because it is too large.',
  'Server Git LFS mengembalikan HTTP {status}{detail}.':
      'The Git LFS server returned HTTP {status}{detail}.',
  'Balasan server Git LFS terlalu besar untuk diproses.':
      'The Git LFS server response is too large to process.',
  'Remote Git belum diatur. Atur URL dan token dulu untuk mengunduh isi LFS.':
      'The Git remote is not configured yet. Set the URL and token before '
          'downloading LFS content.',
  'Belum ada commit di proyek ini. Tidak ada objek LFS untuk diunduh.':
      'There are no commits in this project yet. There are no LFS objects to '
          'download.',
  'File ini bukan file yang dilacak Git LFS di commit terakhir.':
      'This file is not tracked by Git LFS in the latest commit.',
  'Belum ada file LFS di commit terakhir. Tandai pola di .gitattributes dan commit file untuk memakai LFS.':
      'There are no LFS files in the latest commit. Mark patterns in .gitattributes and commit files to use LFS.',
  'Bersihkan objek LFS': 'Clean up LFS objects',
  'Bersihkan objek LFS lokal?': 'Clean up local LFS objects?',
  'Branch sumber: {head}': 'Source branch: {head}',
  'Branch tujuan (base)': 'Target branch (base)',
  'Buat Pull Request…': 'Create Pull Request…',
  'Buka kunci': 'Unlock',
  'Buka paksa': 'Force unlock',
  'Buka paksa kunci LFS?': 'Force unlock LFS lock?',
  'Daftar stash ({count})': 'Stash list ({count})',
  'Deskripsi': 'Description',
  'Draft': 'Draft',
  'Entri stash "{message}" akan dihapus dan tidak bisa diterapkan lagi lewat stash.':
      'The stash entry "{message}" will be deleted and can no longer be applied from stash.',
  'File {path} dikunci di remote': 'File {path} locked on remote',
  'Git LFS': 'Git LFS',
  'Hapus semua': 'Delete all',
  'Hapus semua stash?': 'Delete all stashes?',
  'Hapus stash': 'Delete stash',
  'Hapus stash?': 'Delete stash?',
  'Ikut sertakan {count} file belum dilacak': 'Include {count} untracked files',
  'Judul': 'Title',
  'Kunci LFS di remote ({count})': 'LFS locks on remote ({count})',
  'Kunci di remote': 'Locks on remote',
  'Kunci file "{path}" milik {owner} akan dibuka paksa. Perubahan orang lain bisa tertimpa bila mereka mengunggah file yang sama.':
      'The lock on "{path}" owned by {owner} will be force unlocked. Other people\'s changes may be overwritten if they upload the same file.',
  'Kunci file LFS': 'Lock LFS file',
  'Kunci file di remote agar tidak ditimpa orang lain, lalu bersihkan objek lokal yang tidak lagi dirujuk.':
      'Lock files on the remote to keep others from overwriting them, then clean up local objects that are no longer referenced.',
  'Kunci {path} dibuka': 'Lock on {path} released',
  'Membersihkan objek LFS lokal…': 'Cleaning up local LFS objects…',
  'Membuka kunci LFS…': 'Unlocking LFS…',
  'Memuat kunci LFS…': 'Loading LFS locks…',
  'Mengirim Pull Request ke {provider}…': 'Sending Pull Request to {provider}…',
  'Mengunci file LFS…': 'Locking LFS file…',
  'Objek LFS dihapus: {count} ({bytes} byte)':
      'LFS objects removed: {count} ({bytes} bytes)',
  'Objek LFS yang tidak lagi dirujuk riwayat branch/tag atau file ter-stage akan dihapus dari penyimpanan lokal. Isi file di working tree tidak berubah.':
      'LFS objects no longer referenced by branch/tag history or staged files will be removed from local storage. The contents of files in the working tree are unchanged.',
  'Pemilik: {owner}': 'Owner: {owner}',
  'Permintaan #{number} dibuat di {provider}.':
      'Request #{number} was created on {provider}.',
  'Permintaan dikirim lewat API {provider} memakai token tersimpan. Pastikan branch {head} sudah di-push.':
      'The request is sent through the {provider} API using the stored token. Make sure branch {head} has been pushed.',
  'Perubahan disimpan ke stash': 'Changes saved to stash',
  'Perubahan yang disimpan akan dikembalikan ke kondisi commit terakhir.':
      'The saved changes will be reverted to the latest commit state.',
  'Pesan stash (opsional)': 'Stash message (optional)',
  'Salin tautan': 'Copy link',
  'Semua stash dihapus': 'All stashes deleted',
  'Simpan ke stash': 'Save to stash',
  'Simpan ke stash…': 'Save to stash…',
  'Stash ({count})': 'Stash ({count})',
  'Stash dihapus': 'Stash deleted',
  'Stash diterapkan': 'Stash applied',
  'Stash diterapkan dan dihapus': 'Stash applied and deleted',
  'Terapkan': 'Apply',
  'Terapkan & hapus (pop)': 'Apply & delete (pop)',
  'Tidak ada kunci LFS di remote': 'There are no LFS locks on the remote',
  'Token GitHub/GitLab belum diatur untuk remote ini.':
      'The GitHub/GitLab token has not been set for this remote.',
  '{count} entri stash akan dihapus dan tidak bisa diterapkan lagi lewat stash.':
      '{count} stash entries will be deleted and can no longer be applied from stash.',
  '{count} file dilacak': '{count} tracked files',
  'Selesaikan atau batalkan merge dulu sebelum stash.':
      'Finish or abort the merge before stashing.',
  'Belum ada commit untuk di-stash': 'There is no commit to stash yet',
  'Tidak ada perubahan untuk di-stash': 'There are no changes to stash',
  'Selesaikan atau batalkan merge dulu sebelum menerapkan stash.':
      'Finish or abort the merge before applying a stash.',
  'Stash tidak ditemukan: {index}': 'Stash not found: {index}',
  'Working tree belum bersih. Commit atau stash perubahan dulu sebelum menerapkan stash.':
      'The working tree is not clean. Commit or stash changes before applying a stash.',
  'Balasan daftar kunci Git LFS tidak valid.':
      'The Git LFS lock list response is invalid.',
  'Path file yang akan dikunci tidak boleh kosong.':
      'The path of the file to lock cannot be empty.',
  'File {path} sudah dikunci di remote{detail}.':
      'File {path} is already locked on the remote{detail}.',
  'Server Git LFS tidak mengembalikan data kunci.':
      'The Git LFS server did not return lock data.',
  'Data kunci Git LFS dari server tidak lengkap.':
      'The Git LFS lock data from the server is incomplete.',
  'ID kunci Git LFS tidak boleh kosong.':
      'The Git LFS lock ID cannot be empty.',
  'Remote Git belum diatur. Atur URL dan token dulu untuk mengelola kunci LFS.':
      'The Git remote is not configured yet. Set the URL and token before managing LFS locks.',
  'Remote Git belum diatur. Atur URL dan token dulu untuk mengunci file LFS.':
      'The Git remote is not configured yet. Set the URL and token before locking an LFS file.',
  'Remote Git belum diatur. Atur URL dan token dulu untuk membuka kunci LFS.':
      'The Git remote is not configured yet. Set the URL and token before unlocking LFS.',
  'Remote ini bukan GitHub atau GitLab. Alur Pull Request hanya mendukung keduanya.':
      'This remote is not GitHub or GitLab. The Pull Request flow only supports both.',
  'Judul Pull Request tidak boleh kosong.':
      'The Pull Request title cannot be empty.',
  'Branch tujuan dan branch sumber Pull Request wajib diisi.':
      'The Pull Request target branch and source branch are required.',
  'Branch tujuan dan branch sumber tidak boleh sama.':
      'The target branch and source branch cannot be the same.',
  'Balasan GitHub untuk Pull Request tidak valid.':
      'The GitHub Pull Request response is invalid.',
  'GitHub tidak mengembalikan tautan Pull Request.':
      'GitHub did not return a Pull Request link.',
  'Balasan GitLab untuk Merge Request tidak valid.':
      'The GitLab Merge Request response is invalid.',
  'GitLab tidak mengembalikan tautan Merge Request.':
      'GitLab did not return a Merge Request link.',
  'Server {provider} mengalihkan permintaan tanpa alamat tujuan (HTTP {status}).':
      'The {provider} server redirected the request without a destination (HTTP {status}).',
  'Server terlalu sering mengalihkan permintaan Pull Request.':
      'The server redirected the Pull Request request too many times.',
  'Koneksi ke server hosting habis waktu. Periksa jaringan lalu coba lagi.':
      'The connection to the hosting server timed out. Check your network and try again.',
  'Koneksi aman ke server hosting gagal: {detail}':
      'The secure connection to the hosting server failed: {detail}',
  'Tidak dapat terhubung ke server hosting: {detail}':
      'Could not connect to the hosting server: {detail}',
  'Komunikasi dengan server hosting gagal: {detail}':
      'Communication with the hosting server failed: {detail}',
  'Balasan server hosting terlalu besar untuk diproses.':
      'The hosting server response is too large to process.',
  'Balasan server hosting bukan JSON yang valid.':
      'The hosting server response is not valid JSON.',
  'Autentikasi {provider} gagal atau token tidak punya izin (HTTP {status}). Periksa token di Pengaturan remote.':
      '{provider} authentication failed or the token lacks permission (HTTP {status}). Check the token in Remote settings.',
  '{provider}: repositori atau branch tidak ditemukan (HTTP 404){detail}.':
      '{provider}: repository or branch not found (HTTP 404){detail}.',
  '{provider} menolak Pull Request (HTTP {status}){detail}.':
      '{provider} rejected the Pull Request (HTTP {status}){detail}.',
  '{provider} mengembalikan HTTP {status}{detail}.':
      '{provider} returned HTTP {status}{detail}.',
  'File "{path}" sudah berubah sejak stash dibuat. Commit atau buang '
          'perubahan itu dulu sebelum menerapkan stash.':
      'File "{path}" has changed since the stash was created. Commit or '
          'discard that change before applying the stash.',

  // Penampil gambar & file biner (v1.39)
  'Memuat…': 'Loading…',
  'Gambar terlalu besar untuk ditampilkan (maksimal {size}).':
      'The image is too large to display (max {size}).',
  'Gambar tidak bisa ditampilkan': 'The image could not be displayed',
  'Gambar SVG tidak bisa ditampilkan': 'The SVG image could not be displayed',
  'Buka sebagai teks': 'Open as text',
  'Edit sebagai teks': 'Edit as text',
  'Format: {format}': 'Format: {format}',
  'Dimensi: {width} × {height}': 'Dimensions: {width} × {height}',
  'Lompat ke offset': 'Jump to offset',
  'Offset byte': 'Byte offset',
  'Contoh: 0x1000 atau 4096': 'Example: 0x1000 or 4096',
  'Offset tidak valid': 'Invalid offset',
  'Offset harus antara 0 dan {max}': 'Offset must be between 0 and {max}',
  'File kosong': 'Empty file',
  'Tidak dikenal': 'Unknown',
  'Byte {start}–{end} dari {total}': 'Bytes {start}–{end} of {total}',
  'File terlalu besar untuk dilihat langsung (maksimal 32 MB).':
      'The file is too large to view directly (32 MB max).',
  'Buka di penampil': 'Open in viewer',

  // Operasi file & Dev Server (v1.40)
  'Pindah ke…': 'Move to…',
  'Salin ke…': 'Copy to…',
  'Pilih folder tujuan di proyek ini':
      'Choose a destination folder in this project',
  'Buat salinan di folder lain atau folder ini':
      'Make a copy in another folder or this folder',
  'Akar proyek': 'Project root',
  'Tidak ada folder tujuan lain.': 'No other destination folders.',
  'Pindah "{name}" ke…': 'Move "{name}" to…',
  'Salin "{name}" ke…': 'Copy "{name}" to…',
  'Tab yang terbuka ikut dipindahkan ke path baru.':
      'Open tabs move to the new path too.',
  'Kalau nama sudah ada, salinan diberi akhiran unik.':
      'If the name already exists, the copy gets a unique suffix.',
  'Dipindahkan ke {folder}': 'Moved to {folder}',
  'Disalin ke {folder}': 'Copied to {folder}',
  'Gagal memindahkan: {error}': 'Could not move: {error}',
  'Gagal menyalin: {error}': 'Could not copy: {error}',
  'Tujuan harus berada di dalam proyek':
      'The destination must be inside the project',
  'Folder tujuan tidak ditemukan': 'Destination folder not found',
  'Tujuan bukan folder': 'The destination is not a folder',
  'Folder tidak bisa dipindahkan ke dalam dirinya sendiri':
      'A folder cannot be moved inside itself',
  'Folder tidak bisa disalin ke dalam dirinya sendiri':
      'A folder cannot be copied inside itself',
  'Item tidak ditemukan': 'Item not found',
  'Nama sudah dipakai di folder tujuan':
      'The name is already used in the destination folder',
  'Nama sudah dipakai': 'The name is already used',
  'Lokal hanya bisa dibuka dari HP ini. Pilih Jaringan lokal (0.0.0.0) agar perangkat lain di Wi-Fi yang sama bisa membuka URL IP HP.':
      'Local can only be opened from this phone. Choose Local network '
          '(0.0.0.0) so other devices on the same Wi-Fi can open the phone IP URL.',
  'Perangkat lain di Wi-Fi yang sama bisa membuka URL IP HP yang muncul di kartu status.':
      'Other devices on the same Wi-Fi can open the phone IP URL shown in the '
          'status card.',
  'Hanya alamat IP kustom ini yang di-bind. Pastikan alamatnya milik perangkat ini.':
      'Only this custom IP address is bound. Make sure the address belongs to '
          'this device.',
  'Izinkan request lintas origin dan preflight OPTIONS. Ini tidak membuka server ke perangkat lain — atur Alamat bind untuk itu.':
      'Allow cross-origin requests and OPTIONS preflight. This does not expose '
          'the server to other devices — set the bind address for that.',
  'Hanya bisa dibuka di perangkat ini. Untuk perangkat lain, ubah Alamat bind ke Jaringan lokal (0.0.0.0) atau tekan tombol di bawah.':
      'Only accessible on this device. For other devices, change the bind '
          'address to Local network (0.0.0.0) or press the button below.',
  'Bisa dibuka dari perangkat lain di jaringan yang sama lewat URL IP di atas.':
      'Accessible from other devices on the same network via the IP URL above.',
  'Tidak ada IP jaringan lokal yang terdeteksi. Pastikan Wi-Fi/LAN aktif lalu mulai ulang.':
      'No local network IP was detected. Make sure Wi-Fi/LAN is active and '
          'restart the server.',
  'Buka ke jaringan lokal': 'Expose to local network',
  'Folder tujuan': 'Destination folder',
  'Item baru dibuat di dalam folder ini.':
      'The new item is created inside this folder.',
  'contoh: komponen': 'example: components',
  'Folder dibuat: {folder}': 'Folder created: {folder}',
  'File dibuat: {folder}': 'File created: {folder}',
  'CORS tidak membuka akses LAN. Pilih Alamat bind "Jaringan lokal (0.0.0.0)" agar perangkat lain bisa membuka URL IP HP.':
      'CORS does not open LAN access. Choose bind address "Local network '
          '(0.0.0.0)" so other devices can open the phone IP URL.',
  'Ke definisi': 'Go to definition',
  'Definisi tidak ditemukan untuk simbol ini':
      'Definition not found for this symbol',
  'Definisi berada di luar proyek': 'Definition is outside the project',
  'Mode ringan: definisi tidak tersedia untuk file ini':
      'Light mode: definitions are unavailable for this file',
  'Berikutnya': 'Next',
  'Selesai': 'Done',
  'Tab {current}/{total}': 'Tab {current}/{total}',
  // Cari referensi & rename simbol (v1.44)
  'Cari referensi': 'Find references',
  'Ganti nama simbol': 'Rename symbol',
  'Mode ringan: referensi tidak tersedia untuk file ini':
      'Light mode: references are unavailable for this file',
  'Mode ringan: rename tidak tersedia untuk file ini':
      'Light mode: rename is unavailable for this file',
  'Tidak ada simbol di posisi kursor.': 'No symbol at the cursor position.',
  'Referensi tidak ditemukan untuk "{name}".':
      'No references found for "{name}".',
  'Referensi berada di luar proyek': 'Reference is outside the project',
  'Referensi "{name}" ({count})': 'References for "{name}" ({count})',
  'Pilih kemunculan untuk melompat ke lokasinya.':
      'Pick an occurrence to jump to its location.',
  'Baris {line}, kolom {column}': 'Line {line}, column {column}',
  'Deklarasi': 'Declaration',
  'Nama baru sama dengan nama lama.':
      'The new name is the same as the old name.',
  'Nama baru tidak valid.': 'The new name is not valid.',
  'Nama baru sudah dipakai simbol lain.':
      'The new name is already used by another symbol.',
  'Tidak ada perubahan dari rename simbol.':
      'No changes from renaming the symbol.',
  'Ganti nama "{old}" menjadi "{new}" di {files} file ({count} kemunculan)?':
      'Rename "{old}" to "{new}" in {files} files ({count} occurrences)?',
  'Path file tidak valid.': 'Invalid file path.',
  'File berupa tautan simbolik; rename dilewati.':
      'The file is a symbolic link; rename skipped.',
  'Gagal mengganti nama simbol: {error}': 'Could not rename symbol: {error}',
  'Simbol "{old}" diganti menjadi "{new}" di {files} file ({count} kemunculan).':
      'Symbol "{old}" renamed to "{new}" in {files} files ({count} occurrences).',
  // Folder eksternal via SAF (v1.45)
  'Folder eksternal (SAF)': 'External folders (SAF)',
  'Akses langsung via SAF': 'Direct access via SAF',
  'Hapus dari daftar': 'Remove from list',
  'Hapus dari daftar?': 'Remove from list?',
  'Tambah folder eksternal (SAF)': 'Add external folder (SAF)',
  'Belum ada folder eksternal. Tambahkan folder dari penyimpanan HP lewat pemilih folder sistem; Ncode hanya mendapat akses ke folder yang kamu pilih.':
      'No external folders yet. Add a folder from device storage via the system folder picker; Ncode only gets access to the folder you choose.',
  'Folder eksternal ditambahkan: {name}': 'External folder added: {name}',
  'Gagal menambahkan folder eksternal: {error}':
      'Could not add external folder: {error}',
  'Folder "{name}" dilepas dari Ncode. File di perangkat tidak dihapus.':
      'Folder "{name}" removed from Ncode. Files on the device are not deleted.',
  'Folder eksternal dilepas: {name}': 'External folder removed: {name}',
  'File dibuka lewat salinan kerja lokal lalu disimpan balik ke folder ini. Terminal, Git, dan Dev Server tetap memakai proyek internal.':
      'Files are opened via a local working copy and saved back to this folder. Terminal, Git, and Dev Server still use internal projects.',
  'Folder': 'Folder',
  'Folder kosong': 'Empty folder',
  'File dibuat: {name}': 'File created: {name}',
  'Item di folder eksternal akan dihapus permanen.':
      'The item in the external folder will be permanently deleted.',
  'Path file eksternal tidak valid.': 'Invalid external file path.',
  'File terlalu besar untuk dibuka dari folder eksternal (maks. 16 MB).':
      'File is too large to open from an external folder (max. 16 MB).',
  'Gagal membuka file eksternal: {error}':
      'Could not open external file: {error}',
  'Salin ke proyek aktif': 'Copy to active project',
  'Disalin ke proyek: {name}': 'Copied to project: {name}',
  'Gagal menyalin file: {error}': 'Could not copy file: {error}',
  'Sebagian isi folder tidak ditampilkan (batas daftar).':
      'Some folder contents are not shown (list limit).',
  'Gagal membuka folder eksternal: {error}':
      'Could not open external folder: {error}',
  'Gagal menyimpan ke folder eksternal: {error}':
      'Could not save to external folder: {error}',
  'Setiap proyek punya folder dan tab sendiri. Proyek disimpan di penyimpanan internal aplikasi; ekspor ZIP untuk memindahkannya ke perangkat lain. Fitur Proyek dari folder menyalin folder dari penyimpanan HP menjadi proyek baru tanpa mengubah folder aslinya. Clone dari remote mengambil repositori Git HTTPS menjadi proyek baru. Folder eksternal (SAF) dibaca/ditulis langsung lewat izin folder dari sistem tanpa izin storage luas.':
      'Each project has its own folder and tabs. Projects are stored in the app\'s internal storage; export a ZIP to move them to another device. Project from folder copies a folder from device storage into a new project without changing the original folder. Remote clone fetches a Git HTTPS repository into a new project. External folders (SAF) are read/written directly through system folder permissions without broad storage access.',

  // FTP/FTPS/WebDAV (v1.46.6)
  'FTP / WebDAV': 'FTP / WebDAV',
  'Aksi folder': 'Folder actions',
  'Aksi item': 'Item actions',
  'Belum ada koneksi FTP / WebDAV': 'No FTP / WebDAV connections yet',
  'Edit koneksi FTP / WebDAV': 'Edit FTP / WebDAV connection',
  'Koneksi FTP / WebDAV baru': 'New FTP / WebDAV connection',
  'File': 'File',
  'File "{name}" sudah ada di server. Timpa?':
      'File "{name}" already exists on the server. Overwrite?',
  'File di server remote akan dihapus permanen.':
      'The file on the remote server will be permanently deleted.',
  'File diunduh ke {name}': 'File downloaded to {name}',
  'File diunggah ke {path}': 'File uploaded to {path}',
  'File lama di server akan diganti.':
      'The old file on the server will be replaced.',
  'Folder awal / prefix URL': 'Initial folder / URL prefix',
  'Folder beserta isinya di server remote akan dihapus permanen.':
      'The folder and its contents on the remote server will be permanently deleted.',
  'Folder dibuat.': 'Folder created.',
  'Gagal membuat folder: {error}': 'Failed to create folder: {error}',
  'Gagal memuat folder: {error}': 'Failed to load folder: {error}',
  'Gagal mengubah nama: {error}': 'Failed to rename: {error}',
  'Gagal mengunduh: {error}': 'Failed to download: {error}',
  'Gagal mengunggah: {error}': 'Failed to upload: {error}',
  'Hanya aktifkan untuk server pribadi yang Anda percaya.':
      'Only enable for private servers you trust.',
  'Host tidak valid': 'Invalid host',
  'Item dihapus.': 'Item deleted.',
  'Izinkan sertifikat self-signed': 'Allow self-signed certificate',
  'Kata sandi disimpan di preferensi privat aplikasi, bukan di file proyek.':
      'Passwords are stored in the app\'s private preferences, not in project files.',
  'Kata sandi untuk {name}': 'Password for {name}',
  'Kelola profil FTP, FTPS, dan WebDAV untuk transfer file':
      'Manage FTP, FTPS, and WebDAV profiles for file transfers',
  'Kosongkan untuk anonim': 'Leave empty for anonymous',
  'Menghubungkan ke {target}…': 'Connecting to {target}…',
  'Nama diubah.': 'Renamed.',
  'Nama pengguna tidak valid': 'Invalid username',
  'Nama sudah dipakai di folder ini.': 'Name is already used in this folder.',
  'Kata sandi tidak valid': 'Invalid password',
  'Path remote tidak valid': 'Invalid remote path',
  'Profil ini tidak menyimpan kata sandi. Masukkan kata sandi untuk terhubung.':
      'This profile does not save the password. Enter a password to connect.',
  'Protokol': 'Protocol',
  'Simpan profil FTP, FTPS, atau WebDAV untuk mengunggah dan mengunduh file proyek. Koneksi hanya dibuka saat Anda memilih profil.':
      'Save an FTP, FTPS, or WebDAV profile to upload and download project files. Connections are only opened when you select a profile.',
  'Ubah nama': 'Rename',
  'Ukuran file melebihi batas {limit}':
      'File size exceeds the limit of {limit}',
  'Nama tidak valid': 'Invalid name',
  'Nama tidak boleh mengandung / atau \\': 'Name cannot contain / or \\',
  'Timeout saat menghubungi {host}:{port}':
      'Timed out connecting to {host}:{port}',
  'Tidak dapat terhubung ke {host}:{port}: {error}':
      'Cannot connect to {host}:{port}: {error}',
  'Perintah FTP gagal ({code}): {message}':
      'FTP command failed ({code}): {message}',
  'Gagal memulai TLS FTP: {error}': 'Failed to start FTP TLS: {error}',
  'Server FTP meminta akun tambahan yang tidak didukung':
      'FTP server requested an additional account, which is not supported',
  'Koneksi FTP ditutup server': 'FTP connection closed by server',
  'Server FTP mengirim respons PASV tidak valid':
      'FTP server sent an invalid PASV response',
  'Transfer FTP timeout': 'FTP transfer timed out',
  'Koneksi FTP bermasalah: {error}': 'FTP connection problem: {error}',
  'Server FTP tidak merespons': 'FTP server is not responding',
  'Server FTP mengirim respons tidak valid':
      'FTP server sent an invalid response',
  'Perintah FTP tidak valid': 'Invalid FTP command',
  'Koneksi WebDAV sudah ditutup': 'WebDAV connection is already closed',
  'Server WebDAV tidak merespons': 'WebDAV server is not responding',
  'WebDAV gagal ({status} {reason})': 'WebDAV failed ({status} {reason})',
  'Riwayat query': 'Query history',
  'Belum ada riwayat query.': 'No query history yet.',
  'Riwayat query dihapus': 'Query history cleared',
  'Simpan hasil sebagai': 'Save result as',
  'CSV (pemisah koma)': 'CSV (comma separated)',
  'JSON (daftar objek)': 'JSON (array of objects)',
  'SQL (INSERT INTO hasil_query)': 'SQL (INSERT INTO hasil_query)',
  'Simpan hasil ke file': 'Save result to file',
  'Hasil disimpan di folder database: {name}':
      'Result saved in the database folder: {name}',
  'Gagal menyimpan hasil: {error}': 'Failed to save result: {error}',
  'Format ekspor tidak dikenal: {format}': 'Unknown export format: {format}',
  'Gagal menulis file ekspor: {error}': 'Failed to write export file: {error}',
};
