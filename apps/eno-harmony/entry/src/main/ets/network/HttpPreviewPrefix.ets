export class HttpPreviewPrefix {
  private buffer: ArrayBuffer;
  private bytes: Uint8Array;
  private written: number = 0;
  private headerStatus: number = 0;

  constructor(limit: number) {
    this.buffer = new ArrayBuffer(limit);
    this.bytes = new Uint8Array(this.buffer);
  }

  headers(headers: Object): void {
    const keys = Object.keys(headers);
    for (const key of keys) {
      const statusLine = /^HTTP\/\S+\s+([2-5][0-9]{2})(?:\s|$)/i.exec(key);
      if (!statusLine || /connection established/i.test(key)) continue;
      const status = Number(statusLine[1]);
      if (status < 300 || status >= 400) this.headerStatus = status;
    }
  }

  append(chunk: ArrayBuffer): void {
    const count = Math.min(chunk.byteLength, this.bytes.length - this.written);
    this.bytes.set(new Uint8Array(chunk, 0, count), this.written);
    this.written += count;
  }

  ready(): boolean {
    return this.written === this.bytes.length && this.headerStatus >= 200 && this.headerStatus < 300;
  }

  result(): ArrayBuffer {
    return this.written === this.bytes.length ? this.buffer : this.buffer.slice(0, this.written);
  }
}
