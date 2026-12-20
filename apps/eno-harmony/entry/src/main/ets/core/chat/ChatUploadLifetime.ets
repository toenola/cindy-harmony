export const CHAT_UPLOAD_CACHE_PREFIX = 'cindy-chat-upload-';
const CHAT_UPLOAD_CACHE_TTL_SECONDS = 60 * 60;

export function expiredChatUploadCache(name: string, modifiedSeconds: number, nowMs: number, active: boolean): boolean {
  return !active && /^cindy-chat-upload-[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(name)
    && modifiedSeconds <= nowMs / 1000 - CHAT_UPLOAD_CACHE_TTL_SECONDS;
}

export class ChatUploadOperation {
  private cancelled: boolean = false;
  private interrupt?: () => void;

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

  begin(): ChatUploadOperation {
    const operation = new ChatUploadOperation();
    this.active.add(operation);
    return operation;
  }

  finish(operation: ChatUploadOperation): void { this.active.delete(operation); }

  cancel(): void {
    this.active.forEach((operation: ChatUploadOperation): void => operation.cancel());
  }
}
