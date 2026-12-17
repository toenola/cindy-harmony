class ChatSendActivity {
  private count: number = 0;
  private listeners: Set<() => void> = new Set();

  pending(): boolean { return this.count > 0; }

  onIdle(listener: () => void): () => void {
    this.listeners.add(listener);
    return (): void => { this.listeners.delete(listener); };
  }

  async track(work: Promise<void>): Promise<void> {
    this.count++;
    try { await work; }
    finally {
      this.count--;
      if (!this.count) this.listeners.forEach((listener: () => void): void => listener());
    }
  }
}

export const chatSendActivity = new ChatSendActivity();
