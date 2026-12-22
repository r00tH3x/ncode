import 'dart:convert';
import 'dart:io';

import 'workspace_service.dart';

class TemplateFile {
  const TemplateFile(this.path, this.content) : bytesBase64 = null;

  /// File biner (mis. database SQLite contoh) yang ditulis dari base64.
  const TemplateFile.bytes(this.path, this.bytesBase64) : content = '';

  final String path;
  final String content;
  final String? bytesBase64;
}

/// Pengaturan Dev Server bawaan untuk template yang butuh runtime Node.js.
///
/// Ncode memakai ini untuk membuat profil Dev Server otomatis setelah folder
/// template selesai dibuat, sehingga pengguna tinggal menekan "Mulai server".
class TemplateDevServer {
  const TemplateDevServer({required this.nodeEntry, this.port = 8080});

  /// Entry script Node.js relatif terhadap folder proyek template.
  final String nodeEntry;

  /// Port awal profil. Pengguna tetap bisa mengubahnya di layar Dev Server.
  final int port;
}

class ProjectTemplate {
  const ProjectTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.folderName,
    required this.icon,
    required this.files,
    this.devServer,
  });

  final String id;
  final String name;
  final String description;
  final String folderName;

  /// Nama ikon Material, dipetakan di UI supaya service tetap bebas Flutter.
  final String icon;
  final List<TemplateFile> files;

  /// Profil Dev Server yang disiapkan otomatis, mis. untuk template Node.js.
  final TemplateDevServer? devServer;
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
    id: 'crud',
    name: 'Web CRUD Node.js + SQLite',
    description: 'CRUD dinamis tanpa dependensi + contoh database SQLite',
    folderName: 'crud-catatan',
    icon: 'storage',
    devServer: TemplateDevServer(nodeEntry: 'server.js'),
    files: <TemplateFile>[
      TemplateFile('package.json', r'''{
  "name": "catatan-ncode",
  "version": "1.0.0",
  "private": true,
  "type": "module",
  "description": "Contoh CRUD Node.js tanpa dependensi untuk Ncode",
  "scripts": {
    "start": "node server.js"
  }
}
'''),
      TemplateFile('server.js', r'''import { createServer } from "node:http";
import { createReadStream } from "node:fs";
import { mkdir, readFile, rename, stat, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const rootDir = path.dirname(fileURLToPath(import.meta.url));
const publicDir = path.join(rootDir, "public");
const dataFile = path.join(rootDir, "data", "catatan.json");

const host = process.env.HOST || "127.0.0.1";
const port = Number(process.env.PORT) || 8080;

const batasBody = 64 * 1024;
const batasJudul = 120;

const tipeMime = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".ico": "image/x-icon",
  ".txt": "text/plain; charset=utf-8",
  ".webmanifest": "application/manifest+json",
};

let daftar = [];
let antreanSimpan = Promise.resolve();

function kirimJson(res, status, data) {
  const teks = JSON.stringify(data);
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(teks),
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
  });
  res.end(teks);
}

function kirimError(res, status, pesan) {
  kirimJson(res, status, { error: pesan });
}

function contohAwal() {
  return [
    {
      id: 1,
      judul: "Coba template CRUD Ncode",
      selesai: false,
      dibuat_pada: "2026-01-01T08:00:00.000Z",
    },
    {
      id: 2,
      judul: "Jalankan Dev Server Node.js",
      selesai: true,
      dibuat_pada: "2026-01-01T08:05:00.000Z",
    },
    {
      id: 3,
      judul: "Buka database ini di SQLite Studio",
      selesai: false,
      dibuat_pada: "2026-01-01T08:10:00.000Z",
    },
  ];
}

function rapikanItem(item, idCadangan) {
  const id = Number.isInteger(item?.id) ? item.id : idCadangan;
  return {
    id,
    judul: String(item?.judul ?? "").trim().slice(0, batasJudul),
    selesai: Boolean(item?.selesai),
    dibuat_pada: String(item?.dibuat_pada ?? new Date().toISOString()),
    ...(item?.diubah_pada
      ? { diubah_pada: String(item.diubah_pada) }
      : {}),
  };
}

function idBerikutnya() {
  return daftar.reduce((maks, item) => Math.max(maks, item.id), 0) + 1;
}

function normalisasiJudul(nilai) {
  return String(nilai ?? "").trim().slice(0, batasJudul);
}

function simpanData() {
  antreanSimpan = antreanSimpan.then(async () => {
    await mkdir(path.dirname(dataFile), { recursive: true });
    const sementara = `${dataFile}.tmp`;
    const isi = `${JSON.stringify(daftar, null, 2)}\n`;
    await writeFile(sementara, isi, "utf8");
    await rename(sementara, dataFile);
  });
  return antreanSimpan;
}

async function muatData() {
  let teks;
  try {
    teks = await readFile(dataFile, "utf8");
  } catch (error) {
    if (error.code !== "ENOENT") {
      throw error;
    }
    daftar = contohAwal();
    await simpanData();
    console.log("data/catatan.json belum ada; contoh data dibuat.");
    return;
  }

  try {
    const hasil = JSON.parse(teks);
    if (!Array.isArray(hasil)) {
      throw new Error("isi data harus berupa array");
    }
    daftar = hasil.map((item, index) => rapikanItem(item, index + 1));
  } catch (error) {
    const cadangan = `${dataFile}.rusak-${Date.now()}`;
    await rename(dataFile, cadangan).catch(() => {});
    daftar = contohAwal();
    await simpanData();
    console.error(`Data tidak valid (${error.message}); cadangan: ${cadangan}`);
  }
}

async function bacaBody(req) {
  let total = 0;
  const potongan = [];
  for await (const bagian of req) {
    total += bagian.length;
    if (total > batasBody) {
      const error = new Error("Body permintaan terlalu besar");
      error.status = 413;
      throw error;
    }
    potongan.push(bagian);
  }
  if (total === 0) {
    return {};
  }
  try {
    return JSON.parse(Buffer.concat(potongan).toString("utf8"));
  } catch {
    const error = new Error("JSON tidak valid");
    error.status = 400;
    throw error;
  }
}

async function tanganiApi(req, res, url) {
  const bagian = url.pathname.split("/").filter(Boolean);

  if (bagian[1] === "info") {
    kirimJson(res, 200, {
      data: {
        aplikasi: "Catatan Ncode",
        runtime: `Node.js ${process.version}`,
        penyimpanan: "data/catatan.json",
        database: "database/catatan.db",
        nodeSqlite: false,
        catatan: daftar.length,
      },
    });
    return;
  }

  if (bagian[1] !== "catatan") {
    kirimError(res, 404, "Endpoint tidak ditemukan");
    return;
  }

  if (bagian.length === 2) {
    if (req.method === "GET") {
      kirimJson(res, 200, { data: daftar });
      return;
    }
    if (req.method === "POST") {
      const body = await bacaBody(req);
      const judul = normalisasiJudul(body.judul);
      if (!judul) {
        kirimError(res, 400, "Judul catatan wajib diisi");
        return;
      }
      const item = {
        id: idBerikutnya(),
        judul,
        selesai: false,
        dibuat_pada: new Date().toISOString(),
      };
      daftar.push(item);
      await simpanData();
      kirimJson(res, 201, { data: item });
      return;
    }
    kirimError(res, 405, "Metode tidak didukung");
    return;
  }

  if (bagian.length === 3) {
    const id = Number(bagian[2]);
    if (!Number.isInteger(id)) {
      kirimError(res, 400, "ID catatan tidak valid");
      return;
    }
    const index = daftar.findIndex((item) => item.id === id);
    if (index < 0) {
      kirimError(res, 404, "Catatan tidak ditemukan");
      return;
    }
    const item = daftar[index];

    if (req.method === "GET") {
      kirimJson(res, 200, { data: item });
      return;
    }

    if (req.method === "PATCH" || req.method === "PUT") {
      const body = await bacaBody(req);
      if (body.judul !== undefined) {
        const judul = normalisasiJudul(body.judul);
        if (!judul) {
          kirimError(res, 400, "Judul catatan wajib diisi");
          return;
        }
        item.judul = judul;
      }
      if (body.selesai !== undefined) {
        item.selesai = Boolean(body.selesai);
      }
      item.diubah_pada = new Date().toISOString();
      await simpanData();
      kirimJson(res, 200, { data: item });
      return;
    }

    if (req.method === "DELETE") {
      daftar.splice(index, 1);
      await simpanData();
      kirimJson(res, 200, { ok: true, id });
      return;
    }

    kirimError(res, 405, "Metode tidak didukung");
    return;
  }

  kirimError(res, 404, "Endpoint tidak ditemukan");
}

async function tanganiStatis(req, res, url) {
  if (req.method !== "GET" && req.method !== "HEAD") {
    kirimError(res, 405, "Metode tidak didukung");
    return;
  }

  let pathname;
  try {
    pathname = decodeURIComponent(url.pathname);
  } catch {
    kirimError(res, 400, "Alamat tidak valid");
    return;
  }

  if (pathname.endsWith("/")) {
    pathname += "index.html";
  }

  let filePath = path.resolve(publicDir, `.${pathname}`);
  if (filePath !== publicDir && !filePath.startsWith(publicDir + path.sep)) {
    kirimError(res, 404, "File tidak ditemukan");
    return;
  }

  try {
    let info = await stat(filePath);
    if (info.isDirectory()) {
      filePath = path.join(filePath, "index.html");
      info = await stat(filePath);
    }
    const ext = path.extname(filePath).toLowerCase();
    res.writeHead(200, {
      "Content-Type": tipeMime[ext] || "application/octet-stream",
      "Content-Length": info.size,
      "Cache-Control": ext === ".html" ? "no-store" : "no-cache",
      "X-Content-Type-Options": "nosniff",
    });
    if (req.method === "HEAD") {
      res.end();
      return;
    }
    createReadStream(filePath).pipe(res);
  } catch (error) {
    if (error.code === "ENOENT" || error.code === "ENOTDIR") {
      kirimError(res, 404, "File tidak ditemukan");
      return;
    }
    throw error;
  }
}

const server = createServer(async (req, res) => {
  const mulai = Date.now();
  res.on("finish", () => {
    console.log(
      `${req.method} ${req.url} -> ${res.statusCode} (${Date.now() - mulai} ms)`,
    );
  });

  try {
    const url = new URL(
      req.url || "/",
      `http://${req.headers.host || "localhost"}`,
    );
    if (url.pathname === "/api" || url.pathname.startsWith("/api/")) {
      await tanganiApi(req, res, url);
    } else {
      await tanganiStatis(req, res, url);
    }
  } catch (error) {
    if (!error.status) {
      console.error("Permintaan gagal:", error);
    }
    if (!res.headersSent) {
      kirimError(res, error.status || 500, error.message || "Kesalahan server");
    } else {
      res.destroy();
    }
  }
});

async function main() {
  await muatData();
  server.listen(port, host, () => {
    console.log(`Catatan Ncode jalan di http://${host}:${port}`);
    console.log(`Data: ${dataFile}`);
    console.log(
      "Database SQLite contoh: database/catatan.db (buka lewat SQLite Studio)",
    );
  });
}

function berhenti() {
  console.log("Menghentikan server...");
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 3000).unref();
}

process.on("SIGINT", berhenti);
process.on("SIGTERM", berhenti);

main().catch((error) => {
  console.error("Gagal menjalankan server:", error);
  process.exit(1);
});
'''),
      TemplateFile('public/index.html', r'''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <meta name="theme-color" content="#0b1120">
  <title>Catatan Ncode</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <div class="latar" aria-hidden="true"></div>

  <main class="wadah">
    <header class="kepala">
      <div class="merek">
        <span class="logo" aria-hidden="true">N</span>
        <div>
          <h1>Catatan Ncode</h1>
          <p>Contoh CRUD dinamis · Node.js + SQLite</p>
        </div>
      </div>
      <div class="status" id="status-runtime" title="Status server">
        <span class="titik" aria-hidden="true"></span>
        <span id="teks-runtime">Menghubungkan…</span>
      </div>
    </header>

    <section class="kartu formulir" aria-labelledby="judul-form">
      <h2 id="judul-form" class="sr-only">Tambah catatan</h2>
      <form id="form-tambah" autocomplete="off">
        <label class="sr-only" for="input-judul">Judul catatan</label>
        <input
          id="input-judul"
          name="judul"
          type="text"
          maxlength="120"
          placeholder="Tulis catatan baru…"
          required
        >
        <button type="submit" id="tombol-tambah">Tambah</button>
      </form>

      <div class="alat">
        <div class="filter" role="group" aria-label="Filter catatan">
          <button type="button" class="aktif" data-filter="semua">
            Semua <span id="jumlah-semua">0</span>
          </button>
          <button type="button" data-filter="aktif">
            Aktif <span id="jumlah-aktif">0</span>
          </button>
          <button type="button" data-filter="selesai">
            Selesai <span id="jumlah-selesai">0</span>
          </button>
        </div>
        <p id="pesan" class="pesan" role="status" aria-live="polite"></p>
      </div>
    </section>

    <section class="kartu daftar-kartu" aria-label="Daftar catatan">
      <ul id="daftar" class="daftar"></ul>
      <div id="kosong" class="kosong" hidden>
        <span aria-hidden="true">✓</span>
        <p>Belum ada catatan di filter ini.</p>
      </div>
    </section>

    <section class="info" aria-label="Informasi server">
      <div>
        <span class="label">Runtime</span>
        <strong id="info-runtime">—</strong>
      </div>
      <div>
        <span class="label">Penyimpanan</span>
        <strong id="info-penyimpanan">—</strong>
      </div>
      <div>
        <span class="label">Database SQLite</span>
        <strong id="info-sqlite">—</strong>
      </div>
    </section>

    <footer>
      <p>
        Data CRUD disimpan di <code>data/catatan.json</code>. File
        <code>database/catatan.db</code> bisa dibuka lewat
        <strong>SQLite Studio</strong> di Ncode.
      </p>
      <p class="kecil">
        Node.js 18 bawaan Ncode belum menyediakan <code>node:sqlite</code>,
        jadi contoh ini memakai JSON tanpa dependensi. Database SQLite tetap
        disertakan sebagai contoh skema dan data.
      </p>
    </footer>
  </main>

  <template id="baris-template">
    <li class="item">
      <button class="centang" type="button" aria-label="Tandai selesai">
        <span aria-hidden="true">✓</span>
      </button>
      <div class="isi">
        <span class="judul"></span>
        <span class="waktu"></span>
      </div>
      <div class="aksi">
        <button class="ubah" type="button" aria-label="Ubah judul">Ubah</button>
        <button class="hapus" type="button" aria-label="Hapus catatan">Hapus</button>
      </div>
    </li>
  </template>

  <script src="app.js" type="module"></script>
</body>
</html>
'''),
      TemplateFile('public/style.css', r''':root {
  color-scheme: dark;
  --latar: #070b16;
  --kartu: rgba(17, 24, 39, 0.78);
  --garis: rgba(148, 163, 184, 0.18);
  --teks: #e2e8f0;
  --redup: #94a3b8;
  --aksen: #5eead4;
  --aksen-kuat: #2dd4bf;
  --indigo: #818cf8;
  --bahaya: #fb7185;
  --radius: 18px;
  --bayang: 0 24px 60px rgba(2, 6, 23, 0.55);
}

* {
  box-sizing: border-box;
}

html,
body {
  margin: 0;
  min-height: 100%;
}

body {
  background: var(--latar);
  color: var(--teks);
  font-family: ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto,
    "Helvetica Neue", Arial, sans-serif;
  line-height: 1.5;
  -webkit-font-smoothing: antialiased;
}

.latar {
  position: fixed;
  inset: 0;
  z-index: -1;
  background:
    radial-gradient(720px 420px at 12% -8%, rgba(45, 212, 191, 0.2), transparent 60%),
    radial-gradient(640px 420px at 96% 4%, rgba(129, 140, 248, 0.2), transparent 58%),
    radial-gradient(700px 520px at 50% 110%, rgba(14, 165, 233, 0.12), transparent 60%);
}

.wadah {
  width: min(880px, 100%);
  margin: 0 auto;
  padding: 28px 18px 44px;
}

.kepala {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
  margin-bottom: 22px;
}

.merek {
  display: flex;
  align-items: center;
  gap: 14px;
}

.logo {
  display: grid;
  place-items: center;
  width: 46px;
  height: 46px;
  border-radius: 14px;
  background: linear-gradient(135deg, var(--aksen), var(--indigo));
  color: #06121a;
  font-weight: 800;
  font-size: 22px;
  box-shadow: 0 12px 30px rgba(45, 212, 191, 0.28);
}

h1 {
  margin: 0;
  font-size: clamp(1.3rem, 4vw, 1.6rem);
  letter-spacing: -0.02em;
}

.merek p {
  margin: 2px 0 0;
  color: var(--redup);
  font-size: 0.86rem;
}

.status {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 7px 12px;
  border: 1px solid var(--garis);
  border-radius: 999px;
  background: rgba(15, 23, 42, 0.6);
  color: var(--redup);
  font-size: 0.78rem;
  white-space: nowrap;
}

.titik {
  width: 8px;
  height: 8px;
  border-radius: 50%;
  background: #fbbf24;
  box-shadow: 0 0 0 4px rgba(251, 191, 36, 0.15);
}

.status.siap .titik {
  background: var(--aksen);
  box-shadow: 0 0 0 4px rgba(94, 234, 212, 0.15);
}

.status.gagal .titik {
  background: var(--bahaya);
  box-shadow: 0 0 0 4px rgba(251, 113, 133, 0.15);
}

.kartu {
  border: 1px solid var(--garis);
  border-radius: var(--radius);
  background: var(--kartu);
  box-shadow: var(--bayang);
  backdrop-filter: blur(14px);
}

.formulir {
  padding: 16px;
  margin-bottom: 16px;
}

#form-tambah {
  display: flex;
  gap: 10px;
}

#input-judul {
  flex: 1;
  min-width: 0;
  padding: 13px 15px;
  border: 1px solid var(--garis);
  border-radius: 12px;
  background: rgba(2, 6, 23, 0.55);
  color: var(--teks);
  font: inherit;
  outline: none;
  transition: border-color 0.16s ease, box-shadow 0.16s ease;
}

#input-judul::placeholder {
  color: #64748b;
}

#input-judul:focus {
  border-color: var(--aksen-kuat);
  box-shadow: 0 0 0 3px rgba(45, 212, 191, 0.16);
}

button {
  font: inherit;
  cursor: pointer;
}

#tombol-tambah {
  padding: 0 20px;
  border: 0;
  border-radius: 12px;
  background: linear-gradient(135deg, var(--aksen), var(--aksen-kuat));
  color: #04231f;
  font-weight: 700;
  transition: transform 0.12s ease, filter 0.16s ease;
}

#tombol-tambah:hover {
  filter: brightness(1.06);
}

#tombol-tambah:active {
  transform: translateY(1px);
}

#tombol-tambah:disabled {
  opacity: 0.55;
  cursor: progress;
}

.alat {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  margin-top: 14px;
}

.filter {
  display: inline-flex;
  gap: 4px;
  padding: 4px;
  border: 1px solid var(--garis);
  border-radius: 12px;
  background: rgba(2, 6, 23, 0.4);
}

.filter button {
  border: 0;
  border-radius: 9px;
  padding: 7px 11px;
  background: transparent;
  color: var(--redup);
  font-size: 0.82rem;
  font-weight: 600;
}

.filter button span {
  opacity: 0.7;
  font-variant-numeric: tabular-nums;
}

.filter button.aktif {
  background: rgba(94, 234, 212, 0.14);
  color: var(--aksen);
}

.pesan {
  margin: 0;
  min-height: 1.2em;
  color: var(--redup);
  font-size: 0.8rem;
}

.pesan.gagal {
  color: var(--bahaya);
}

.daftar-kartu {
  padding: 8px;
}

.daftar {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 6px;
}

.item {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 12px;
  border: 1px solid transparent;
  border-radius: 13px;
  transition: background 0.16s ease, border-color 0.16s ease;
}

.item:hover {
  background: rgba(148, 163, 184, 0.06);
  border-color: var(--garis);
}

.centang {
  flex: 0 0 auto;
  display: grid;
  place-items: center;
  width: 30px;
  height: 30px;
  border: 1.5px solid rgba(148, 163, 184, 0.45);
  border-radius: 50%;
  background: transparent;
  color: transparent;
  font-size: 0.86rem;
  font-weight: 800;
  transition: all 0.16s ease;
}

.centang:hover {
  border-color: var(--aksen);
  color: rgba(94, 234, 212, 0.6);
}

.item.selesai .centang {
  border-color: transparent;
  background: var(--aksen-kuat);
  color: #04231f;
}

.isi {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 2px;
}

.judul {
  overflow-wrap: anywhere;
}

.item.selesai .judul {
  color: var(--redup);
  text-decoration: line-through;
  text-decoration-color: rgba(148, 163, 184, 0.6);
}

.waktu {
  color: #64748b;
  font-size: 0.72rem;
}

.ubah-judul {
  width: 100%;
  padding: 7px 9px;
  border: 1px solid var(--aksen-kuat);
  border-radius: 8px;
  background: rgba(2, 6, 23, 0.7);
  color: var(--teks);
  font: inherit;
  outline: none;
  box-shadow: 0 0 0 3px rgba(45, 212, 191, 0.12);
}

.aksi {
  display: flex;
  gap: 4px;
  flex: 0 0 auto;
}

.aksi button {
  border: 0;
  border-radius: 8px;
  padding: 6px 8px;
  background: transparent;
  color: #64748b;
  font-size: 0.74rem;
  font-weight: 600;
}

.aksi button:hover {
  background: rgba(148, 163, 184, 0.1);
  color: var(--teks);
}

.aksi .hapus:hover {
  background: rgba(251, 113, 133, 0.12);
  color: var(--bahaya);
}

.kosong {
  padding: 36px 16px;
  text-align: center;
  color: var(--redup);
}

.kosong span {
  display: inline-grid;
  place-items: center;
  width: 44px;
  height: 44px;
  margin-bottom: 8px;
  border: 1px dashed var(--garis);
  border-radius: 50%;
  color: var(--aksen);
  font-size: 1.2rem;
}

.kosong p {
  margin: 0;
  font-size: 0.88rem;
}

.info {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(170px, 1fr));
  gap: 10px;
  margin-top: 16px;
}

.info > div {
  padding: 12px 14px;
  border: 1px solid var(--garis);
  border-radius: 13px;
  background: rgba(15, 23, 42, 0.45);
}

.label {
  display: block;
  margin-bottom: 2px;
  color: #64748b;
  font-size: 0.68rem;
  text-transform: uppercase;
  letter-spacing: 0.08em;
}

.info strong {
  font-size: 0.82rem;
  font-weight: 600;
  overflow-wrap: anywhere;
}

footer {
  margin-top: 22px;
  color: var(--redup);
  font-size: 0.8rem;
}

footer p {
  margin: 0 0 8px;
}

footer .kecil {
  color: #64748b;
  font-size: 0.74rem;
}

code {
  padding: 1px 5px;
  border: 1px solid var(--garis);
  border-radius: 5px;
  background: rgba(2, 6, 23, 0.5);
  color: #cbd5e1;
  font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
  font-size: 0.9em;
}

.sr-only {
  position: absolute;
  width: 1px;
  height: 1px;
  padding: 0;
  margin: -1px;
  overflow: hidden;
  clip: rect(0, 0, 0, 0);
  white-space: nowrap;
  border: 0;
}

button:focus-visible,
input:focus-visible {
  outline: 2px solid var(--aksen);
  outline-offset: 2px;
}

@media (max-width: 560px) {
  .wadah {
    padding: 20px 12px 36px;
  }

  .status {
    width: 100%;
    justify-content: center;
  }

  #form-tambah {
    flex-direction: column;
  }

  #tombol-tambah {
    padding: 12px 20px;
  }

  .aksi button {
    padding: 8px 6px;
  }
}

@media (prefers-reduced-motion: reduce) {
  * {
    transition: none !important;
  }
}
'''),
      TemplateFile('public/app.js', r'''const API = "/api/catatan";

const state = {
  daftar: [],
  filter: "semua",
  sibuk: false,
};

const els = {
  form: document.getElementById("form-tambah"),
  input: document.getElementById("input-judul"),
  tombolTambah: document.getElementById("tombol-tambah"),
  daftar: document.getElementById("daftar"),
  kosong: document.getElementById("kosong"),
  pesan: document.getElementById("pesan"),
  status: document.getElementById("status-runtime"),
  teksStatus: document.getElementById("teks-runtime"),
  infoRuntime: document.getElementById("info-runtime"),
  infoPenyimpanan: document.getElementById("info-penyimpanan"),
  infoSqlite: document.getElementById("info-sqlite"),
  jumlahSemua: document.getElementById("jumlah-semua"),
  jumlahAktif: document.getElementById("jumlah-aktif"),
  jumlahSelesai: document.getElementById("jumlah-selesai"),
  templatBaris: document.getElementById("baris-template"),
};

let timerPesan = null;

function aturStatus(jenis, teks) {
  els.status.classList.remove("siap", "gagal");
  if (jenis) {
    els.status.classList.add(jenis);
  }
  els.teksStatus.textContent = teks;
}

function tampilPesan(teks, gagal = false) {
  els.pesan.textContent = teks;
  els.pesan.classList.toggle("gagal", gagal);
  if (timerPesan) {
    clearTimeout(timerPesan);
  }
  if (teks) {
    timerPesan = setTimeout(() => {
      els.pesan.textContent = "";
      els.pesan.classList.remove("gagal");
    }, 4000);
  }
}

async function minta(url, opsi = {}) {
  const headers = { Accept: "application/json", ...(opsi.headers || {}) };
  if (opsi.body !== undefined) {
    headers["Content-Type"] = "application/json";
  }
  const res = await fetch(url, { cache: "no-store", ...opsi, headers });
  let data = null;
  try {
    data = await res.json();
  } catch {
    // Respons tanpa JSON (mis. 500 dari proses lain).
  }
  if (!res.ok) {
    throw new Error(data?.error || `Permintaan gagal (HTTP ${res.status})`);
  }
  return data;
}

function formatTanggal(iso) {
  const tanggal = new Date(iso);
  if (Number.isNaN(tanggal.getTime())) {
    return "";
  }
  try {
    return new Intl.DateTimeFormat("id-ID", {
      dateStyle: "medium",
      timeStyle: "short",
    }).format(tanggal);
  } catch {
    return tanggal.toLocaleString();
  }
}

function tersaring() {
  if (state.filter === "aktif") {
    return state.daftar.filter((item) => !item.selesai);
  }
  if (state.filter === "selesai") {
    return state.daftar.filter((item) => item.selesai);
  }
  return state.daftar;
}

function render() {
  const daftar = tersaring();
  els.daftar.replaceChildren();
  for (const item of daftar) {
    els.daftar.append(buatBaris(item));
  }
  els.kosong.hidden = daftar.length > 0;

  const selesai = state.daftar.filter((item) => item.selesai).length;
  els.jumlahSemua.textContent = String(state.daftar.length);
  els.jumlahAktif.textContent = String(state.daftar.length - selesai);
  els.jumlahSelesai.textContent = String(selesai);

  for (const tombol of document.querySelectorAll("[data-filter]")) {
    tombol.classList.toggle("aktif", tombol.dataset.filter === state.filter);
  }
}

function buatBaris(item) {
  const baris = els.templatBaris.content.firstElementChild.cloneNode(true);
  baris.dataset.id = String(item.id);
  baris.classList.toggle("selesai", item.selesai);

  const judul = baris.querySelector(".judul");
  judul.textContent = item.judul;

  const waktu = baris.querySelector(".waktu");
  const dibuat = formatTanggal(item.dibuat_pada);
  const diubah = item.diubah_pada ? formatTanggal(item.diubah_pada) : "";
  waktu.textContent = diubah ? `Diubah ${diubah}` : `Dibuat ${dibuat}`;

  const centang = baris.querySelector(".centang");
  centang.setAttribute(
    "aria-label",
    item.selesai ? "Tandai belum selesai" : "Tandai selesai",
  );
  centang.addEventListener("click", () => {
    ubah(item.id, { selesai: !item.selesai });
  });

  baris.querySelector(".ubah").addEventListener("click", () => {
    mulaiUbah(baris, item);
  });

  baris.querySelector(".hapus").addEventListener("click", () => {
    hapus(item);
  });

  return baris;
}

function mulaiUbah(baris, item) {
  if (baris.querySelector(".ubah-judul")) {
    return;
  }
  const judul = baris.querySelector(".judul");
  const input = document.createElement("input");
  input.className = "ubah-judul";
  input.type = "text";
  input.maxLength = 120;
  input.value = item.judul;
  input.setAttribute("aria-label", "Judul catatan");
  judul.replaceWith(input);
  input.focus();
  input.select();

  let selesai = false;
  const tutup = async (simpan) => {
    if (selesai) {
      return;
    }
    selesai = true;
    const nilai = input.value.trim();
    if (!simpan || !nilai || nilai === item.judul) {
      render();
      return;
    }
    const berhasil = await ubah(item.id, { judul: nilai });
    if (!berhasil) {
      render();
    }
  };

  input.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      tutup(true);
    } else if (event.key === "Escape") {
      event.preventDefault();
      tutup(false);
    }
  });
  input.addEventListener("blur", () => tutup(true));
}

async function tambah(judul) {
  if (state.sibuk) {
    return;
  }
  state.sibuk = true;
  els.tombolTambah.disabled = true;
  try {
    const hasil = await minta(API, {
      method: "POST",
      body: JSON.stringify({ judul }),
    });
    state.daftar.push(hasil.data);
    els.input.value = "";
    if (state.filter === "selesai") {
      state.filter = "semua";
    }
    render();
    tampilPesan("Catatan ditambahkan.");
  } catch (error) {
    tampilPesan(error.message, true);
  } finally {
    state.sibuk = false;
    els.tombolTambah.disabled = false;
    els.input.focus();
  }
}

async function ubah(id, perubahan) {
  if (state.sibuk) {
    return false;
  }
  state.sibuk = true;
  try {
    const hasil = await minta(`${API}/${id}`, {
      method: "PATCH",
      body: JSON.stringify(perubahan),
    });
    const index = state.daftar.findIndex((item) => item.id === id);
    if (index >= 0) {
      state.daftar[index] = hasil.data;
    }
    render();
    tampilPesan("Perubahan disimpan.");
    return true;
  } catch (error) {
    tampilPesan(error.message, true);
    return false;
  } finally {
    state.sibuk = false;
  }
}

async function hapus(item) {
  if (state.sibuk) {
    return;
  }
  const setuju = confirm(`Hapus catatan "${item.judul}"?`);
  if (!setuju) {
    return;
  }
  state.sibuk = true;
  try {
    await minta(`${API}/${item.id}`, { method: "DELETE" });
    state.daftar = state.daftar.filter((catatan) => catatan.id !== item.id);
    render();
    tampilPesan("Catatan dihapus.");
  } catch (error) {
    tampilPesan(error.message, true);
  } finally {
    state.sibuk = false;
  }
}

async function muatInfo() {
  try {
    const hasil = await minta("/api/info");
    const info = hasil.data;
    els.infoRuntime.textContent = info.runtime;
    els.infoPenyimpanan.textContent = info.penyimpanan;
    els.infoSqlite.textContent = `${info.database} (contoh)`;
    aturStatus("siap", "Server siap");
  } catch (error) {
    aturStatus("gagal", "Server tidak merespons");
    tampilPesan(error.message, true);
  }
}

async function muatCatatan() {
  try {
    const hasil = await minta(API);
    state.daftar = Array.isArray(hasil.data) ? hasil.data : [];
    render();
    aturStatus("siap", "Server siap");
  } catch (error) {
    aturStatus("gagal", "Server tidak merespons");
    tampilPesan(error.message, true);
    render();
  }
}

els.form.addEventListener("submit", (event) => {
  event.preventDefault();
  const judul = els.input.value.trim();
  if (!judul) {
    tampilPesan("Judul catatan wajib diisi.", true);
    els.input.focus();
    return;
  }
  tambah(judul);
});

for (const tombol of document.querySelectorAll("[data-filter]")) {
  tombol.addEventListener("click", () => {
    state.filter = tombol.dataset.filter || "semua";
    render();
  });
}

muatInfo();
muatCatatan();
'''),
      TemplateFile('data/catatan.json', r'''[
  {
    "id": 1,
    "judul": "Coba template CRUD Ncode",
    "selesai": false,
    "dibuat_pada": "2026-01-01T08:00:00.000Z"
  },
  {
    "id": 2,
    "judul": "Jalankan Dev Server Node.js",
    "selesai": true,
    "dibuat_pada": "2026-01-01T08:05:00.000Z"
  },
  {
    "id": 3,
    "judul": "Buka database ini di SQLite Studio",
    "selesai": false,
    "dibuat_pada": "2026-01-01T08:10:00.000Z"
  }
]
'''),
      TemplateFile('README.md', r'''# Catatan Ncode — CRUD Node.js + SQLite

Contoh proyek siap jalan untuk menguji **Dynamic Dev Server** Ncode dan
**SQLite Studio**. Semua kode memakai modul bawaan Node.js, jadi **tidak perlu
`npm install`** dan tetap bisa dipakai offline.

## Struktur

```
catatan-ncode/
├── server.js              # Server HTTP + REST API (modul bawaan Node.js)
├── package.json
├── public/
│   ├── index.html         # UI CRUD
│   ├── style.css
│   └── app.js
├── data/
│   └── catatan.json       # Penyimpanan data CRUD
└── database/
    ├── catatan.db         # Database SQLite contoh (buka di SQLite Studio)
    └── schema.sql         # Skema + data contoh
```

## Menjalankan di Ncode

Profil Dev Server otomatis dibuat saat template dipakai. Kalau belum aktif:

1. Buka **⋮ → Dev server**.
2. Pilih profil **Web CRUD Node.js + SQLite**.
3. Pastikan **Jenis server → Node.js tertanam**, **Folder kerja** adalah nama
   folder proyek ini, dan **Entry Node** `server.js`.
4. Tekan **Mulai server**, lalu **Buka di browser**.

Server membaca `HOST` dan `PORT` dari Ncode. Secara bawaan hanya
`127.0.0.1` (perangkat sendiri). Untuk membuka dari HP/laptop lain di jaringan
lokal, ubah bind ke **LAN** di profil Dev Server dan konfirmasi peringatan yang
muncul.

## REST API

| Metode | Path | Keterangan |
| --- | --- | --- |
| `GET` | `/api/info` | Info runtime dan penyimpanan |
| `GET` | `/api/catatan` | Daftar catatan |
| `POST` | `/api/catatan` | Tambah: `{ "judul": "..." }` |
| `GET` | `/api/catatan/:id` | Satu catatan |
| `PATCH` | `/api/catatan/:id` | Ubah `judul` / `selesai` |
| `DELETE` | `/api/catatan/:id` | Hapus catatan |

Contoh dengan `curl` dari komputer yang sama (port sesuai Dev Server):

```bash
curl http://127.0.0.1:8080/api/catatan
curl -X POST http://127.0.0.1:8080/api/catatan \
  -H 'Content-Type: application/json' \
  -d '{"judul":"Catatan dari curl"}'
```

## Menguji SQLite Studio

1. Buka **Pengaturan → SQLite Studio**.
2. Pilih file `database/catatan.db` di folder proyek ini.
3. Jalankan query, misalnya:

```sql
SELECT * FROM catatan;
INSERT INTO catatan (judul, selesai) VALUES ('Dari SQLite Studio', 0);
```

Database contoh sudah berisi tabel `catatan` dengan tiga baris. Skema lengkap
ada di `database/schema.sql`.

## Kenapa CRUD memakai JSON, bukan SQLite?

Node.js 18.20.4 bawaan Ncode **belum memiliki modul `node:sqlite`** dan tidak
bisa memasang native addon (`better-sqlite3`, `sqlite3`) tanpa `npm install` di
perangkat. Supaya contoh langsung jalan, CRUD memakai file JSON. Database
SQLite tetap disertakan untuk latihan SQL dan untuk menguji SQLite Studio.

Kalau ingin data JSON kembali ke contoh awal, hentikan server lalu **hapus**
`data/catatan.json` lewat file explorer Ncode. Saat server dijalankan lagi,
file itu dibuat ulang berisi tiga catatan contoh. Mengubah isi file secara
manual juga bisa, asalkan formatnya tetap array JSON yang valid.
'''),
      TemplateFile.bytes('database/catatan.db',
          r'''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'''),
      TemplateFile('database/schema.sql',
          r'''-- Skema contoh database SQLite untuk SQLite Studio Ncode.
-- File database siap pakai: database/catatan.db

CREATE TABLE IF NOT EXISTS catatan (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  judul TEXT NOT NULL,
  selesai INTEGER NOT NULL DEFAULT 0,
  dibuat_pada TEXT NOT NULL DEFAULT (datetime('now'))
);

INSERT INTO catatan (judul, selesai, dibuat_pada) VALUES
  ('Coba template CRUD Ncode', 0, '2026-01-01 08:00:00'),
  ('Jalankan Dev Server Node.js', 1, '2026-01-01 08:05:00'),
  ('Buka database ini di SQLite Studio', 0, '2026-01-01 08:10:00');

-- Query latihan:
-- SELECT * FROM catatan ORDER BY id;
-- SELECT COUNT(*) AS jumlah, SUM(selesai) AS selesai FROM catatan;
-- UPDATE catatan SET selesai = 1 WHERE id = 1;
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
    final bytes = file.bytesBase64;
    if (bytes == null) {
      await target.writeAsString(file.content, flush: true);
    } else {
      await target.writeAsBytes(base64Decode(bytes), flush: true);
    }
  }

  await workspace.refresh();
  return folderPath;
}
