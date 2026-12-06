import { hapTasks } from '@ohos/hvigor-ohos-plugin';
import { HvigorNode, HvigorPlugin } from '@ohos/hvigor';
import * as fs from 'fs';
import * as path from 'path';

// The native library is a git-ignored build product. Without it the HAP still builds but every self-hosted relay
// connection and join fails at runtime, so packaging stops here instead.
function requireAgentNetLibrary(): HvigorPlugin {
  return {
    pluginId: 'requireAgentNetLibrary',
    apply(node: HvigorNode) {
      node.registerTask({
        name: 'requireAgentNetLibrary',
        run: () => {
          if (!fs.existsSync(path.join(node.getNodePath(), 'libs', 'arm64-v8a', 'libcindy_agent_net.so'))) {
            throw new Error('missing entry/libs/arm64-v8a/libcindy_agent_net.so: copy it from the main checkout or run native/agent-net/build.sh --stage');
          }
        },
        postDependencies: ['default@ProcessLibs'],
      });
    },
  };
}

export default {
  system: hapTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: [requireAgentNetLibrary()] /* Custom plugin to extend the functionality of Hvigor. */
}
