import { util } from '@kit.ArkTS';

const INLINE_FILE_MARK: string = ';base64,';

export function decodeInlineFile(url: string): ArrayBuffer | null {
  const mark = url.startsWith('data:') ? url.indexOf(INLINE_FILE_MARK) : -1;
  if (mark < 0) return null;
  const body = url.slice(mark + INLINE_FILE_MARK.length);
  const bytes = new util.Base64Helper().decodeSync(body + '='.repeat((4 - body.length % 4) % 4));
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
}

export function exceedsAgentNetFileLimit(message: string): boolean {
  return message.includes('ATTACHMENT_TOO_LARGE');
}
