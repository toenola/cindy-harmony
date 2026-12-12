import {build} from '../../.cache/view/node_modules/esbuild/lib/main.js'
import {resolve} from 'node:path'
import {fileURLToPath} from 'node:url'
const root=fileURLToPath(new URL('../../', import.meta.url))
await build({absWorkingDir:root,entryPoints:['native/management/settings.ts'],bundle:true,platform:'neutral',format:'esm',target:'es2020',minify:true,legalComments:'none',
  alias:{'@cindy/device-link':'./native/management/settingsLink.ts'},nodePaths:[resolve(root,'.cache/view/node_modules')],
  plugins:[{name:'cancel',setup(b){b.onLoad({filter:/pluginAuthorizationController\.ts$/},async({path})=>({
    loader:'ts',contents:"import { LocalAbortController as AbortController } from '"+resolve(root,'native/management/settings.ts')+"';\n"+await (await import('node:fs/promises')).readFile(path,'utf8')
  }))}}],
  banner:{js:"import arkUrl from '@ohos.url';import arkUtil from '@ohos.util';class TextEncoder{encode(value){return new arkUtil.TextEncoder().encodeInto(value)}}const URL=arkUrl.URL,atob=v=>String.fromCharCode(...new arkUtil.Base64Helper().decodeSync(v));"},
  outfile:'entry/src/main/ets/core/plugin-view/settings.js'})
