import { socket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

export class CallbackRequest {
  id: string = '';
  callbackUrl: string = '';
  state: string = '';
  expiresAt: number = 0;
}

export function callbackValue(request: CallbackRequest, line: string, now: number): Record<string, Object> | undefined {
  const prefix = request.callbackUrl.substring(request.callbackUrl.indexOf('/', 8));
  const target = line.split(' ');
  if (!request.state || now >= request.expiresAt || target[0] !== 'GET' || !target[1]?.startsWith(prefix + '?')) return undefined;
  const values = new Map<string, string>();
  for (const item of target[1].substring(prefix.length + 1).split('&')) {
    const index = item.indexOf('=');
    if (index < 0) continue;
    const key = decodeURIComponent(item.substring(0, index));
    if (values.has(key)) return undefined;
    values.set(key, decodeURIComponent(item.substring(index + 1).replace(/\+/g, ' ')));
  }
  if (values.get('state') !== request.state || values.has('code') === values.has('error')) return undefined;
  const reply: Record<string, Object> = { 'state': request.state };
  const key = values.has('code') ? 'code' : 'error';
  reply[key] = values.get(key) ?? '';
  return reply;
}

export class PluginCallbackListener {
  private server?: socket.TCPSocketServer;
  private id: string = '';
  private result?: Record<string, Object>;
  private resolve?: (value: Record<string, Object>) => void;
  private reject?: (error: Error) => void;
  private sockets: Set<socket.TCPSocketConnection> = new Set();
  response: string = '';

  async start(request: CallbackRequest): Promise<void> {
    const match = /^http:\/\/127\.0\.0\.1:(\d+)\//.exec(request.callbackUrl);
    if (!match || this.server) throw new Error('PLUGIN_OAUTH_CALLBACK_UNSUPPORTED');
    const server = socket.constructTCPSocketServerInstance();
    this.id = request.id;
    this.server = server;
    this.result = undefined;
    server.on('connect', (connection: socket.TCPSocketConnection): void => {
      if (this.server !== server || this.result) {
        void connection.close().catch(() => {});
        return;
      }
      this.sockets.add(connection);
      let input = '';
      connection.on('message', (info: socket.SocketMessageInfo): void => {
        if (this.server !== server || this.result) {
          this.sockets.delete(connection);
          void connection.close().catch(() => {});
          return;
        }
        input += util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(info.message));
        if (!input.includes('\r\n') && input.length < 32768) return;
        let result: Record<string, Object> | undefined;
        try { result = callbackValue(request, input.split('\r\n')[0], Date.now()); } catch (_) {}
        if (result) this.result = result;
        const status = result ? '200 OK' : '400 Bad Request';
        const data = 'HTTP/1.1 ' + status + '\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n'
          + (result ? this.response : '');
        connection.send({ data: data }).catch(() => {}).finally(() => {
          this.sockets.delete(connection);
          void connection.close().catch(() => {});
          if (result && this.server === server) this.resolve?.(result);
        });
      });
    });
    try {
      await server.listen({ address: '127.0.0.1', port: Number(match[1]), family: 1 });
    } catch (error) {
      if (this.server === server) await this.close(request.id).catch(() => {});
      throw error as Error;
    }
  }

  wait(id: string): Promise<Record<string, Object>> {
    if (id !== this.id) return Promise.reject(new Error('PLUGIN_OAUTH_CLOSED'));
    if (this.result) return Promise.resolve(this.result);
    return new Promise<Record<string, Object>>((resolve, reject) => { this.resolve = resolve; this.reject = reject; });
  }

  async status(id: string): Promise<string> { return this.id === id && this.result ? 'received' : 'waiting'; }

  async close(id: string = this.id): Promise<void> {
    if (this.id !== id) return;
    this.id = '';
    this.reject?.(new Error('PLUGIN_OAUTH_CLOSED'));
    this.resolve = undefined;
    this.reject = undefined;
    const server = this.server;
    this.server = undefined;
    this.result = undefined;
    this.sockets.forEach((connection: socket.TCPSocketConnection) => { void connection.close().catch(() => {}); });
    this.sockets.clear();
    await server?.close();
  }
}
