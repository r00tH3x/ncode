import 'plugin.dart';

/// Plugin resmi Ncode yang ikut dipasang bersama aplikasi.
///
/// File plugin disimpan sebagai teks di dalam aplikasi supaya katalog tetap
/// tersedia offline. Pengguna bisa memasang, menonaktifkan, atau menghapus
/// plugin ini kapan saja; setelah dihapus plugin kembali muncul di daftar
/// "Tersedia" dan bisa dipasang ulang tanpa jaringan.
const Map<String, Map<String, String>> _kBuiltinPluginFiles =
    <String, Map<String, String>>{
  'ncode.tema.resmi': <String, String>{
    'plugin.json': r'''{
  "id": "ncode.tema.resmi",
  "name": "Tema Resmi Ncode",
  "version": "1.0.0",
  "author": "Nusacode",
  "description": "Tiga tema editor tambahan: Senja, Samudra, dan Hutan.",
  "contributes": {
    "themes": [
      "themes/senja.json",
      "themes/samudra.json",
      "themes/hutan.json"
    ]
  }
}''',
    'themes/senja.json': r'''{
  "id": "senja",
  "name": "Nusacode Senja",
  "isDark": true,
  "background": "#1B1B2F",
  "foreground": "#E6E6F0",
  "styles": {
    "keyword": {"color": "#FF7A93", "bold": true},
    "string": {"color": "#A6E3A1"},
    "comment": {"color": "#6C7086", "italic": true},
    "number": {"color": "#FAB387"},
    "function": {"color": "#89B4FA"},
    "class": {"color": "#F9E2AF"},
    "variable": {"color": "#CBA6F7"},
    "operator": {"color": "#89DCEB"},
    "punctuation": {"color": "#BAC2DE"},
    "tag": {"color": "#F38BA8"},
    "attr": {"color": "#A6E3A1"},
    "built_in": {"color": "#F9E2AF"}
  }
}''',
    'themes/samudra.json': r'''{
  "id": "samudra",
  "name": "Nusacode Samudra",
  "isDark": true,
  "background": "#0B1220",
  "foreground": "#D7E3F4",
  "styles": {
    "keyword": {"color": "#5EEAD4", "bold": true},
    "string": {"color": "#93C5FD"},
    "comment": {"color": "#64748B", "italic": true},
    "number": {"color": "#FCD34D"},
    "function": {"color": "#60A5FA"},
    "class": {"color": "#F472B6"},
    "variable": {"color": "#C4B5FD"},
    "operator": {"color": "#7DD3FC"},
    "punctuation": {"color": "#94A3B8"},
    "tag": {"color": "#38BDF8"},
    "attr": {"color": "#34D399"},
    "built_in": {"color": "#FCD34D"}
  }
}''',
    'themes/hutan.json': r'''{
  "id": "hutan",
  "name": "Nusacode Hutan",
  "isDark": false,
  "background": "#F7F5EC",
  "foreground": "#2F3E2E",
  "styles": {
    "keyword": {"color": "#2E7D32", "bold": true},
    "string": {"color": "#8D6E63"},
    "comment": {"color": "#7C8A7C", "italic": true},
    "number": {"color": "#C05621"},
    "function": {"color": "#1B5E20"},
    "class": {"color": "#00695C"},
    "variable": {"color": "#5D4037"},
    "operator": {"color": "#4E342E"},
    "punctuation": {"color": "#6D7B6D"},
    "tag": {"color": "#2E7D32"},
    "attr": {"color": "#33691E"},
    "built_in": {"color": "#C05621"}
  }
}''',
  },
  'ncode.snippet.web': <String, String>{
    'plugin.json': r'''{
  "id": "ncode.snippet.web",
  "name": "Snippet Web Ncode",
  "version": "1.0.0",
  "author": "Nusacode",
  "description": "Snippet HTML, CSS, JavaScript, Python, SQL, dan Dart untuk mengetik lebih cepat.",
  "contributes": {
    "snippets": [
      "snippets/html.json",
      "snippets/css.json",
      "snippets/javascript.json",
      "snippets/python.json",
      "snippets/sql.json",
      "snippets/dart.json"
    ]
  }
}''',
    'snippets/html.json': r'''{
  "snippets": [
    {
      "label": "html5",
      "description": "Kerangka halaman HTML5",
      "language": "html",
      "body": "<!DOCTYPE html>\n<html lang=\"id\">\n<head>\n  <meta charset=\"UTF-8\">\n  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n  <title>$0</title>\n</head>\n<body>\n  \n</body>\n</html>"
    },
    {
      "label": "htmlform",
      "description": "Form dengan label dan tombol",
      "language": "html",
      "body": "<form id=\"$0\">\n  <label for=\"nama\">Nama</label>\n  <input id=\"nama\" name=\"nama\" type=\"text\" required>\n  <button type=\"submit\">Kirim</button>\n</form>"
    },
    {
      "label": "htmltable",
      "description": "Tabel HTML dengan header",
      "language": "html",
      "body": "<table>\n  <thead>\n    <tr><th>Kolom</th><th>Nilai</th></tr>\n  </thead>\n  <tbody>\n    <tr><td>$0</td><td></td></tr>\n  </tbody>\n</table>"
    }
  ]
}''',
    'snippets/css.json': r'''{
  "snippets": [
    {
      "label": "flexcenter",
      "description": "Pusatkan isi dengan flexbox",
      "language": "css",
      "body": "display: flex;\nalign-items: center;\njustify-content: center;\nmin-height: 100vh;"
    },
    {
      "label": "gridauto",
      "description": "Grid responsif otomatis",
      "language": "css",
      "body": "display: grid;\ngrid-template-columns: repeat(auto-fit, minmax(220px, 1fr));\ngap: 16px;"
    },
    {
      "label": "mediadark",
      "description": "Media query mode gelap",
      "language": "css",
      "body": "@media (prefers-color-scheme: dark) {\n  $0\n}"
    }
  ]
}''',
    'snippets/javascript.json': r'''{
  "snippets": [
    {
      "label": "fetchjson",
      "description": "Ambil JSON dengan fetch",
      "language": "js",
      "body": "const response = await fetch(\"$0\");\nif (!response.ok) {\n  throw new Error(`HTTP ${response.status}`);\n}\nconst data = await response.json();"
    },
    {
      "label": "addevent",
      "description": "Pasang event listener",
      "language": "js",
      "body": "document.addEventListener(\"$0\", (event) => {\n  \n});"
    },
    {
      "label": "asyncfunc",
      "description": "Fungsi async dengan try/catch",
      "language": "js",
      "body": "async function $0() {\n  try {\n    \n  } catch (error) {\n    console.error(error);\n  }\n}"
    }
  ]
}''',
    'snippets/python.json': r'''{
  "snippets": [
    {
      "label": "pymain",
      "description": "Fungsi main dan guard Python",
      "language": "python",
      "body": "def main() -> None:\n    $0\n\n\nif __name__ == \"__main__\":\n    main()"
    },
    {
      "label": "pyread",
      "description": "Baca file teks dengan aman",
      "language": "python",
      "body": "from pathlib import Path\n\nisi = Path(\"$0\").read_text(encoding=\"utf-8\")"
    }
  ]
}''',
    'snippets/sql.json': r'''{
  "snippets": [
    {
      "label": "sqlselect",
      "description": "SELECT dengan filter dan urutan",
      "language": "sql",
      "body": "SELECT *\nFROM $0\nWHERE id = ?\nORDER BY id DESC\nLIMIT 20;"
    },
    {
      "label": "sqlcreate",
      "description": "Buat tabel dengan primary key",
      "language": "sql",
      "body": "CREATE TABLE IF NOT EXISTS $0 (\n  id INTEGER PRIMARY KEY AUTOINCREMENT,\n  nama TEXT NOT NULL,\n  dibuat_pada TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP\n);"
    }
  ]
}''',
    'snippets/dart.json': r'''{
  "snippets": [
    {
      "label": "dartmain",
      "description": "Fungsi main Dart",
      "language": "dart",
      "body": "void main() {\n  $0\n}"
    },
    {
      "label": "dartclass",
      "description": "Kelas Dart dengan konstruktor",
      "language": "dart",
      "body": "class NamaKelas {\n  const NamaKelas({required this.id});\n\n  final String id;\n  $0\n}"
    }
  ]
}''',
  },
  'ncode.template.pro': <String, String>{
    'plugin.json': r'''{
  "id": "ncode.template.pro",
  "name": "Template Proyek Ncode",
  "version": "1.0.0",
  "author": "Nusacode",
  "description": "Dua template siap pakai: portofolio pribadi dan dashboard admin.",
  "contributes": {
    "templates": [
      "templates/portfolio.json",
      "templates/dashboard.json"
    ]
  }
}''',
    'templates/portfolio.json': r'''{
  "id": "portfolio",
  "name": "Portofolio Pribadi",
  "description": "Halaman portofolio satu layar dengan proyek dan kontak",
  "folderName": "portofolio",
  "icon": "code",
  "files": {
    "index.html": "<!DOCTYPE html>\n<html lang=\"id\">\n<head>\n  <meta charset=\"UTF-8\">\n  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n  <title>Portofolio</title>\n  <link rel=\"stylesheet\" href=\"style.css\">\n</head>\n<body>\n  <header>\n    <strong>Nama Kamu</strong>\n    <nav>\n      <a href=\"#proyek\">Proyek</a>\n      <a href=\"#kontak\">Kontak</a>\n    </nav>\n  </header>\n  <main>\n    <section class=\"hero\">\n      <p class=\"eyebrow\">Pengembang Android & Web</p>\n      <h1>Membangun aplikasi yang rapi dan cepat.</h1>\n      <p>Ganti teks ini dengan cerita singkat tentang dirimu.</p>\n    </section>\n    <section id=\"proyek\">\n      <h2>Proyek pilihan</h2>\n      <article class=\"card\">\n        <h3>Nama proyek</h3>\n        <p>Deskripsi singkat, teknologi, dan hasil yang dicapai.</p>\n      </article>\n    </section>\n  </main>\n  <footer id=\"kontak\">\n    <p>Hubungi: email@contoh.com</p>\n  </footer>\n  <script src=\"app.js\"></script>\n</body>\n</html>",
    "style.css": ":root {\n  --bg: #0b1020;\n  --card: #141b30;\n  --text: #e8eefc;\n  --muted: #9aa8c7;\n  --accent: #6ee7b7;\n}\n* { box-sizing: border-box; }\nbody {\n  margin: 0;\n  font-family: system-ui, sans-serif;\n  background: var(--bg);\n  color: var(--text);\n}\nheader, main, footer { padding: 20px 6vw; }\nheader { display: flex; justify-content: space-between; align-items: center; }\nnav a { color: var(--muted); margin-left: 16px; text-decoration: none; }\n.hero { min-height: 60vh; display: grid; align-content: center; }\n.eyebrow { color: var(--accent); font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase; }\nh1 { font-size: clamp(2rem, 6vw, 4rem); line-height: 1.05; margin: 8px 0 16px; }\n.card { background: var(--card); border: 1px solid #24304d; border-radius: 16px; padding: 18px; }\nfooter { color: var(--muted); }\n",
    "app.js": "document.querySelectorAll('nav a').forEach((link) => {\n  link.addEventListener('click', (event) => {\n    const target = document.querySelector(link.getAttribute('href'));\n    if (target) {\n      event.preventDefault();\n      target.scrollIntoView({ behavior: 'smooth' });\n    }\n  });\n});\n"
  }
}''',
    'templates/dashboard.json': r'''{
  "id": "dashboard",
  "name": "Dashboard Admin",
  "description": "Dashboard gelap dengan kartu statistik dan tabel",
  "folderName": "dashboard-admin",
  "icon": "store",
  "files": {
    "index.html": "<!DOCTYPE html>\n<html lang=\"id\">\n<head>\n  <meta charset=\"UTF-8\">\n  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n  <title>Dashboard</title>\n  <link rel=\"stylesheet\" href=\"css/style.css\">\n</head>\n<body>\n  <aside>\n    <strong>Ncode Admin</strong>\n    <a class=\"active\" href=\"#\">Ringkasan</a>\n    <a href=\"#\">Pesanan</a>\n    <a href=\"#\">Pengaturan</a>\n  </aside>\n  <main>\n    <h1>Ringkasan</h1>\n    <section class=\"stats\">\n      <article><span>Pesanan</span><strong id=\"orders\">0</strong></article>\n      <article><span>Pendapatan</span><strong>Rp0</strong></article>\n      <article><span>Pelanggan</span><strong>0</strong></article>\n    </section>\n    <table>\n      <thead><tr><th>ID</th><th>Status</th><th>Total</th></tr></thead>\n      <tbody id=\"rows\"></tbody>\n    </table>\n  </main>\n  <script src=\"js/app.js\"></script>\n</body>\n</html>",
    "css/style.css": ":root { --bg: #0d1117; --panel: #161b22; --line: #30363d; --text: #e6edf3; --muted: #8b949e; --accent: #2f81f7; }\n* { box-sizing: border-box; }\nbody { margin: 0; display: flex; min-height: 100vh; font-family: system-ui, sans-serif; background: var(--bg); color: var(--text); }\naside { width: 220px; padding: 20px; background: var(--panel); border-right: 1px solid var(--line); display: grid; align-content: start; gap: 8px; }\naside strong { margin-bottom: 16px; }\naside a { color: var(--muted); text-decoration: none; padding: 8px; border-radius: 8px; }\naside a.active, aside a:hover { background: #1f6feb33; color: var(--text); }\nmain { flex: 1; padding: 24px; }\nh1 { margin-top: 0; }\n.stats { display: grid; grid-template-columns: repeat(auto-fit, minmax(160px, 1fr)); gap: 12px; margin-bottom: 24px; }\n.stats article { background: var(--panel); border: 1px solid var(--line); border-radius: 12px; padding: 16px; display: grid; gap: 6px; }\n.stats span { color: var(--muted); font-size: 13px; }\n.stats strong { font-size: 26px; }\ntable { width: 100%; border-collapse: collapse; background: var(--panel); border-radius: 12px; overflow: hidden; }\nth, td { text-align: left; padding: 12px; border-bottom: 1px solid var(--line); }\nth { color: var(--muted); font-size: 12px; text-transform: uppercase; }\n",
    "js/app.js": "const rows = [\n  { id: '#1001', status: 'Selesai', total: 'Rp120.000' },\n  { id: '#1002', status: 'Diproses', total: 'Rp85.000' },\n  { id: '#1003', status: 'Baru', total: 'Rp60.000' }\n];\n\nconst body = document.querySelector('#rows');\nfor (const row of rows) {\n  const tr = document.createElement('tr');\n  tr.innerHTML = `<td>${row.id}</td><td>${row.status}</td><td>${row.total}</td>`;\n  body.appendChild(tr);\n}\ndocument.querySelector('#orders').textContent = rows.length;\n"
  }
}''',
  },
  'ncode.perintah.teks': <String, String>{
    'plugin.json': r'''{
  "id": "ncode.perintah.teks",
  "name": "Perintah Teks Ncode",
  "version": "1.0.0",
  "author": "Nusacode",
  "description": "Perintah sandbox untuk merapikan teks: urutkan baris, hapus duplikat, nomor baris, dan lainnya.",
  "contributes": {
    "commands": [
      {
        "id": "urutkan-baris",
        "name": "Urutkan baris A-Z",
        "description": "Urutkan seluruh baris dokumen dari A ke Z",
        "script": "scripts/urutkan-baris.ncs"
      },
      {
        "id": "balik-baris",
        "name": "Balik urutan baris",
        "description": "Balik urutan baris dari bawah ke atas",
        "script": "scripts/balik-baris.ncs"
      },
      {
        "id": "hapus-baris-kosong",
        "name": "Hapus baris kosong",
        "description": "Buang baris yang hanya berisi spasi",
        "script": "scripts/hapus-baris-kosong.ncs"
      },
      {
        "id": "hapus-duplikat",
        "name": "Hapus baris duplikat",
        "description": "Simpan hanya kemunculan pertama setiap baris",
        "script": "scripts/hapus-duplikat.ncs"
      },
      {
        "id": "rapikan-spasi",
        "name": "Rapikan spasi",
        "description": "Potong spasi tepi dan ganti spasi ganda menjadi satu",
        "script": "scripts/rapikan-spasi.ncs"
      },
      {
        "id": "nomor-baris",
        "name": "Beri nomor baris",
        "description": "Tambahkan nomor urut di awal setiap baris",
        "script": "scripts/nomor-baris.ncs"
      },
      {
        "id": "huruf-besar",
        "name": "Ubah ke huruf besar",
        "description": "Ubah seluruh teks menjadi huruf besar",
        "script": "scripts/huruf-besar.ncs"
      },
      {
        "id": "huruf-kecil",
        "name": "Ubah ke huruf kecil",
        "description": "Ubah seluruh teks menjadi huruf kecil",
        "script": "scripts/huruf-kecil.ncs"
      }
    ]
  }
}''',
    'scripts/urutkan-baris.ncs': r'''let lines = text.lines();
lines.sort();
return { text: lines.join("\n"), message: "Baris diurutkan A-Z." };''',
    'scripts/balik-baris.ncs': r'''let lines = text.lines();
lines.reverse();
return { text: lines.join("\n"), message: "Urutan baris dibalik." };''',
    'scripts/hapus-baris-kosong.ncs': r'''let lines = text.lines();
let out = [];
for (let line of lines) {
  if (line.trim() != "") {
    out.push(line);
  }
}
return { text: out.join("\n"), message: "Baris kosong dihapus." };''',
    'scripts/hapus-duplikat.ncs': r'''let lines = text.lines();
let out = [];
for (let line of lines) {
  if (!out.includes(line)) {
    out.push(line);
  }
}
return { text: out.join("\n"), message: "Baris duplikat dihapus." };''',
    'scripts/rapikan-spasi.ncs': r'''let lines = text.lines();
let out = [];
for (let line of lines) {
  let value = line.trim();
  while (value.includes("  ")) {
    value = value.replaceAll("  ", " ");
  }
  out.push(value);
}
return { text: out.join("\n"), message: "Spasi baris dirapikan." };''',
    'scripts/nomor-baris.ncs': r'''let lines = text.lines();
let out = [];
for (let i = 0; i < len(lines); i += 1) {
  out.push(str(i + 1) + ". " + lines[i]);
}
return { text: out.join("\n"), message: "Nomor baris ditambahkan." };''',
    'scripts/huruf-besar.ncs':
        r'''return { text: text.toUpperCase(), message: "Teks diubah ke huruf besar." };''',
    'scripts/huruf-kecil.ncs':
        r'''return { text: text.toLowerCase(), message: "Teks diubah ke huruf kecil." };''',
  },
  'ncode.perintah.api': <String, String>{
    'plugin.json': r'''{
  "id": "ncode.perintah.api",
  "name": "Alat API Ncode",
  "version": "1.0.0",
  "author": "Nusacode",
  "description": "Contoh perintah Ncode Script yang memakai API host: editor, ui, workspace baca-saja, dan clipboard.",
  "permissions": [
    "editor:write",
    "ui:notify",
    "workspace:read",
    "clipboard:write"
  ],
  "contributes": {
    "commands": [
      {
        "id": "urutkan-baris-api",
        "name": "Urutkan baris (API editor)",
        "description": "Urutkan baris lewat editor, kursor pindah ke akhir",
        "script": "scripts/urutkan-baris-api.ncs"
      },
      {
        "id": "balik-teks-konfirmasi",
        "name": "Balik urutan baris (konfirmasi)",
        "description": "Minta konfirmasi dulu sebelum membalik urutan baris",
        "script": "scripts/balik-teks-konfirmasi.ncs"
      },
      {
        "id": "salin-daftar-file",
        "name": "Salin daftar file proyek",
        "description": "Salin path relatif semua file proyek ke clipboard",
        "script": "scripts/salin-daftar-file.ncs"
      },
      {
        "id": "salin-readme",
        "name": "Salin isi README.md",
        "description": "Baca README.md di akar proyek lalu salin ke clipboard",
        "script": "scripts/salin-readme.ncs"
      }
    ]
  }
}''',
    'scripts/urutkan-baris-api.ncs': r'''let lines = editor.text.lines();
lines.sort();
editor.selectAll();
editor.replaceSelection(lines.join("\n"));
ui.notify("Baris diurutkan lewat API editor.");''',
    'scripts/balik-teks-konfirmasi.ncs':
        r'''if (ui.confirm("Balik urutan semua baris di dokumen ini?")) {
  let lines = editor.text.lines();
  lines.reverse();
  editor.selectAll();
  editor.replaceSelection(lines.join("\n"));
  ui.notify("Urutan baris dibalik.");
}''',
    'scripts/salin-daftar-file.ncs': r'''let files = workspace.listFiles();
clipboard.write(files.join("\n"));
if (len(files) == 0) {
  ui.notify("Proyek belum memiliki file.");
} else {
  ui.notify("Daftar " + str(len(files)) + " file disalin ke clipboard.");
}''',
    'scripts/salin-readme.ncs': r'''let isi = workspace.readText("README.md");
if (isi == null) {
  ui.notify("README.md di akar proyek tidak ditemukan atau tidak bisa dibaca.");
} else {
  clipboard.write(isi);
  ui.notify("Isi README.md disalin (" + str(len(isi)) + " karakter).");
}''',
  },
};

/// Plugin bawaan yang sudah divalidasi dengan parser plugin yang sama.
final List<DecodedPlugin> kBuiltinPlugins = List<DecodedPlugin>.unmodifiable(
  _kBuiltinPluginFiles.values.map(parsePluginFiles),
);

/// Mencari plugin bawaan berdasarkan [id].
DecodedPlugin? builtinPluginById(String id) {
  for (final plugin in kBuiltinPlugins) {
    if (plugin.definition.id == id) {
      return plugin;
    }
  }
  return null;
}

/// Apakah [id] merupakan ID plugin bawaan Ncode.
bool isBuiltinPluginId(String id) => builtinPluginById(id) != null;
