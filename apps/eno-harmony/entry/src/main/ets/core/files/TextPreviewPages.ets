const PAGE_BYTES: number = 64 * 1024;
const LINE_LOOKAHEAD: number = 2048;
const MAX_ROW_CHARACTERS: number = 4096;
const MAX_SEARCH_MATCHES: number = 200;

export interface TextPageSource {
  size: number;
  read: (position: number, length: number) => Promise<Uint8Array>;
  decode: (bytes: Uint8Array) => string;
  release: () => void;
}

export class TextPreviewPages {
  readonly count: number;
  first: string = '';
  private readonly source: TextPageSource;
  private lineCounts: number[] = [];

  constructor(source: TextPageSource) {
    this.source = source;
    this.count = Math.max(1, Math.ceil((source.size - LINE_LOOKAHEAD) / PAGE_BYTES));
  }

  static async open(source: TextPageSource): Promise<TextPreviewPages> {
    const pages = new TextPreviewPages(source);
    pages.first = await pages.load(0);
    return pages;
  }

  release(): void {
    this.source.release();
  }

  read(index: number): Promise<string> {
    return index === 0 ? Promise.resolve(this.first) : this.load(index);
  }

  private async load(index: number): Promise<string> {
    const position = index * PAGE_BYTES;
    const size = this.source.size;
    if (!Number.isSafeInteger(index) || index < 0 || index >= this.count || size <= 0) throw new Error('INVALID_DOCUMENT_PAGE');
    const length = Math.min(size - position, PAGE_BYTES + LINE_LOOKAHEAD);
    const bytes = await this.source.read(position, length);
    if (bytes.byteLength !== length) throw new Error('PREVIEW_CHANGED');
    const start = index === 0 ? 0 : pageBoundary(bytes, 0);
    const end = size - position <= PAGE_BYTES + LINE_LOOKAHEAD ? length : pageBoundary(bytes, PAGE_BYTES);
    const text = this.source.decode(bytes.slice(start, end));
    return index === 0 && text.charCodeAt(0) === 0xfeff ? text.slice(1) : text;
  }

  async firstLine(index: number): Promise<number> {
    for (let page = this.lineCounts.length; page < index; page++) {
      const count = newlineCount(await this.read(page));
      this.lineCounts[page] = count;
    }
    return this.lineCounts.slice(0, index).reduce((line: number, count: number): number => line + count, 1);
  }
}

export interface TextPageRow {
  text: string;
  continued: boolean;
}

export interface TextPageMatch {
  page: number;
  row: number;
}

export interface TextPageSearchResult {
  matches: TextPageMatch[];
  truncated: boolean;
}

export interface TextPageLine {
  page: number;
  row: number;
  text: string;
  firstLine: number;
}

export function isBinaryPreviewText(text: string): boolean {
  return /[\x00-\x08\x0B\x0E-\x1F]/.test(text);
}

function pageBoundary(bytes: Uint8Array, offset: number): number {
  if (offset >= bytes.length) return bytes.length;
  const end = Math.min(bytes.length, offset + LINE_LOOKAHEAD);
  for (let index = offset; index < end; index++) {
    if (bytes[index] === 10) return index + 1;
  }
  let next = offset;
  while (next < offset + 3 && (bytes[next] & 0xc0) === 0x80) next++;
  return next;
}

function newlineCount(text: string): number {
  let count = 0;
  for (let index = 0; index < text.length; index++) {
    if (text.charCodeAt(index) === 10) count++;
  }
  return count;
}

export function textPageRows(text: string): TextPageRow[] {
  const rows: TextPageRow[] = [];
  for (const line of text.split(/\r?\n/)) {
    let start = 0;
    while (line.length - start > MAX_ROW_CHARACTERS) {
      const last = line.charCodeAt(start + MAX_ROW_CHARACTERS - 1);
      const end = start + (last >= 0xd800 && last <= 0xdbff ? MAX_ROW_CHARACTERS - 1 : MAX_ROW_CHARACTERS);
      rows.push({ text: line.slice(start, end), continued: start > 0 });
      start = end;
    }
    rows.push({ text: line.slice(start), continued: start > 0 });
  }
  return rows;
}

export function textPageLineNumbers(rows: TextPageRow[], firstLine: number, text: string): string[] {
  let line = firstLine;
  return rows.map((row: TextPageRow, index: number): string => {
    if (row.continued || (index === rows.length - 1 && row.text === '' && text.endsWith('\n'))) return '';
    return String(line++);
  });
}

export async function locateTextPageLine(pages: TextPreviewPages, target: number,
  current: () => boolean): Promise<TextPageLine | null> {
  if (!Number.isSafeInteger(target) || target <= 0) return null;
  for (let page = 0; page < pages.count; page++) {
    const text = await pages.read(page);
    const firstLine = await pages.firstLine(page);
    if (!current()) return null;
    const rows = textPageRows(text);
    const row = textPageLineNumbers(rows, firstLine, text).indexOf(String(target));
    if (row >= 0) return { page, row, text, firstLine };
    if (page === pages.count - 1 && text.endsWith('\n') && firstLine + newlineCount(text) === target) {
      return { page, row: rows.length - 1, text, firstLine };
    }
  }
  return null;
}

export function foldSearchText(text: string): string {
  return text.toLowerCase().replace(/ς/g, 'σ');
}

class SearchPart {
  readonly page: number;
  readonly row: number;
  readonly text: string;

  constructor(page: number, row: number, text: string) {
    this.page = page;
    this.row = row;
    this.text = text;
  }
}

export async function searchTextPages(pages: TextPreviewPages, query: string, current: () => boolean,
  limit: number = MAX_SEARCH_MATCHES): Promise<TextPageSearchResult> {
  const needle = foldSearchText(query);
  const result: TextPageSearchResult = { matches: [], truncated: false };
  if (!needle) return result;
  let parts: SearchPart[] = [];
  let following = 0;
  const decide = (): boolean => {
    const part = parts.shift() as SearchPart;
    const rest = parts.map((next: SearchPart): string => next.text).join('').slice(0, needle.length - 1);
    const hit = (part.text + rest).indexOf(needle);
    if (hit >= 0 && hit < part.text.length) {
      if (result.matches.length >= limit) return false;
      result.matches.push({ page: part.page, row: part.row });
    }
    if (parts.length > 0) following -= parts[0].text.length;
    return true;
  };
  const finishLine = (): boolean => {
    while (parts.length > 0) {
      if (!decide()) return false;
    }
    following = 0;
    return true;
  };
  let lineOpen = false;
  for (let page = 0; page < pages.count; page++) {
    const text = await pages.read(page);
    if (!current()) return result;
    const rows = textPageRows(text);
    for (let row = 0; row < rows.length; row++) {
      if (!rows[row].continued && !(row === 0 && lineOpen) && !finishLine()) {
        result.truncated = true;
        return result;
      }
      const part = new SearchPart(page, row, foldSearchText(rows[row].text));
      if (parts.length > 0) following += part.text.length;
      parts.push(part);
      while (parts.length > 1 && following >= needle.length - 1) {
        if (!decide()) {
          result.truncated = true;
          return result;
        }
      }
    }
    lineOpen = !text.endsWith('\n');
  }
  result.truncated = !finishLine();
  return result;
}
