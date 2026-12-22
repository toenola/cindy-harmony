import { AppServices } from '../AppServices';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { installPlatformUrl } from '../device-link/PlatformUrl';
import { RelayRoute } from '../device-link/RelayRoute';
import { HarmonyHttp, HttpMethod } from '../../network/HarmonyHttp';
import { deviceDirectoryCoverage, readStr, readNum, readObj, recordOrEmpty, parseDeviceView, DeviceView } from '../tasks/TaskModels';
import { owner, RemoteOptions, computer, updateEntry } from './portable';

export class ManagedDevice extends DeviceView {
  app?: string;
  modelLabel: string = '';
  osVersion: string = '';
  cpuLabel: string = '';
  memoryGb: number = 0;
  icon: string = '';
  update: string = '';
}

export function deviceRow(raw: Record<string, Object>): ManagedDevice {
  const row = new ManagedDevice();
  const base = parseDeviceView(raw);
  row.deviceId = base.deviceId;
  row.selfName = base.selfName;
  row.name = base.name;
  row.platform = base.platform;
  row.appVersion = base.appVersion;
  row.online = base.online;
  row.busy = base.busy;
  row.remoteControlKnown = base.remoteControlKnown;
  row.remoteControlEnabled = base.remoteControlEnabled;
  row.lastSeenAt = base.lastSeenAt;
  row.isSelf = base.isSelf;
  row.app = raw['app'] as string;
  const info = readObj(raw, 'deviceInfo');
  row.modelLabel = readStr(info, 'modelLabel');
  row.osVersion = readStr(info, 'osVersion');
  row.cpuLabel = readStr(info, 'cpuLabel');
  row.memoryGb = readNum(info, 'memoryGb', 0);
  return row;
}

export function liveDevice(row: ManagedDevice, live: PresenceSnapshot): ManagedDevice | null {
  if (row.online === live.online && row.busy === live.busy && row.remoteControlEnabled === live.remoteControlEnabled &&
    row.appVersion === live.appVersion) return null;
  const next = new ManagedDevice();
  next.deviceId = row.deviceId;
  next.selfName = row.selfName;
  next.name = row.name;
  next.platform = row.platform;
  next.appVersion = live.appVersion;
  next.online = live.online;
  next.busy = live.busy;
  next.remoteControlKnown = row.remoteControlKnown || live.remoteControlKnown;
  next.remoteControlEnabled = live.remoteControlEnabled;
  next.lastSeenAt = live.lastSeenAt || row.lastSeenAt;
  next.isSelf = row.isSelf;
  next.app = row.app;
  next.modelLabel = row.modelLabel;
  next.osVersion = row.osVersion;
  next.cpuLabel = row.cpuLabel;
  next.memoryGb = row.memoryGb;
  next.icon = row.icon;
  next.update = row.update;
  return next;
}

export class Directory {
  private app = AppServices.instance;
  private membership = this.app.auth.activeMembership;
  private relayUser = this.app.auth.cacheAccountId;
  private epoch = this.app.auth.sessionEpoch;
  private route = RelayRoute.instance.generation;
  private key = 'device.icon.' + RelayRoute.instance.cacheScope(this.app.auth.cacheAccountId) + '.';
  private items: ManagedDevice[] = [];

  constructor() {
    installPlatformUrl();
    owner(JSON.stringify([this.epoch, this.route]));
  }

  current(): boolean {
    return this.epoch === this.app.auth.sessionEpoch && this.route === RelayRoute.instance.generation;
  }

  sameAccount(): boolean {
    return this.app.auth.isLoggedIn && this.membership === this.app.auth.activeMembership &&
      (!this.relayUser || this.relayUser === this.app.auth.cacheAccountId);
  }

  static observe(changed: () => void): () => void {
    const app = AppServices.instance;
    const offAuth = app.auth.onChanged(changed);
    const offStatus = app.onStatus(() => { void Promise.resolve().then(changed); });
    return () => { offAuth(); offStatus(); };
  }

