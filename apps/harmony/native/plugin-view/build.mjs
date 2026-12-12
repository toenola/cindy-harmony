import { build } from '../../.cache/view/node_modules/esbuild/lib/main.js';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { readFile } from 'node:fs/promises';
const root = fileURLToPath(new URL('../../', import.meta.url));
const shared = '../../packages/maker-shared/src/';
const config = { absWorkingDir: root, bundle: true, platform: 'neutral', format: 'esm', target: 'es2020',
  legalComments: 'none', minifyWhitespace: true, nodePaths: [resolve(root, '.cache/view/node_modules')] };
await build({ ...config, entryPoints: ['native/plugin-view/safety.ts'],
  outfile: 'entry/src/main/ets/core/messages/portable/safety.js' });
await build({ ...config, entryPoints: ['native/plugin-view/view.ts'], minify: true,
  alias: { '@cindy/device-link': '../../packages/device-link/src/viewPackageCache.ts',
    '@cindy/device-link-protocol': '../../packages/device-link-protocol/src/index.ts',
    '@cindy/maker-shared/mcp-apps': shared + 'mcpApps.ts' },
  mainFields: ['module','main'],
  plugins: [{ name: 'ark-url', setup(b) {
    b.onLoad({filter: /mcpAppSdk\.ts$/}, async ({path}) => ({ loader:'ts',
      contents: "import url from '@ohos.url'; const URL = url.URL;\n" + await readFile(path, 'utf8') }));
  }}], external: ['@ohos.url'], outfile: 'entry/src/main/ets/core/plugin-view/view.js' });
