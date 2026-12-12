set -eu
cd "$(dirname "$0")/../.."
npm exec --yes --cache .cache/npm --package esbuild@0.28.2 -- esbuild native/portable/homeActions.ts \
  --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none \
  --alias:@cindy/maker-shared/device-link-contract=../../packages/maker-shared/src/deviceLinkContract.ts \
  --alias:@/device-link/remoteRetry=../mobile/src/device-link/remoteRetry.ts \
  --outfile=entry/src/main/ets/core/tasks/homeActions.js
