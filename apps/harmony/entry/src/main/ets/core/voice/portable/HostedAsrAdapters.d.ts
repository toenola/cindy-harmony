export interface SocketEvents {
  open(): void
  message(data: string | ArrayBuffer): void
  error(): void
  close(code: number): void
}
export interface NativeSocket {
  send(data: string | ArrayBuffer): void
  close(): void
}
export interface ConnectionTicket {
  websocketUrl: string
  authorizationToken: string
}
export interface HostedEvent {
  type: string
  text?: string
}
export interface HostedProvider {
  start(): Promise<void>
  stop(): Promise<void>
  appendAudio(chunk: ArrayBuffer): void
  flushAudio(): Promise<void>
  recover?(): Promise<void>
  onEvent(listener: (event: HostedEvent) => void): void
}
export function createHosted(language: string, ticket: (provider: string) => Promise<ConnectionTicket>,
  socket: (url: string, headers: Record<string, string>, events: SocketEvents) => NativeSocket,
  encode: (text: string) => Uint8Array, decode: (bytes: Uint8Array) => string,
  gzip: (bytes: Uint8Array, decompress: boolean) => Promise<Uint8Array>, context?: () => AsrContext): HostedProvider
export function encodeVolcengineAudioOnlyRequest(pcm: Uint8Array, sequence: number): Promise<Uint8Array>

interface AsrEntry { text: string; source?: string; frequency?: number; updatedAt?: number }
interface AsrContext { dictionary: string[]; history: string[]; asrEntries?: AsrEntry[] }
