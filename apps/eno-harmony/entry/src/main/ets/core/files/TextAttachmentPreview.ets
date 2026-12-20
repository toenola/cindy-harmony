import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { readExactFileBytes } from '../attachments/ReadExactFileBytes';
import { HarmonyHttp } from '../../network/HarmonyHttp';

export const TEXT_ATTACHMENT_PREVIEW_BYTES = 256 * 1024;

export interface TextAttachmentPreview {
  text: string;
  truncated: boolean;
}

export function textPreviewUtf8PrefixLength(bytes: Uint8Array, limit: number): number {
  if (bytes.byteLength <= limit) return bytes.byteLength;
  let start = limit;
  while (start > 0 && (bytes[start] & 0xc0) === 0x80) start--;
  return start;
}

function decodeTextAttachmentPreview(bytes: Uint8Array): TextAttachmentPreview {
  const length = textPreviewUtf8PrefixLength(bytes, TEXT_ATTACHMENT_PREVIEW_BYTES);
  const text = util.TextDecoder.create('utf-8').decodeToString(bytes.subarray(0, length));
  return { text, truncated: length < bytes.byteLength };
}

export function limitTextAttachmentPreview(text: string): TextAttachmentPreview {
  const sample = util.TextEncoder.create('utf-8').encodeInto(text.slice(0, TEXT_ATTACHMENT_PREVIEW_BYTES + 1));
  return decodeTextAttachmentPreview(sample);
}

export async function loadTextAttachmentPreview(url: string): Promise<TextAttachmentPreview> {
  const probeBytes = TEXT_ATTACHMENT_PREVIEW_BYTES + 1;
  if (/^https?:\/\//i.test(url)) {
    const bytes = await new HarmonyHttp().downloadBytes(url, undefined, probeBytes);
    return decodeTextAttachmentPreview(new Uint8Array(bytes));
  }
  const file = fileIo.openSync(url, fileIo.OpenMode.READ_ONLY);
  try {
    const length = Math.min(fileIo.statSync(file.fd).size, probeBytes);
    const bytes = readExactFileBytes(length,
      (chunk: ArrayBuffer, size: number): number => fileIo.readSync(file.fd, chunk, { length: size }));
    return decodeTextAttachmentPreview(new Uint8Array(bytes));
  } finally { fileIo.closeSync(file); }
}
