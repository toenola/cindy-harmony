import { fileIo, fileUri } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { image } from '@kit.ImageKit';
import { http } from '@kit.NetworkKit';
import { readFileBytes } from './ImagePreprocess';
import { decodeInlineFile } from '../files/InlineFile';

export function composerImageSource(uri: string): string {
  return uri.startsWith('/') ? fileUri.getUriFromPath(uri) : uri;
}

export function saveComposerImage(directory: string, bytes: ArrayBuffer, extension: string): string {
  const path = directory + '/cindy-composer-' + util.generateRandomUUID() + '.' + extension;
  const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
  try {
    fileIo.writeSync(file.fd, bytes);
  } finally {
    fileIo.closeSync(file);
  }
  return path;
}

export function discardComposerImage(path: string): void {
  try { fileIo.unlinkSync(path); } catch (_) {}
}

export async function annotationSource(uri: string): Promise<image.PixelMap> {
  let bytes: ArrayBuffer;
  const limit = 30 * 1024 * 1024;
  const inline = decodeInlineFile(uri);
  if (inline !== null) {
    bytes = inline;
  } else if (/^https?:\/\//.test(uri)) {
    const request = http.createHttp();
    try {
      const response = await request.request(uri, { expectDataType: http.HttpDataType.ARRAY_BUFFER, maxLimit: limit });
      if (response.responseCode !== 200) throw new Error('ANNOTATION_DOWNLOAD_FAILED');
      bytes = response.result as ArrayBuffer;
    } finally {
      request.destroy();
    }
  } else {
    bytes = await readFileBytes(uri);
  }
  if (bytes.byteLength > limit) throw new Error('ANNOTATION_IMAGE_TOO_LARGE');
  const source = image.createImageSource(bytes);
  try { return await source.createPixelMap(); } finally { await source.release(); }
}
