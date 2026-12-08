#!/bin/bash
# Saari flat files se Xcode project ke folders banata hai (Codemagic isse khud chalata hai).
set -e
cd "$(dirname "$0")"
A=CalcVault/Assets.xcassets
mkdir -p CalcVault.xcodeproj "$A/AppIcon.appiconset" "$A/AccentColor.colorset"
cp *.swift CalcVault/
cp project.pbxproj CalcVault.xcodeproj/project.pbxproj
cp AppIcon.png "$A/AppIcon.appiconset/AppIcon.png"
echo '{"info":{"author":"xcode","version":1}}' > "$A/Contents.json"
echo '{"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$A/AppIcon.appiconset/Contents.json"
echo '{"colors":[{"idiom":"universal","color":{"color-space":"srgb","components":{"red":"1.000","green":"0.584","blue":"0.000","alpha":"1.000"}}}],"info":{"author":"xcode","version":1}}' > "$A/AccentColor.colorset/Contents.json"
echo "Project ready:"
find CalcVault CalcVault.xcodeproj -type f
