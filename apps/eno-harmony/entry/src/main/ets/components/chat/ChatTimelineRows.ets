import { ChatMessage } from '../../core/chat/ChatModels';

export class ChatTimelineRows implements IDataSource {
  private rows: ChatMessage[] = [];
  private keys: Map<string, string> = new Map();
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.rows.length; }

  getData(index: number): ChatMessage { return this.rows[index]; }

  key(id: string): string { return this.keys.get(id) ?? id; }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }

  replace(messages: ChatMessage[], keyOf: (message: ChatMessage) => string): void {
    const previous = this.keys;
    this.keys = new Map(messages.map((message: ChatMessage): [string, string] => [message.id, keyOf(message)]));
    for (let index = this.rows.length - 1; index >= 0; index--) {
      if (this.keys.has(this.rows[index].id)) continue;
      this.rows.splice(index, 1);
      this.listeners.forEach((listener: DataChangeListener): void => listener.onDataDelete(index));
    }
    messages.forEach((message: ChatMessage, index: number): void => {
      if (index >= this.rows.length || this.rows[index].id !== message.id) {
        this.rows.splice(index, 0, message);
        this.listeners.forEach((listener: DataChangeListener): void => listener.onDataAdd(index));
        return;
      }
      this.rows[index] = message;
      if (previous.get(message.id) !== this.keys.get(message.id)) {
        this.listeners.forEach((listener: DataChangeListener): void => listener.onDataChange(index));
      }
    });
  }
}
