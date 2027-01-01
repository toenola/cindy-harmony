export const FILE_SHARE_BATCH_LIMIT = 20;

export type FileDelivery = 'explicit' | 'saved' | 'document';

export class DeliveredFile {
  url: string = '';
  path: string = '';
  title: string = '';
  name: string = '';
  bytes: number = 0;
  delivery: FileDelivery = 'explicit';
}

function toolFileUrl(path: string): string {
  return 'xdt-file://open?path=' + encodeURIComponent(path)
    .replace(/[()!'*]/g, (char: string): string => '%' + char.charCodeAt(0).toString(16).toUpperCase());
}

function absoluteToolFilePath(link: string): string {
  let path = '';
  if (link.startsWith('xdt-file:///')) {
    path = link.slice('xdt-file://'.length);
    try {
      path = decodeURIComponent(path);
    } catch (_error) {
      return path;
    }
  } else {
    const query = /^xdt-file:\/\/[^?#]*\?(?:[^#]*&)?path=([^&#]*)/.exec(link);
    if (!query) return '';
    try {
      path = decodeURIComponent(query[1].replace(/\+/g, ' '));
    } catch (_error) {
      return '';
    }
  }
  return path.startsWith('/') || /^[A-Za-z]:[\\/]/.test(path) ? path : '';
}

export function extractTurnFiles(toolName: string, text: string): DeliveredFile[] {
  const explicit = /^(?:(?:mcp[:.]|mcp__)?cindy(?:__|:|\.))?deliver_files$/.test(toolName);
  const document = /^(?:(?:mcp[:.]|mcp__)?cindy_docs(?:__|:|\.))?(?:make_docx|make_xlsx|make_pptx|render_pdf)$/.test(toolName);
  const saved = /^(?:(?:mcp[:.]|mcp__)?cindy(?:__|:|\.))?ghost_call$/.test(toolName);
  if (!text || (!explicit && !document && (!saved || !text.includes('xdt_saved_files')))) return [];
  let raw: Object;
  try {
    raw = JSON.parse(text) as Object;
  } catch (_error) {
    return [];
  }
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return [];
  const outer = raw as Record<string, Object>;
  const rawInner = outer['result'];
  const inner: Record<string, Object> = rawInner && typeof rawInner === 'object' && !Array.isArray(rawInner)
    ? rawInner as Record<string, Object> : {};
  if (outer['ok'] !== true || (outer['isError'] ?? inner['isError']) === true
    || (outer['success'] ?? inner['success']) === false) return [];
  const path = outer['path'] ?? inner['path'];
  let records = outer[explicit ? 'xdt_delivered_files' : 'xdt_saved_files'];
  if (document && typeof path === 'string') {
    const record: Record<string, Object> = { 'url': toolFileUrl(path) };
    const bytes = outer['bytes'] ?? inner['bytes'];
    if (typeof bytes === 'number') record['size'] = bytes;
    records = [record];
  }
  if (!Array.isArray(records)) return [];

  const delivery: FileDelivery = explicit ? 'explicit' : document ? 'document' : 'saved';
  const files: DeliveredFile[] = [];
  for (const item of (records as Object[]).slice(0, FILE_SHARE_BATCH_LIMIT)) {
    if (!item || typeof item !== 'object' || Array.isArray(item)) continue;
    const record = item as Record<string, Object>;
    const link = record['url'];
    if (typeof link !== 'string' || !link.startsWith('xdt-file://')) continue;
    const absolute = absoluteToolFilePath(link);
    if (!absolute || /^(?:[\\/]{2}|[\\/]\?\?[\\/])|[\x00\r\n]/.test(absolute)) continue;
    const segments = absolute.split(/[\\/]/);
    const name = segments[segments.length - 1];
    if (!name || name === '.' || name === '..') continue;
    const file = new DeliveredFile();
    file.url = link;
    file.path = absolute;
    file.name = name;
    const title = record['title'];
    file.title = typeof title === 'string' && title.trim() ? title.trim() : name;
    const bytes = record['size'];
    if (typeof bytes === 'number' && Number.isSafeInteger(bytes) && bytes > 0) file.bytes = bytes;
    file.delivery = delivery;
    files.push(file);
  }
  return files;
}

export function distinctDeliveredFiles(files: DeliveredFile[]): DeliveredFile[] {
  const byUrl = new Map<string, DeliveredFile>();
  for (const file of files.filter((entry: DeliveredFile): boolean => entry.delivery === 'explicit')
    .concat(files.filter((entry: DeliveredFile): boolean => entry.delivery !== 'explicit'))) {
    if (!byUrl.has(file.url)) byUrl.set(file.url, file);
  }
  return Array.from(byUrl.values());
}

export function safeShareName(value: string, suffix: string = ''): string {
  const original = value.replace(/[\u202A-\u202E\u2066-\u2069]/g, '').replace(/[\\/:*?"<>|\x00-\x1f]/g, '_').trim();
  if (!original || original === '.' || original === '..') throw new Error('INVALID_FILE_NAME');
  const dot = original.lastIndexOf('.');
  const base = dot > 0 ? original.slice(0, dot) : original;
  const tail = suffix + (dot > 0 ? original.slice(dot) : '');
  let remaining = 255;
  const fit = (part: string): string => {
    let end = 0;
    while (end < part.length) {
      const point = part.codePointAt(end) ?? 0;
      const size = point <= 0x7f ? 1 : point <= 0x7ff ? 2 : point <= 0xffff ? 3 : 4;
      if (size > remaining) break;
      remaining -= size;
      end += point > 0xffff ? 2 : 1;
    }
    return part.slice(0, end);
  };
  if (fit(tail) !== tail) throw new Error('INVALID_FILE_NAME');
  const prefix = fit(base);
  if (!prefix) throw new Error('INVALID_FILE_NAME');
  return prefix + tail;
}

export function distinctShareNames(files: DeliveredFile[]): string[] {
  const used = new Set<string>();
  return files.map((file: DeliveredFile): string => {
    const original = safeShareName(file.name || file.title);
    let name = original;
    for (let index = 2; used.has(name.normalize('NFC').toLowerCase()); index++) {
      name = safeShareName(original, ' (' + index + ')');
    }
    used.add(name.normalize('NFC').toLowerCase());
    return name;
  });
}
