import { fileIo } from '@kit.CoreFileKit';

export const CHAT_UPLOAD_CACHE_PREFIX = 'cindy-chat-upload-';
export const WORKDIR_DOWNLOAD_CACHE_PREFIX = 'cindy-workdir-download-';

const TRANSFER_CACHE_TTL_SECONDS = 60 * 60;
const TRANSFER_CACHE_UUID = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

export function expiredTransferCache(prefix: string, name: string, modifiedSeconds: number, nowMs: number, active: boolean): boolean {
  return !active && name.startsWith(prefix) && TRANSFER_CACHE_UUID.test(name.slice(prefix.length))
    && modifiedSeconds <= nowMs / 1000 - TRANSFER_CACHE_TTL_SECONDS;
}

export class TransferCache {
  private prefix: string;
  private active: Set<string> = new Set();
  private swept: Set<string> = new Set();

  constructor(prefix: string) { this.prefix = prefix; }

  retain(path: string): void { this.active.add(path); }

  release(path: string): void { this.active.delete(path); }

  async sweep(directory: string): Promise<void> {
    if (this.swept.has(directory)) return;
    this.swept.add(directory);
    const now = Date.now();
    try {
      const names = await fileIo.listFile(directory, { filter: { displayName: [this.prefix + '*'] } });
      for (const name of names) {
        const path = directory + '/' + name;
        try {
          const stat = await fileIo.stat(path);
          if (stat.isFile() && expiredTransferCache(this.prefix, name, stat.mtime, now, this.active.has(path))) {
            await fileIo.unlink(path);
          }
        } catch (_) {}
      }
    } catch (_) { this.swept.delete(directory); }
  }
}
