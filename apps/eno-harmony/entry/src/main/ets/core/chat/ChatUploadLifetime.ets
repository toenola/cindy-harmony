export class ChatUploadOperation {
  private cancelled: boolean = false;
  private interrupt?: () => void;

  get active(): boolean { return !this.cancelled; }

  onCancel(interrupt?: () => void): void {
    this.interrupt = interrupt;
    if (this.cancelled) this.interrupt?.();
  }

  cancel(): void {
    if (this.cancelled) return;
    this.cancelled = true;
    this.interrupt?.();
  }

  check(current: () => boolean): void {
    if (this.cancelled || !current()) throw new Error('OWNER_CHANGED');
  }
}

export class ChatUploadOperations {
  private active: Set<ChatUploadOperation> = new Set();

  begin(operation: ChatUploadOperation = new ChatUploadOperation()): ChatUploadOperation {
    this.active.add(operation);
    return operation;
  }

  finish(operation: ChatUploadOperation): void { this.active.delete(operation); }

  cancel(): void {
    this.active.forEach((operation: ChatUploadOperation): void => operation.cancel());
  }
}
