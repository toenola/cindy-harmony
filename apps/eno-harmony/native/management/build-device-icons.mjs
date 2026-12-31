import { build } from '../../.cache/view/node_modules/esbuild/lib/main.js';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const lucide = root + '.cache/icons/node_modules/lucide-static/icons/';
const media = root + 'entry/src/main/resources/base/media/';
const bundled = await build({ entryPoints: [root + '../../packages/maker-shared/src/deviceIcons.ts'], bundle: true,
  format: 'esm', write: false });
const { DEVICE_HARDWARE_GLYPHS } = await import('data:text/javascript;base64,'
  + Buffer.from(bundled.outputFiles[0].contents).toString('base64'));
const mobile = readFileSync(root + '../mobile/src/device-link/MobileDeviceIcon.tsx', 'utf8');
const mark = name => new RegExp('const ' + name + "_MARK =\\s*'([^']+)'").exec(mobile)[1];
const STROKE = 1.75;
const ROLE_SCALE = 0.92;

function save(id, body, viewBox = '0 0 24 24') {
  const [x, y, width, height] = viewBox.split(' ').map(Number);
  const placed = x === 0 && y === 0 ? body : `<g transform="translate(${-x} ${-y})">${body}</g>`;
  writeFileSync(media + 'device_icon_' + id.replaceAll('-', '_') + '.svg',
    `<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 ${width} ${height}">${placed}</svg>\n`);
}

const line = d => `<path d="${d}" fill="none" fill-opacity="0" stroke="#000000" stroke-width="${STROKE}" stroke-linecap="round" stroke-linejoin="round"/>`;
for (const [id, glyph] of Object.entries(DEVICE_HARDWARE_GLYPHS)) {
  save(id, [
    glyph.line ? line(glyph.line) : '',
    glyph.solid ? `<path d="${glyph.solid}" fill="#000000" fill-rule="evenodd"/>` : '',
    glyph.mark ? `<path d="${glyph.mark}" fill="#000000"${glyph.embolden
      ? ` stroke="#000000" stroke-width="${glyph.embolden}" stroke-linejoin="round"` : ''}/>` : '',
  ].join(''), glyph.viewBox);
}
save('apple', `<path d="${mark('APPLE')}" fill="#000000"/>`, '16.4 13.9 23.2 23.2');
save('linux', `<path d="${mark('LINUX')}" fill="#000000"/>`, '-2.6 -2.6 29.2 29.2');
save('android', `<path d="${mark('ANDROID')}" fill="#000000"/>`, '-2 -2 28 28');
save('windows', `<path d="${mark('WINDOWS')}" fill="#000000"/>`);

const roles = { home: 'house', building: 'building-2', briefcase: 'briefcase', globe: 'globe', sparkles: 'sparkles',
  rocket: 'rocket', wrench: 'wrench', shield: 'shield', bot: 'bot', gamepad: 'gamepad-2' };
const inset = 12 * (1 / ROLE_SCALE - 1);
const extent = Number((24 / ROLE_SCALE).toFixed(3));
for (const [id, name] of Object.entries(roles)) {
  const inner = /<svg[^>]*>([\s\S]*)<\/svg>/.exec(readFileSync(lucide + name + '.svg', 'utf8'))[1]
    .replace(/\s+/g, ' ').trim();
  save(id, `<g fill="none" fill-opacity="0" stroke="#000000" stroke-width="${STROKE}" stroke-linecap="round" stroke-linejoin="round">${inner}</g>`,
    `${-Number(inset.toFixed(3))} ${-Number(inset.toFixed(3))} ${extent} ${extent}`);
}
