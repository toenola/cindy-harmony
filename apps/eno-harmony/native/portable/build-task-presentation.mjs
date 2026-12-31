import {build} from '../../.cache/view/node_modules/esbuild/lib/main.js';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
await build({absWorkingDir:root,bundle:true,platform:'neutral',target:'es2020',format:'esm',minify:true,legalComments:'none',
  alias:{'@cindy/maker-shared/error-redaction':'../../packages/maker-shared/src/errorRedaction.ts',
    '@cindy/maker-shared/queue':'../../packages/maker-shared/src/queue.ts',
    '@cindy/maker-shared/agent-input-projection':'../../packages/maker-shared/src/agentInputProjection.ts'},
  entryPoints:['native/portable/taskPresentation.ts'],outfile:'entry/src/main/ets/core/messages/portable/taskPresentation.js'});
