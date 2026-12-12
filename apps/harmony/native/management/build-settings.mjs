import {build,transform} from '../../.cache/view/node_modules/esbuild/lib/main.js'
import {readFile} from 'node:fs/promises'
import {resolve} from 'node:path'
import {fileURLToPath} from 'node:url'
const root=fileURLToPath(new URL('../../', import.meta.url))
await build({absWorkingDir:root,entryPoints:['native/management/settings.ts'],bundle:true,platform:'neutral',format:'esm',target:'es2020',minify:true,legalComments:'none',
  alias:{'@cindy/device-link':'./native/management/settingsLink.ts'},nodePaths:[resolve(root,'.cache/view/node_modules')],
  plugins:[{name:'settings',setup(b){
    b.onLoad({filter:/pluginSettingsBootstrap\.generated\.ts$/},async({path})=>{
      const source=await readFile(path,'utf8')
      const script=JSON.parse(source.slice(source.indexOf('=')+1).trim().replace(/;$/,''))
      const {code}=await transform(script,{minify:true,legalComments:'none',target:'es2020'})
      return {contents:'export const PLUGIN_SETTINGS_BOOTSTRAP = '+JSON.stringify(code)}
    })
    b.onLoad({filter:/pluginAuthorizationController\.ts$/},async({path})=>({
    loader:'ts',contents:"import { LocalAbortController as AbortController } from '"+resolve(root,'native/management/settings.ts')+"';\n"+await readFile(path,'utf8')
  }))}}],
  banner:{js:"import arkUrl from '@ohos.url';import arkUtil from '@ohos.util';class TextEncoder{encode(value){return new arkUtil.TextEncoder().encodeInto(value)}}const URL=arkUrl.URL,atob=v=>{const bytes=new arkUtil.Base64Helper().decodeSync(v);let text='';for(const byte of bytes)text+=String.fromCharCode(byte);return text};"},
  outfile:'entry/src/main/ets/core/plugin-view/settings.js'})
