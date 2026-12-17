set -eu
cd "$(dirname "$0")/../.."
npm exec --yes --cache .cache/npm --package esbuild@0.28.2 -- esbuild native/portable/automation.ts \
  --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none \
  --alias:@cindy/maker-shared/schedule-model=../../packages/maker-shared/src/scheduleModel.ts \
  --alias:@cindy/maker-shared/schedule-form=../../packages/maker-shared/src/scheduleForm.ts \
  --outfile=entry/src/main/ets/core/scheduler/automationPortable.js
