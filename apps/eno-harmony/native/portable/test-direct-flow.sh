set -eu
npm exec --offline --cache .cache/npm --package esbuild@0.28.2 -- sh -ec '
  esbuild native/portable/directAttachmentFlow.test.ts --bundle --platform=node --external:esbuild \
    --alias:@cindy/device-link=../../packages/device-link/src/index.ts \
    --alias:@cindy/device-link-protocol=../../packages/device-link-protocol/src/index.ts \
    --outfile=.cache/directAttachmentFlow.test.cjs
  NODE_PATH="$(dirname "$(command -v esbuild)")/.." node --test .cache/directAttachmentFlow.test.cjs
'
