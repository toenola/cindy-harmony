set -eu
npm install --prefix .cache/push --no-save --ignore-scripts --no-audit --no-fund @noble/curves@1.9.7 @noble/ciphers@1.3.0 @noble/hashes@1.8.0
NODE_PATH="$PWD/.cache/push/node_modules" npm exec --yes --cache .cache/npm --package esbuild@0.28.2 -- esbuild native/push/registration.ts --bundle --platform=neutral --format=esm --target=es2020 --minify --legal-comments=none --outfile=entry/src/main/ets/core/notifications/registration.js
{
  printf '%s\n\n' '@noble/curves 1.9.7, @noble/hashes 1.8.0, @noble/ciphers 1.3.0'
  cat .cache/push/node_modules/@noble/ciphers/LICENSE
} > entry/src/main/resources/rawfile/push-licenses.txt
