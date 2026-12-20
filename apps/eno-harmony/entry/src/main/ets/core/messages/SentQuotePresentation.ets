import { markdownPlainText } from './MarkdownParser';

const SENT_MESSAGE_CHIP_MAX_CHARS = 24;
const SENT_MESSAGE_CHIP_SOURCE_MAX = 2000;
const RESIDUAL_IMAGE_MARKDOWN = /!\[([^\]\n]*)\]\([^)\n]*\)/g;
const RESIDUAL_MARKUP = /<img\b[^>\n]*>?|\b(?:cindy-media|cindy-oss-attach|xdt-[a-z0-9-]+):\/\/\S*|!\[/gi;
const CLUSTER_EXTEND = /^[\p{M}\u200D\uFE0E\uFE0F\u{1F3FB}-\u{1F3FF}\u{E0020}-\u{E007F}]$/u;
const REGIONAL_INDICATOR = /^[\u{1F1E6}-\u{1F1FF}]$/u;

function displayCharacters(text: string): string[] {
  const clusters: string[] = [];
  let joinNext = false;
  let regionalRun = 0;
  for (const codePoint of text) {
    const lastIndex = clusters.length - 1;
    const regional = REGIONAL_INDICATOR.test(codePoint);
    if (lastIndex >= 0 && (joinNext || CLUSTER_EXTEND.test(codePoint) || (regional && regionalRun % 2 === 1))) {
      clusters[lastIndex] += codePoint;
    } else {
      clusters.push(codePoint);
    }
    regionalRun = regional ? regionalRun + 1 : 0;
    joinNext = codePoint === '\u200D';
  }
  return clusters;
}

function chipSourcePrefix(text: string): string {
  if (text.length <= SENT_MESSAGE_CHIP_SOURCE_MAX) return text;
  const lineEnd = text.indexOf('\n', SENT_MESSAGE_CHIP_SOURCE_MAX);
  return lineEnd < 0 ? text : text.slice(0, lineEnd);
}

export function sentSessionMessageChipLabel(text: string): string {
  const compact = markdownPlainText(chipSourcePrefix(text))
    .replace(RESIDUAL_IMAGE_MARKDOWN, '$1').replace(RESIDUAL_MARKUP, '')
    .replace(/\s+/g, ' ').trim();
  const characters = displayCharacters(compact);
  return characters.length <= SENT_MESSAGE_CHIP_MAX_CHARS ? compact
    : characters.slice(0, SENT_MESSAGE_CHIP_MAX_CHARS - 1).join('').trimEnd() + '…';
}
