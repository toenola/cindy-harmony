import { COMPOSER_FILE_READ_FAILED } from './ComposerFileCandidate';

export function readExactFileBytes(size: number, read: (buffer: ArrayBuffer, length: number) => number): ArrayBuffer {
  const bytes = new Uint8Array(size);
  if (size === 0) return bytes.buffer;
  const chunk = new ArrayBuffer(Math.min(size, 256 * 1024));
  let offset = 0;
  while (offset < size) {
    const count = read(chunk, Math.min(chunk.byteLength, size - offset));
    if (count <= 0) throw new Error(COMPOSER_FILE_READ_FAILED);
    bytes.set(new Uint8Array(chunk, 0, count), offset);
    offset += count;
  }
  return bytes.buffer;
}
