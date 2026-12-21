#!/usr/bin/env bash
# LedgerMate-style release builder for Cold Storage WMS.
#
# Every update gets a new version + build number, a single arm64 release APK
# (versionCode == build number, no split-ABI offset), a versioned Download
# folder with README, and optionally a debug APK for testing.
#
# Usage (from the repo root):
#   bash tool/release_apk.sh                      # bump patch (X.Y.Z+1) and build
#   bash tool/release_apk.sh --bump minor         # bump minor
#   bash tool/release_apk.sh --bump major         # bump major
#   bash tool/release_apk.sh --bump none          # rebuild current version
#   bash tool/release_apk.sh --debug              # also build -DEBUG.apk
#   bash tool/release_apk.sh --skip-tests         # skip flutter test
#   bash tool/release_apk.sh --notes-file RELEASE_NOTES_1.3.1.md --summary "Short line"
#
# After it finishes:
#   git add -A && git commit -m "Release <version>: <summary>"
#   git tag v<version> && git push origin main --tags
#   gh release create v<version> --title "Cold Storage WMS <version> - <summary>" \
#     --notes-file RELEASE_NOTES_<version>.md \
#     "/sdcard/Download/ColdStorageWMS/<version>/ColdStorageWMS-<version>.apk"
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"

BUMP="patch"
NOTES_FILE=""
SUMMARY=""
BUILD_DEBUG=0
SKIP_TESTS=0

usage() {
  sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
  case "$1" in
    --bump) BUMP="${2:-}"; shift 2 ;;
    --bump=*) BUMP="${1#*=}"; shift ;;
    --notes-file) NOTES_FILE="${2:-}"; shift 2 ;;
    --notes-file=*) NOTES_FILE="${1#*=}"; shift ;;
    --summary) SUMMARY="${2:-}"; shift 2 ;;
    --summary=*) SUMMARY="${1#*=}"; shift ;;
    --debug|--with-debug) BUILD_DEBUG=1; shift ;;
    --skip-tests) SKIP_TESTS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
done

case "$BUMP" in
  major|minor|patch|none) ;;
  *) echo "Invalid --bump '$BUMP' (use major, minor, patch or none)" >&2; exit 2 ;;
esac

# ---------------------------------------------------------------------------
# Locate toolchain (works on this Android/Termux device and normal desktops)
# ---------------------------------------------------------------------------
if [ -d /data/data/com.termux/files/home ]; then
  export HOME="${WMS_HOME:-/data/data/com.termux/files/home}"
fi
if ! command -v flutter >/dev/null 2>&1; then
  for candidate in "${FLUTTER_ROOT:-}" /data/local/tmp/opencode/flutter350 "$HOME/flutter/bin"; do
    if [ -n "$candidate" ] && [ -x "$candidate/bin/flutter" ]; then
      export PATH="$candidate/bin:$PATH"
      break
    fi
  done
fi
command -v flutter >/dev/null 2>&1 || { echo "flutter not found in PATH" >&2; exit 1; }

export PUB_CACHE="${PUB_CACHE:-$HOME/.pub-cache}"
if [ -z "${JAVA_HOME:-}" ]; then
  if [ -x /usr/lib/jvm/java-21-openjdk-arm64/bin/java ]; then
    export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-arm64
  elif [ -x /usr/lib/jvm/java-17-openjdk-arm64/bin/java ]; then
    export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-arm64
  fi
fi
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$HOME/android_sdk}"
export ANDROID_HOME="$ANDROID_SDK_ROOT"
export PATH="$ANDROID_SDK_ROOT/platform-tools:$PATH"
export GRADLE_OPTS="${GRADLE_OPTS:--Xmx3072m -Dorg.gradle.jvmargs=-Xmx3072m -XX:MaxMetaspaceSize=768m}"
if [ -d /data/local/tmp/opencode/sq3lib ]; then
  export LD_LIBRARY_PATH="/data/local/tmp/opencode/sq3lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

