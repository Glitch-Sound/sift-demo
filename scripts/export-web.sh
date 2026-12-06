#!/bin/sh
set -eu

if [ "$#" -ne 1 ]; then
    printf '%s\n' '使い方: sh scripts/export-web.sh <出力先ディレクトリ>' >&2
    exit 2
fi

project=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
mkdir -p -- "$1"
output=$(CDPATH='' cd -- "$1" && pwd)
if [ "$output" = "$project" ]; then
    printf '%s\n' 'Webの出力先にはプロジェクト直下以外のディレクトリを指定してください。' >&2
    exit 2
fi

godot --headless --path "$project" --editor --import
godot --headless --path "$project" --export-release "Web Demo" "$output/index.html"

# Godot の Web シェルは PNG を生成するため、配布版の表示だけ SVG に切り替える。
cp "$project/assets/branding/sift-startup.svg" "$output/sift-startup.svg"
splash_html=$(mktemp "$output/.sift-splash.XXXXXX")
trap 'rm -f "$splash_html"' EXIT HUP INT TERM
sed '/id="status-splash"/c\
		<img id="status-splash" src="sift-startup.svg" alt="SIFT">
' "$output/index.html" > "$splash_html"
grep -q 'id="status-splash" src="sift-startup.svg"' "$splash_html"
cat "$splash_html" > "$output/index.html"
rm -f "$splash_html"
trap - EXIT HUP INT TERM

mkdir -p "$output/licenses/godot" "$output/licenses/fonts" "$output/licenses/lucide"
cp "$project/assets/godot/LICENSE.txt" "$project/assets/godot/COPYRIGHT.txt" "$project/assets/godot/NOTICE.md" "$output/licenses/godot/"
cp "$project/assets/fonts/OFL.txt" "$project/assets/fonts/NOTICE.md" "$output/licenses/fonts/"
cp "$project/assets/lucide/LICENSE" "$project/assets/lucide/NOTICE.md" "$output/licenses/lucide/"
mkdir -p "$output/manual"
cp "$project/manual/index.html" "$project/manual/guide.css" "$project/manual/guide.js" "$output/manual/"
cp -R "$project/manual/media" "$output/manual/"
touch "$output/.nojekyll"
