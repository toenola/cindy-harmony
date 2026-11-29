import { zlib } from '@kit.BasicServicesKit'

// RFC 1952 wraps DEFLATE with a gzip header and trailer (windowBits = 15 + 16).
export async function voiceGzip(bytes: Uint8Array, decompress: boolean): Promise<Uint8Array> {
  const input = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer
  const zip = zlib.createZipSync()
  const stream: zlib.ZStream = {}
  let status = decompress ? await zip.inflateInit2(stream, 31) :
    await zip.deflateInit2(stream, zlib.CompressLevel.COMPRESS_LEVEL_BEST_SPEED, zlib.CompressMethod.DEFLATED,
      31, zlib.MemLevel.MEM_LEVEL_DEFAULT, zlib.CompressStrategy.COMPRESS_STRATEGY_DEFAULT_STRATEGY)
  if (status !== zlib.ReturnStatus.OK) throw new Error('recognition')
  try {
    let capacity: number
    if (decompress) {
      if (input.byteLength < 18) throw new Error('recognition')
      const size = new DataView(input).getUint32(input.byteLength - 4, true)
      if (size > 4 * 1024 * 1024) throw new Error('recognition')
      capacity = Math.max(1, size)
    } else capacity = await zip.deflateBound(stream, input.byteLength)
    const output = new ArrayBuffer(capacity)
    const frame: zlib.ZStream = { nextIn: input, availableIn: input.byteLength, nextOut: output, availableOut: capacity }
    status = decompress ? await zip.inflate(frame, zlib.CompressFlushMode.FINISH) :
      await zip.deflate(frame, zlib.CompressFlushMode.FINISH)
    if (status !== zlib.ReturnStatus.STREAM_END) throw new Error('recognition')
    const result = await zip.getZStream()
    if (result.totalOut === undefined || result.totalOut > capacity) throw new Error('recognition')
    return new Uint8Array(output.slice(0, result.totalOut))
  } finally {
    if (decompress) await zip.inflateEnd(stream)
    else await zip.deflateEnd(stream)
  }
}
