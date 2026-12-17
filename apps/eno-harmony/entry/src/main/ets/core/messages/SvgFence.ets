export const SVG_FENCE_MAX_SOURCE_LENGTH = 200000;
export const SVG_FENCE_MAX_ELEMENTS = 5000;

export class SvgFenceResult {
  ok: boolean = false;
  svg: string = '';
  lossy: boolean = false;
  width: number = 0;
  height: number = 0;
}

const SVG_NAMESPACE = 'http://www.w3.org/2000/svg';
const XLINK_NAMESPACE = 'http://www.w3.org/1999/xlink';

const ALLOWED_ELEMENTS: Set<string> = new Set<string>([
  'svg', 'g', 'defs', 'use', 'path', 'rect', 'circle', 'ellipse', 'line', 'polyline', 'polygon',
  'linearGradient', 'radialGradient', 'stop', 'clipPath', 'mask', 'pattern', 'filter',
  'feOffset', 'feGaussianBlur', 'feBlend', 'feComposite', 'feColorMatrix', 'feFlood', 'image',
]);

const SILENT_ELEMENTS: Set<string> = new Set<string>(['title', 'desc', 'metadata']);

const ALLOWED_ATTRIBUTES: Set<string> = new Set<string>([
  'id', 'x', 'y', 'x1', 'y1', 'x2', 'y2', 'cx', 'cy', 'r', 'rx', 'ry', 'fx', 'fy', 'fr', 'width', 'height',
  'd', 'points', 'viewBox', 'preserveAspectRatio', 'version', 'fill', 'fill-rule', 'fill-opacity',
  'stroke', 'stroke-width', 'stroke-dasharray', 'stroke-dashoffset', 'stroke-linecap', 'stroke-linejoin',
  'stroke-miterlimit', 'stroke-opacity', 'opacity', 'transform', 'clip-path', 'clip-rule', 'mask', 'filter',
  'offset', 'stop-color', 'stop-opacity', 'gradientUnits', 'gradientTransform', 'spreadMethod',
  'patternUnits', 'patternContentUnits', 'patternTransform', 'maskUnits', 'maskContentUnits', 'clipPathUnits',
  'filterUnits', 'primitiveUnits', 'in', 'in2', 'result', 'dx', 'dy', 'stdDeviation', 'edgeMode', 'mode',
  'operator', 'k1', 'k2', 'k3', 'k4', 'type', 'values', 'flood-color', 'flood-opacity', 'display',
  'visibility', 'color', 'style', 'href', 'xlink:href',
]);

const SAFE_STYLE_PROPERTIES: Set<string> = new Set<string>([
  'fill', 'fill-rule', 'fill-opacity', 'stroke', 'stroke-width', 'stroke-dasharray', 'stroke-dashoffset',
  'stroke-linecap', 'stroke-linejoin', 'stroke-miterlimit', 'stroke-opacity', 'opacity', 'stop-color',
  'stop-opacity', 'display', 'visibility', 'color', 'clip-path', 'clip-rule', 'mask', 'filter',
  'flood-color', 'flood-opacity', 'transform',
]);

