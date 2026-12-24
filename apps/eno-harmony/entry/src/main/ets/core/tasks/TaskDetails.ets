import { AppServices } from '../AppServices';
import { DlInvokeOptions } from '../device-link/DlClient';
import { RemoteSession, readStr, recordOrEmpty } from './TaskModels';
import { unwrapInvokeResult } from './TaskStore';

export function contextOptions(session: RemoteSession): Record<string, Object> {
  const args: Record<string, Object> = {};
  const runtime = session.runtimeEffective ?? session;
  args['agentKind'] = runtime.agentKind === 'codex' || runtime.agentKind === 'pi' ? runtime.agentKind : 'claude-code';
  args['workingDir'] = session.workingDir;
  args['model'] = runtime.model;
  args['effort'] = runtime.effort;
  args['permissionMode'] = session.permissionMode;
  args['fastMode'] = runtime.fastModeTier === 'ultrafast' ? 'ultrafast' : runtime.fastMode;
  return args;
}

export async function readTaskDetail(device: string, channel: string, args: Object[],
  current: () => boolean, timeoutMs?: number, background?: boolean): Promise<Object | undefined> {
  const app = AppServices.instance;
  const scope = app.moduleScope;
  const check = (): void => {
    if (!scope || scope !== app.moduleScope || !current()) throw new Error('OWNER_CHANGED');
  };
  check();
  await app.openLink(device);
  check();
  const options = new DlInvokeOptions();
  options.channel = channel;
  options.args = args;
  options.timeoutMs = timeoutMs;
  options.background = background;
  options.preSend = check;
  const reply = await app.client.invoke(device, options);
  check();
  return unwrapInvokeResult(reply);
}

export async function delegationTitle(device: string, session: string, id: string, current: () => boolean): Promise<string> {
  const raw = recordOrEmpty(await AppServices.instance.invokeOwnedModule(device, 'maker:bot-delegations:list',
    [session], undefined, current));
  const list = raw['delegations'];
  if (raw['ok'] !== true || !Array.isArray(list)) return '';
  const row = (list as Object[]).find((item: Object): boolean => readStr(recordOrEmpty(item), 'id') === id);
  return readStr(recordOrEmpty(row), 'title').trim();
}
