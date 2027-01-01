import { safeShareName } from '../messages/DeliveredFiles';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo, picker } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { decodeInlineFile } from './InlineFile';
import { FileDownloadSlot, WorkdirDownloadState } from './WorkdirDownloadState';
import { TransferCache, WORKDIR_DOWNLOAD_CACHE_PREFIX } from './TransferCache';

export const WORKDIR_DOWNLOAD_MAX_BYTES = 100 * 1024 * 1024;
const STREAM_CONNECT_TIMEOUT_MS = 15000;
const STREAM_READ_TIMEOUT_MS = 120000;

export class WorkdirDownload {
  private static cache = new TransferCache(WORKDIR_DOWNLOAD_CACHE_PREFIX);
  private cacheDir: string;
  readonly state: WorkdirDownloadState;
  readonly path: string;
  private retain: boolean = false;
  keep(): void { this.retain = true; }
  private file: fileIo.File | undefined = undefined;
  private written: number = 0;

  constructor(context: common.UIAbilityContext, path?: string) {
    this.cacheDir = context.cacheDir;
    this.path = path ?? this.cacheDir + '/' + WORKDIR_DOWNLOAD_CACHE_PREFIX + util.generateRandomUUID();
    if (path === undefined) WorkdirDownload.cache.retain(this.path);
    this.state = new WorkdirDownloadState((): void => {
      this.close();
      try {
        if (!this.retain && fileIo.accessSync(this.path)) fileIo.unlinkSync(this.path);
      } catch (_) {}
      finally { if (path === undefined) WorkdirDownload.cache.release(this.path); }
    });
  }

  private close(): void {
    const file = this.file;
    this.file = undefined;
    if (file !== undefined) {
      try { fileIo.closeSync(file); } catch (_) {}
    }
  }

  private append(data: ArrayBuffer): void {
    const file = this.file;
    if (file === undefined) throw new Error('DOWNLOAD_IO');
    if (this.written + data.byteLength > WORKDIR_DOWNLOAD_MAX_BYTES) throw new Error('DOWNLOAD_LIMIT');
    let next = data;
    while (next.byteLength > 0) {
      const count = fileIo.writeSync(file.fd, next);
      if (count <= 0 || count > next.byteLength) throw new Error('DOWNLOAD_IO');
      this.written += count;
      if (count === next.byteLength) break;
      next = next.slice(count);
    }
  }

  async receive(url: string, current: () => boolean, progress: (received: number, total: number) => void): Promise<void> {
    await WorkdirDownload.cache.sweep(this.cacheDir);
    if (!current()) throw new Error('DOWNLOAD_INTERRUPTED');
    this.file = fileIo.openSync(this.path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      const inline = decodeInlineFile(url);
      if (inline !== null) {
        this.append(inline);
        progress(this.written, this.written);
      } else {
        await this.receiveStream(url, current, progress);
      }
    } finally {
      this.close();
    }
  }

  private receiveStream(url: string, current: () => boolean,
    progress: (received: number, total: number) => void): Promise<void> {
    return new Promise<void>((resolve, reject) => {
      const request = http.createHttp();
      let ended = false;
      let status = 0;
      let done = false;
      let total = 0;
      const settle = (error: string): void => {
        if (done) return;
        done = true;
        this.state.onCancel(undefined);
        try { request.destroy(); } catch (_) {}
        if (error) reject(new Error(error));
        else resolve();
      };
      const finish = (): void => {
        if (!ended || status === 0 || done) return;
        if (!current()) { settle('DOWNLOAD_INTERRUPTED'); return; }
        if (total > 0 && this.written !== total) { settle('DOWNLOAD_INCOMPLETE'); return; }
        progress(this.written, this.written);
        settle('');
      };
      this.state.onCancel((): void => settle('DOWNLOAD_INTERRUPTED'));
      if (done) return;
      request.on('dataReceive', (data: ArrayBuffer): void => {
        if (done) return;
        if (!current()) { settle('DOWNLOAD_INTERRUPTED'); return; }
        try { this.append(data); }
        catch (error) { settle(error instanceof Error ? error.message : 'DOWNLOAD_IO'); }
      });
      request.on('dataReceiveProgress', (info: http.DataReceiveProgressInfo): void => {
        if (done) return;
        if (!current()) { settle('DOWNLOAD_INTERRUPTED'); return; }
        if (info.totalSize > WORKDIR_DOWNLOAD_MAX_BYTES || info.receiveSize > WORKDIR_DOWNLOAD_MAX_BYTES) {
          settle('DOWNLOAD_LIMIT');
          return;
        }
        if (Number.isFinite(info.totalSize) && info.totalSize > 0) total = info.totalSize;
        progress(info.receiveSize, total);
      });
      request.on('dataEnd', (): void => { ended = true; finish(); });
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: STREAM_CONNECT_TIMEOUT_MS,
        readTimeout: STREAM_READ_TIMEOUT_MS,
        maxLimit: WORKDIR_DOWNLOAD_MAX_BYTES,
        usingCache: false,
      };
      // No retry: one signed GET per user attempt. Never expose URL or platform error text.
      try {
        void request.requestInStream(url, options).then((code: number): void => {
          if (done) return;
          if (code !== 200) { settle('DOWNLOAD_HTTP'); return; }
          status = code;
          finish();
        }).catch((): void => settle('DOWNLOAD_HTTP'));
      } catch (_) {
        settle('DOWNLOAD_HTTP');
      }
    });
  }

  async receiveText(text: string, current: () => boolean): Promise<void> {
    await WorkdirDownload.cache.sweep(this.cacheDir);
    if (!current()) throw new Error('DOWNLOAD_INTERRUPTED');
    this.file = fileIo.openSync(this.path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      const bytes = util.TextEncoder.create('utf-8').encodeInto(text);
      this.append(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
    } finally {
      this.close();
    }
  }

  async receiveLocal(uri: string, current: () => boolean): Promise<void> {
    await WorkdirDownload.cache.sweep(this.cacheDir);
    if (!current()) throw new Error('DOWNLOAD_INTERRUPTED');
    const source = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    try {
      if (fileIo.statSync(source.fd).size > WORKDIR_DOWNLOAD_MAX_BYTES) throw new Error('DOWNLOAD_LIMIT');
      await fileIo.copyFile(source.fd, this.path);
    } finally {
      await fileIo.close(source);
    }
  }

  async save(context: common.UIAbilityContext, fileName: string, current: () => boolean): Promise<boolean> {
    await WorkdirDownload.cache.sweep(this.cacheDir);
    if (!current()) throw new Error('DOWNLOAD_INTERRUPTED');
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [safeShareName(fileName)];
    const uris = await new picker.DocumentViewPicker(context).save(options);
    if (!current()) throw new Error('DOWNLOAD_INTERRUPTED');
    if (uris.length === 0) return false;
    // The picker grants access only to this destination. Native copy does not materialize the file in JS.
    const destination = fileIo.openSync(uris[0], fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      if (!current()) throw new Error('DOWNLOAD_INTERRUPTED');
      await fileIo.copyFile(this.path, destination.fd);
    } finally {
      await fileIo.close(destination);
    }
    return true;
  }
}

export async function saveResolvedFile(context: common.UIAbilityContext, url: string, name: string,
  current: () => boolean): Promise<boolean> {
  const download = new WorkdirDownload(context);
  try {
    const release = await FileDownloadSlot.take();
    try {
      if (url.startsWith('file://')) await download.receiveLocal(url, current);
      else await download.receive(url, current, (): void => {});
    } finally { release(); }
    return await download.save(context, name, current);
  } finally {
    download.state.finish();
  }
}
