import { describe, expect, it } from '@ohos/hypium';
import { isBinaryPreviewText, locateTextPageLine, searchTextPages, TextPageMatch, textPageLineNumbers, textPageRows,
  TextPreviewPages } from '../main/ets/core/files/TextPreviewPages';

const PAGE: number = 64 * 1024;

class PageSourceProbe {
  released: number = 0;
  reads: number[] = [];
}

function utf8Bytes(text: string): Uint8Array {
  const bytes: number[] = [];
  for (const character of text) {
    const code = character.codePointAt(0) as number;
    if (code < 0x80) bytes.push(code);
    else if (code < 0x800) bytes.push(0xc0 | code >> 6, 0x80 | code & 63);
    else if (code < 0x10000) bytes.push(0xe0 | code >> 12, 0x80 | code >> 6 & 63, 0x80 | code & 63);
    else bytes.push(0xf0 | code >> 18, 0x80 | code >> 12 & 63, 0x80 | code >> 6 & 63, 0x80 | code & 63);
  }
  return new Uint8Array(bytes);
}

function utf8Text(bytes: Uint8Array): string {
  const parts: string[] = [];
  let at = 0;
  while (at < bytes.length) {
    const lead = bytes[at];
    const size = lead < 0x80 ? 1 : lead >= 0xf0 ? 4 : lead >= 0xe0 ? 3 : lead >= 0xc0 ? 2 : 0;
    if (size === 0 || at + size > bytes.length) {
      parts.push('\ufffd');
      at += 1;
      continue;
    }
    let code = size === 1 ? lead : lead & (0xff >> size + 1);
    for (let next = 1; next < size; next++) code = code << 6 | bytes[at + next] & 63;
    parts.push(String.fromCodePoint(code));
    at += size;
  }
  return parts.join('');
}

async function openText(text: string, probe: PageSourceProbe = new PageSourceProbe()): Promise<TextPreviewPages> {
  const bytes = utf8Bytes(text);
  return TextPreviewPages.open({
    size: bytes.byteLength,
    read: async (position: number, length: number): Promise<Uint8Array> => {
      probe.reads.push(length);
      return bytes.slice(position, position + length);
    },
    decode: utf8Text,
    release: (): void => { probe.released += 1; },
  });
}

async function allPages(pages: TextPreviewPages): Promise<string[]> {
  const texts: string[] = [];
  for (let index = 0; index < pages.count; index++) texts.push(await pages.read(index));
  return texts;
}

function numberedLines(count: number): string {
  const lines: string[] = [];
  for (let index = 1; index <= count; index++) lines.push('line ' + index + ' ' + 'x'.repeat(40));
  return lines.join('\n') + '\n';
}

function positions(matches: TextPageMatch[]): string {
  return matches.map((match: TextPageMatch): string => match.page + ':' + match.row).join(',');
}

export default function v170TextPagesTests(): void {
  describe('v170TextPages', () => {
    it('reads a large text back whole while loading one bounded range per page', 0, async () => {
      const probe = new PageSourceProbe();
      const text = numberedLines(6000);
      const pages = await openText(text, probe);
      expect(pages.count > 3).assertTrue();
      const texts = await allPages(pages);
      expect(texts.join('') === text).assertTrue();
      expect(texts.slice(0, -1).every((page: string): boolean => page.endsWith('\n'))).assertTrue();
      expect(Math.max(...probe.reads) <= PAGE + 2048).assertTrue();
    });

    it('never cuts a multi-byte character when a line is longer than a page', 0, async () => {
      const text = 'a' + '汉😀'.repeat(30000);
      const texts = await allPages(await openText(text));
      expect(texts.length > 2).assertTrue();
      expect(texts.join('') === text).assertTrue();
      expect(texts.some((page: string): boolean => page.includes('\ufffd'))).assertFalse();
    });

    it('drops the byte order mark only at the start of the file', 0, async () => {
      expect((await openText('\ufeffhello')).first).assertEqual('hello');
    });

    it('splits very long lines without separating surrogate pairs or repeating the line number', 0, () => {
      const rows = textPageRows('a' + '😀'.repeat(3000) + '\r\nnext\n');
      expect(rows.map((row): number => row.text.length).join(',')).assertEqual('4095,1906,4,0');
      expect(textPageLineNumbers(rows, 7, 'text\n').join('|')).assertEqual('7||8|');
    });

    it('continues line numbers across pages and opens the page that holds a target line', 0, async () => {
      const pages = await openText(numberedLines(6000));
      const line = await locateTextPageLine(pages, 5000, (): boolean => true);
      if (line === null) throw new Error('EXPECTED_LINE');
      expect(line.page > 0).assertTrue();
      expect(textPageRows(line.text)[line.row].text.startsWith('line 5000 ')).assertTrue();
      expect(textPageLineNumbers(textPageRows(line.text), line.firstLine, line.text)[line.row]).assertEqual('5000');
      expect(await locateTextPageLine(pages, 6002, (): boolean => true)).assertNull();
      expect(await locateTextPageLine(pages, 5000, (): boolean => false)).assertNull();
    });

    it('finds matches across long-line segments and page boundaries once', 0, async () => {
      const segment = 'a'.repeat(4094) + 'needle' + 'b'.repeat(10);
      expect(positions((await searchTextPages(await openText(segment), 'NEEDLE', (): boolean => true)).matches)).assertEqual('0:0');
      const crossing = 'c'.repeat(PAGE - 3) + 'needle' + 'd'.repeat(PAGE);
      const pages = await openText(crossing);
      const first = textPageRows(pages.first);
      expect(pages.first.endsWith('nee')).assertTrue();
      expect(positions((await searchTextPages(pages, 'needle', (): boolean => true)).matches)).assertEqual('0:' + (first.length - 1));
    });

    it('does not join separate lines and folds case the same way in every segment', 0, async () => {
      const pages = await openText('need\nle\nΟΔΟΣ\nοδος');
      expect(positions((await searchTextPages(pages, 'needle', (): boolean => true)).matches)).assertEqual('');
      expect(positions((await searchTextPages(pages, 'οδοσ', (): boolean => true)).matches)).assertEqual('0:2,0:3');
    });

    it('marks results as incomplete past the limit and stops when the query changes', 0, async () => {
      const pages = await openText(numberedLines(6000));
      const limited = await searchTextPages(pages, 'line', (): boolean => true, 5);
      expect(limited.matches.length).assertEqual(5);
      expect(limited.truncated).assertTrue();
      const exact = await searchTextPages(await openText('one\none\n'), 'one', (): boolean => true, 2);
      expect(exact.truncated).assertFalse();
      expect((await searchTextPages(pages, 'line', (): boolean => false)).matches.length).assertEqual(0);
    });

    it('reports a file that shrank while it was open and passes release to its owner', 0, async () => {
      const probe = new PageSourceProbe();
      const bytes = utf8Bytes(numberedLines(3000));
      const pages = await TextPreviewPages.open({
        size: bytes.byteLength,
        read: async (position: number, length: number): Promise<Uint8Array> =>
          position === 0 ? bytes.slice(0, length) : bytes.slice(position, position + 10),
        decode: utf8Text,
        release: (): void => { probe.released += 1; },
      });
      let failure = '';
      try { await pages.read(1); } catch (error) { failure = (error as Error).message; }
      expect(failure).assertEqual('PREVIEW_CHANGED');
      pages.release();
      expect(probe.released).assertEqual(1);
    });

    it('recognizes binary content', 0, () => {
      expect(isBinaryPreviewText('a\u0000b')).assertTrue();
      expect(isBinaryPreviewText('a\tb\r\n')).assertFalse();
    });
  });
}
