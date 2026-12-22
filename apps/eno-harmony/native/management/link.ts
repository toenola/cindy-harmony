export { isCloudDeviceId } from '../../../../packages/device-link/src/cloudDeviceId';
export * from '../../../../packages/device-link/src/peerAppUpdate';
export * from '../../../../packages/device-link/src/machineStatus';
export * from '../../../../packages/device-link/src/sharedTaskPeer';
export * from '../../../../packages/device-link/src/providerSharePeer';
export * from '../../../../packages/device-link/src/remoteResources';
export class DeviceLinkError extends Error {}
export function isRemoteResourcesUnsupported(e: any) {
  return ['CHANNEL_NOT_ALLOWED','DEVICE_LINK_CHANNEL_NOT_ALLOWED'].includes(e?.code) || String(e).includes('CHANNEL_NOT_ALLOWED');
}
