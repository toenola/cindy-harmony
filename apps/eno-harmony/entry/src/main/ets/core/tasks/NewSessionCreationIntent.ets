import { OrcaWorkerDraft } from './OrcaWorkerCreation';
import { WorktreeReservation, WorktreeUnavailableReason } from './NewSessionWorktree';
import { RemoteSession, parseSession, readStr, recordOrEmpty } from './TaskModels';

export class NewSessionCreationIntent {
  session: RemoteSession = new RemoteSession();
  orcaEnable?: Record<string, Object>;
  collabDraft?: OrcaWorkerDraft;
  collabApplied: boolean = false;
  createOptions: Record<string, Object> = {};
  planModeArm: boolean = false;
  routeId: string = '';
  routeEffort: string = '';
  routeFastMode: boolean | string = false;
  keptModelName: string = '';
  worktree: WorktreeReservation | undefined = undefined;
  worktreePath: string = '';
  createAttempted: boolean = false;
  atomicAttempted: boolean = false;
  failure: string = '';
  failureKind: string = '';
  worktreeUnavailableReason: WorktreeUnavailableReason | undefined = undefined;
  deletePending: boolean = false;
}

export function readNewSessionCreationIntent(text: string, sessionId: string): NewSessionCreationIntent | null {
  try {
    const row = recordOrEmpty(JSON.parse(text) as Object);
    const session = recordOrEmpty(row['session']);
    const options = recordOrEmpty(row['createOptions']);
    if (readStr(session, 'id') !== sessionId || readStr(options, 'id') !== sessionId) return null;
    const intent = new NewSessionCreationIntent();
    intent.session = parseSession(session);
    intent.createOptions = options;
    if (row['orcaEnable']) intent.orcaEnable = recordOrEmpty(row['orcaEnable']);
    if (intent.orcaEnable && row['collabDraft']) intent.collabDraft = row['collabDraft'] as OrcaWorkerDraft;
    intent.collabApplied = row['collabApplied'] === true;
    intent.planModeArm = row['planModeArm'] === true;
    intent.routeId = readStr(row, 'routeId'); intent.routeEffort = readStr(row, 'routeEffort');
    intent.routeFastMode = row['routeFastMode'] === 'ultrafast' ? 'ultrafast' : row['routeFastMode'] === true;
    intent.keptModelName = readStr(row, 'keptModelName');
    intent.atomicAttempted = row['atomicAttempted'] === true;
    intent.worktreePath = readStr(row, 'worktreePath'); intent.createAttempted = row['createAttempted'] === true;
    intent.failure = readStr(row, 'failure'); intent.failureKind = readStr(row, 'failureKind');
    intent.deletePending = row['deletePending'] === true;
    const reason = readStr(row, 'worktreeUnavailableReason');
    if (reason === 'not-git' || reason === 'inside-worktree' || reason === 'git-unavailable'
      || reason === 'cleanup-unsupported' || reason === 'repository-changed') intent.worktreeUnavailableReason = reason;
    const tree = recordOrEmpty(row['worktree']);
    if (readStr(tree, 'sessionId') === sessionId && readStr(tree, 'recoveryKey') && readStr(tree, 'baseRepo')) {
      const reservation: WorktreeReservation = {
        sessionId, recoveryKey: readStr(tree, 'recoveryKey'), baseRepo: readStr(tree, 'baseRepo'),
        sourceBranch: readStr(tree, 'sourceBranch'), name: readStr(tree, 'name'),
      };
      if (tree['onDemand'] === true) { reservation.onDemand = true; reservation.agentKind = readStr(tree, 'agentKind'); }
      if (readStr(tree, 'sparseProfile')) reservation.sparseProfile = readStr(tree, 'sparseProfile');
      intent.worktree = reservation;
    }
    return intent;
  } catch (_) { return null; }
}
