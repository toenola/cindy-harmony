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

export class BackgroundUpload {
  static context?: common.Context;
  private static active: Map<string, string> = new Map();

  static cancel(id: string): void {
    const tid = BackgroundUpload.active.get(id);
    if (tid) void request.agent.remove(tid).catch((): void => {});
  }

  private static path(id: string): string {
    if (!/^composer-[a-z0-9]+-[a-z0-9]+$/.test(id) || !BackgroundUpload.context) throw new Error('INVALID_UPLOAD');
    return BackgroundUpload.context.cacheDir + '/' + id;
  }

  private static clear(path: string, id: string): void {
    BackgroundUpload.active.delete(id);
    try { fileIo.unlinkSync(path); } catch (_) {}
    try { fileIo.unlinkSync(path + '.tid'); } catch (_) {}
  }

  private static async follow(task: request.agent.Task, id: string, current: () => void): Promise<number> {
    BackgroundUpload.active.set(id, task.tid);
    let code = 0;
    const response = (value: request.agent.HttpResponse): void => { code = value.statusCode; };
    task.on('response', response);
    try {
      for (;;) {
        current();
        const info = await request.agent.show(task.tid);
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
    try {
      const task = await request.agent.getTask(context, fileIo.readTextSync(path + '.tid'));
      const extras = task.config.extras as Record<string, string>;
      if (extras['digest'] !== digest || !extras['object']) return '';
      const code = await BackgroundUpload.follow(task, id, current);
      return code >= 200 && code < 300 ? extras['object'] : '';
    } finally {
      BackgroundUpload.clear(path, id);
    }
  }

  static async put(id: string, url: string, headers: Record<string, string>, bytes: ArrayBuffer,
    key: string, digest: string, current: () => void): Promise<number> {
    const context = BackgroundUpload.context;
    if (!context) throw new Error('UPLOAD_NOT_READY');
    const path = BackgroundUpload.path(id);
    try {
      const fd = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        if (await fileIo.write(fd.fd, bytes) !== bytes.byteLength) throw new Error('UPLOAD_COPY_INCOMPLETE');
      } finally { await fileIo.close(fd); }
      current();
      const task = await request.agent.create(context, uploadConfig(url, headers, path, key, digest));
      try {
        current();
        const receipt = fileIo.openSync(path + '.tid', fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
        try { fileIo.writeSync(receipt.fd, task.tid); } finally { fileIo.closeSync(receipt); }
        await task.start();
      } catch (error) {
        await request.agent.remove(task.tid).catch((): void => {});
        throw error instanceof Error ? error : new Error('UPLOAD_START_FAILED');
      }
      return await BackgroundUpload.follow(task, id, current);
    } finally {
      BackgroundUpload.clear(path, id);
    }
  }
}
