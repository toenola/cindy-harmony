set -e
npm exec --offline --cache .cache/npm --package esbuild@0.28.2 -- esbuild native/portable/directAttachment.test.ts --bundle --alias:@cindy/device-link=../../packages/device-link/src/index.ts --platform=node --alias:@cindy/device-link-protocol=../../packages/device-link-protocol/src/index.ts --outfile=.cache/directAttachment.test.cjs
node --test .cache/directAttachment.test.cjs
