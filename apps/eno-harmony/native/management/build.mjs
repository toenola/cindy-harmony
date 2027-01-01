import { build } from '../../.cache/view/node_modules/esbuild/lib/main.js';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('../../', import.meta.url));
await build({ absWorkingDir: root, entryPoints: ['native/management/index.ts'], bundle: true, platform: 'neutral',
  format: 'esm', target: 'es2020', minify: true, legalComments: 'none',
  plugins: [{ name: 'harmony-route', setup(build) {
    build.onResolve({filter:/^\.\/selfHostedRelayRouting$/}, () => ({
      path: fileURLToPath(new URL('./route.ts', import.meta.url))
    }));
  }}],
  alias: {
    '@cindy/model-providers/branding': '../../packages/model-providers/src/providerBranding.ts',
    'expo-crypto': './native/management/uuid.ts',
    '@cindy/device-link': './native/management/link.ts',
    '@cindy/device-link-protocol': '../../packages/device-link-protocol/src/index.ts',
    '@cindy/auth-client': '../../packages/auth-client/src/accountMetadata.ts',
    '@cindy/maker-shared/remote-access-scope': '../../packages/maker-shared/src/remoteAccessScope.ts',
    '@cindy/maker-shared/device-list': '../../packages/maker-shared/src/deviceList.ts',
    '@cindy/plugin-protocol': '../../packages/plugin-protocol/src/toolUi.ts',
    '@/auth/authOwnerGeneration': '../mobile/src/auth/authOwnerGeneration.ts',
    '@/device-link/remoteResources': './native/management/link.ts',
  }, outfile: 'entry/src/main/ets/core/management/portable.js' });
await build({ absWorkingDir: root, entryPoints: ['native/management/voice.ts'], bundle: true, platform: 'neutral',
  alias: { '@cindy/device-link': '../../packages/device-link/src/voiceCall.ts' },
  format: 'esm', target: 'es2020', minify: true, legalComments: 'none',
  outfile: 'entry/src/main/ets/core/voice-call/voiceSettings.js' });
