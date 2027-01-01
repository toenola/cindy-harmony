import { common } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { WORKDIR_DOWNLOAD_MAX_BYTES } from './WorkdirDownload';

export class DownloadReceipt {
  id: string = '';
  owner: string = '';
  device: string = '';
  root: string = '';
  path: string = '';
  name: string = '';
  size: number = 0;
  modified: number = 0;
  object: string = '';
  task: string = '';
  ready: boolean = false;
  created: number = Date.now();
}

const DAY = 86400000;
export class WorkdirSystemDownload {
  private readonly directory: string;
  private readonly context: common.UIAbilityContext;
  constructor(context: common.UIAbilityContext) {
    this.context = context;
    this.directory = context.cacheDir + '/workdir-exports';
    if (!fileIo.accessSync(this.directory)) fileIo.mkdirSync(this.directory, true);
  }
  file(row: DownloadReceipt): string { return this.directory + '/' + row.id + '.part'; }
  private meta(row: DownloadReceipt): string { return this.directory + '/' + row.id + '.json'; }
  write(row: DownloadReceipt): void {
    const path = this.meta(row);
    const fd = fileIo.openSync(path + '.new', fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try { fileIo.writeSync(fd.fd, JSON.stringify(row)); } finally { fileIo.closeSync(fd); }
    fileIo.renameSync(path + '.new', path);
  }
  records(): DownloadReceipt[] {
    const rows: DownloadReceipt[] = [];
    for (const name of fileIo.listFileSync(this.directory)) {
      if (!/^[a-fA-F0-9-]{36}\.json$/.test(name)) continue;
      try {
        const row = JSON.parse(fileIo.readTextSync(this.directory + '/' + name)) as DownloadReceipt;
        if (row.id + '.json' !== name) continue;
        if (Date.now() - row.created > DAY) { this.remove(row); continue; }
        rows.push(row);
      } catch (_) {}
    }
    return rows.sort((a, b) => b.created - a.created);
  }
  create(row: DownloadReceipt): void { row.id = util.generateRandomUUID(); this.write(row); }
  removeOwner(owner: string): void {
    for (const row of this.records()) {
      if (row.owner === owner) this.remove(row);
    }
  }
  remove(row: DownloadReceipt): void {
    if (row.task) request.agent.remove(row.task).catch((): void => {});
    for (const file of [this.meta(row), this.file(row)]) {
      try { fileIo.unlinkSync(file); } catch (_) {}
    }
  }
  async start(row: DownloadReceipt, url: string): Promise<void> {
    const config: request.agent.Config = { action: request.agent.Action.DOWNLOAD, url: url,
      mode: request.agent.Mode.BACKGROUND, title: row.name, retry: true, gauge: true, metered: true,
      extras: { object: row.object, receipt: row.id }, saveas: this.file(row), overwrite: true, precise: true,
      notification: { visibility: request.agent.VISIBILITY_PROGRESS | request.agent.VISIBILITY_COMPLETION } };
    const task = await request.agent.create(this.context, config);
    row.task = task.tid;
    this.write(row);
    await task.start();
  }
  async follow(row: DownloadReceipt, current: () => boolean, progress: (bytes: number, total: number) => void,
    sameVersion?: () => Promise<boolean>): Promise<boolean> {
    if (!row.ready) {
      const task = await request.agent.getTask(this.context, row.task);
      const extras = task.config.extras as Record<string, string>;
      if (!row.object || !extras || extras['object'] !== row.object || extras['receipt'] !== row.id) throw new Error('DOWNLOAD_RESTART');
      let resumed = false;
      let invalidResponse = false;
      let processed = 0;
      const response = (value: request.agent.HttpResponse): void => {
        if (value.statusCode === 200 && processed > 0 || [401, 403, 404, 410, 416].includes(value.statusCode)) {
          invalidResponse = true;
        }
      };
      task.on('response', response);
      try {
      while (current()) {
        const info = await request.agent.show(task.tid);
        if (invalidResponse) throw new Error('DOWNLOAD_RESTART');
        const p = info.progress;
        processed = p.processed;
        if (p.processed > WORKDIR_DOWNLOAD_MAX_BYTES || p.sizes[0] > WORKDIR_DOWNLOAD_MAX_BYTES) throw new Error('DOWNLOAD_LIMIT');
        progress(p.processed, row.size);
        if (p.state === request.agent.State.COMPLETED) break;
        if (p.state === request.agent.State.PAUSED && !resumed) {
          if (sameVersion && !await sameVersion()) throw new Error('DOWNLOAD_CHANGED');
          if (!current()) return false;
          resumed = true;
          await task.resume();
        } else if (p.state !== request.agent.State.PAUSED) {
          resumed = false;
        }
        if (p.state === request.agent.State.FAILED || p.state === request.agent.State.REMOVED ||
          p.state === request.agent.State.STOPPED) throw new Error('DOWNLOAD_RESTART');
        await new Promise<void>((done: () => void): void => { setTimeout(done, 500); });
      }
      } finally { task.off('response', response); }
      if (!current()) return false;
      if (this.records().some((item: DownloadReceipt): boolean => item.id === row.id && item.ready)) return false;
    }
    if (!fileIo.accessSync(this.file(row))) { row.ready = false; throw new Error('DOWNLOAD_RESTART'); }
    const size = fileIo.statSync(this.file(row)).size;
    if (size !== row.size || size > WORKDIR_DOWNLOAD_MAX_BYTES) {
      row.ready = false;
      throw new Error('DOWNLOAD_RESTART');
    }
    row.ready = true;
    this.write(row);
    return true;
  }
}