# ---------------------------------------------------------------------------
# Bump version in pubspec.yaml + lib/constants/app_version.dart
# ---------------------------------------------------------------------------
CURRENT=$(grep -E '^version:[[:space:]]*' pubspec.yaml | head -1 | awk '{print $2}')
if ! [[ "$CURRENT" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)\+([0-9]+)$ ]]; then
  echo "pubspec.yaml version must look like X.Y.Z+B (found: '$CURRENT')" >&2
  exit 1
fi
MAJ="${BASH_REMATCH[1]}"; MIN="${BASH_REMATCH[2]}"; PAT="${BASH_REMATCH[3]}"; BUILD="${BASH_REMATCH[4]}"
case "$BUMP" in
  major) MAJ=$((MAJ + 1)); MIN=0; PAT=0; BUILD=$((BUILD + 1)) ;;
  minor) MIN=$((MIN + 1)); PAT=0; BUILD=$((BUILD + 1)) ;;
  patch) PAT=$((PAT + 1)); BUILD=$((BUILD + 1)) ;;
  none) ;;
esac
VERSION="$MAJ.$MIN.$PAT"
FULL="$VERSION+$BUILD"

sed -i -E "s/^version:.*/version: $FULL/" pubspec.yaml
sed -i -E "s/(static const String version = ')[^']*(';)/\1${VERSION}\2/" lib/constants/app_version.dart
sed -i -E "s/(static const int buildNumber = )[0-9]+(;)/\1${BUILD}\2/" lib/constants/app_version.dart

if [ -z "$SUMMARY" ]; then
  SUMMARY="Cold Storage WMS $VERSION"
fi
if [ -z "$NOTES_FILE" ] && [ -f "RELEASE_NOTES_${VERSION}.md" ]; then
  NOTES_FILE="RELEASE_NOTES_${VERSION}.md"
fi

echo "==> Building Cold Storage WMS $FULL (versionName $VERSION, versionCode $BUILD)"

# ---------------------------------------------------------------------------
# Tests + prepare Android plugins
# ---------------------------------------------------------------------------
if [ -f tool/patch_pub_plugins_agp9.py ]; then
  python3 tool/patch_pub_plugins_agp9.py >/dev/null 2>&1 || true
fi
flutter pub get >/dev/null
if [ "$SKIP_TESTS" -eq 0 ]; then
  echo "==> Running tests"
  flutter test test/ --no-pub --reporter compact
fi

# ---------------------------------------------------------------------------
# Build single arm64 release APK (same as LedgerMate; no split-ABI versionCode)
# ---------------------------------------------------------------------------
echo "==> Building release APK"
flutter build apk --release --target-platform android-arm64 --no-pub
REL_SRC="build/app/outputs/flutter-apk/app-release.apk"
[ -f "$REL_SRC" ] || REL_SRC="build/app/outputs/apk/release/app-release.apk"
[ -f "$REL_SRC" ] || { echo "Release APK not found after build" >&2; exit 1; }

DBG_SRC=""
if [ "$BUILD_DEBUG" -eq 1 ]; then
  echo "==> Building debug APK"
  flutter build apk --debug --target-platform android-arm64 --no-pub
  DBG_SRC="build/app/outputs/flutter-apk/app-debug.apk"
  [ -f "$DBG_SRC" ] || DBG_SRC="build/app/outputs/apk/debug/app-debug.apk"
  [ -f "$DBG_SRC" ] || { echo "Debug APK not found after build" >&2; exit 1; }
fi

