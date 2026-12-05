import { RemoteSession } from './TaskModels';
import { ForkInvoke, forkErrorCode } from './TaskFork';

export function sideChatMatches(row: RemoteSession | undefined, id: string, parent: string): boolean {
  return row !== undefined && row.id === id && row.parentSessionId === parent
    && (row.source === 'side-chat' || row.sideChatPromoted);
}
export function sideChatMissing(error: Object): boolean {
  return error instanceof Error && error.message.replace(/^(?:\[IPC_ERROR\]\s*)+/, '') === '[NOT_FOUND] Session 不存在';
}
export async function deleteUnpromotedSideChat(id: string, invoke: ForkInvoke): Promise<void> {
  const patch: Record<string, Object> = {}; patch['status'] = 'deleted'; patch['deleteTarget'] = 'side-chat';
  try { await invoke('local-db:sessions:patch-meta', [id, patch]); }
  catch (error) {
    const message = error instanceof Error ? error.message.replace(/^(?:\[IPC_ERROR\]\s*)+/, '') : '';
    // This exact legacy rejection happens before writing. Timeouts never permit a replay.
    if (message !== '[INVALID_PARAMS] field not allowed in patch-meta: deleteTarget') throw error as Error;
    const legacy: Record<string, Object> = {}; legacy['status'] = 'deleted';
    await invoke('local-db:sessions:patch-meta', [id, legacy]);
  }
}
export class SideChatCloseOptions {
  row: RemoteSession = new RemoteSession();
  parentId: string = '';
  readLocal: (id: string) => RemoteSession | undefined = (): RemoteSession | undefined => undefined;
  getSession: (id: string) => Promise<RemoteSession> = async (): Promise<RemoteSession> => new RemoteSession();
  invoke: ForkInvoke = async (): Promise<Object | undefined> => undefined;
  confirm: (kind: string) => Promise<boolean> = async (): Promise<boolean> => false;
  current: () => boolean = (): boolean => false;
  discard: (row: RemoteSession) => Promise<void> = async (): Promise<void> => {};
  finish: (status: string) => Promise<void> = async (): Promise<void> => {};
}

/** Mirrors Mobile sideChatClose, including a promotion racing a delete. */
export async function closeSideChat(options: SideChatCloseOptions): Promise<boolean> {
  const id = options.row.id, parent = options.parentId;
  let row = options.row.pendingLocalCreation ? options.readLocal(id) ?? options.row : options.row;
  if (!sideChatMatches(row, id, parent)) return false;
  if (row.pendingLocalCreation) {
    if (!await options.confirm('pending') || !options.current()) return false;
    row = options.readLocal(id) ?? row;
    if (!sideChatMatches(row, id, parent)) return false;
    if (row.pendingLocalCreation) { await options.discard(row); return options.current(); }
  }
  const confirmed = row.sideChatPromoted ? (row.orcaRole ? 'promoted-running' : 'promoted') : 'unpromoted';
  if (!await options.confirm(confirmed) || !options.current()) return false;
  const read = async (): Promise<RemoteSession | undefined> => {
    try { return await options.getSession(id); }
    catch (error) {
      if (!sideChatMissing(error)) throw error as Error;
      await options.finish('deleted'); return undefined;
    }
  };
  let latest = await read();
  if (!options.current() || latest === undefined || !sideChatMatches(latest, id, parent)) return latest === undefined && options.current();
  if (latest.status === 'deleted') { await options.finish('deleted'); return options.current(); }
  const archive = async (snapshot: RemoteSession, priorConfirm: string): Promise<boolean> => {
    if (snapshot.status === 'archived' && !snapshot.orcaRole) { await options.finish('archived'); return options.current(); }
    const required = snapshot.orcaRole ? 'promoted-running' : 'promoted';
    if (required !== priorConfirm && (!await options.confirm(required) || !options.current())) return false;
    if (snapshot.status !== 'archived' && !snapshot.orcaRole) {
      const fresh = await read();
      if (!options.current() || fresh === undefined || !sideChatMatches(fresh, id, parent)) return fresh === undefined && options.current();
      if (fresh.status === 'deleted' || (fresh.status === 'archived' && !fresh.orcaRole)) {
        await options.finish(fresh.status); return options.current();
      }
      if (fresh.status !== 'active') return false;
      if (fresh.orcaRole && (!await options.confirm('promoted-running') || !options.current())) return false;
    }
    const patch: Record<string, Object> = {}; patch['status'] = 'archived'; patch['archiveSideChatParentId'] = parent;
    await options.invoke('local-db:sessions:patch-meta', [id, patch]);
    if (!options.current()) return false;
    await options.finish('archived'); return options.current();
  };
  if (latest.sideChatPromoted) return archive(latest, confirmed);
  try { await deleteUnpromotedSideChat(id, options.invoke); }
  catch (error) {
    if (!options.current()) return false;
    if (sideChatMissing(error)) { await options.finish('deleted'); return options.current(); }
    if (forkErrorCode(error) === 'PRECONDITION_FAILED') {
      latest = await read();
      if (!options.current() || latest === undefined) return latest === undefined && options.current();
      if (sideChatMatches(latest, id, parent) && latest.sideChatPromoted
        && (latest.status === 'active' || !!latest.orcaRole)) return archive(latest, '');
    }
    throw error as Error;
  }
  if (!options.current()) return false;
  await options.finish('deleted'); return options.current();
}
