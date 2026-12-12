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
  if (reason === 'gone') return '工作树已不存在，无法恢复';
  if (reason === 'no-worktree') return '此任务没有可恢复的工作树';
  if (reason === 'references-unverified') return '暂时无法确认工作树引用，请稍后重试';
  if (reason === 'git-error') return 'Git 无法恢复工作树，请检查电脑上的仓库';
  return '恢复工作树失败';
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
    state.notice = '已切换到 ' + readStr(receipt, 'to');
    if (receipt['hadChanges']) state.notice += receipt['strategy'] === 'stash' ? '，改动已暂存' : '，已携带改动';
  } else if (branch && state.files.length && (!blocked || ['changed', 'dirty', 'conflict'].includes(blocked))
    && !status['ignoredCollision']) {
    state.branch = branch;
  } else if (blocked) {
    const messages: Record<string, string> = {
      'busy': '仓库正在使用中', 'operation': '请先完成正在进行的 Git 操作', 'occupied': '该分支已被其他工作树使用',
      'changed': '仓库状态已改变，请重新选择', 'conflict': '切换会覆盖现有文件', 'dirty': '请先处理本地改动',
      'diverged': '本地与远端分支已分叉', 'missing': '未找到目标分支', 'git': 'Git 操作失败'
    };
    state.blocked = messages[blocked] || '无法切换分支';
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
