#!/usr/bin/env bash
# Builds everything a release ships, into dist/:
#   school-tools.zip                         any distro: extract and run
#   school-tools.deb                         Ubuntu, Mint, Debian, Pop!_OS (installs GTK for you)
#   school-tools.rpm                         Fedora, openSUSE (installs GTK for you)
#   school-tools-x86_64.AppImage             one file, any distro (uses the laptop's own Python + GTK)
#   school-tools-aarch64.AppImage            the same for ARM laptops
# Needs python3 and git, plus nfpm and appimagetool: the release workflow downloads them. To build
# locally, set NFPM, APPIMAGETOOL and RUNTIME_DIR (holding runtime-x86_64 and runtime-aarch64 from
# https://github.com/AppImage/type2-runtime).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
DIST="$ROOT/dist"
STAGE="$ROOT/build"
NFPM="${NFPM:-nfpm}"
APPIMAGETOOL="${APPIMAGETOOL:-appimagetool}"
RUNTIME_DIR="${RUNTIME_DIR:-$STAGE/runtime}"
export APPIMAGE_EXTRACT_AND_RUN=1          # run appimagetool without FUSE

rm -rf "$DIST" "$STAGE/app-"* "$STAGE/AppDir"
mkdir -p "$DIST" "$STAGE"
cd "$ROOT"

# The app as it's shipped: the files in git, minus the repo and packaging bits.
# copy_app DEST [PACKAGED]   (PACKAGED tells the app and its updater how it was installed)
copy_app() {
  mkdir -p "$1"
  git ls-files -z | while IFS= read -r -d '' f; do
    case "$f" in .github/*|packaging/*|.gitignore) continue ;; esac
    mkdir -p "$1/$(dirname "$f")"
    cp -p "$f" "$1/$f"
  done
  if [ -n "${2:-}" ]; then printf '%s\n' "$2" > "$1/PACKAGED"; fi
}

echo "==> School Tools $VERSION"

echo "==> zip"
copy_app "$STAGE/app-zip/school-tools"
python3 - "$STAGE/app-zip" "$DIST/school-tools.zip" <<'EOF'
import os, sys, zipfile
base, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(base):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(root, name)
            info = zipfile.ZipInfo.from_file(path, os.path.relpath(path, base))   # keeps the run.sh exec bits
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(path, "rb") as fh:
                z.writestr(info, fh.read())
EOF

for fmt in deb rpm; do
  echo "==> $fmt"
  copy_app "$STAGE/app-$fmt" "$fmt"
  VERSION="$VERSION" APP_STAGE="$STAGE/app-$fmt" "$NFPM" package --config packaging/nfpm.yaml \
    --packager "$fmt" --target "$DIST/school-tools.$fmt"
done

for arch in x86_64 aarch64; do
  echo "==> AppImage ($arch)"
  appdir="$STAGE/AppDir"
  rm -rf "$appdir"
  copy_app "$appdir/usr/share/school-tools" appimage
  install -m755 packaging/AppRun "$appdir/AppRun"
  cp packaging/school-tools.desktop "$appdir/school-tools.desktop"
  cp school-tools.svg "$appdir/school-tools.svg"
  ln -s school-tools.svg "$appdir/.DirIcon"
  ARCH="$arch" "$APPIMAGETOOL" --no-appstream --runtime-file "$RUNTIME_DIR/runtime-$arch" \
    "$appdir" "$DIST/school-tools-$arch.AppImage"
done

echo "==> Done:"
ls -la "$DIST"
