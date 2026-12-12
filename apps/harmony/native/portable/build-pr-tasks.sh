set -eu
cd "$(dirname "$0")/../.."
npm exec --yes --cache .cache/npm --package esbuild@0.28.2 -- esbuild native/portable/prTasks.ts \
  --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none \
  --alias:@cindy/device-link-protocol=../../packages/device-link-protocol/src/index.ts \
  --alias:@cindy/device-link=./native/portable/prDeviceLink.ts \
  --alias:@cindy/device-link/orca-remote-worker=../../packages/device-link/src/orcaRemoteWorker.ts \
  --alias:@cindy/maker-shared/ghost-card-task-archive=../../packages/maker-shared/src/ghostCardTaskArchive.ts \
  --alias:@cindy/maker-shared/message-source=../../packages/maker-shared/src/messageSource.ts \
  --outfile=entry/src/main/ets/core/tasks/prTasks.js
