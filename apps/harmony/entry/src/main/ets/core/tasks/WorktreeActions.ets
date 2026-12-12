import { util } from '@kit.ArkTS';
import { NewSessionWorktreeInvoke } from './NewSessionWorktree';
import { readObj, readStr, readNum, recordOrEmpty } from './TaskModels';

export function pushedWorktreeToggle(value: Object | undefined): boolean | undefined {
  const row = recordOrEmpty(value);
  for (const slot of ['claudeCode', 'codex']) {
    const enabled = readObj(row, slot)['worktreeEnabled'];
    if (typeof enabled === 'boolean') return enabled;
  }
  return undefined;
}

export class BranchPreference {
  revision: number = -1;
  branch: string = '';

  accept(repo: string, value: Object | undefined): boolean {
    const row = recordOrEmpty(value);
    const revision = readNum(row, 'revision', -1);
    const branch = readStr(row, 'sourceBranch').trim();
    if (!repo || readStr(row, 'baseRepo').trim() !== repo || !branch || !Number.isInteger(revision)
      || revision < 0 || revision <= this.revision) return false;
    this.branch = branch;
    this.revision = revision;
    return true;
  }
}

export function restoreVariant(status: Record<string, Object>): string {
  if (!readStr(status, 'worktreePath')) return '';
  if (status['state'] === 'restorable' && status['autoRestoreFailed'] !== false) return 'missing';
  return status['state'] === 'present' && status['hasSnapshot'] === true ? 'pending' : '';
}

export function restoreFailure(reason: string): string {
  if (reason === 'gone') return 'v160_task_gone';
  if (reason === 'no-worktree') return 'v160_task_no_tree';
  if (reason === 'references-unverified') return 'v160_task_refs';
  if (reason === 'git-error') return 'v160_task_git_restore';
  return 'v160_task_restore_error';
}

export class CheckoutStash {
  id: string = '';
  branch: string = '';
}

export class CheckoutState {
  current: string = '';
  head: string = '';
  fingerprint: string = '';
  branch: string = '';
  files: string[] = [];
  stashes: CheckoutStash[] = [];
  carryAllowed: boolean = false;
  blocked: string = '';
  receipt: string = '';
  notice: string = '';
  suffix: string = '';
}

export function checkoutState(reply: Record<string, Object>, branch: string): CheckoutState {
  const status = readObj(reply, 'status');
  const state = new CheckoutState();
  state.current = readStr(status, 'current');
  state.head = readStr(status, 'head');
  state.fingerprint = readStr(status, 'fingerprint');
  state.carryAllowed = status['carryAllowed'] === true;
  const files = status['files'];
  if (Array.isArray(files)) state.files = files as string[];
  const stashes = status['stashes'];
  if (Array.isArray(stashes)) state.stashes = stashes as CheckoutStash[];
  const blocked = readStr(reply, 'blocked') || readStr(status, 'blocked');
  const receipt = readObj(reply, 'receipt');
  state.receipt = readStr(receipt, 'id');
  if (state.receipt) {
    state.notice = readStr(receipt, 'to');
    if (receipt['hadChanges']) state.suffix = receipt['strategy'] === 'stash' ? 'v160_task_stashed' : 'v160_task_carried';
  } else if (branch && state.files.length && (!blocked || ['changed', 'dirty', 'conflict'].includes(blocked))
    && !status['ignoredCollision']) {
    state.branch = branch;
  } else if (blocked) {
    const messages: Record<string, string> = {
      'busy': 'v160_task_repo_busy', 'operation': 'v160_task_operation', 'occupied': 'v160_task_occupied',
      'changed': 'v160_task_repo_changed', 'conflict': 'v160_task_overwrite', 'dirty': 'v160_task_dirty',
      'diverged': 'v160_task_diverged', 'missing': 'v160_task_no_branch', 'git': 'v160_task_git_error'
    };
    state.blocked = messages[blocked] || 'v160_task_blocked';
  }
  return state;
}

export async function runCheckout(invoke: NewSessionWorktreeInvoke, repo: string, action: string,
  state: CheckoutState, target: string, current: () => boolean): Promise<CheckoutState> {
  const args: Record<string, Object> = { 'action': action, 'baseRepo': repo };
  if (action === 'status') {
    if (target) args['branch'] = target;
    return checkoutState(recordOrEmpty(await invoke('worktree:checkout', [args])), target);
  }
  const operationId = util.generateRandomUUID();
  args['operationId'] = operationId;
  if (action === 'switch') {
    args['branch'] = state.branch;
    args['expected'] = state.current;
    args['fingerprint'] = state.fingerprint;
    args['strategy'] = target;
  } else if (action === 'undo') {
    args['receiptId'] = state.receipt;
  } else {
    args['stashId'] = target;
    args['expected'] = state.current;
  }
  const query: Record<string, Object> = { 'action': 'result', 'baseRepo': repo, 'operationId': operationId };
  let reply: Record<string, Object>;
  try {
    reply = recordOrEmpty(await invoke('worktree:checkout', [args]));
    while (reply['pending'] === true && current()) {
      query['operationId'] = reply['operationId'];
      reply = recordOrEmpty(await invoke('worktree:checkout', [query]));
    }
  } catch (e) {
    const message = (e as Error).message;
    if (message.includes('CHANNEL_NOT_ALLOWED') || message.includes('INVALID_PARAMS') || message.includes('checkout:changed')) throw e as Error;
    query['operationId'] = operationId;
    for (let i = 0; i < 2 && current(); i++) {
      try {
        const recovered = recordOrEmpty(await invoke('worktree:checkout', [query]));
        if (!recovered['pending']) return checkoutState(recovered, action === 'switch' ? state.branch : '');
      } catch (_) {}
    }
    throw e as Error;
  }
  return checkoutState(reply, action === 'switch' ? state.branch : '');
}
