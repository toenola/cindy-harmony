import { util } from '@kit.ArkTS';
import { zlib } from '@kit.BasicServicesKit';

export async function gunzipInvokeResult(base64: string, maxChars: number): Promise<string> {
  const byteLimit = maxChars * 3;
  if (base64.length > Math.ceil(byteLimit / 3) * 4) throw new Error('INVOKE_GZIP_TOO_LARGE');
  const bytes = new util.Base64Helper().decodeSync(base64);
  if (bytes.byteLength < 18) throw new Error('INVOKE_GZIP_INVALID');
  const size = new DataView(bytes.buffer, bytes.byteOffset + bytes.byteLength - 4, 4).getUint32(0, true);
  if (size > byteLimit) throw new Error('INVOKE_GZIP_TOO_LARGE');
  const zip = zlib.createZipSync();
  const stream: zlib.ZStream = {};
  const initialized = await zip.inflateInit2(stream, 31);
  if (initialized !== zlib.ReturnStatus.OK) throw new Error('INVOKE_GZIP_INIT_FAILED');
  try {
    const input = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
    const capacity = Math.max(1, size);
    const output = new ArrayBuffer(capacity);
    const frame: zlib.ZStream = { nextIn: input, availableIn: input.byteLength, nextOut: output, availableOut: capacity };
    const status = await zip.inflate(frame, zlib.CompressFlushMode.FINISH);
    if (status !== zlib.ReturnStatus.STREAM_END) throw new Error('INVOKE_GZIP_INVALID');
    const result = await zip.getZStream();
    if (result.totalOut !== size || result.totalIn !== bytes.byteLength) throw new Error('INVOKE_GZIP_INVALID');
    const text = util.TextDecoder.create('utf-8', { fatal: true, ignoreBOM: true })
      .decodeToString(new Uint8Array(output, 0, size));
    if (text.length > maxChars) throw new Error('INVOKE_GZIP_TOO_LARGE');
    return text;
  } finally {
    await zip.inflateEnd(stream);
  }
}
