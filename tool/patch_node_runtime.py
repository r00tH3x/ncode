#!/usr/bin/env python3
"""Pasang konfigurasi native Node.js Mobile di scaffold Android Flutter.

Dipakai oleh CI. File `libnode` (bin + include) diharapkan sudah ada di
`android/app/cpp/libnode`, dan `node_bridge.cpp`/`CMakeLists.txt` di
`android/app/cpp`.
"""

from __future__ import annotations

import sys
from pathlib import Path


NDK_VERSION = "28.2.13676358"
CMAKE_VERSION = "3.22.1"


def patch(path: Path) -> None:
    text = path.read_text()

    text = text.replace(
        "ndkVersion = flutter.ndkVersion",
        f'ndkVersion = "{NDK_VERSION}"',
    )
    text = text.replace(
        "ndkVersion flutter.ndkVersion",
        f'ndkVersion "{NDK_VERSION}"',
    )

    if "cpp/CMakeLists.txt" not in text:
        marker = "    defaultConfig {\n"
        if marker not in text:
            raise SystemExit(f"Blok defaultConfig tidak ditemukan di {path}")
        native_default = (
            "        ndk {\n"
            '            abiFilters "arm64-v8a", "armeabi-v7a", "x86_64"\n'
            "        }\n"
            "        externalNativeBuild {\n"
            "            cmake {\n"
            '                arguments "-DANDROID_STL=c++_shared"\n'
            "            }\n"
            "        }\n"
        )
        text = text.replace(marker, marker + native_default, 1)

        closing = "\n}\n\nflutter {"
        if closing not in text:
            raise SystemExit(f"Akhir blok android tidak ditemukan di {path}")
        native_block = (
            "\n"
            "    sourceSets {\n"
            "        main {\n"
            "            jniLibs.srcDirs += ['cpp/libnode/bin']\n"
            "        }\n"
            "    }\n"
            "\n"
            "    externalNativeBuild {\n"
            "        cmake {\n"
            '            path = file("cpp/CMakeLists.txt")\n'
            f'            version = "{CMAKE_VERSION}"\n'
            "        }\n"
            "    }\n"
        )
        text = text.replace(closing, native_block + closing, 1)

    path.write_text(text)
    final = path.read_text()
    if "cpp/CMakeLists.txt" not in final or NDK_VERSION not in final:
        raise SystemExit("Gagal memasang konfigurasi native Node.js")
    print(f"Konfigurasi native Node.js terpasang di {path}")


def main() -> None:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else "android/app/build.gradle")
    if not path.is_file():
        raise SystemExit(f"File build.gradle tidak ditemukan: {path}")
    patch(path)


if __name__ == "__main__":
    main()
