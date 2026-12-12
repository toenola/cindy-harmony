set -eu
npm exec --yes --package esbuild@0.28.2 -- esbuild native/portable/sessionReferences.mjs --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none \
  --alias:@cindy/device-link=./native/portable/sessionReferenceChannels.ts \
  --alias:@cindy/device-link-protocol=../../packages/device-link-protocol/src/sharedTask.ts \
  --alias:@/session=../mobile/src/session \
  --alias:@cindy/maker-shared/brand-identity=../../packages/maker-shared/src/brandIdentity.ts \
  --alias:@cindy/maker-shared/agent-input-projection=../../packages/maker-shared/src/agentInputProjection.ts \
  --alias:@cindy/maker-shared/synthetic-trigger=../../packages/maker-shared/src/syntheticTrigger.ts \
  --outfile=entry/src/main/ets/core/messages/portable/sessionReferences.js
