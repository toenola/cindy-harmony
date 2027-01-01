set -eu
cd "$(dirname "$0")/../.."
npm install --prefix .cache/chat-preview --cache .cache/npm --ignore-scripts --no-audit --no-fund marked@16.4.2
npm exec --yes --cache .cache/npm --package esbuild@0.28.2 -- esbuild native/portable/groupCards.ts \
  --alias:marked=./.cache/chat-preview/node_modules/marked/lib/marked.esm.js --alias:@cindy/maker-shared=../../packages/maker-shared/src --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none \
  --outfile=entry/src/main/ets/core/chat/groupCards.js
