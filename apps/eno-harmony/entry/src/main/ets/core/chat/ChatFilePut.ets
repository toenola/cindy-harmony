import { common } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { assertChatUploadSize } from './ChatUpload';

export class ChatFilePut {
  private context: common.UIAbilityContext;
  private abort?: () => void;

  constructor(context: common.UIAbilityContext) { this.context = context; }

  cancel(): void { this.abort?.(); }

  async put(url: string, uri: string, mimeType: string, size: number, current: () => boolean): Promise<void> {
    const path = this.context.cacheDir + '/cindy-chat-upload-' + util.generateRandomUUID(false);
    const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      try {
        if (!current()) throw new Error('OWNER_CHANGED');
        assertChatUploadSize(size, (await fileIo.stat(source.fd)).size);
        await fileIo.copyFile(source.fd, path);
      } finally { await fileIo.close(source); }
      if (!current()) throw new Error('OWNER_CHANGED');
      assertChatUploadSize(size, (await fileIo.stat(path)).size);
      const file: request.agent.FileSpec = { path, contentType: mimeType };
      const form: request.agent.FormItem = { name: 'file', value: file };
      const headers: Record<string, string> = { 'Content-Type': mimeType };
      const config: request.agent.Config = {
        action: request.agent.Action.UPLOAD, mode: request.agent.Mode.FOREGROUND, method: 'PUT',
        url, headers, data: [form], multipart: false, redirect: false, retry: false, metered: true,
        timeout: { connectionTimeout: 60, totalTimeout: 600 },
      };
      const task = await request.agent.create(this.context, config);
      try { await this.send(task, current); }
      finally { await request.agent.remove(task.tid).catch((): void => {}); }
    } finally {
      if (fileIo.accessSync(path)) await fileIo.unlink(path);
    }
  }

  private async send(task: request.agent.Task, current: () => boolean): Promise<void> {
    if (!current()) throw new Error('OWNER_CHANGED');
    let complete = (): void => {};
    let fail = (): void => {};
    let progress = (): void => {};
    let response = (_value: request.agent.HttpResponse): void => {};
    try {
      await new Promise<void>((resolve, reject) => {
        let status = 0;
        response = (value: request.agent.HttpResponse): void => { status = value.statusCode; };
        this.abort = (): void => reject(new Error('OWNER_CHANGED'));
        progress = (): void => { if (!current()) this.cancel(); };
        fail = (): void => reject(new Error('MEDIA_UPLOAD_FAILED'));
        complete = (): void => {
          if (!current()) this.cancel();
          else if (status >= 200 && status < 300) resolve();
          else fail();
        };
        task.on('response', response);
        task.on('completed', complete);
        task.on('failed', fail);
        task.on('remove', fail);
        task.on('progress', progress);
        void task.start().catch(fail);
      });
    } finally {
      this.abort = undefined;
      task.off('response', response);
      task.off('completed', complete);
      task.off('failed', fail);
      task.off('remove', fail);
      task.off('progress', progress);
    }
  }
}
