import { AppServices } from '../AppServices';
import { TeammateRosterEntry } from '../tasks/TeammateRoster';

export const PIN_REVISION = 'conversationPinRevision';

class ConversationPins {
  private owner: string = '';
  private times = new Map<string, number>();
  private writing = new Set<string>();
  private revision: number = 0;
  private writingLocal: Promise<void> = Promise.resolve();
  private loading: Promise<void> = Promise.resolve();

  load(owner: string): void {
    if (owner === this.owner) return;
    this.owner = owner;
    this.times.clear();
    this.writing.clear();
    if (!owner) return;
    this.loading = AppServices.instance.privateClientStorage.get('conversation.pins.' + owner, '[]').then((raw: string): void => {
      if (this.owner !== owner) return;
      this.times = new Map<string, number>(JSON.parse(raw) as [string, number][]);
      this.changed();
    });
  }

  private changed(): void { AppStorage.setOrCreate(PIN_REVISION, ++this.revision); }

  time(id: string, device: string = '', row?: TeammateRosterEntry): number {
    if (row?.hostPin) return row.pinnedAt;
    return this.times.get(JSON.stringify([device, id])) ?? 0;
  }

  async toggle(id: string, device: string = '', row?: TeammateRosterEntry): Promise<void> {
    const owner = this.owner;
    const key = JSON.stringify([device, id]);
    if (!owner || this.writing.has(key)) return;
    this.writing.add(key);
    try {
      await this.loading;
      if (this.owner !== owner) return;
      const pinned = !this.time(id, device, row);
      if (row?.hostPin) {
        await AppServices.instance.teammateRoster.pin(row, pinned);
        if (owner !== this.owner) return;
        this.changed();
        return;
      }
      const save = (): Promise<void> => this.save(owner, key, pinned);
      const pending = this.writingLocal.then(save, save);
      this.writingLocal = pending;
      await pending;
    } finally {
      if (this.owner === owner) this.writing.delete(key);
    }
  }

  private async save(owner: string, key: string, pinned: boolean): Promise<void> {
    if (owner !== this.owner) return;
    const next = new Map(this.times);
    if (pinned) next.set(key, Math.max(Date.now(), ...Array.from(next.values()).map((time: number): number => time + 1)));
    else next.delete(key);
    const values = Array.from(next.entries()).sort((a: [string, number], b: [string, number]): number => b[1] - a[1]);
    const saved: [string, number][] = [];
    let groups = 0, bots = 0, length = 2;
    for (const item of values) {
      const group = item[0].startsWith('["",');
      if ((group ? groups : bots) >= 500) continue;
      const cost = JSON.stringify(item).length + (saved.length ? 1 : 0);
      if (cost + length > 65536) continue;
      if (group) groups++; else bots++;
      saved.push(item);
      length += cost;
    }
    await AppServices.instance.privateClientStorage.set('conversation.pins.' + owner, JSON.stringify(saved));
    if (owner !== this.owner) return;
    this.times = new Map(saved);
    this.changed();
  }
}

export const conversationPins = new ConversationPins();
