import { ComposerModelOption, recommendedPickerEffort } from '../ComposerCatalog';

export class PickerSourcePresentation {
  key: string = '';
  kind: string = 'provider';
  deviceId: string = '';
  name: string = '';
  account: string = '';
  mark: string = '';
  initials: string = '';
  available: boolean = false;
  models: ComposerModelOption[] = [];
}

export class PickerComputerPresentation {
  deviceId: string = '';
  name: string = '';
  sources: PickerSourcePresentation[] = [];
}

export function pickerSourceKey(row: ComposerModelOption, hostDeviceId: string): string {
  return JSON.stringify([row.agentDeviceId || hostDeviceId, row.providerId || row.pickerHarness, row.pickerProviderAccount]);
}

export function pickerComputerSources(rows: ComposerModelOption[], hostDeviceId: string, hostName: string,
  query: string = ''): PickerComputerPresentation[] {
  const computers = new Map<string, PickerComputerPresentation>();
  const sources = new Map<string, PickerSourcePresentation>();
  const text = query.trim().toLowerCase();
  for (const row of rows) {
    const deviceId = row.agentDeviceId || hostDeviceId;
    const deviceName = row.agentDeviceName || (deviceId === hostDeviceId ? hostName : '');
    const name = row.pickerProviderTitle || row.providerName || row.providerId || row.pickerHarness;
    if (text && ![name, row.pickerProviderAccount, deviceName, row.id, row.label, row.description]
      .some((value: string): boolean => value.toLowerCase().includes(text))) continue;
    let computer = computers.get(deviceId);
    if (computer === undefined) {
      computer = new PickerComputerPresentation();
      computer.deviceId = deviceId;
      computer.name = deviceName;
      computers.set(deviceId, computer);
    }
    const key = pickerSourceKey(row, hostDeviceId);
    let source = sources.get(key);
    if (source === undefined) {
      source = new PickerSourcePresentation();
      source.key = key;
      source.deviceId = deviceId;
      source.kind = row.pickerHarness === 'acp' ? 'plugin' : 'provider';
      source.name = name;
      source.account = row.pickerProviderAccount;
      source.mark = row.providerLogoKind;
      source.initials = name.trim().slice(0, 1).toUpperCase();
      sources.set(key, source);
      computer.sources.push(source);
    }
    source.models.push(row);
    if (!row.suspended && row.availability !== 'requires_payment') source.available = true;
  }
  const host = computers.get(hostDeviceId);
  const other = Array.from(computers.values()).filter((row: PickerComputerPresentation): boolean => row.deviceId !== hostDeviceId);
  return host === undefined ? other : [host, ...other];
}

export class PickerPillPresentation {
  modelLabel: string = '';
  sourceLabel: string = '';
  disabledReason: string = '';
  effort: string = '';
  recommendedEffort: string = '';
  efforts: string[] = [];
  speed: string = 'normal';
  speeds: string[] = [];
  hasSettings: boolean = false;
}

export function pickerPillPresentation(row: ComposerModelOption, effort: string, speed: string,
  disabledReason: string = ''): PickerPillPresentation {
  const pill = new PickerPillPresentation();
  pill.modelLabel = row.label || row.id;
  pill.sourceLabel = row.pickerProviderTitle || row.providerName;
  pill.disabledReason = disabledReason;
  pill.effort = effort;
  pill.recommendedEffort = recommendedPickerEffort(row);
  pill.efforts = row.efforts.slice();
  pill.speed = speed;
  if (row.supportsFastMode || row.supportsUltrafastMode) pill.speeds.push('normal');
  if (row.supportsFastMode) pill.speeds.push('fast');
  if (row.supportsUltrafastMode) pill.speeds.push('ultrafast');
  pill.hasSettings = pill.efforts.length > 1 || pill.speeds.length > 1;
  return pill;
}

export interface ModelPickerActions {
  changeSource: (key: string) => void;
  changeQuery: (query: string) => void;
  selectModel: (row: ComposerModelOption) => void;
  openModels: () => void;
  openModelSettings: () => void;
  chooseEffort: (effort: string) => void;
  chooseSpeed: (speed: string) => void;
}
