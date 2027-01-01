import { readFileSync, writeFileSync } from 'node:fs';
import { build } from '../../.cache/view/node_modules/esbuild/lib/main.js';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const shared = JSON.parse(readFileSync(root + '../../packages/maker-shared/package.json', 'utf8')).exports;
const alias = Object.fromEntries(Object.entries(shared).filter(([key]) => key.startsWith('./'))
  .map(([key, value]) => ['@cindy/maker-shared/' + key.slice(2), '../../packages/maker-shared/' + value]));
const outfile = 'entry/src/main/ets/core/messages/portable/taskPresentation.js';
const result = await build({
  absWorkingDir: root, bundle: true, platform: 'neutral', target: 'es2020', format: 'esm', minify: true, legalComments: 'none',
  alias: { ...alias, marked: './.cache/chat-preview/node_modules/marked/lib/marked.esm.js', '@/session': '../mobile/src/session', 'pako': './.cache/view/node_modules/pako/dist/pako.esm.mjs',
    '@cindy/device-link/orca-remote-worker': '../../packages/device-link/src/orcaRemoteWorker.ts' },
  plugins: [{name: 'mobile-presentation', setup(ctx) {
    ctx.onLoad({filter: /audienceDraft\.ts$/}, ({path}) => ({
      loader: 'ts', contents: readFileSync(path, 'utf8').replace('new TextEncoder().encode(JSON.stringify(request)).length',
        "encodeURIComponent(JSON.stringify(request)).replace(/%../g, 'x').length"),
    }));
    ctx.onResolve({filter: /^(react|@cindy\/device-link|@\/session\/(messageNormalize|subagentGrouping)|\.\/(expandedBlockMemory|messageRenderReconcile|companionStartedTasks))$/},
      ({path}) => ({path, external: true, sideEffects: false}));
  }}],
  entryPoints: ['native/portable/taskPresentation.ts'], outfile, write: false, metafile: true,
});
if (result.metafile.outputs[outfile].imports.length) throw new Error(JSON.stringify(result.metafile.outputs[outfile].imports));
writeFileSync(root + outfile, result.outputFiles[0].contents);
