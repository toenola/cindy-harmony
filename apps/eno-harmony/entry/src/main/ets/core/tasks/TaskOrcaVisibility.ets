import { RemoteSession } from './TaskModels';

export type TaskSearchScope = 'active' | 'archived' | 'all';

export function isTaskListSession(session: RemoteSession): boolean {
  return session.orcaRole !== 'worker' && !session.orcaRemoteLead;
}

export function isSearchableTaskSession(
  session: RemoteSession, scope: TaskSearchScope, identity: RemoteSession = session,
): boolean {
  if (isTaskListSession(identity)) return true;
  if (session.status === 'archived') return scope !== 'active';
  return identity.orcaRole !== 'worker' && identity.orcaRemoteLeadReleased && scope === 'all';
}

export function orcaLeadKey(session: RemoteSession, deviceId: string, separator: string = ':'): string {
  if (session.status !== 'active' || isTaskListSession(session)) return '';
  if (session.orcaRemoteLead) {
    return !session.orcaRemoteLeadReleased && session.orcaRemoteLeadDeviceId && session.orcaRemoteLeadSessionId
      ? session.orcaRemoteLeadDeviceId + separator + session.orcaRemoteLeadSessionId : '';
  }
  return session.orcaLeadSessionId ? deviceId + separator + session.orcaLeadSessionId : '';
}

export class OrcaQuestionRow {
  key: string = '';
  deviceId: string = '';
  session: RemoteSession = new RemoteSession();
  phase: string = '';
  interactionKind: string = '';
  errorAttention: boolean = false;
  pendingKnown: boolean = false;
  pendingKinds: string[] = [];
}

export class OrcaQuestionProjection {
  visibleWorkers: Set<string> = new Set();
  pendingCounts: Map<string, number> = new Map();
  workerTargets: Map<string, string> = new Map();
}

function unhandledInteraction(kind: string): boolean {
  return kind === 'permission' || kind === 'plan_review' || kind === 'input_handoff';
}

export function projectOrcaQuestions(
  rows: OrcaQuestionRow[], canReachLead: (key: string) => boolean,
): OrcaQuestionProjection {
  const projection = new OrcaQuestionProjection();
  const leads = new Map<string, OrcaQuestionRow>();
  const ownQuestions = new Set<string>();
  for (const row of rows) {
    if (row.pendingKinds.length) projection.pendingCounts.set(row.key, row.pendingKinds.length);
    if (row.session.orcaRole === 'lead' && row.session.status === 'active' && isTaskListSession(row.session)) {
      leads.set(row.key, row);
      if (row.session.canonicalDeviceId) leads.set(row.session.canonicalDeviceId + ':' + row.session.id, row);
    }
  }
  for (const row of rows) {
    const session = row.session;
    if (session.status !== 'active' || (!session.orcaRole && !session.orcaRemoteLead)) continue;
    const remoteWorker = session.orcaRemoteLead && !session.orcaRemoteLeadReleased;
    const pendingKnown = remoteWorker && row.pendingKnown;
    const liveQuestion = row.phase === 'needs-interaction' && row.interactionKind === 'ask_user_question';
    const waiting = !pendingKnown && !(remoteWorker && row.phase === 'error')
      && ((remoteWorker && liveQuestion) || (session.orcaHasPendingQuestion ??
        (liveQuestion || (row.phase === 'needs-interaction' && !row.interactionKind))));
    const questions = row.pendingKinds.filter((kind: string): boolean => kind === 'ask_user_question').length
      || Number(waiting);
    const lead = leads.get(orcaLeadKey(session, row.deviceId));
    if (remoteWorker) {
      const hasUnhandledInteraction = row.pendingKinds.some((kind: string): boolean => unhandledInteraction(kind))
        || (!pendingKnown && row.phase === 'needs-interaction' && unhandledInteraction(row.interactionKind));
      const reachable = lead !== undefined && canReachLead(lead.key);
      if (hasUnhandledInteraction || (row.phase === 'error' && row.errorAttention) || (questions > 0 && !reachable)) {
        projection.visibleWorkers.add(row.key);
      }
      if (!reachable) {
        if (questions > 0 && !row.pendingKinds.length) projection.pendingCounts.set(row.key, questions);
        continue;
      }
    } else if (session.orcaHasPendingQuestion === false && !(session.orcaRole === 'lead' && questions > 0)) {
      continue;
    }
    if (!questions || session.orcaRemoteLeadReleased) continue;
    if (session.orcaRole === 'lead') {
      ownQuestions.add(row.key);
    } else if (lead !== undefined) {
      projection.pendingCounts.set(lead.key, (projection.pendingCounts.get(lead.key) ?? 0) + questions);
      if (!projection.workerTargets.has(lead.key)) projection.workerTargets.set(lead.key, row.key);
    } else if (session.orcaRole === 'worker') {
      projection.visibleWorkers.add(row.key);
      projection.pendingCounts.set(row.key, Math.max(questions, row.pendingKinds.length));
    }
  }
  ownQuestions.forEach((key: string): void => { projection.workerTargets.delete(key); });
  return projection;
}
