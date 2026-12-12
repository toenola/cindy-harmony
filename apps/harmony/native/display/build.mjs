import {build} from '../../.cache/view/node_modules/esbuild/lib/main.js';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
await build({absWorkingDir:root,bundle:true,platform:'neutral',target:'es2020',format:'esm',minify:true,legalComments:'none',
  stdin:{loader:'ts',resolveDir:root,contents:`
export { HTML_SNAPSHOT_MAX_ENTRIES } from '../mobile/src/session/htmlDirectorySnapshot';
import { collectHtmlSnapshot } from '../mobile/src/session/htmlDirectorySnapshot';
export async function snapshotFiles(entry, base, list, active) {
  const files = await collectHtmlSnapshot(entry, async directory => {
    const rows = await list(directory);
    return Array.isArray(rows) ? rows.map(row => ({
      ...row, relPath: row?.relPath?.startsWith(base) ? row.relPath.slice(base.length) : null
    })) : rows;
  }, { get aborted() { return !active(); } });
  return files.map(file => file.relPath);
}
export { HTML_SNAPSHOT_CSP, withSnapshotHtmlCsp } from '../../packages/maker-shared/src/htmlPreviewCsp';
export { parseUserBubblePreference, userBubbleSeed, bubbleHueColor, resolveUserBubbleColors, USER_BUBBLE_PRESETS } from '../../packages/maker-shared/src/userBubbleAppearance';
export { resolveSystemLocale } from '../mobile/src/i18n/locale';
export { isClassicalReplyStyle, defaultClassicalReplyStyleFor } from '../../packages/maker-shared/src/classicalReply';
`},outfile:'entry/src/main/ets/core/settings/display.js'});
