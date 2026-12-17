import {build} from '../../.cache/view/node_modules/esbuild/lib/main.js';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
await build({absWorkingDir:root,bundle:true,platform:'neutral',target:'es2020',format:'esm',minify:true,legalComments:'none',
  alias:{'@cindy/device-link':'../../packages/device-link/src/index.ts','@cindy/device-link-protocol':'../../packages/device-link-protocol/src/index.ts'},
  entryPoints:['native/portable/terminal.ts'],outfile:'entry/src/main/ets/core/device-link/portable/terminal.js'});
