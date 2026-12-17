import {build} from '../../.cache/view/node_modules/esbuild/lib/main.js';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
const mobile=await readFile(new URL('../../../mobile/src/device-link/agentNetLan.ts',import.meta.url),'utf8');
const source=mobile.slice(mobile.indexOf('interface Beacon')).replace('export function mobileAgentNetDiscovery','function mobileAgentNetDiscovery');
await build({absWorkingDir:root,bundle:true,platform:'neutral',target:'es2020',format:'esm',minify:true,legalComments:'none',
  alias:{'@cindy/device-link':'../../packages/device-link/src/index.ts','@cindy/device-link-protocol':'../../packages/device-link-protocol/src/index.ts'},
  stdin:{loader:'ts',resolveDir:root,contents:`
import {fromBase64Url,toBase64Url,utf8,decodeUtf8} from '../../packages/agent-net/src/portableBytes';
export function discovery(options,command,guard,createNative){
  let agentNetNative=createNative();
  const identity=command({op:'identity'});
  const signer={identity,random:async()=>command({op:'random'}),sign:async text=>command({op:'sign',text})};
  const mobileRelayAuthCrypto={ed25519Verify:(key,text,sig)=>command({op:'verify',key:toBase64Url(key),
    text:decodeUtf8(text),signature:toBase64Url(sig)})===true};
  ${source}
  let lan=mobileAgentNetDiscovery(options,signer,guard);
  let closed=false;
  return {start:()=>lan.start(),close(){closed=true;lan.close()},updatePort(port){
    if(closed||options.port===port)return;
    lan.close();options.port=port;agentNetNative=createNative();
    lan=mobileAgentNetDiscovery(options,signer,guard);
    lan.start();
  }};
}`},outfile:'entry/src/main/ets/core/device-link/portable/discovery.js'});
