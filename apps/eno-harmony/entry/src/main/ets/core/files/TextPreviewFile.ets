import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { isBinaryPreviewText, TextPreviewPages } from './TextPreviewPages';
import { WorkdirDownload } from './WorkdirDownload';

export const TEXT_PREVIEW_BINARY: string = 'BINARY_FILE';

async function readPreviewRange(fd: number, position: number, length: number): Promise<Uint8Array> {
  const bytes = new Uint8Array(length);
  const chunk = new ArrayBuffer(length);
  let read = 0;
  while (read < length) {
    const count = await fileIo.read(fd, chunk, { offset: position + read, length: length - read });
    if (count <= 0) return bytes.slice(0, read);
    bytes.set(new Uint8Array(chunk, 0, count), read);
    read += count;
  }
  return bytes;
}

export async function openTextPreviewFile(uri: string, cleanup: () => void = (): void => {}): Promise<TextPreviewPages> {
  let file: fileIo.File | undefined = undefined;
  const release = (): void => {
    const opened = file;
    file = undefined;
    if (opened !== undefined) fileIo.closeSync(opened);
    cleanup();
  };
  try {
    file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    const fd = file.fd;
    const pages = await TextPreviewPages.open({
      size: fileIo.statSync(fd).size,
      read: (position: number, length: number): Promise<Uint8Array> => readPreviewRange(fd, position, length),
      decode: (bytes: Uint8Array): string => util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes),
      release,
    });
    if (isBinaryPreviewText(pages.first)) throw new Error(TEXT_PREVIEW_BINARY);
    return pages;
  } catch (error) {
    release();
    throw error as Error;
  }
}

async function openReceivedText(download: WorkdirDownload, receive: () => Promise<void>): Promise<TextPreviewPages> {
  try {
    await receive();
  } catch (error) {
    download.state.finish();
    throw error as Error;
  }
  return openTextPreviewFile(download.path, (): void => download.state.finish());
}

export function downloadTextPreviewFile(context: common.UIAbilityContext, url: string,
  current: () => boolean): Promise<TextPreviewPages> {
  const download = new WorkdirDownload(context);
  return openReceivedText(download, (): Promise<void> => download.receive(url, current, (): void => {}));
}

export function storeTextPreviewFile(context: common.UIAbilityContext, text: string,
  current: () => boolean): Promise<TextPreviewPages> {
  const download = new WorkdirDownload(context);
  return openReceivedText(download, (): Promise<void> => download.receiveText(text, current));
}
