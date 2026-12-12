import { common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { MAX_ATTACHMENT_BYTES } from './AttachmentModels';

function validAssetKey(key: string): boolean {
  return /^(?:[0-9a-f-]{36}|harmony-[a-z0-9]+-[a-z0-9]+-[a-z0-9]+)$/i.test(key);
}

export class CreationAttachmentFiles {
  private root: string;

  constructor(context: common.Context) { this.root = context.filesDir + '/pending-creation-files'; }

  private directory(sessionId: string): string {
    if (!validAssetKey(sessionId)) throw new Error('NEW_SESSION_INVALID_ASSET_KEY');
    return this.root + '/' + sessionId;
  }

  async copy(sessionId: string, index: number, sourceUri: string): Promise<string> {
    const directory = this.directory(sessionId);
    if (!fileIo.accessSync(this.root)) fileIo.mkdirSync(this.root);
    if (!fileIo.accessSync(directory)) fileIo.mkdirSync(directory);
    const path = directory + '/' + String(index);
    const source = await fileIo.open(sourceUri, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = await fileIo.stat(source.fd);
      if (!stat.isFile() || stat.size <= 0 || stat.size > MAX_ATTACHMENT_BYTES) {
        throw new Error('NEW_SESSION_INVALID_ASSET');
      }
      await fileIo.copyFile(source.fd, path);
      const target = await fileIo.open(path, fileIo.OpenMode.READ_WRITE);
      try {
        if ((await fileIo.stat(target.fd)).size !== stat.size) throw new Error('NEW_SESSION_ASSET_COPY_INCOMPLETE');
        fileIo.fsyncSync(target.fd);
      } finally { fileIo.closeSync(target); }
    } finally { fileIo.closeSync(source); }
    return fileUri.getUriFromPath(path);
  }

  clear(): void {
    if (!fileIo.accessSync(this.root)) return;
    for (const sessionId of fileIo.listFileSync(this.root)) {
      if (validAssetKey(sessionId)) this.remove(sessionId);
    }
  }

  remove(sessionId: string): void {
    const directory = this.directory(sessionId);
    if (!fileIo.accessSync(directory)) return;
    for (const name of fileIo.listFileSync(directory)) {
      if (/^[0-9]+$/.test(name)) fileIo.unlinkSync(directory + '/' + name);
    }
    fileIo.rmdirSync(directory);
  }
}
