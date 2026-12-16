#!/usr/bin/env python3
"""Pasang signing config stabil di scaffold Android Flutter.

Dipakai oleh CI dan tool/bootstrap.sh. File keystore diharapkan sudah disalin
ke android/app/ncode-release.p12. Password/alias dibaca Gradle dari environment
NC_STORE_PASSWORD, NC_KEY_ALIAS, dan NC_KEY_PASSWORD.
"""

from __future__ import annotations

import sys
from pathlib import Path


SIGNING_BLOCK = """    signingConfigs {
        release {
            storeFile file("ncode-release.p12")
            storePassword System.getenv("NC_STORE_PASSWORD")
            keyAlias System.getenv("NC_KEY_ALIAS")
            keyPassword System.getenv("NC_KEY_PASSWORD")
            storeType(System.getenv("NC_STORE_TYPE") ?: "PKCS12")
        }
    }

"""


def patch(path: Path) -> None:
    text = path.read_text()
    if "signingConfigs.release" not in text:
        marker = "android {\n"
        if marker not in text:
            raise SystemExit(f"Blok 'android {{' tidak ditemukan di {path}")
        text = text.replace(marker, marker + SIGNING_BLOCK, 1)
    text = text.replace(
        "signingConfig = signingConfigs.debug",
        "signingConfig = signingConfigs.release",
    )
    text = text.replace(
        "signingConfig signingConfigs.debug",
        "signingConfig signingConfigs.release",
    )
    path.write_text(text)
    final = path.read_text()
    if "signingConfigs.release" not in final:
        raise SystemExit("Gagal memasang signingConfigs.release")
    if "signingConfig = signingConfigs.release" not in final and (
        "signingConfig signingConfigs.release" not in final
    ):
        raise SystemExit("Gagal mengarahkan build release ke signingConfigs.release")


def main() -> None:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else "android/app/build.gradle")
    if not path.is_file():
        raise SystemExit(f"File build.gradle tidak ditemukan: {path}")
    patch(path)
    print(f"Signing config stabil terpasang di {path}")


if __name__ == "__main__":
    main()
