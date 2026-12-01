#!/bin/zsh
# Builds Halo.app into ./build.
#   ./build.sh --test     build, then run the self-test against the example settings
#   ./build.sh --install  build, copy to /Applications and start it
set -e
cd "$(dirname "$0")"
APP=build/Halo.app
rm -rf build
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o $APP/Contents/MacOS/Halo
cp Info.plist $APP/Contents/
# Sign with the local "Halo Local Signing" certificate when it's in the keychain, so macOS keeps
# Halo's Accessibility permission across rebuilds. Otherwise sign ad hoc (permission resets each build).
ID=$(security find-identity -p codesigning 2>/dev/null | awk '/"Halo Local Signing"/ {print $2; exit}')
codesign --force --sign "${ID:--}" --identifier local.halo.app $APP
echo "built $APP"

if [[ "$1" == "--test" ]]; then
  for f in examples/config.example.json examples/config.template.json; do
    echo "== self-test with $f"
    $APP/Contents/MacOS/Halo --selftest --config "$f" 2>/dev/null > build/test.log || { cat build/test.log; exit 1; }
    echo "$(grep -c '^PASS' build/test.log) checks passed"
  done
fi

if [[ "$1" == "--install" ]]; then
  pkill -x Halo 2>/dev/null && sleep 0.5 || true
  rm -rf /Applications/Halo.app
  cp -R $APP /Applications/Halo.app
  open /Applications/Halo.app
  echo "installed and started /Applications/Halo.app"
fi
