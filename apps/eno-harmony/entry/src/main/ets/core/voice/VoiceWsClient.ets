import { voiceSocketDiagnostic } from './VoiceDiagnostics'
import { webSocket } from '@kit.NetworkKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { NativeSocket, SocketEvents } from './portable/HostedAsrAdapters'

export class VoiceWsClient implements NativeSocket {
  private socket: webSocket.WebSocket = webSocket.createWebSocket()
  private sent: number = 0
  private outgoing: Promise<void> = Promise.resolve()
  private closed: boolean = false
  private events: SocketEvents
  constructor(address: string, headers: Record<string, string>, events: SocketEvents) {
    this.events = events
    this.socket.on('open', (error: BusinessError) => {
      if (!this.closed) { if (error) events.error(); else { voiceSocketDiagnostic(true, 0); events.open() } }
    })
    this.socket.on('message', (error: BusinessError, data: string | ArrayBuffer) => {
      if (!this.closed) { if (error) events.error(); else events.message(data) }
    })
    this.socket.on('close', (_error: BusinessError, result: webSocket.CloseResult) => {
      if (!this.closed) events.close(result.code)
    })
    this.socket.on('error', () => { if (!this.closed) events.error() })
    const options: webSocket.WebSocketRequestOptions = { header: headers }
    this.socket.connect(address, options).catch(() => { if (!this.closed) events.error() })
  }
  send(data: string | ArrayBuffer): void {
    this.outgoing = this.outgoing.then(async (): Promise<void> => {
      if (!this.closed && await this.socket.send(data)) this.sent++
    }).catch(() => { if (!this.closed) this.events.error() })
  }
  close(): void {
    if (this.closed) return
    this.closed = true
    voiceSocketDiagnostic(false, this.sent)
    this.socket.close().catch(() => {})
  }
}
