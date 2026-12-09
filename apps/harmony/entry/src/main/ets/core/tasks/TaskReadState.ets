import { DlError } from '../device-link/DlProtocol';

export function taskReadCanReplay(error: Object): boolean {
  const text = error instanceof DlError ? error.code : error instanceof Error ? error.message : '';
  if (/REMOTE_DISABLED|CHANNEL_NOT_ALLOWED|ACCESS_REVOKED|PERMISSION_DENIED|DEVICE_UNRESPONSIVE/.test(text)) return false;
  return /NOT_CONNECTED|LINK_NOT_OPEN|DEVICE_OFFLINE|DEVICE_LINK_TIMEOUT|INVOKE_TIMEOUT|REQUEST_TIMEOUT|NETWORK_UNAVAILABLE|BACKPRESSURE|DEVICE_LINK_BUSY|TASK_READ_SUPERSEDED/.test(text);
}
