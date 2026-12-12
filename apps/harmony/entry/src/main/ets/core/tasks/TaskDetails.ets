import { AppServices } from '../AppServices';
import { DlInvokeOptions } from '../device-link/DlClient';
import { RemoteSession, readStr, recordOrEmpty } from './TaskModels';
import { unwrapInvokeResult } from './TaskStore';

export function contextOptions(session: RemoteSession): Record<string, Object> {
  const args: Record<string, Object> = {};
  args['agentKind'] = session.agentKind === 'codex' || session.agentKind === 'pi' ? session.agentKind : 'claude-code';
  args['workingDir'] = session.workingDir;
  args['model'] = session.model;
  args['effort'] = session.effort;
  args['permissionMode'] = session.permissionMode;
  args['fastMode'] = session.fastModeTier === 'ultrafast' ? 'ultrafast' : session.fastMode;
  return args;
}

export async function readTaskDetail(device: string, channel: string, args: Object[],
  current: () => boolean): Promise<Object | undefined> {
  const app = AppServices.instance;
  await app.openLink(device);
  const options = new DlInvokeOptions();
  options.channel = channel;
  options.args = args;
  options.preSend = (): void => {
    if (!current()) throw new Error('OWNER_CHANGED');
  };
  return unwrapInvokeResult(await app.client.invoke(device, options));
}

export async function delegationTitle(device: string, session: string, id: string, current: () => boolean): Promise<string> {
  const raw = recordOrEmpty(await AppServices.instance.invokeOwnedModule(device, 'maker:bot-delegations:list',
    [session], undefined, current));
  const list = raw['delegations'];
  if (raw['ok'] !== true || !Array.isArray(list)) return '';
  const row = (list as Object[]).find((item: Object): boolean => readStr(recordOrEmpty(item), 'id') === id);
  return readStr(recordOrEmpty(row), 'title').trim();
}
