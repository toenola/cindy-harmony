import { fileIo } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { ChatHistoryStorage, ChatHistoryState } from './ChatHistory';
import { chatId, chatCursor, ChatMessage, validateChatMessage } from './ChatModels';

const CHAT_HISTORY_ROOMS = 8;

/** Derived room cache in a dedicated app-private directory. No tokens/URLs in filenames. */
export class ChatHistoryFiles implements ChatHistoryStorage {
  private root: string = '';
  private chain: Promise<void> = Promise.resolve();
  init(filesDir: string): void {
    const root = `${filesDir}/chat-history-v1`;
    if (!fileIo.accessSync(root)) fileIo.mkdirSync(root);
    this.root = root;
  }
  private async tag(owner: string): Promise<string> {
    const digest = cryptoFramework.createMd('SHA256');
    await digest.update({ data: new util.TextEncoder().encodeInto(owner) });
    return Array.from((await digest.digest()).data).map((b: number): string => b.toString(16).padStart(2, '0')).join('');
  }
  private serial(run: () => Promise<void>): Promise<void> {
    const task = this.chain.catch((): void => {}).then(run);
    this.chain = task; return task;
  }
  async read(owner: string, room: string): Promise<ChatHistoryState | null> {
    await this.chain.catch((): void => {});
    const path = `${this.root}/${await this.tag(owner)}-${chatId(room)}.json`;
    try {
      const value = JSON.parse(await fileIo.readText(path)) as ChatHistoryState;
      if (value.version !== 1 || value.snapshot?.room?.id !== room || !Array.isArray(value.messages) || !Array.isArray(value.pages)
        || !Array.isArray(value.stale)) return null;
      chatCursor(value.cursor); value.messages.forEach((m: ChatMessage): void => { validateChatMessage(m); }); return value;
    } catch (_) { return null; }
  }
  write(owner: string, room: string, state: ChatHistoryState | null): Promise<void> {
    const text = state ? JSON.stringify(state) : '';
    return this.serial(async (): Promise<void> => {
      const tag = await this.tag(owner), path = `${this.root}/${tag}-${chatId(room)}.json`;
      if (!text) { if (await fileIo.access(path)) await fileIo.unlink(path); return; }
      const bytes = new util.TextEncoder().encodeInto(text), temp = `${path}.tmp`;
      const file = await fileIo.open(temp, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        if (await fileIo.write(file.fd, bytes.buffer) !== bytes.byteLength) throw new Error('CHAT_HISTORY_WRITE_FAILED');
        await fileIo.fsync(file.fd);
      } finally { await fileIo.close(file); }
      await fileIo.rename(temp, path);
      await this.keepRecent(tag);
    });
  }
  private async keepRecent(tag: string): Promise<void> {
    const names = (await fileIo.listFile(this.root)).filter((name: string): boolean => name.startsWith(`${tag}-`) && name.endsWith('.json'));
    if (names.length <= CHAT_HISTORY_ROOMS) return;
    const times = new Map<string, number>();
    for (const name of names) times.set(name, (await fileIo.stat(`${this.root}/${name}`)).mtime);
    names.sort((a: string, b: string): number => (times.get(b) ?? 0) - (times.get(a) ?? 0));
    for (const name of names.slice(CHAT_HISTORY_ROOMS)) await fileIo.unlink(`${this.root}/${name}`);
  }
  clear(): Promise<void> {
    if (!this.root) return Promise.resolve();
    return this.serial(async (): Promise<void> => {
      let failed = false;
      for (const name of await fileIo.listFile(this.root)) {
        try { await fileIo.unlink(`${this.root}/${name}`); } catch (_) { failed = true; }
      }
      if (failed) throw new Error('CHAT_HISTORY_CLEAR_FAILED');
    });
  }
}
