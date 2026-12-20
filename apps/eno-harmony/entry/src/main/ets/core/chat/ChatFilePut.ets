import { common } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { assertChatUploadSize } from './ChatUpload';
import { ChatUploadOperation } from './ChatUploadLifetime';
import { CHAT_UPLOAD_CACHE_PREFIX, TransferCache } from '../files/TransferCache';

export class ChatFilePut {
  private static cache = new TransferCache(CHAT_UPLOAD_CACHE_PREFIX);
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) { this.context = context; }

  async put(url: string, uri: string, mimeType: string, size: number,
    operation: ChatUploadOperation, current: () => boolean): Promise<void> {
    const path = this.context.cacheDir + '/' + CHAT_UPLOAD_CACHE_PREFIX + util.generateRandomUUID(false);
    ChatFilePut.cache.retain(path);
    try {
      await ChatFilePut.cache.sweep(this.context.cacheDir);
      operation.check(current);
      const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        operation.check(current);
        assertChatUploadSize(size, (await fileIo.stat(source.fd)).size);
        operation.check(current);
        await fileIo.copyFile(source.fd, path);
      } finally { await fileIo.close(source); }
      operation.check(current);
      assertChatUploadSize(size, (await fileIo.stat(path)).size);
      operation.check(current);
      const file: request.agent.FileSpec = { path, contentType: mimeType };
      const form: request.agent.FormItem = { name: 'file', value: file };
      const headers: Record<string, string> = { 'Content-Type': mimeType };
      const config: request.agent.Config = {
        action: request.agent.Action.UPLOAD, mode: request.agent.Mode.FOREGROUND, method: 'PUT',
        url, headers, data: [form], multipart: false, redirect: false, retry: false, metered: true,
        timeout: { connectionTimeout: 60, totalTimeout: 600 },
      };
      const task = await request.agent.create(this.context, config);
      try { await this.send(task, operation, current); }
      finally { await request.agent.remove(task.tid).catch((): void => {}); }
    } finally {
      try { if (fileIo.accessSync(path)) await fileIo.unlink(path); }
      finally { ChatFilePut.cache.release(path); }
    }
  }

  private async send(task: request.agent.Task, operation: ChatUploadOperation, current: () => boolean): Promise<void> {
    operation.check(current);
    let complete = (): void => {};
    let fail = (): void => {};
    let response = (_value: request.agent.HttpResponse): void => {};
    try {
      await new Promise<void>((resolve, reject) => {
        let status = 0;
        response = (value: request.agent.HttpResponse): void => { status = value.statusCode; };
        operation.onCancel((): void => reject(new Error('OWNER_CHANGED')));
        fail = (): void => reject(new Error('MEDIA_UPLOAD_FAILED'));
        complete = (): void => {
          if (!current()) operation.cancel();
          else if (status >= 200 && status < 300) resolve();
          else fail();
        };
        task.on('response', response);
        task.on('completed', complete);
        task.on('failed', fail);
        task.on('remove', fail);
        void task.start().catch(fail);
      });
    } finally {
      operation.onCancel();
      task.off('response', response);
      task.off('completed', complete);
      task.off('failed', fail);
      task.off('remove', fail);
    }
  }
}
