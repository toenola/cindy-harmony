#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")/../.."
npm exec --yes --package esbuild@0.28.2 -- esbuild native/portable/taskDetails.mjs --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none --outfile=entry/src/main/ets/core/tasks/portable/details.js
