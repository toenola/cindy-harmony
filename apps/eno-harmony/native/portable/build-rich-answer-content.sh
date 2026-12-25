set -eu
cd "$(dirname "$0")/../.."
npm exec --yes --cache .cache/npm --package esbuild@0.28.2 -- esbuild native/portable/richAnswerContent.ts \
  --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none \
  --outfile=entry/src/main/ets/core/messages/richAnswerContent.js
