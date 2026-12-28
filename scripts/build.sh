#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
swift build -c "$config"
app="PIP-in.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Logos"
cp ".build/$config/PIP-in" "$app/Contents/MacOS/PIP-in"
cp Assets/Info.plist "$app/Contents/"
cp Assets/{AppIcon.icns,Mark.png,Feature.png,Devicon-LICENSE.txt} "$app/Contents/Resources/"
cp Assets/Logos/*.png "$app/Contents/Resources/Logos/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $PWD/$app"
