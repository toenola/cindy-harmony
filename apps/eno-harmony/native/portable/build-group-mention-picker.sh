set -eu
cd "$(dirname "$0")/../.."
npm exec --yes --cache .cache/npm --package esbuild@0.28.2 --package pinyin-pro@3.29.5 -c 'NODE_PATH="$(dirname "$(dirname "$(command -v esbuild)")")" esbuild native/portable/groupMentionPicker.ts \
  --alias:@cindy/maker-shared=../../packages/maker-shared/src --bundle --format=esm --platform=neutral --main-fields=module,main --target=es2020 --minify --legal-comments=none \
  --outfile=entry/src/main/ets/core/chat/groupMentionPicker.js'
