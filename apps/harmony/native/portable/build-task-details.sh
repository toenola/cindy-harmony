#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")/../.."
labels=$(node -p "JSON.stringify(require('../mobile/src/i18n/locales/zh-CN/session.json').presentation.controls.context)")
npm exec --yes --package esbuild@0.28.2 -- esbuild native/portable/taskDetails.mjs --define:CONTEXT_LABELS="$labels" --bundle --format=esm --platform=neutral --target=es2020 --minify --legal-comments=none --outfile=entry/src/main/ets/core/tasks/portable/details.js
