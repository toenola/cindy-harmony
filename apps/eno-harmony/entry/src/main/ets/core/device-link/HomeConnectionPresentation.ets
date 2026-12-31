export type HomeConnectionNoticeKind = 'silent' | 'computer-offline' | 'slow';

export class HomeConnectionNotice {
  kind: HomeConnectionNoticeKind;
  deviceName: string;

  constructor(kind: HomeConnectionNoticeKind, deviceName: string = '') {
    this.kind = kind;
    this.deviceName = deviceName;
  }
}

export function homeConnectionNotice(relayStatus: string, networkUnavailable: boolean, selectedDeviceId: string,
  deviceName: string, confirmedOffline: boolean, slow: boolean = false): HomeConnectionNotice {
  if (!networkUnavailable && relayStatus === 'online' && slow && !confirmedOffline) return new HomeConnectionNotice('slow');
  if (networkUnavailable || relayStatus !== 'online' || !selectedDeviceId || !confirmedOffline) {
    return new HomeConnectionNotice('silent');
  }
  return new HomeConnectionNotice('computer-offline', deviceName);
}
