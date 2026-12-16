#!/usr/bin/env bash
# Membuat folder android/ lalu build APK.
# Jalankan sekali dari root project: bash tool/bootstrap.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter belum terpasang."
  echo "Install dulu: https://docs.flutter.dev/get-started/install"
  exit 1
fi

echo "==> Membuat scaffold android/ di folder sementara"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

flutter create \
  --no-pub \
  --platforms=android \
  --project-name=ncode \
  --org com.nusacode \
  "$TMP_DIR/scaffold" >/dev/null

rm -rf "$ROOT/android"
cp -R "$TMP_DIR/scaffold/android" "$ROOT/android"

echo "==> Memasang ikon & splash Ncode"
cp -R "$ROOT/android_res/." "$ROOT/android/app/src/main/res/"

echo "==> Memasang jembatan native (SAF + foreground service Dev server)"
PKG_DIR="$ROOT/android/app/src/main/kotlin/com/nusacode/ncode"
mkdir -p "$PKG_DIR"
cp "$ROOT/android_src/MainActivity.kt" "$PKG_DIR/MainActivity.kt"
cp "$ROOT/android_src/SafImportBridge.kt" "$PKG_DIR/SafImportBridge.kt"
cp "$ROOT/android_src/DevServerService.kt" "$PKG_DIR/DevServerService.kt"

echo "==> Memasang signing key tetap (development)"
cp "$ROOT/android_src/ncode-dev.p12" "$ROOT/android/app/ncode-release.p12"
python3 "$ROOT/tool/patch_signing.py" "$ROOT/android/app/build.gradle"
export NC_STORE_PASSWORD=ncode-dev-2026
export NC_KEY_ALIAS=ncode
export NC_KEY_PASSWORD=ncode-dev-2026
export NC_STORE_TYPE=PKCS12

MANIFEST="$ROOT/android/app/src/main/AndroidManifest.xml"

if ! grep -q 'android.permission.INTERNET' "$MANIFEST"; then
  echo "==> Menambahkan izin INTERNET (dibutuhkan live preview lokal)"
  sed -i.bak 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <application|' "$MANIFEST"
  rm -f "$MANIFEST.bak"
fi

if ! grep -q 'usesCleartextTraffic' "$MANIFEST"; then
  echo "==> Mengizinkan HTTP ke 127.0.0.1"
  sed -i.bak 's|<application|<application\n        android:usesCleartextTraffic="true"|' "$MANIFEST"
  rm -f "$MANIFEST.bak"
fi

if ! grep -q 'FOREGROUND_SERVICE' "$MANIFEST"; then
  echo "==> Menambahkan izin foreground service Dev server"
  sed -i.bak 's|<application|    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application|' "$MANIFEST"
  rm -f "$MANIFEST.bak"
fi

if ! grep -q 'DevServerService' "$MANIFEST"; then
  echo "==> Mendaftarkan DevServerService"
  sed -i.bak 's|</application>|        <service android:name=".DevServerService" android:exported="false" android:foregroundServiceType="dataSync" />\n    </application>|' "$MANIFEST"
  rm -f "$MANIFEST.bak"
fi

if ! grep -q 'android:roundIcon' "$MANIFEST"; then
  echo "==> Menambahkan roundIcon"
  sed -i.bak 's|android:icon="@mipmap/ic_launcher"|android:icon="@mipmap/ic_launcher" android:roundIcon="@mipmap/ic_launcher_round"|' "$MANIFEST"
  rm -f "$MANIFEST.bak"
fi

sed -i.bak 's/android:label="ncode"/android:label="Ncode"/' "$MANIFEST"
rm -f "$MANIFEST.bak"

# webview_flutter butuh minSdk 21.
# flutter_plugin_android_lifecycle butuh compileSdk 35.
for GRADLE in "$ROOT/android/app/build.gradle" "$ROOT/android/app/build.gradle.kts"; do
  [ -f "$GRADLE" ] || continue
  sed -i.bak 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 21/' "$GRADLE" || true
  sed -i.bak 's/minSdk = flutter.minSdkVersion/minSdk = 21/' "$GRADLE" || true
  sed -i.bak 's/compileSdk = flutter.compileSdkVersion/compileSdk = 35/' "$GRADLE" || true
  sed -i.bak 's/compileSdkVersion 34/compileSdkVersion 35/' "$GRADLE" || true
  rm -f "$GRADLE.bak"
done

echo "==> flutter pub get"
flutter pub get

echo "==> flutter analyze (informatif)"
flutter analyze || true

echo "==> flutter build apk --release"
flutter build apk --release

APK_DIR="build/app/outputs/flutter-apk"
if [ -f "$APK_DIR/app-release.apk" ]; then
  mv "$APK_DIR/app-release.apk" "$APK_DIR/ncode-release.apk"
fi

echo
echo "APK siap: $APK_DIR/ncode-release.apk"
