#!/usr/bin/env bash
# Compile the gallery to web and copy it into docs/ for GitHub Pages.
# Your art in docs/art/ is left untouched.
set -euo pipefail
cd "$(dirname "$0")"

flutter build web --release --no-web-resources-cdn --web-content-hash

mkdir -p docs/art
# Replace everything in docs/ except the art folder.
find docs -mindepth 1 -maxdepth 1 ! -name art -exec rm -rf {} +
cp -R build/web/. docs/
touch docs/.nojekyll

python3 tools/update_gallery.py
