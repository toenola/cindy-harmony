export type HomeConnectionNoticeKind = 'silent' | 'computer-offline';

export class HomeConnectionNotice {
  kind: HomeConnectionNoticeKind;
  deviceName: string;

  constructor(kind: HomeConnectionNoticeKind, deviceName: string = '') {
    this.kind = kind;
    this.deviceName = deviceName;
  }
}

export function homeConnectionNotice(relayStatus: string, networkUnavailable: boolean, selectedDeviceId: string,
  deviceName: string, confirmedOffline: boolean): HomeConnectionNotice {
  if (networkUnavailable || relayStatus !== 'online' || !selectedDeviceId || !confirmedOffline) {
    return new HomeConnectionNotice('silent');
  }
  return new HomeConnectionNotice('computer-offline', deviceName);
}
