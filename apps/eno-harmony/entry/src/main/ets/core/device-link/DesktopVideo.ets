import { webview } from '@kit.ArkWeb';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { AppConfig } from '../../AppConfig';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { DesktopSession } from './DesktopSession';

export class DesktopVideo {
  controller = new webview.WebviewController();
  private ready: boolean = false;
  private configuration: number = 0;
  private session?: DesktopSession;
  private config?: Record<string, Object>;
  private load?: () => Promise<Object>;

  bind(session: DesktopSession, device: string, token: () => Promise<string | null>, valid: () => boolean): void {
    this.session = session;
    this.load = async (): Promise<Object> => {
      if (!valid()) throw new Error('ICE_UNAVAILABLE');
      const access = await token();
      if (!access || !valid()) throw new Error('ICE_UNAVAILABLE');
      const headers: Record<string, string> = { 'Authorization': 'Bearer ' + access, 'Cache-Control': 'no-store' };
      const response = await new HarmonyHttp().requestJson(AppConfig.deviceLinkApiBaseUrl +
        '/api/device-link/ice-servers?peerDeviceId=' + encodeURIComponent(device), 'GET', headers, undefined, 8000, true);
      if (!valid() || response.statusCode !== 200) throw new Error('ICE_UNAVAILABLE');
      return JSON.parse(response.body) as Object;
    };
  }

  loaded(): void {
    this.ready = true;
    if (this.config) this.send(this.config);
  }

  exited(): void {
    this.ready = false;
    this.session?.videoActive(false);
  }

  configure(config?: Record<string, Object>): void {
    this.configuration++;
    if (config) config['configuration'] = this.configuration;
    this.config = config;
    const stop: Record<string, Object> = { 'type': 'stop' };
    this.send(config ?? stop);
  }

  private send(data: Record<string, Object>): void {
    if (!this.ready) return;
    void this.controller.runJavaScript('window.desktopVideo(' + JSON.stringify(data) + ')')
      .catch((): void => this.exited());
  }

  postMessage = (raw: string): void => {
    const data = recordOrEmpty(JSON.parse(raw) as Object);
    const config = this.config;
    if (!config || !this.ready || data['configuration'] !== config['configuration'] || data['epoch'] !== readObj(config, 'lease')['lease']) return;
    const type = readStr(data, 'type');
    if (type === 'reconnecting') this.session?.videoReconnecting();
    if (type === 'video') this.session?.videoActive(data['active'] === true, data['directFailed'] === true ? true : undefined);
    if (type === 'channelClosed') void this.session?.stop();
    if (type === 'route') this.session?.videoPath(readStr(data, 'route'));
    if (type === 'turn') this.session?.turnAvailable(data['available'] === true);
    if (type === 'request') void this.respond(config, data);
  };

  private async respond(config: Record<string, Object>, data: Record<string, Object>): Promise<void> {
    const message = readObj(data, 'message');
    const reply: Record<string, Object> = { 'type': 'reply', 'id': data['id'] };
    try {
      const result = message['op'] === 'iceConfig' ? await this.load?.() : await this.session?.signal(message);
      if (result) reply['value'] = result;
    } catch (e) {
      reply['error'] = String(e).match(/DESKTOP_[A-Z_]+/)?.[0] ?? 'RTC_UNAVAILABLE';
    }
    if (config === this.config) this.send(reply);
  }
}
