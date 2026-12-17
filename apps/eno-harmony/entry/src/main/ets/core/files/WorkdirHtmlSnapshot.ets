import { util } from '@kit.ArkTS';
import { readStr, recordOrEmpty } from '../tasks/TaskModels';
import { safeWorkdirRelative, WorkdirRequest } from './WorkdirFiles';
import { HTML_SNAPSHOT_MAX_ENTRIES, snapshotFiles, withSnapshotHtmlCsp } from '../settings/display';

const MIME: Record<string, string> = {
  'html': 'text/html', 'htm': 'text/html', 'css': 'text/css', 'js': 'text/javascript', 'mjs': 'text/javascript',
  'json': 'application/json', 'wasm': 'application/wasm', 'svg': 'image/svg+xml', 'png': 'image/png',
  'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'gif': 'image/gif', 'webp': 'image/webp', 'ico': 'image/x-icon',
  'woff': 'font/woff', 'woff2': 'font/woff2', 'ttf': 'font/ttf', 'otf': 'font/otf',
  'mp4': 'video/mp4', 'webm': 'video/webm', 'mp3': 'audio/mpeg', 'wav': 'audio/wav', 'txt': 'text/plain'
};

export class WorkdirHtmlAsset {
  mime: string = '';
  body: string = '';
  bytes: ArrayBuffer | null = null;
}

export function snapshotPath(origin: string, raw: string, document: boolean): string {
  if (!raw.startsWith(origin)) return '';
  const path = raw.slice(origin.length).split(/[?#]/, 1)[0];
  try {
    const parts = path.split('/').map((item: string): string => decodeURIComponent(item));
    if (!parts[parts.length - 1]) parts[parts.length - 1] = 'index.html';
    if (parts.some((part: string): boolean => !part || part.startsWith('.') || /[\/\\:\0\r\n]/.test(part))) return '';
    const decoded = parts.join('/');
    if (document && !/\.html?$/i.test(decoded)) return '';
    return decoded;
  } catch (_) { return ''; }
}

type Reader = (request: WorkdirRequest) => Promise<Object | undefined>;

export class WorkdirHtmlSnapshot {
  origin: string = 'https://' + util.generateRandomUUID() + '.cindy-file-preview.invalid/';
  entry: string = '';
  private root: string;
  private base: string;
  private read: Reader;
  private binary: (path: string) => Promise<ArrayBuffer>;
  private current: () => boolean;
  private closed: boolean = false;
  private pending: Map<string, Promise<WorkdirHtmlAsset>> = new Map();
  private files: Set<string> = new Set();

  constructor(root: string, entry: string, read: Reader, binary: (path: string) => Promise<ArrayBuffer>,
    current: () => boolean) {
    this.root = root;
    this.read = read;
    this.binary = binary;
    this.current = current;
    const start = entry.lastIndexOf('/') + 1;
    this.base = entry.slice(0, start);
    this.entry = this.origin + encodeURIComponent(entry.slice(start));
  }

  close(): void {
    this.closed = true;
    this.pending.clear();
    this.files.clear();
  }

  active(): boolean { return !this.closed && this.current(); }

  async prepare(entry: string): Promise<void> {
    const caps = recordOrEmpty(await this.read(new WorkdirRequest('caps', this.root)));
    if (caps['ok'] !== true || caps['completeDirectoryListing'] !== true) throw new Error('COMPLETE_DIRECTORY_LISTING_UNSUPPORTED');
    const paths = await snapshotFiles(entry.slice(this.base.length), this.base, (directory: string) => {
      const request = new WorkdirRequest('listDir', this.root, directory ? this.base + directory : this.base.slice(0, -1));
      request.showIgnoredDirs = true;
      request.maxEntries = HTML_SNAPSHOT_MAX_ENTRIES;
      return this.read(request);
    }, () => this.active());
    this.files = new Set(paths);
    await this.resource(this.entry, true);
  }

  private async materialize(relative: string): Promise<WorkdirHtmlAsset> {
    const path = this.base + relative;
    const asset = new WorkdirHtmlAsset();
    asset.mime = MIME[path.slice(path.lastIndexOf('.') + 1).toLowerCase()] ?? 'application/octet-stream';
    if (asset.mime.startsWith('text/') || asset.mime === 'application/json' || asset.mime === 'image/svg+xml') {
      const result = recordOrEmpty(await this.read(new WorkdirRequest('readFile', this.root, path)));
      const payload = recordOrEmpty(result['data']);
      if (result['ok'] !== true || payload['truncated'] === true) throw new Error('HTML_PREVIEW_UNAVAILABLE');
      const text = readStr(payload, 'content');
      asset.body = asset.mime === 'text/html' ? withSnapshotHtmlCsp(text) : text;
    } else asset.bytes = await this.binary(path);
    if (!this.active()) throw new Error('OWNER_CHANGED');
    return asset;
  }

  async resource(raw: string, document: boolean): Promise<WorkdirHtmlAsset> {
    const relative = snapshotPath(this.origin, raw, document);
    if (!this.files.has(relative) || !this.active()) throw new Error('NOT_FOUND');
    let task = this.pending.get(relative);
    if (!task) {
      task = this.materialize(relative).catch((error: Error): WorkdirHtmlAsset => {
        this.pending.delete(relative);
        throw error;
      });
      this.pending.set(relative, task);
    }
    return task;
  }
}

export async function buildWorkdirHtmlSnapshot(root: string, entry: string, read: Reader,
  readBinary: (path: string) => Promise<ArrayBuffer>, current: () => boolean): Promise<WorkdirHtmlSnapshot> {
  if (!safeWorkdirRelative(entry)) throw new Error('HTML_PREVIEW_UNAVAILABLE');
  const snapshot = new WorkdirHtmlSnapshot(root, entry, read, readBinary, current);
  await snapshot.prepare(entry);
  return snapshot;
}
