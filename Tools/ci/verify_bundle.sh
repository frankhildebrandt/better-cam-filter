#!/bin/bash
set -euo pipefail

# The unsigned CI build and the signed archive must contain the same three universal binaries.
app="${1:?Usage: verify_bundle.sh BetterCam.app [version build]}"
version="${2:-$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")}"
build="${3:-$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")}"

for bundle in "$app" "$app/Contents/Library/SystemExtensions/de.bettercam.camera.systemextension" \
              "$app/Contents/XPCServices/CodexServer.xpc"; do
  plist="$bundle/Contents/Info.plist"
  executable=$(plutil -extract CFBundleExecutable raw "$plist")
  actual_version=$(plutil -extract CFBundleShortVersionString raw "$plist")
  actual_build=$(plutil -extract CFBundleVersion raw "$plist")
  if [[ "$actual_version" != "$version" || "$actual_build" != "$build" ]]; then
    echo "$bundle has version $actual_version ($actual_build), expected $version ($build)" >&2
    exit 1
  fi
  # Some lipo versions interpret a second architecture as another input file.
  for arch in arm64 x86_64; do
    if ! lipo -verify_arch "$arch" "$bundle/Contents/MacOS/$executable"; then
      echo "Could not verify $arch in $bundle" >&2
      exit 1
    fi
  done
  echo "$executable $version ($build) · arm64, x86_64"
done
