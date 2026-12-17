import { workScheduler, WorkSchedulerExtensionAbility } from '@kit.BackgroundTasksKit';
import { AppConfig } from '../AppConfig';
import { AppServices } from '../core/AppServices';
import { AuthStore } from '../core/auth/AuthStore';
import { DlClient, DlClientOptions, DlOpenLinkOptions } from '../core/device-link/DlClient';
import { HelloPayload, PresenceSnapshot } from '../core/device-link/DlProtocol';
import { AgentNetSocket } from '../core/device-link/AgentNetSocket';
import { LegacyRelaySocket } from '../core/device-link/LegacyRelaySocket';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { parseDeviceView, readObj, readStr, recordOrEmpty } from '../core/tasks/TaskModels';
import { createHarmonyUsageCardStore } from '../core/usage-card/HarmonyUsageCards';
import { UsageCardStore } from '../core/usage-card/UsageCardStore';
import { refreshUsageCards } from '../core/usage-card/UsageRefresh';
import { HarmonyHttp } from '../network/HarmonyHttp';
import { HarmonyWsAdapter } from '../network/HarmonyWsAdapter';

class UsageJob {
  private stopped: boolean = false;
  private client?: DlClient;
  private encrypted?: AgentNetSocket;
  private timer: number = -1;

  stop(): void {
    this.stopped = true;
    clearTimeout(this.timer);
    this.client?.stop();
    this.client = undefined;
  }

  async run(store: UsageCardStore, auth: AuthStore, restore: () => Promise<boolean>): Promise<void> {
    const state = store.refreshTargets();
    if (!state.owner || !state.instances.length) return;
    this.timer = setTimeout(() => this.stop(), 25000);
    const app = AppServices.instance;
    const cold = !app.usageCards;
    if (cold && !await restore()) return;
    const account = auth.cacheAccountId;
    if (!account || JSON.stringify([AppConfig.region, account]) !== state.owner || this.stopped) return;
    const route = RelayRoute.instance;
    await route.prepare(account);
    const revision = route.generation;
    const epoch = auth.sessionEpoch;
    const current = (): boolean => !this.stopped && revision === route.generation && auth.sessionEpoch === epoch &&
      (cold ? !app.usageCards : app.usageCardOwner === state.owner && epoch === state.generation);
    if (!current()) return;
    if (app.client.getStatus() === 'online') {
      if (await app.loadDevices() && current()) {
        await refreshUsageCards(store, app.client, app.tasks.deviceList, state.owner, state.generation, current,
          (device: string): Promise<void> => app.openLink(device));
      }
      return;
    }
    const token = route.custom ? 'relay' : await auth.getAccessToken();
    if (!token || !current()) return;
    const options = new DlClientOptions();
    options.getToken = async (): Promise<string | null> => current() ? token : null;
    options.getWsUrl = (): string => route.wsUrl;
    options.getHello = (): HelloPayload => {
      const hello = new HelloPayload();
      hello.platform = AppConfig.deviceLinkPlatform;
      hello.appVersion = AppConfig.appVersion;
      hello.remoteControlEnabled = false;
      hello.deviceName = 'Cindy Harmony';
      return hello;
    };
    const guard = (): void => { if (!current()) throw new Error('USAGE_CARD_STALE'); };
    options.createWs = () => {
      guard();
      if (route.agentNet) {
        this.encrypted = new AgentNetSocket(route.agentNet, guard);
        return this.encrypted;
      }
      return route.legacy ? new LegacyRelaySocket(route.legacy, guard) : new HarmonyWsAdapter();
    };
    options.transportAttestation = (peer: string, id: string): Record<string, Object> | undefined => route.transportProof(peer, id);
    const client = new DlClient(options);
    this.client = client;
    client.start();
    if (!await client.waitUntilOnline(25000) || !current()) return;
    const devices = await this.directory(route, token);
    if (!devices || !current()) return;
    await store.reconcileDirectory(state.owner, state.generation, new Set<string>(devices.map((row: PresenceSnapshot): string => row.deviceId)));
    await refreshUsageCards(store, client, devices, state.owner, state.generation, current, async (id: string): Promise<void> => {
      const link = new DlOpenLinkOptions();
      link.controllerName = 'Cindy Harmony'; link.appVersion = AppConfig.appVersion;
      await client.openLink(id, link);
    });
  }

  private async directory(route: RelayRoute, token: string): Promise<PresenceSnapshot[] | null> {
    let rows: Object[];
    if (this.encrypted) {
      rows = JSON.parse(await this.encrypted.directory()) as Object[];
    } else {
      const headers: Record<string, string> = { 'Authorization': route.authorization(token) };
      const response = await new HarmonyHttp().requestJson(route.apiBase + '/api/device-link/devices',
        'GET', headers, undefined, 15000, route.custom);
      if (response.statusCode >= 300) return null;
      const body = JSON.parse(response.body) as Object;
      rows = Array.isArray(body) ? body as Object[] : recordOrEmpty(body)['devices'] as Object[];
    }
    if (!Array.isArray(rows)) return null;
    const devices: PresenceSnapshot[] = [];
    for (const row of rows) {
      const raw = recordOrEmpty(row);
      const view = parseDeviceView(raw);
      const device = new PresenceSnapshot();
      device.deviceId = this.encrypted ? readStr(readObj(raw, 'certificate'), 'deviceId') : view.deviceId;
      if (!device.deviceId) return null;
      device.online = view.online; device.platform = view.platform;
      device.remoteControlEnabled = view.remoteControlEnabled;
      device.deviceName = view.name; device.selfName = view.selfName;
      if (!view.isSelf && (!view.remoteControlKnown || view.remoteControlEnabled)) devices.push(device);
    }
    return devices;
  }
}

export default class UsageWorkSchedulerExtensionAbility extends WorkSchedulerExtensionAbility {
  private job?: UsageJob;

  onWorkStart(_work: workScheduler.WorkInfo): void {
    const app = AppServices.instance;
    const store = app.usageCards ?? createHarmonyUsageCardStore(this.context);
    const auth = app.usageCards ? app.auth : new AuthStore();
    const job = new UsageJob();
    this.job = job;
    void job.run(store, auth, async (): Promise<boolean> => {
      await auth.init(this.context);
      return auth.restoreSession();
    }).catch((): void => {}).finally((): void => {
      job.stop();
      void store.publishAll().catch((): void => {});
    });
  }

  onWorkStop(_work: workScheduler.WorkInfo): void { this.job?.stop(); }
}
