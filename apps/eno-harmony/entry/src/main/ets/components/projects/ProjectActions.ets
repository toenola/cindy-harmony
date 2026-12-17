import { safeErrorMessage } from '../../core/tasks/TaskModels';
import { AppServices } from '../../core/AppServices';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { applyRemoteProjectArchive, previewRemoteProjectArchive, ProjectArgs, ProjectCounts } from '../../core/tasks/homeActions';
import { uiConfirm, uiConfirmCopy, uiToast } from '../common/UiOverlay';
import { operationHaptic } from '../common/OperationHaptics';

function copy(context: UIContext, key: string): string {
  return harmonyV12String(context.getHostContext(), 'v160_action_' + key);
}

function skipped(context: UIContext, counts: ProjectCounts): string {
  return copy(context, 'skips').replace('{p}', String(counts.skippedPinned))
    .replace('{r}', String(counts.skippedRunning)).replace('{a}', String(counts.skippedAttached));
}

export async function changeProjectArchive(context: UIContext, device: string, directory: string,
  restore: boolean, active: () => boolean): Promise<void> {
  const app = AppServices.instance, scope = app.moduleScope;
  const current = (): boolean => active() && scope === app.moduleScope;
  const input: ProjectArgs = {
    deviceId: device, directory: directory, action: restore ? 'unarchive' : 'archive', isCurrent: current,
    invoke: (host: string, channel: string, args: Object[]): Promise<Object | undefined> =>
      app.invokeOwnedModule(host, channel, args, undefined, current),
    onMemberUpdated: (id: string, status: string): void => {
      const patch: Record<string, Object> = { 'status': status };
      if (current()) app.tasks.applyHomePatch(device, id, patch);
    }
  };
  const preview = await previewRemoteProjectArchive(input);
  if (!current()) return;
  if (!preview.ok) { uiToast(context, copy(context, preview.unsupported ? 'unavailable' : 'loadFailed')); return; }
  const title = copy(context, restore ? 'restore' : 'archive'), summary = preview.summary;
  const message = copy(context, 'eligible').replace('{n}', String(summary.eligible.length)) + skipped(context, summary)
    + (summary.dirtyWorktreeCount ? '\n' + copy(context, 'dirty').replace('{n}', String(summary.dirtyWorktreeCount)) : '');
  if (!summary.eligible.length) { uiToast(context, message); return; }
  if (!await uiConfirm(context, uiConfirmCopy(title, directory + '\n' + message, title, copy(context, 'cancel'), !restore)) || !current()) return;
  input.members = summary.eligible;
  const result = await applyRemoteProjectArchive(input);
  if (!current()) return;
  if (result.succeededIds.length) operationHaptic(restore ? 'success' : 'archive');
  uiToast(context, copy(context, 'result').replace('{n}', String(result.succeededIds.length))
    .replace('{f}', String(result.failedIds.length)) + skipped(context, result));
}

export async function removeRecentDirectory(context: UIContext, device: string, path: string,
  active: () => boolean, removed: () => void): Promise<void> {
  const app = AppServices.instance, scope = app.moduleScope;
  const current = (): boolean => active() && scope === app.moduleScope;
  const title = copy(context, 'remove');
  if (!await uiConfirm(context, uiConfirmCopy(title, path + '\n' + copy(context, 'keep'), title, copy(context, 'cancel'), true)) || !current()) return;
  const request: Record<string, Object> = { 'path': path };
  try {
    await app.invokeOwnedModule(device, 'local-db:recent-workdirs:remove', [request], undefined, current);
    if (current()) removed();
  } catch (err) { if (current()) uiToast(context, safeErrorMessage(err) || copy(context, 'failed')); }
}