const TAG_PATTERN = /^<(\/?)([A-Za-z][\w.:-]*)((?:\s+[A-Za-z_:][\w.:-]*\s*=\s*(?:"[^"<]*"|'[^'<]*'))*)\s*(\/?)>/;
const ATTRIBUTE_PATTERN = /([A-Za-z_:][\w.:-]*)\s*=\s*(?:"([^"<]*)"|'([^'<]*)')/g;
const ENTITY_PATTERN = /&(?!(?:amp|lt|gt|quot|apos|#\d{1,7}|#x[0-9A-Fa-f]{1,6});)/;
const EMBEDDED_IMAGE_PATTERN = /^data:image\/(?:png|jpe?g|webp|gif|bmp);base64,[A-Za-z0-9+/=\s]+$/;

class SvgOpenElement {
  name: string = '';
  emitted: boolean = false;
}

export class SvgFenceCache {
  private source: string = '';
  private closed: boolean = false;
  private result: SvgFenceResult = new SvgFenceResult();

  read(source: string, closed: boolean): SvgFenceResult {
    if (this.source !== source || this.closed !== closed) {
      this.source = source;
      this.closed = closed;
      this.result = closed ? sanitizeSvgFence(source) : new SvgFenceResult();
    }
    return this.result;
  }
}

export function svgFenceLanguage(lang: string): boolean {
  return lang.trim().toLowerCase() === 'svg';
}

export function sanitizeSvgFence(source: string): SvgFenceResult {
  const out = new SvgFenceResult();
  const text = source.trim();
  if (text.length === 0 || text.length > SVG_FENCE_MAX_SOURCE_LENGTH) return out;
  const parts: string[] = [];
  const stack: SvgOpenElement[] = [];
  let skipDepth = -1;
  let rootClosed = false;
  let elements = 0;
  let index = 0;
  while (index < text.length) {
    const next = text.indexOf('<', index);
    if (next < 0) {
      if (text.slice(index).trim().length > 0 && stack.length === 0) return out;
      break;
    }
    if (stack.length === 0 && text.slice(index, next).trim().length > 0) return out;
    const rest = text.slice(next);
    if (rest.startsWith('<!--')) {
      const end = rest.indexOf('-->');
      if (end < 0) return out;
      index = next + end + 3;
      continue;
    }
    if (rest.startsWith('<![CDATA[')) {
      const end = rest.indexOf(']]>');
      if (end < 0 || stack.length === 0) return out;
      index = next + end + 3;
      continue;
    }
    if (rest.startsWith('<?')) {
      const end = rest.indexOf('?>');
      if (end < 0 || parts.length > 0) return out;
      index = next + end + 2;
      continue;
    }
    if (rest.startsWith('<!')) {
      const end = rest.indexOf('>');
      if (end < 0 || parts.length > 0 || rest.slice(0, end).includes('[')) return out;
      index = next + end + 1;
      continue;
    }
    const tag = TAG_PATTERN.exec(rest);
    if (tag === null) return out;
    index = next + tag[0].length;
    const closing = tag[1] === '/';
    const name = tag[2];
    const selfClosing = tag[4] === '/';
    if (closing) {
      const open = stack.pop();
      if (open === undefined || open.name !== name || selfClosing) return out;
      if (skipDepth === stack.length) skipDepth = -1;
      if (open.emitted) parts.push(`</${name}>`);
      if (stack.length === 0) rootClosed = true;
      continue;
    }
    if (rootClosed) return out;
    if (stack.length === 0 && name !== 'svg') return out;
    elements += 1;
    if (elements > SVG_FENCE_MAX_ELEMENTS) return out;
    const isRoot = stack.length === 0;
    let emitted = false;
    if (skipDepth < 0) {
      if (ALLOWED_ELEMENTS.has(name)) {
        const element = sanitizedElement(name, tag[3], isRoot, out);
        if (element === null) return out;
        if (element.length > 0) {
          parts.push(selfClosing ? element.slice(0, -1) + '/>' : element);
          emitted = !selfClosing;
        } else {
          out.lossy = true;
          if (!selfClosing) skipDepth = stack.length;
        }
      } else {
        if (!SILENT_ELEMENTS.has(name)) out.lossy = true;
        if (!selfClosing) skipDepth = stack.length;
      }
    }
    if (!selfClosing) {
      const open = new SvgOpenElement();
      open.name = name;
      open.emitted = emitted;
      stack.push(open);
    } else if (isRoot) {
      rootClosed = true;
    }
  }
  if (!rootClosed || stack.length > 0 || parts.length === 0) return out;
  out.svg = parts.join('');
  out.ok = true;
  return out;
}

function sanitizedElement(name: string, attributeSource: string, isRoot: boolean, out: SvgFenceResult): string | null {
  const attributes: string[] = [];
  let hasHref = false;
  ATTRIBUTE_PATTERN.lastIndex = 0;
  let match = ATTRIBUTE_PATTERN.exec(attributeSource);
  while (match !== null) {
    const key = match[1];
    const raw = match[2] !== undefined ? match[2] : (match[3] ?? '');
    match = ATTRIBUTE_PATTERN.exec(attributeSource);
    if (ENTITY_PATTERN.test(raw)) return null;
    const value = decodeEntities(raw);
    if (key === 'xmlns') {
      if (value !== SVG_NAMESPACE) return null;
      continue;
    }
    if (key === 'xmlns:xlink') {
      if (value !== XLINK_NAMESPACE) return null;
      continue;
    }
    if (!ALLOWED_ATTRIBUTES.has(key)) {
      if (/^on/i.test(key)) out.lossy = true;
      continue;
    }
    if (key === 'href' || key === 'xlink:href') {
      const safe = name === 'image' ? EMBEDDED_IMAGE_PATTERN.test(value) : /^#[\w.:-]+$/.test(value);
      if (!safe) {
        out.lossy = true;
        continue;
      }
      hasHref = true;
      attributes.push(`${key === 'xlink:href' ? 'href' : key}="${escapeAttribute(value)}"`);
      continue;
    }
    const cleaned = key === 'style' ? sanitizedStyle(value, out) : sanitizedValue(value, out);
    if (cleaned.length === 0) continue;
    attributes.push(`${key}="${escapeAttribute(cleaned)}"`);
    if (isRoot && (key === 'width' || key === 'height')) {
      const size = Number(/^\s*([\d.]+)\s*(?:px)?\s*$/.exec(cleaned)?.[1] ?? NaN);
      if (Number.isFinite(size) && size > 0) {
        if (key === 'width') out.width = size;
        else out.height = size;
      }
    }
    if (isRoot && key === 'viewBox' && (out.width <= 0 || out.height <= 0)) {
      const box = cleaned.trim().split(/[\s,]+/).map((part: string): number => Number(part));
      if (box.length === 4 && box[2] > 0 && box[3] > 0 && box.every((part: number): boolean => Number.isFinite(part))) {
        if (out.width <= 0) out.width = box[2];
        if (out.height <= 0) out.height = box[3];
      }
    }
  }
  if ((name === 'image' || name === 'use') && !hasHref) return '';
  if (isRoot) attributes.unshift(`xmlns="${SVG_NAMESPACE}"`);
  return `<${name}${attributes.length > 0 ? ' ' + attributes.join(' ') : ''}>`;
}

function sanitizedValue(value: string, out: SvgFenceResult): string {
  if (!/url\s*\(/i.test(value)) return value;
  const references = value.match(/url\s*\(([^)]*)\)/gi) ?? [];
  for (let i = 0; i < references.length; i++) {
    if (!/^url\s*\(\s*['"]?#[\w.:-]+['"]?\s*\)$/i.test(references[i])) {
      out.lossy = true;
      return '';
    }
  }
  return value;
}

function sanitizedStyle(value: string, out: SvgFenceResult): string {
  const declarations: string[] = [];
  const rules = value.split(';');
  for (let i = 0; i < rules.length; i++) {
    const rule = rules[i].trim();
    if (rule.length === 0) continue;
    const colon = rule.indexOf(':');
    const property = colon > 0 ? rule.slice(0, colon).trim().toLowerCase() : '';
    const content = colon > 0 ? rule.slice(colon + 1).trim() : '';
    if (!SAFE_STYLE_PROPERTIES.has(property) || /[@\\<>{}]|expression\s*\(/i.test(content)) {
      out.lossy = true;
      continue;
    }
    const cleaned = sanitizedValue(content, out);
    if (cleaned.length > 0) declarations.push(`${property}:${cleaned}`);
  }
  return declarations.join(';');
}

function decodeEntities(value: string): string {
  return value.replace(/&(amp|lt|gt|quot|apos|#\d{1,7}|#x[0-9A-Fa-f]{1,6});/g, (_all: string, entity: string): string => {
    if (entity === 'amp') return '&';
    if (entity === 'lt') return '<';
    if (entity === 'gt') return '>';
    if (entity === 'quot') return '"';
    if (entity === 'apos') return '\'';
    const code = entity.startsWith('#x') ? parseInt(entity.slice(2), 16) : parseInt(entity.slice(1), 10);
    return code > 0 && code <= 0x10FFFF ? String.fromCodePoint(code) : '';
  });
}

function escapeAttribute(value: string): string {
  return value.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}