  private check(): void { if (!this.current()) throw new Error('OWNER_CHANGED'); }

  invoke = async (id: string, channel: string, args: Object[], opts?: RemoteOptions): Promise<Object | undefined> => {
    return this.app.invokeOwnedModule(id, channel, args, channel === 'device-link:peer-app-update:v1' ? 20000 : undefined,
      (): boolean => {
        if (!this.current() || !this.items.some((r: ManagedDevice): boolean => r.deviceId === id && computer(r))) return false;
        opts?.preSend?.();
        return true;
      });
  };

  private async request(method: HttpMethod, id: string = '', body: string = ''): Promise<Record<string, Object>> {
    this.check();
    const route = RelayRoute.instance;
    const path = '/devices' + (id ? '/' + encodeURIComponent(id) : '');
    if (route.agentNet) {
      const text = await this.app.encryptedDirectoryRequest(method, path, body);
      this.check();
      if (method === 'GET') {
        let rows: Record<string, Object>[];
        try { rows = JSON.parse(text) as Record<string, Object>[]; }
        catch (_) { throw new Error('INVALID_RESPONSE'); }
        for (const row of rows) {
          row['deviceId'] = readStr(readObj(row, 'certificate'), 'deviceId');
          row['isSelf'] = row['deviceId'] === route.agentNet.deviceId;
        }
        return { 'devices': rows };
      }
      if (!route.parallelLegacy) return { 'deleted': method === 'DELETE' };
    }
    const legacy = route.parallelLegacy;
    const token = legacy ? '' : await this.app.auth.getAccessToken();
    this.check();
    const headers: Record<string, string> = { 'Authorization': legacy ? 'CindyRelay ' + legacy.credential :
      route.authorization(token ?? '') };
    const res = await new HarmonyHttp().requestJson((legacy?.baseUrl ?? route.apiBase) + '/api/device-link' + path,
      method, headers, body || undefined, 8000, true);
    this.check();
    let value: Record<string, Object>;
    try { value = JSON.parse(res.body) as Record<string, Object>; }
    catch (_) { throw new Error('INVALID_RESPONSE'); }
    if (res.statusCode >= 300) {
      const code = readStr(readObj(value, 'error'), 'code') || readStr(value, 'code');
      if (route.agentNet && res.statusCode === 404 && code === 'NOT_FOUND') return { 'deleted': true };
      throw new Error(code);
    }
    return value;
  }

  async list(): Promise<ManagedDevice[]> {
    const scope = this.app.moduleScope;
    const raw = await this.request('GET');
    const rows = (raw['devices'] as Object[]).map((value: Object): ManagedDevice => deviceRow(recordOrEmpty(value)));
    for (const row of rows) {
      row.icon = await this.app.privateClientStorage.get(this.key + row.deviceId, '');
      row.update = updateEntry(row.deviceId).kind;
    }
    this.check();
    this.items = rows;
    const coverage = deviceDirectoryCoverage(raw, rows, RelayRoute.instance.custom, scope === this.app.moduleScope);
    this.app.tasks.mergeServerDevices(rows, false, coverage.route, coverage.account);
    return rows;
  }

  async icon(id: string, value: string): Promise<void> {
    this.check();
    if (value) await this.app.privateClientStorage.set(this.key + id, value);
    else await this.app.privateClientStorage.remove(this.key + id);
  }

  async rename(row: ManagedDevice, name: string): Promise<void> {
    this.check();
    if (row.isSelf) await this.app.renameSelfDevice(name);
    else await this.request('PATCH', row.deviceId, JSON.stringify({ name: name }));
  }

  async remove(row: ManagedDevice): Promise<void> {
    const id = row.deviceId;
    const response = await this.request('DELETE', id);
    if (!response['deleted']) throw new Error('DELETE_FAILED');
    this.app.tasks.forgetManagedDevice(id);
    await this.icon(id, '');
  }
}
