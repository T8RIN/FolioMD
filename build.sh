#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/Folio MD.app"
resources="$app/Contents/Resources"
mkdir -p build "$app/Contents/MacOS" "$resources/fonts"
cp -R Localizations/*.lproj "$resources/"
cp Info.plist "$app/Contents/"
cp src/index.html src/reader.css node_modules/katex/dist/katex.min.css "$resources/"
cp node_modules/katex/dist/fonts/*.woff2 "$resources/fonts/"
cp node_modules/highlight.js/styles/github.min.css "$resources/light.css"
cp node_modules/highlight.js/styles/github-dark.min.css "$resources/dark.css"
node_modules/.bin/esbuild src/reader.js --bundle --minify --outfile="$resources/reader.js"
for license in node_modules/*/LICENSE* node_modules/@vscode/*/LICENSE node_modules/@lezer/*/LICENSE; do
    echo "$license"
    cat "$license"
    echo
done > "$resources/Notices.txt"
xcrun actool Folio.icon --compile "$resources" --app-icon Folio --platform macosx \
    --minimum-deployment-target 13.0 --output-partial-info-plist build/icons.plist
swiftc -swift-version 5 -module-cache-path build/modules -O -target "$(uname -m)-apple-macosx13.0" src/*.swift -o "$app/Contents/MacOS/FolioMD"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
ditto "$app" "build/Folio MD.app"
if [[ "${1:-}" == "--dmg" ]]; then
    ln -s /Applications "$stage/Applications"
    hdiutil create -ov -volname "Folio MD" -srcfolder "$stage" -format UDZO build/FolioMD.dmg
fi
