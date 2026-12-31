import { common } from '@kit.AbilityKit';
import { mdns } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { NativeLan, Subscription, LanEvent } from './portable/discovery';

const TYPE = '_cindy-agentnet._udp';

export class AgentNetLan implements NativeLan {
  private context: common.Context;
  private browser?: mdns.DiscoveryService;
  private publishing: Promise<void> = Promise.resolve();
  private published?: mdns.LocalServiceInfo;
  private name: string = '';
  private port: number = 0;
  private receive?: (event: LanEvent) => void;
  private peers: Map<string, mdns.LocalServiceInfo> = new Map();
  private refresh: number = -1;

  foreground: () => boolean;
  onForeground: (listener: (active: boolean) => void) => Subscription;

  constructor(context: common.Context, foreground: () => boolean,
    onForeground: (listener: (active: boolean) => void) => Subscription) {
    this.context = context;
    this.foreground = foreground;
    this.onForeground = onForeground;
  }

  addListener(name: string, receive: (event: LanEvent) => void): Subscription {
    this.receive = receive;
    return { remove: (): void => { if (this.receive === receive) this.receive = undefined; } };
  }

  private async resolve(peer: mdns.LocalServiceInfo, id: string): Promise<void> {
    const info = await mdns.resolveLocalService(this.context, peer);
    const attrs = info.serviceAttribute;
    if (this.name !== id || this.peers.get(peer.serviceName) !== peer || !attrs || attrs.length > 8 ||
      !info.host?.address || !info.port) return;
    const txt: Record<string, string> = {};
    for (const attr of attrs) {
      if (attr.value.length > 200 || attr.key.length > 8) return;
      txt[attr.key] = attr.value.map((v: number): string => String.fromCharCode(v)).join('');
    }
    this.receive?.({ id: id, port: info.port, addresses: [info.host.address], txt: txt });
  }

  async startLan(port: number, txt: string): Promise<string> {
    if (this.name) void this.stopLan(this.name).catch((): void => {});
    const id = 'cindy-' + util.generateRandomUUID();
    this.name = id;
    this.port = port;
    try {
      const browser = mdns.createDiscoveryService(this.context, TYPE);
      this.browser = browser;
      browser.on('serviceFound', (peer: mdns.LocalServiceInfo): void => {
        if (this.name !== id || peer.serviceName === id || !peer.serviceName.startsWith('cindy-') ||
          peer.serviceName.length > 128 || this.peers.size >= 128) return;
        this.peers.set(peer.serviceName, peer);
        void this.resolve(peer, id).catch((): void => {});
      });
      browser.on('serviceLost', (peer: mdns.LocalServiceInfo): void => {
        if (id === this.name) this.peers.delete(peer.serviceName);
      });
      browser.startSearchingMDNS();
      this.refresh = setInterval(() => {
        this.peers.forEach((peer: mdns.LocalServiceInfo) => { void this.resolve(peer, id).catch((): void => {}); });
      }, 5000);
      await this.updateLan(id, txt);
      return id;
    } catch (error) {
      await this.stopLan(id);
      throw error as Error;
    }
  }

  updateLan(id: string, txt: string): Promise<void> {
    const next = this.publishing.then((): Promise<void> => this.publish(id, txt));
    this.publishing = next.catch((): void => {});
    return next;
  }

  private async publish(id: string, txt: string): Promise<void> {
    if (id !== this.name) return;
    if (this.published) await this.unpublish();
    if (id !== this.name) return;
    const fields = JSON.parse(txt) as Record<string, string>;
    const attrs: mdns.ServiceAttribute[] = [];
    for (const key of Object.keys(fields)) {
      attrs.push({ key: key, value: fields[key].split('').map((ch: string): number => ch.charCodeAt(0)) });
    }
    const service = await mdns.addLocalService(this.context, {
      serviceName: id, serviceType: TYPE, port: this.port, serviceAttribute: attrs
    });
    if (id === this.name) this.published = service;
    else await mdns.removeLocalService(this.context, service);
  }

  withdrawLan(id: string): Promise<void> {
    const next = this.publishing.then(async (): Promise<void> => {
      if (id === this.name) await this.unpublish();
    });
    this.publishing = next.catch((): void => {});
    return next;
  }

  private async unpublish(): Promise<void> {
    const previous = this.published;
    this.published = undefined;
    if (previous) await mdns.removeLocalService(this.context, previous);
  }

  async stopLan(id: string): Promise<void> {
    if (id !== this.name) return;
    this.name = '';
    clearInterval(this.refresh);
    this.peers.clear();
    const browser = this.browser;
    this.browser = undefined;
    try {
      browser?.off('serviceFound');
      browser?.off('serviceLost');
      browser?.stopSearchingMDNS();
    } finally {
      const removal = this.publishing.then(async (): Promise<void> => {
        await this.unpublish();
      });
      this.publishing = removal.catch((): void => {});
      await removal;
    }
  }
}
