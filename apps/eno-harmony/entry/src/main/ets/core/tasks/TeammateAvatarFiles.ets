import { util } from '@kit.ArkTS';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';

const MAX_BYTES = 32 * 1024 * 1024;

export interface AvatarFiles {
  lookup(key: string): string;
  store(key: string, source: string): string;
  remove(key: string): void;
  clear(): void;
}

export class TeammateAvatarFiles implements AvatarFiles {
  private root: string;

  constructor(cacheDir: string) {
    this.root = cacheDir + '/teammate-avatars';
  }

  private path(key: string): string {
    const hash = cryptoFramework.createMd('SHA256');
    hash.updateSync({ data: new util.TextEncoder().encodeInto(key) });
    return this.root + '/' + Array.from(hash.digestSync().data)
      .map((byte: number): string => byte.toString(16).padStart(2, '0')).join('');
  }

  lookup(key: string): string {
    try {
      const path = this.path(key);
      return fileIo.accessSync(path) ? fileUri.getUriFromPath(path) : '';
    } catch (_error) {
      return '';
    }
  }

  store(key: string, source: string): string {
    const bytes = new util.Base64Helper().decodeSync(source.slice(source.indexOf(',') + 1));
    if (bytes.byteLength > MAX_BYTES) return source;
    if (!fileIo.accessSync(this.root)) fileIo.mkdirSync(this.root);
    const path = this.path(key);
    const temp = path + '.tmp';
    const file = fileIo.openSync(temp, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      if (fileIo.writeSync(file.fd, bytes.buffer) !== bytes.byteLength) throw new Error('AVATAR_WRITE_FAILED');
    } finally {
      fileIo.closeSync(file);
    }
    fileIo.renameSync(temp, path);
    const entries = fileIo.listFileSync(this.root).map((name: string): string => this.root + '/' + name)
      .filter((entry: string): boolean => entry !== path);
    const stats = new Map<string, fileIo.Stat>();
    let total = bytes.byteLength;
    for (const entry of entries) {
      if (entry.endsWith('.tmp')) {
        fileIo.unlinkSync(entry);
        continue;
      }
      const stat = fileIo.statSync(entry);
      stats.set(entry, stat);
      total += stat.size;
    }
    const stored = Array.from(stats.keys());
    stored.sort((a: string, b: string): number => stats.get(a)!.mtime - stats.get(b)!.mtime);
    for (const entry of stored) {
      if (total <= MAX_BYTES) break;
      fileIo.unlinkSync(entry);
      total -= stats.get(entry)!.size;
    }
    return fileUri.getUriFromPath(path);
  }

  remove(key: string): void {
    try {
      const path = this.path(key);
      if (fileIo.accessSync(path)) fileIo.unlinkSync(path);
    } catch (_error) {
      return;
    }
  }

  clear(): void {
    try {
      if (fileIo.accessSync(this.root)) fileIo.rmdirSync(this.root);
    } catch (_error) {
      return;
    }
  }
}
