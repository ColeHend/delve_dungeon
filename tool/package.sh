#!/usr/bin/env bash
# Builds the Delve example app and puts ready-to-share files in dist/:
#   dist/Delve-<version>.apk               install on any Android phone
#   dist/Delve-<version>-linux-x64.zip     unzip and run on a Linux desktop
#
# Usage: tool/package.sh          build both
#        tool/package.sh apk      APK only
#        tool/package.sh linux    Linux zip only
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app="$root/example"
dist="$root/dist"

target="${1:-all}"
case "$target" in
  all | apk | linux) ;;
  *)
    echo "Usage: $0 [apk|linux]" >&2
    exit 2
    ;;
esac

# "version: 0.1.0+1" in example/pubspec.yaml -> "0.1.0"
version="$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' "$app/pubspec.yaml")"
if [[ -z "$version" ]]; then
  echo "No version: line found in $app/pubspec.yaml" >&2
  exit 1
fi

cd "$app"
flutter pub get

rm -rf "$dist"
mkdir -p "$dist"

if [[ "$target" == all || "$target" == apk ]]; then
  flutter build apk --release
  cp build/app/outputs/flutter-apk/app-release.apk "$dist/Delve-$version.apk"
fi

if [[ "$target" == all || "$target" == linux ]]; then
  flutter build linux --release
  stage="$(mktemp -d)"
  trap 'rm -rf "$stage"' EXIT
  cp -r build/linux/x64/release/bundle "$stage/Delve"
  cp "$root/tool/linux-zip-README.txt" "$stage/Delve/README.txt"
  (cd "$stage" && zip -qr "$dist/Delve-$version-linux-x64.zip" Delve)
fi

echo
echo "Done. Files in $dist:"
ls -lh "$dist"