# ---------------------------------------------------------------------------
# Verify versionName / versionCode
# ---------------------------------------------------------------------------
AAPT2=""
for candidate in /data/local/tmp/opencode/aapt2run/aapt2 "$ANDROID_SDK_ROOT"/build-tools/*/aapt2; do
  if [ -x "$candidate" ] && [ ! -d "$candidate" ]; then AAPT2="$candidate"; fi
done
BADGING=""
if [ -n "$AAPT2" ]; then
  BADGING="$("$AAPT2" dump badging "$REL_SRC" 2>/dev/null | head -1 || true)"
  VC="$(printf '%s\n' "$BADGING" | sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p")"
  VN="$(printf '%s\n' "$BADGING" | sed -n "s/.*versionName='\([^']*\)'.*/\1/p")"
  if [ -n "$VC" ] && [ "$VC" != "$BUILD" ]; then
    echo "ERROR: APK versionCode=$VC does not match build number $BUILD" >&2
    exit 1
  fi
  if [ -n "$VN" ] && [ "$VN" != "$VERSION" ]; then
    echo "ERROR: APK versionName=$VN does not match $VERSION" >&2
    exit 1
  fi
fi

# ---------------------------------------------------------------------------
# Package into the LedgerMate-style versioned Download folder
# ---------------------------------------------------------------------------
OUT_DIR="${WMS_OUT_DIR:-/sdcard/Download/ColdStorageWMS}"
VER_DIR="$OUT_DIR/$VERSION"
mkdir -p "$VER_DIR"

REL_OUT="$VER_DIR/ColdStorageWMS-$VERSION.apk"
cp "$REL_SRC" "$REL_OUT"
FILES_LINE="- ColdStorageWMS-$VERSION.apk - Android release APK (arm64); install over the existing app to keep data"
if [ -n "$DBG_SRC" ]; then
  cp "$DBG_SRC" "$VER_DIR/ColdStorageWMS-$VERSION-DEBUG.apk"
  FILES_LINE="$FILES_LINE
- ColdStorageWMS-$VERSION-DEBUG.apk - Debug build (optional testing)"
fi
if [ -n "$NOTES_FILE" ] && [ -f "$NOTES_FILE" ]; then
  cp "$NOTES_FILE" "$VER_DIR/RELEASE_NOTES_$VERSION.md"
  FILES_LINE="$FILES_LINE
- RELEASE_NOTES_$VERSION.md - Full release notes"
fi

{
  echo "Cold Storage WMS $VERSION (versionCode $BUILD) - by RK M Studio"
  echo "Release: https://github.com/rahulrajmodi10-cmyk/cold_storage_wms/releases/tag/v$VERSION"
  echo
  echo "What's new in $VERSION:"
  if [ -n "$NOTES_FILE" ] && [ -f "$NOTES_FILE" ]; then
    cat "$NOTES_FILE"
  else
    echo "$SUMMARY"
  fi
  echo
  echo "Files:"
  printf '%s\n' "$FILES_LINE"
} > "$VER_DIR/README.txt"

{
  echo "Cold Storage WMS (by RK M Studio) - all app files"
  echo
  echo "Latest version: $VERSION -> open the \"$VERSION\" folder."
  echo "  Android update/fresh install: ColdStorageWMS-$VERSION.apk"
  echo
  echo "What's new in $VERSION: $SUMMARY"
  echo
  echo "Older versions are kept in their version folders."
} > "$OUT_DIR/README.txt"

echo
echo "==> Done"
echo "Version: $FULL (versionName $VERSION, versionCode $BUILD)"
[ -n "$BADGING" ] && echo "APK: $BADGING"
echo "Release APK: $REL_OUT"
[ -n "$DBG_SRC" ] && echo "Debug APK:   $VER_DIR/ColdStorageWMS-$VERSION-DEBUG.apk"
echo "Notes:       ${NOTES_FILE:-none}"
echo
echo "Publish (LedgerMate flow):"
echo "  git add -A && git commit -m \"Release $VERSION: $SUMMARY\""
echo "  git tag v$VERSION && git push origin main --tags"
echo "  gh release create v$VERSION --title \"Cold Storage WMS $VERSION - $SUMMARY\" \\"
echo "    ${NOTES_FILE:+--notes-file $NOTES_FILE }\"$REL_OUT\""
