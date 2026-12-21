import { execFileSync } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
process.chdir(fileURLToPath(new URL('../..',import.meta.url)));
const build = (...args) => execFileSync(process.env.ESBUILD || 'esbuild', [...args, '--bundle','--minify','--legal-comments=none','--target=es2020'], {encoding:'utf8'});
const js = build('native/portable/desktopVideo.ts','--platform=browser',
  '--alias:@cindy/device-link=../../packages/device-link/src/remoteDesktopVideoRoute.ts');
const shell = build('../../packages/maker-shared/src/remote-desktop/mobileHtml.ts','--format=cjs');
const api = {};
new Function('module', shell)(api);
const template = api.exports.remoteDesktopViewerHtml('#111111','#ffffff',{});
const html = template.slice(0,template.indexOf('<script>')).replace(/\/\*[\s\S]*?\*\//g,'') +
  '<script>' + js.replaceAll('</script', '<\\/script') + '</script></body></html>';
const dir = 'entry/src/main/resources/rawfile/desktop';
mkdirSync(dir,{recursive:true});
writeFileSync(dir+'/video.html',html);
