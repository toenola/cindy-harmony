import { AppConfig } from '../../AppConfig';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { AuthStore } from '../auth/AuthStore';
import { ChatBlock } from './ChatModels';
import { SharePage, SharePlugin, groupPluginPage, groupPluginSharePath, batchGroupPlugin,
  groupPluginShareDetail, groupPluginPresentation, groupPluginUrls, readBotGroupPluginCard } from './groupCards';

export class PluginBubble {
  caption: string = '';
  id: string = '';
  scope: string = '';
  urls: string[] = [];
}

export function pluginBubble(body: string, blocks: ChatBlock[]): PluginBubble {
  const result = new PluginBubble();
  const message: Record<string, Object> = { 'content': blocks };
  const card = readBotGroupPluginCard(message);
  result.urls = groupPluginUrls(body, AppConfig.shareBaseUrl);
  const preview = groupPluginPresentation(body, card, []);
  result.caption = preview?.caption ?? body;
  result.id = preview?.market?.pluginId ?? '';
  result.scope = preview?.market?.scope ?? '';
  return result;
}

const pluginOrigin = AppConfig.region === 'cn' ? 'https://plugin.cindy.com.cn' : 'https://plugin.cindy.app';
const pending = new Map<string, Promise<SharePlugin | null | undefined>>();

export class ChatPlugins {
  private auth: AuthStore;
  private epoch: number;
  constructor(auth: AuthStore) { this.auth = auth; this.epoch = auth.sessionEpoch; }

  private async read(url: string, organization: boolean, body?: string): Promise<Object> {
    const headers: Record<string, string> = {};
    if (organization) {
      const token = await this.auth.getAccessToken();
      if (!token || this.epoch !== this.auth.sessionEpoch) throw new Error('OWNER_CHANGED');
      headers['Authorization'] = 'Bearer ' + token;
    }
    if (organization || body) headers['x-cindy-version'] = AppConfig.appVersion;
    const response = await new HarmonyHttp().requestJson(url, body ? 'POST' : 'GET', headers, body, 12000, true);
    if (response.statusCode === 403) throw new Error('FORBIDDEN');
    if (this.epoch !== this.auth.sessionEpoch || response.statusCode !== 200) throw new Error('CHAT_UNAVAILABLE');
    return JSON.parse(response.body) as Object;
  }

  async catalog(scope: string, query: string, cursor: string): Promise<SharePage> {
    const url = pluginOrigin + '/api/plugins/catalog?scope=' + scope + '&limit=20&counts=false&usage=none' +
      (query.trim() ? '&query=' + encodeURIComponent(query.trim()) : '') + (cursor ? '&cursor=' + encodeURIComponent(cursor) : '');
    return groupPluginPage(await this.read(url, scope === 'organization'), scope);
  }

  preview(scope: string, id: string, url: string): Promise<SharePlugin | null | undefined> {
    const key = JSON.stringify([this.epoch, scope, id, url]);
    const existing = pending.get(key);
    if (existing) return existing;
    const task = this.load(scope, id, url).finally((): void => { pending.delete(key); });
    pending.set(key, task);
    return task;
  }

  private async load(scope: string, id: string, url: string): Promise<SharePlugin | null | undefined> {
    if (url) {
      const path = groupPluginSharePath(url, AppConfig.shareBaseUrl);
      return path ? groupPluginShareDetail(await this.read(AppConfig.shareBaseUrl + path, false), url) : null;
    }
    return batchGroupPlugin(this.epoch, scope, id, (body: string): Promise<Object> =>
      this.read(pluginOrigin + '/api/plugins/resolve?usage=none', scope === 'organization', body));
  }
}
