import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { readExactFileBytes } from '../attachments/ReadExactFileBytes';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { decodeInlineFile } from './InlineFile';
import { downloadTextPreviewFile, openTextPreviewFile, storeTextPreviewFile } from './TextPreviewFile';
import { TextPreviewPages } from './TextPreviewPages';

export const TEXT_ATTACHMENT_PREVIEW_BYTES = 256 * 1024;

export interface TextAttachmentPreview {
  text: string;
  truncated: boolean;
  pages?: TextPreviewPages;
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

async function withTextPages(preview: TextAttachmentPreview,
  open: () => Promise<TextPreviewPages>): Promise<TextAttachmentPreview> {
  if (!preview.truncated) return preview;
  try {
    const pages = await open();
    return { text: '', truncated: false, pages };
  } catch (error) {
    if (error instanceof Error && error.message === 'DOWNLOAD_LIMIT') return preview;
    throw error as Error;
  }
}

export function readTextAttachmentPreview(context: common.UIAbilityContext, text: string,
  current: () => boolean): Promise<TextAttachmentPreview> {
  const sample = util.TextEncoder.create('utf-8').encodeInto(text.slice(0, TEXT_ATTACHMENT_PREVIEW_BYTES + 1));
  return withTextPages(decodeTextAttachmentPreview(sample),
    (): Promise<TextPreviewPages> => storeTextPreviewFile(context, text, current));
}

export async function loadTextAttachmentPreview(context: common.UIAbilityContext, url: string,
  current: () => boolean): Promise<TextAttachmentPreview> {
  const probeBytes = TEXT_ATTACHMENT_PREVIEW_BYTES + 1;
  const inline = decodeInlineFile(url);
  if (inline !== null || /^https?:\/\//i.test(url)) {
    const bytes = inline ?? await new HarmonyHttp().downloadPreviewPrefix(url, probeBytes);
    return withTextPages(decodeTextAttachmentPreview(new Uint8Array(bytes)),
      (): Promise<TextPreviewPages> => downloadTextPreviewFile(context, url, current));
  }
  const file = fileIo.openSync(url, fileIo.OpenMode.READ_ONLY);
  let preview: TextAttachmentPreview;
  try {
    const length = Math.min(fileIo.statSync(file.fd).size, probeBytes);
    const bytes = readExactFileBytes(length,
      (chunk: ArrayBuffer, size: number): number => fileIo.readSync(file.fd, chunk, { length: size }));
    preview = decodeTextAttachmentPreview(new Uint8Array(bytes));
  } finally { fileIo.closeSync(file); }
  return withTextPages(preview, (): Promise<TextPreviewPages> => openTextPreviewFile(url));
}
