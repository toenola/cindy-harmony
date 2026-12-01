/** Mobile keeps at most eight per-process bookmarks. Never persist a viewport with the message cache. */
export class TaskReadingPosition {
  anchor: string = '';
  offset: number = 0;
  tail: string = '';
}

export class RecentTaskReadingPositions {
  private owner: string = '';
  private entries: Map<string, TaskReadingPosition> = new Map();

  open(owner: string, device: string, session: string): TaskReadingPosition {
    if (owner !== this.owner) {
      this.entries.clear();
      this.owner = owner;
    }
    const key = JSON.stringify([device, session]);
    const position = this.entries.get(key) ?? new TaskReadingPosition();
    this.entries.delete(key);
    this.entries.set(key, position);
    if (this.entries.size > 8) this.entries.delete(Array.from(this.entries.keys())[0]);
    return position;
  }
}

export const recentTaskReadingPositions = new RecentTaskReadingPositions();
