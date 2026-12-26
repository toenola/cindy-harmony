import { GROUP_MENTION_READ_MS } from './groupCards';

export class ChatMentionDwell {
  private timers: Map<string, number> = new Map();
  private attempted: Set<string> = new Set();

  update(unread: string[], readable: (id: string) => boolean, onRead: (id: string) => void): void {
    for (const id of Array.from(this.attempted)) {
      if (!unread.includes(id)) this.attempted.delete(id);
    }
    for (const id of Array.from(this.timers.keys())) {
      if (!unread.includes(id) || !readable(id)) this.cancel(id);
    }
    for (const id of unread) {
      if (this.timers.has(id) || this.attempted.has(id) || !readable(id)) continue;
      this.timers.set(id, setTimeout((): void => {
        this.timers.delete(id);
        if (!readable(id)) return;
        this.attempted.add(id);
        onRead(id);
      }, GROUP_MENTION_READ_MS));
    }
  }

  clear(): void {
    for (const id of Array.from(this.timers.keys())) this.cancel(id);
    this.attempted.clear();
  }

  private cancel(id: string): void {
    clearTimeout(this.timers.get(id));
    this.timers.delete(id);
  }
}
