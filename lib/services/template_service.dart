import 'dart:io';

import 'workspace_service.dart';

class TemplateFile {
  const TemplateFile(this.path, this.content);

  final String path;
  final String content;
}

class ProjectTemplate {
  const ProjectTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.folderName,
    required this.icon,
    required this.files,
  });

  final String id;
  final String name;
  final String description;
  final String folderName;

  /// Nama ikon Material, dipetakan di UI supaya service tetap bebas Flutter.
  final String icon;
  final List<TemplateFile> files;
}

const List<ProjectTemplate> kProjectTemplates = <ProjectTemplate>[
  ProjectTemplate(
    id: 'html',
    name: 'HTML + CSS + JS',
    description: 'Halaman web dasar dengan file terpisah',
    folderName: 'web-baru',
    icon: 'language',
    files: <TemplateFile>[
      TemplateFile('index.html', r'''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Halaman Baru</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <main>
    <h1>Halo, dunia!</h1>
    <p>Edit file ini, lalu lihat hasilnya di live preview.</p>
    <button id="tombol">Klik saya</button>
    <p id="hasil"></p>
  </main>
  <script src="app.js"></script>
</body>
</html>
'''),
      TemplateFile('style.css', r'''* {
  box-sizing: border-box;
}

body {
  margin: 0;
  min-height: 100vh;
  display: grid;
  place-items: center;
  font-family: system-ui, sans-serif;
  background: #0f1117;
  color: #e5e7eb;
}

main {
  width: min(560px, 92vw);
  padding: 32px;
  border: 1px solid #2a2f3a;
  border-radius: 16px;
  background: #161a22;
}

h1 {
  margin-top: 0;
}

button {
  padding: 10px 16px;
  border: 0;
  border-radius: 8px;
  background: #6366f1;
  color: white;
  font-size: 15px;
  cursor: pointer;
}

button:hover {
  background: #4f46e5;
}

#hasil {
  color: #a5b4fc;
  font-weight: 600;
}
'''),
      TemplateFile(
          'app.js', r'''const tombol = document.getElementById('tombol');
const hasil = document.getElementById('hasil');

tombol.addEventListener('click', () => {
  hasil.textContent = 'Tombol diklik pada ' + new Date().toLocaleTimeString();
  console.log('Tombol diklik');
});
'''),
    ],
  ),
  ProjectTemplate(
    id: 'landing',
    name: 'Landing page',
    description: 'Satu halaman promosi yang responsif',
    folderName: 'landing-page',
    icon: 'rocket_launch',
    files: <TemplateFile>[
      TemplateFile('index.html', r'''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Nusacode</title>
  <style>
    :root {
      --bg: #070b14;
      --card: #101827;
      --text: #e8eefc;
      --muted: #9aa8c7;
      --accent: #6ee7b7;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: system-ui, sans-serif;
      background: radial-gradient(circle at top, #172554, var(--bg) 55%);
      color: var(--text);
    }
    header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 20px 6vw;
    }
    .brand { font-weight: 800; letter-spacing: 0.5px; }
    nav a { color: var(--muted); margin-left: 18px; text-decoration: none; }
    main {
      display: grid;
      place-items: center;
      text-align: center;
      min-height: 78vh;
      padding: 24px;
    }
    h1 {
      font-size: clamp(34px, 7vw, 64px);
      line-height: 1.05;
      max-width: 820px;
      margin: 0 0 18px;
    }
    p { color: var(--muted); max-width: 620px; font-size: 18px; }
    .cta {
      display: inline-block;
      margin-top: 26px;
      padding: 14px 22px;
      border-radius: 12px;
      background: var(--accent);
      color: #062018;
      font-weight: 800;
      text-decoration: none;
    }
    .grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
      gap: 16px;
      padding: 0 6vw 64px;
    }
    .card {
      background: var(--card);
      border: 1px solid #1f2a40;
      border-radius: 16px;
      padding: 22px;
      text-align: left;
    }
    .card h3 { margin: 0 0 8px; }
    .card p { margin: 0; font-size: 14px; }
  </style>
</head>
<body>
  <header>
    <div class="brand">NUSACODE</div>
    <nav><a href="#fitur">Fitur</a><a href="#unduh">Unduh</a></nav>
  </header>
  <main>
    <div>
      <h1>Ngoding di HP tanpa ribet.</h1>
      <p>Editor kode offline dengan autocomplete, Emmet, dan live preview.</p>
      <a class="cta" href="#unduh">Coba sekarang</a>
    </div>
  </main>
  <section class="grid" id="fitur">
    <div class="card"><h3>Offline</h3><p>Semua file tetap di perangkat.</p></div>
    <div class="card"><h3>Emmet</h3><p>Ketik ! untuk boilerplate HTML.</p></div>
    <div class="card"><h3>Preview</h3><p>Lihat hasil tanpa keluar aplikasi.</p></div>
  </section>
</body>
</html>
'''),
    ],
  ),
  ProjectTemplate(
    id: 'markdown',
    name: 'Dokumen Markdown',
    description: 'README dan panduan dengan preview',
    folderName: 'dokumen-baru',
    icon: 'article',
    files: <TemplateFile>[
      TemplateFile('README.md', r'''# Judul Proyek

Deskripsi singkat proyek.

## Cara menjalankan

1. Buka file yang ingin diedit.
2. Simpan dengan tombol simpan.
3. Buka live preview.

## Catatan

- Poin pertama
- Poin kedua
'''),
      TemplateFile('docs/panduan.md', r'''# Panduan

## Struktur

- `README.md` — ringkasan proyek
- `docs/` — dokumentasi tambahan

## Tips

Gunakan **Ncode** untuk mengedit, lalu lihat hasilnya di preview Markdown.
'''),
    ],
  ),
  ProjectTemplate(
    id: 'python',
    name: 'Skrip Python',
    description: 'Program Python sederhana dengan argparse',
    folderName: 'skrip-python',
    icon: 'terminal',
    files: <TemplateFile>[
      TemplateFile('main.py', r'''"""Skrip Python sederhana."""

import argparse


def main() -> None:
    parser = argparse.ArgumentParser(description="Contoh skrip Python")
    parser.add_argument("nama", nargs="?", default="dunia")
    args = parser.parse_args()
    print(f"Halo, {args.nama}!")


if __name__ == "__main__":
    main()
'''),
      TemplateFile('README.md', r'''# Skrip Python

```bash
python main.py "Nusacode"
```
'''),
    ],
  ),
  ProjectTemplate(
    id: 'node',
    name: 'Server HTTP Node.js',
    description: 'Server Node.js tanpa dependensi eksternal (siap offline)',
    folderName: 'server-node',
    icon: 'dns',
    files: <TemplateFile>[
      TemplateFile('package.json', r'''{
  "name": "server-node",
  "version": "1.0.0",
  "private": true,
  "type": "module",
  "scripts": {
    "start": "node server.js"
  }
}
'''),
      TemplateFile('server.js', r'''import http from "node:http";

const host = process.env.HOST || "127.0.0.1";
const port = Number(process.env.PORT) || 3000;

const server = http.createServer((req, res) => {
  const url = new URL(
    req.url || "/",
    `http://${req.headers.host || "localhost"}`,
  );
  const kirimJson = (status, data) => {
    res.writeHead(status, {
      "Content-Type": "application/json; charset=utf-8",
    });
    res.end(JSON.stringify(data));
  };

  if (url.pathname === "/") {
    kirimJson(200, { ok: true, pesan: "Halo dari Ncode" });
    return;
  }
  if (url.pathname.startsWith("/halo/")) {
    const nama = decodeURIComponent(url.pathname.slice("/halo/".length));
    kirimJson(200, { pesan: `Halo, ${nama}!` });
    return;
  }
  kirimJson(404, { error: "Tidak ditemukan" });
});

server.listen(port, host, () => {
  console.log(`Server jalan di http://${host}:${port}`);
});
'''),
      TemplateFile('README.md', r'''# Server HTTP Node.js

Template ini hanya memakai modul bawaan Node.js sehingga bisa langsung
dijalankan di Ncode tanpa `npm install`.

1. Buka **⋮ → Dev server**.
2. Pilih **Jenis server → Node.js tertanam**.
3. Isi **Entry Node** `server.js`, lalu tekan **Mulai server**.

Endpoint contoh:

- `/` → `{ "ok": true, "pesan": "Halo dari Ncode" }`
- `/halo/Nusacode` → `{ "pesan": "Halo, Nusacode!" }`

Server membaca `PORT` dan `HOST` dari environment yang diisi Ncode
(`127.0.0.1` untuk lokal atau `0.0.0.0` untuk jaringan lokal).
'''),
    ],
  ),
  ProjectTemplate(
    id: 'flutter',
    name: 'Aplikasi Flutter',
    description: 'Struktur awal aplikasi Flutter',
    folderName: 'flutter-baru',
    icon: 'phone_android',
    files: <TemplateFile>[
      TemplateFile('pubspec.yaml', r'''name: aplikasi_baru
description: Contoh aplikasi Flutter.
publish_to: "none"
version: 1.0.0+1

environment:
  sdk: ">=3.3.0 <4.0.0"

dependencies:
  flutter:
    sdk: flutter
'''),
      TemplateFile('lib/main.dart', r'''import 'package:flutter/material.dart';

void main() {
  runApp(const AplikasiBaru());
}

class AplikasiBaru extends StatelessWidget {
  const AplikasiBaru({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(title: const Text('Aplikasi Baru')),
        body: const Center(
          child: Text('Halo dari Flutter!'),
        ),
      ),
    );
  }
}
'''),
      TemplateFile('README.md', r'''# Aplikasi Flutter

Jalankan `flutter pub get` lalu `flutter run` dari komputer.
'''),
    ],
  ),
];

ProjectTemplate? templateById(String id) {
  for (final template in kProjectTemplates) {
    if (template.id == id) {
      return template;
    }
  }
  return null;
}

/// Membuat folder proyek dari template. Mengembalikan path folder baru.
Future<String> applyTemplate(
  WorkspaceService workspace,
  ProjectTemplate template,
) async {
  final root = workspace.rootDirectory;
  if (root == null) {
    throw StateError('Workspace belum siap');
  }

  final folderPath = await workspace.createFolder(
    workspace.rootPath,
    template.folderName,
  );
  final folder = Directory(folderPath);

  for (final file in template.files) {
    final target = File('${folder.path}/${file.path}');
    await target.parent.create(recursive: true);
    await target.writeAsString(file.content, flush: true);
  }

  await workspace.refresh();
  return folderPath;
}
