import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { AppServices } from '../AppServices';
import { InvokeSignal } from '../device-link/portable/index';
import { DlInvokeOptions } from '../device-link/DlClient';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { unwrapInvokeResult } from '../tasks/TaskStore';
import { readStr, recordOrEmpty } from '../tasks/TaskModels';
import { TaskSourceTarget } from '../messages/MessageSourcePresentation';
import { parseGhostCardSessionLink } from './view';

export function pluginTaskTarget(raw: string, source: string): TaskSourceTarget | undefined {
  const link = parseGhostCardSessionLink(raw);
  if (!link || !source) return undefined;
  const target = new TaskSourceTarget();
  target.sessionId = link.sessionId;
  target.deviceId = link.deviceId || source;
  return target;
}

export async function pluginPageDigest(text: string): Promise<string> {
  const hash = cryptoFramework.createMd('SHA256');
  await hash.update({ data: util.TextEncoder.create('utf-8').encodeInto(text) });
  const bytes = (await hash.digest()).data;
  return Array.from(bytes, (byte: number): string => byte.toString(16).padStart(2, '0')).join('');
}

export class PluginLink {
  private device: string = '';
  private owner: string = '';
  private identity: string = '';
  private packaged: boolean = false;
  private disposed: boolean = false;
  private subscriptions: Array<() => void> = [];

  async start(device: string, packaged: boolean, onLost: () => void): Promise<void> {
    const app = AppServices.instance;
    this.owner = app.moduleScope;
    this.device = device;
    this.packaged = packaged;
    if (!device || !this.owner || app.isSharedTaskPeer(device)) throw new Error('REMOTE_DISABLED');
    await app.openLink(device);
    this.identity = app.client.connectionIdentity(device);
    if (packaged && !app.client.hasPeerCapability(device, 'view-package-v1')) throw new Error('UPDATE_REQUIRED');
    this.check();
    const watch = (): void => {
      if (!this.disposed && !this.current()) onLost();
    };
    this.subscriptions = [app.onStatus(watch), app.tasks.onChanged(watch),
      app.onModulePush((peer: string, channel: string): void => {
        if (peer === device && (channel === 'link-closed' || channel === 'link-opened')) watch();
      })];
  }

  current(): boolean {
    const app = AppServices.instance;
    return !this.disposed && app.appInForeground && this.sameLink();
  }

  private sameLink(): boolean {
    const app = AppServices.instance;
    return !!this.identity && this.owner === app.moduleScope && !app.isSharedTaskPeer(this.device)
      && app.client.connectionIdentity(this.device) === this.identity && app.client.getStatus(this.device) === 'online'
      && (!this.packaged || app.client.hasPeerCapability(this.device, 'view-package-v1'))
      && app.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === this.device && row.online && row.remoteControlEnabled);
  }

  private check(): void {
    if (!this.current()) throw new Error('LINK_NOT_OPEN');
  }

  async invoke(channel: string, args: Object[], timeout?: number, signal?: InvokeSignal): Promise<Object | undefined> {
    const cleanup = channel === 'maker:mcp-apps:v1'
      ? ['cancel-open', 'teardown'].includes(readStr(recordOrEmpty(args[1]), 'op'))
      : channel === 'maker:remote-resources:invoke' && readStr(recordOrEmpty(args[0]), 'actionId') === 'close'
        && readStr(recordOrEmpty(args[0]), 'collectionId') === 'plugins';
    const guard = (): void => {
      if (cleanup && this.sameLink()) return;
      this.check();
    };
    guard();
    const options = new DlInvokeOptions();
    options.channel = channel;
    options.args = args;
    options.timeoutMs = timeout;
    options.cancelBeforeWrite = signal;
    options.preSend = guard;
    const reply = await AppServices.instance.client.invoke(this.device, options);
    guard();
    return unwrapInvokeResult(reply);
  }

  close(): void {
    this.disposed = true;
    this.subscriptions.forEach((off: () => void): void => off());
    this.subscriptions = [];
  }
}
