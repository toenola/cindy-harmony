import { RenderItem, RenderMessageItem, RenderSubagentGroupItem, RenderWorkGroupItem } from '../core/messages/MessageRender';

export class RenderItemDataSource implements IDataSource {
  private rows: RenderItem[] = [];
  private keys: string[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): RenderItem {
    return this.rows[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }

  replace(next: RenderItem[], prependCount: number, nodeKey: (item: RenderItem) => string): void {
    const keys = next.map(nodeKey);
    if (prependCount > 0 && this.rows.length > 0) {
      this.rows = this.rows.slice();
      for (let i = prependCount - 1; i >= 0; i--) {
        this.rows.splice(0, 0, next[i]);
        for (const listener of this.listeners) listener.onDataAdd(0);
      }
      this.rows = next;
      this.keys = keys;
      return;
    }

    const previousCount = this.rows.length;
    const nextCount = next.length;
    const overlap = Math.min(previousCount, nextCount);
    let first = 0;
    while (first < overlap && this.keys[first] === keys[first]) first++;
    let end = overlap;
    if (previousCount === nextCount) {
      while (end > first && this.keys[end - 1] === keys[end - 1]) end--;
    }
    if (previousCount !== nextCount) this.rows = this.rows.slice();
    for (let i = previousCount - 1; i >= nextCount; i--) {
      this.rows.pop();
      for (const listener of this.listeners) listener.onDataDelete(i);
    }
    for (let i = previousCount; i < nextCount; i++) {
      this.rows.push(next[i]);
      for (const listener of this.listeners) listener.onDataAdd(i);
    }
    this.rows = next;
    for (let i = first; i < end; i++) {
      if (this.keys[i] !== keys[i]) {
        for (const listener of this.listeners) listener.onDataChange(i);
      }
    }
    this.keys = keys;
  }
}

export function findPresentationMessage(items: RenderItem[], key: string): RenderMessageItem | null {
  for (const item of items) {
    if (item.type === 'message' && item.key === key) return item as RenderMessageItem;
    if (item.type === 'work_group' || item.type === 'subagent_group') {
      const children = item.type === 'work_group'
        ? (item as RenderWorkGroupItem).children : (item as RenderSubagentGroupItem).children;
      const found = findPresentationMessage(children, key);
      if (found !== null) return found;
    }
  }
  return null;
}

export function resolvePresentationMessage(items: RenderItem[], captured: RenderMessageItem,
  sessionId: string): RenderMessageItem | null {
  const original = captured.message;
  if (original === undefined || (original.sessionId.length > 0 && original.sessionId !== sessionId)) return null;
  const current = findPresentationMessage(items, captured.key);
  const message = current?.message;
  if (message === undefined || (message.sessionId.length > 0 && message.sessionId !== sessionId)) return null;
  return current;
}
