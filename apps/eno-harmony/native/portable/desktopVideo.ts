import { MobileVideoRoute } from '../../../mobile/src/remote-desktop/videoRoutePreference';
import { mountRemoteDesktopViewer } from '../../../../packages/maker-shared/src/remote-desktop/viewerRuntime.js';
import { RemoteDesktopViewerMedia } from '../../../../packages/device-link/src/remoteDesktopViewerMedia';
import { resolveDesktopVideoIceConfig } from '../../../../packages/device-link/src/remoteDesktopIceConfig';
import { REMOTE_DESKTOP_NETWORK, REMOTE_DESKTOP_ICE_SERVERS } from '../../../../packages/device-link/src/remoteDesktopIce';
import { DESKTOP_KEY_CODES } from '../../../../packages/device-link/src/remoteDesktop';

const post = data => window.CindyVideo.postMessage(JSON.stringify({ ...data, configuration: current.configuration }));
let current = null, sequence = 0;
const pending = new Map();
const videoRoute = new MobileVideoRoute();
const request = (message, check) => new Promise((resolve, reject) => {
  check?.();
  const id = ++sequence;
  pending.set(id, { resolve, reject });
  post({ type: 'request', id, epoch: current.lease.lease, message });
});
const media = new RemoteDesktopViewerMedia({
  request,
  current: () => current && {
    ...current, route: videoRoute.route(current.route, () => false, current.caps)
  },
  loadIce: () => resolveDesktopVideoIceConfig(() => request({op:'iceConfig'})),
  send: message => viewer.receive(videoRoute.receiverMessage(message)),
  preferUdpRelay: () => videoRoute.preferUdpRelay,
  onIceAvailability: available => post({type:'turn', available, epoch:current.lease.lease})
});
function event(message) {
  if (!current || current.lease.lease !== message.epoch) return;
  if (['offer','ice','iceConfig'].includes(message.type)) {
    void media.handle(message);
  } else if (message.type === 'reconnecting' && media.matches(message.attemptId)) {
    post({type:'reconnecting', epoch:message.epoch});
  } else if (message.type === 'streaming' && media.streaming(message.attemptId)) {
    videoRoute.pictureShown();
    post({type:'video', epoch:message.epoch, active:true});
  } else if (message.type === 'fallback') {
    const reason = media.fallbackReason(message);
    if (!media.fallback(message)) return;
    const directFailed = videoRoute.attemptEnded(reason) && current.route === 'direct';
    post({type:'video', epoch:message.epoch, active:false, directFailed});
  } else if (message.type === 'channelClosed') {
    post({type:'channelClosed', epoch:message.epoch});
  } else if (message.type === 'network' && message.route && media.matches(message.attemptId)) {
    post({type:'route', epoch:message.epoch, route:message.transport});
  }
}
const viewer = mountRemoteDesktopViewer(document, event, {
  net: REMOTE_DESKTOP_NETWORK, iceServers: REMOTE_DESKTOP_ICE_SERVERS, keyCodes: DESKTOP_KEY_CODES
});
function stop(keepVideoRoute = false) {
  current = null;
  media.reset();
  if (keepVideoRoute) videoRoute.rebuild();
  else videoRoute.restart();
  viewer.receive({type:'stop', preserveFrame:false});
  for (const item of pending.values()) item.reject(new Error('DESKTOP_VIDEO_STOPPED'));
  pending.clear();
}
window.desktopVideo = data => {
  if (data.type === 'reply') {
    const item = pending.get(data.id);
    if (!item) return;
    pending.delete(data.id);
    if (data.error) item.reject(new Error(data.error));
    else item.resolve(data.value);
    return;
  }
  const sameVideoRoute = data.type === 'init' && current?.lease.lease === data.lease.lease && current.route === data.route;
  stop(sameVideoRoute);
  if (data.type !== 'init') return;
  current = data;
  viewer.receive({type:'init', epoch:data.lease.lease, width:data.lease.display.width,
    height:data.lease.display.height, audio:data.settings.audio, trickleIce:data.caps.trickleIce, privacyActive:data.privacyActive});
};
window.addEventListener('pagehide', () => stop());
