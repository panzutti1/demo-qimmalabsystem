#!/usr/bin/env bash
# Builds the demo as plain files in demo-site/ for any static host (build command: bash tools/demo/build-site.sh, output: demo-site).
set -euo pipefail
VX_SPA=1 bunx vite build
rm -rf demo-site && cp -r .output/public demo-site
mv demo-site/_shell.html demo-site/index.html
find demo-site -name "*.map" -delete
printf '/* /index.html 200\n' > demo-site/_redirects
printf 'User-agent: *\nDisallow: /\n' > demo-site/robots.txt
printf '/*\n  X-Robots-Tag: noindex\n  X-Frame-Options: DENY\n' > demo-site/_headers
