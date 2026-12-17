export class ReplySegment {
  private chunks: Uint8Array[] = [];
  private size: number = 0;
  private sequence: number = 0;

  append(sequence: number, bytes: Uint8Array, done: boolean): Uint8Array | undefined {
    if (sequence !== this.sequence++) throw new Error('AUDIO_INTERRUPTED');
    this.size += bytes.length;
    if (this.size > 8 * 1024 * 1024) throw new Error('INVALID_AUDIO');
    this.chunks.push(bytes);
    if (!done) return undefined;
    if (!this.size || this.size % 2) throw new Error('INVALID_AUDIO');
    const data = new Uint8Array(this.size);
    let offset = 0;
    for (const chunk of this.chunks) {
      data.set(chunk, offset);
      offset += chunk.length;
    }
    return data;
  }
}
