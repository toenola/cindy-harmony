import {build} from '../../.cache/view/node_modules/esbuild/lib/main.js';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
const mobile=await readFile(new URL('../../../mobile/src/device-link/agentNetLan.ts',import.meta.url),'utf8');
const source=mobile.slice(mobile.indexOf('interface Beacon')).replace('export function mobileAgentNetDiscovery','function mobileAgentNetDiscovery');
await build({absWorkingDir:root,bundle:true,platform:'neutral',target:'es2020',format:'esm',minify:true,legalComments:'none',
  define:{'Platform.OS':'"harmony"'},
  alias:{'@cindy/device-link':'../../packages/device-link/src/index.ts','@cindy/device-link-protocol':'../../packages/device-link-protocol/src/index.ts'},
  stdin:{loader:'ts',resolveDir:root,contents:`
import {DiscoverySchedule} from '../../packages/agent-net/src/discovery';
import {fromBase64Url,toBase64Url,utf8,decodeUtf8} from '../../packages/agent-net/src/portableBytes';
export function discovery(options,command,guard,createNative){
  const agentNetNative=createNative();
  const getEffectiveAppState=()=>agentNetNative.foreground()?'active':'background';
  const subscribeAppForegroundState=listener=>agentNetNative.onForeground(active=>listener(active?'active':'background'));
  const identity=command({op:'identity'});
  const signer={identity,random:async()=>command({op:'random'}),sign:async text=>command({op:'sign',text})};
  const mobileRelayAuthCrypto={ed25519Verify:(key,text,sig)=>command({op:'verify',key:toBase64Url(key),
    text:decodeUtf8(text),signature:toBase64Url(sig)})===true};
  ${source}
  return mobileAgentNetDiscovery(options,signer,guard);
}`},outfile:'entry/src/main/ets/core/device-link/portable/discovery.js'});
