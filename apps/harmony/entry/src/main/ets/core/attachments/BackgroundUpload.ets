import { common } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';

export function uploadConfig(url: string, headers: Record<string, string>, path: string,
  key: string, digest: string): request.agent.Config {
  const file: request.agent.FileSpec = { path: path, contentType: headers['Content-Type'] };
  const form: request.agent.FormItem = { name: 'file', value: file };
  return {
    action: request.agent.Action.UPLOAD, mode: request.agent.Mode.BACKGROUND,
    method: 'PUT', url: url, headers: headers, data: [form], multipart: false, retry: false,
    extras: { object: key, digest: digest }, redirect: false, metered: true,
    timeout: { connectionTimeout: 60, totalTimeout: 600 }
  };
}

class Transfer {
  tid: string = '';
  cancelled: boolean = false;
}

export class BackgroundUpload {
  static readonly verifiedRawPut: boolean = false;
  static context?: common.Context;
  private static active: Map<string, Transfer> = new Map();

  static cancel(id: string): void {
    const transfer = BackgroundUpload.active.get(id);
    if (!transfer) return;
    transfer.cancelled = true;
    const tid = transfer.tid;
    if (tid) void request.agent.remove(tid).catch((): void => {});
  }

  private static path(id: string): string {
    if (!/^composer-[a-z0-9]+-[a-z0-9]+$/.test(id) || !BackgroundUpload.context) throw new Error('INVALID_UPLOAD');
    return BackgroundUpload.context.cacheDir + '/' + id;
  }

  private static clear(path: string, id: string, transfer: Transfer): void {
    if (BackgroundUpload.active.get(id) !== transfer) return;
    BackgroundUpload.active.delete(id);
    try { fileIo.unlinkSync(path); } catch (_) {}
    try { fileIo.unlinkSync(path + '.tid'); } catch (_) {}
  }

  private static check(id: string, transfer: Transfer, current: () => void): void {
    current();
    if (transfer.cancelled || BackgroundUpload.active.get(id) !== transfer) throw new Error('UPLOAD_CANCELLED');
  }

  private static async follow(task: request.agent.Task, current: () => void, start: boolean): Promise<number> {
    let code = 0;
    const response = (value: request.agent.HttpResponse): void => { code = value.statusCode; };
    task.on('response', response);
    try {
      current();
      if (start) await task.start();
      for (;;) {
        current();
        const info = await request.agent.show(task.tid);
        current();
        const state = info.progress.state;
        if (state === request.agent.State.COMPLETED) return code || 200;
        if (state === request.agent.State.FAILED || state === request.agent.State.REMOVED ||
          state === request.agent.State.STOPPED) return code || 0;
        await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 500); });
      }
    } finally {
      task.off('response', response);
      await request.agent.remove(task.tid).catch((): void => {});
    }
  }

  static async recover(id: string, digest: string, current: () => void): Promise<string> {
    const context = BackgroundUpload.context;
    if (!context || !id) return '';
    const path = BackgroundUpload.path(id);
    if (!fileIo.accessSync(path + '.tid')) return '';
    const transfer = new Transfer();
    BackgroundUpload.active.set(id, transfer);
    const check = (): void => BackgroundUpload.check(id, transfer, current);
    try {
      let task: request.agent.Task;
      try {
        const tid = fileIo.readTextSync(path + '.tid').trim();
        if (!tid) return '';
        task = await request.agent.getTask(context, tid);
      } catch (_) { check(); return ''; }
      transfer.tid = task.tid;
      const extras = task.config.extras;
      if (!extras || extras['digest'] !== digest || !extras['object']) {
        await request.agent.remove(task.tid).catch((): void => {});
        check();
        return '';
      }
      const code = await BackgroundUpload.follow(task, check, false);
      return code >= 200 && code < 300 ? extras['object'] : '';
    } finally {
      BackgroundUpload.clear(path, id, transfer);
    }
  }

  static async put(id: string, url: string, headers: Record<string, string>, bytes: ArrayBuffer,
    key: string, digest: string, current: () => void): Promise<number> {
    const context = BackgroundUpload.context;
    if (!context) throw new Error('UPLOAD_NOT_READY');
    const path = BackgroundUpload.path(id);
    const transfer = new Transfer();
    BackgroundUpload.active.set(id, transfer);
    const check = (): void => BackgroundUpload.check(id, transfer, current);
    try {
      const fd = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        check();
        if (await fileIo.write(fd.fd, bytes) !== bytes.byteLength) throw new Error('UPLOAD_COPY_INCOMPLETE');
      } finally { await fileIo.close(fd); }
      for (let attempt = 0; ; attempt++) {
        check();
        const task = await request.agent.create(context, uploadConfig(url, headers, path, key, digest));
        transfer.tid = task.tid;
        try {
          check();
          const receipt = fileIo.openSync(path + '.tid', fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
          try { fileIo.writeSync(receipt.fd, task.tid); } finally { fileIo.closeSync(receipt); }
        } catch (error) {
          await request.agent.remove(task.tid).catch((): void => {});
          throw error as Error;
        }
        let status = 0;
        try { status = await BackgroundUpload.follow(task, check, true); }
        catch (error) {
          check();
          if (attempt) throw error as Error;
        }
        check();
        if (attempt || (status !== 0 && status !== 408 && status !== 429 && status < 500)) return status;
      }
    } finally {
      BackgroundUpload.clear(path, id, transfer);
    }
  }
}
