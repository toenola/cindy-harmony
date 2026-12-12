import { AppServices } from '../AppServices';
import { RemoteSession, recordOrEmpty } from './TaskModels';
import { SessionMetaPatch } from './TaskStore';
import { ArchivePorts, checkLeave, createGhostCardTaskAutoArchive } from './prTasks';

export const taskArchiveMachine = createGhostCardTaskAutoArchive();

export function taskArchiveKey(device: string, session: string): string {
  const app = AppServices.instance;
  return JSON.stringify([app.auth.sessionEpoch, app.auth.cacheAccountId, device, session]);
}

export class ArchiveUndo {
  title: string = '';
  owner: () => boolean = (): boolean => false;
  restore: () => void = (): void => {};
}

let undo: ArchiveUndo | null = null;
let timer = -1;
const listeners = new Set<(item: ArchiveUndo | null) => void>();

function show(item: ArchiveUndo | null): void {
  clearTimeout(timer); undo = item;
  if (item) timer = setTimeout((): void => show(null), 8000);
  listeners.forEach((fn: (value: ArchiveUndo | null) => void): void => fn(item));
}

export function watchArchiveUndo(fn: (item: ArchiveUndo | null) => void): () => void {
  listeners.add(fn); fn(undo);
  return (): void => { listeners.delete(fn); };
}

async function draftExists(device: string, id: string): Promise<boolean> {
  const app = AppServices.instance, owner = app.composerDraftOwner;
  if (await app.composerDrafts.read(id, device)) return true;
  const key = 'composer.synced.v1.' + encodeURIComponent(JSON.stringify([owner, device, id]));
  const synced = await app.composerDraftSync.read(key).catch((): null => null);
  if (synced?.text.trim() || synced?.attachments.length) return true;
  const attachments = await app.composerAttachmentDrafts.read(owner, device, id);
  return attachments.images.length > 0 || attachments.files.length > 0;
}

export function enterArchiveTask(device: string, session: RemoteSession, managed: boolean): () => void {
  const app = AppServices.instance, id = session.id;
  if (!device || !id || managed || session.status !== 'active' || session.orcaRole === 'worker' ||
    session.source === 'bot' || session.source === 'side-chat') return (): void => {};
  const key = taskArchiveKey(device, id);
  const disable = taskArchiveMachine.enable(key);
  const owner = (): boolean => app.auth.isLoggedIn && taskArchiveKey(device, id) === key;
  const active = (): boolean => (app.tasks.findSessionById(id, device)?.status ?? 'active') === 'active';
  const ports: ArchivePorts = {
    device: device, id: id, lead: session.orcaRole === 'lead', owner: owner, active: active,
    running: (): boolean => app.messages.isSessionRunning(id, device),
    draft: (): Promise<boolean> => draftExists(device, id),
    invoke: (target: string, channel: string, args: Object[], timeout?: number): Promise<Object | undefined> =>
      app.invokeOwnedModule(target, channel, args, timeout, owner),
    archive: async (current: () => boolean): Promise<void> => {
      if (!current()) return;
      const patch = new SessionMetaPatch(); patch.status = 'archived';
      const result = await app.tasks.patchSessionOutcome(device, id, patch);
      if (!owner() || result.state !== 'confirmed' || app.tasks.findSessionById(id, device)?.status === 'active') return;
      const item = new ArchiveUndo();
      item.title = session.title.trim(); item.owner = owner;
      item.restore = (): void => {
        if (!owner() || undo !== item) return;
        show(null);
        const restore = new SessionMetaPatch(); restore.status = 'active';
        void app.tasks.patchSessionOutcome(device, id, restore);
      };
      show(item);
    }
  };
  return (): void => checkLeave(taskArchiveMachine, key, disable, ports);
}
