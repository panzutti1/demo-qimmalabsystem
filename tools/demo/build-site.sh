#!/usr/bin/env bash
# Builds the demo as plain files in demo-site/ for any static host (build command: bash tools/demo/build-site.sh, output: demo-site).
set -euo pipefail
# Cloudflare Pages is detected by these variables and would switch the build to its own server format; plain files are wanted.
unset CF_PAGES CF_PAGES_BRANCH CF_PAGES_COMMIT_SHA CF_PAGES_URL WORKERS_CI
rm -rf .output dist
VX_SPA=1 bunx vite build
rm -rf demo-site && cp -r .output/public demo-site
mv demo-site/_shell.html demo-site/index.html
find demo-site -name "*.map" -delete
printf '/* /index.html 200\n' > demo-site/_redirects
printf 'User-agent: *\nDisallow: /\n' > demo-site/robots.txt
printf '/*\n  X-Robots-Tag: noindex\n  X-Frame-Options: DENY\n' > demo-site/_headers
