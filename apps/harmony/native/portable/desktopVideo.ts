import { mountRemoteDesktopViewer } from '../../../../packages/maker-shared/src/remote-desktop/viewerRuntime.js';
import { RemoteDesktopViewerMedia } from '../../../../packages/device-link/src/remoteDesktopViewerMedia';
import { resolveDesktopVideoIceConfig } from '../../../../packages/device-link/src/remoteDesktopIceConfig';
import { REMOTE_DESKTOP_NETWORK, REMOTE_DESKTOP_ICE_SERVERS } from '../../../../packages/device-link/src/remoteDesktopIce';
import { DESKTOP_KEY_CODES } from '../../../../packages/device-link/src/remoteDesktop';

const post = data => window.CindyVideo.postMessage(JSON.stringify(data));
let current = null, sequence = 0;
const pending = new Map();
const request = (message, check) => new Promise((resolve, reject) => {
  check?.();
  const id = ++sequence;
  pending.set(id, { resolve, reject });
  post({ type: 'request', id, epoch: current.lease.lease, message });
});
const media = new RemoteDesktopViewerMedia({
  request, current: () => current,
  loadIce: () => resolveDesktopVideoIceConfig(() => request({op:'iceConfig'})),
  send: message => viewer.receive(message),
  onIceAvailability: available => post({type:'turn', available, epoch:current.lease.lease})
});
function event(message) {
  if (!current || current.lease.lease !== message.epoch) return;
  if (['offer','ice','iceConfig'].includes(message.type)) {
    void media.handle(message);
  } else if (message.type === 'streaming' && media.streaming(message.attemptId)) {
    post({type:'video', epoch:message.epoch, active:true});
  } else if (message.type === 'fallback' && media.fallback(message)) {
    post({type:'video', epoch:message.epoch, active:false});
  } else if (message.type === 'network' && message.route && media.matches(message.attemptId)) {
    if (!video.paused && video.videoWidth && video.readyState >= 2 && media.streaming(message.attemptId))
      post({type:'video', epoch:message.epoch, active:true});
    post({type:'route', epoch:message.epoch, route:message.transport});
  }
}
const video = document.getElementById('video');
const viewer = mountRemoteDesktopViewer(document, event, {
  net: REMOTE_DESKTOP_NETWORK, iceServers: REMOTE_DESKTOP_ICE_SERVERS, keyCodes: DESKTOP_KEY_CODES
});
function stop() {
  current = null;
  media.reset();
  viewer.receive({type:'stop'});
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
  stop();
  if (data.type !== 'init') return;
  current = data;
  viewer.receive({type:'init', epoch:data.lease.lease, width:data.lease.display.width,
    height:data.lease.display.height, audio:data.settings.audio, trickleIce:data.caps.trickleIce});
};
window.addEventListener('pagehide', stop);
