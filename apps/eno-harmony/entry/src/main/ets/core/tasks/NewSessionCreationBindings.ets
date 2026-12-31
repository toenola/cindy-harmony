import { findPluginEngine, PluginEngineModel, acceptsPluginModel } from '../plugin-engines/PluginEngines';
import { common } from '@kit.AbilityKit';
import type { AppServices } from '../AppServices';
import { CreationAttachmentFiles } from '../attachments/CreationAttachmentFiles';
import { ModelRoute, buildModelRoutingNote, modelRoutingReason } from '../model-routing/ModelRoutingModels';
import { harmonyV12String } from '../HarmonyStrings';
import { ModelRoutingContext, ModelRoutingTicket } from '../model-routing/ModelRoutingStore';
import type { NewSessionCreationParams } from './NewSessionCreationStore';
import { NewSessionModelUnavailable } from './NewSessionCreationStore';
import { NewSessionRuntimePreparation } from './NewSessionRuntimePreparation';
import {
  NewSessionWorktreeInvoke, WorktreePreparation, WorktreeRecoveryLedger, cancelWorktreeReservation,
  verifyWorktreeReservation,
} from './NewSessionWorktree';

export function bindDurableCreation(params: NewSessionCreationParams, context: common.Context, app: AppServices): void {
  const intent = params.intent;
  if (intent === null) return;
  const device = params.deviceId, sessionId = params.session.id;
  const epoch = app.auth.sessionEpoch, ledgerKey = app.newSessionWorktreeLedgerKey(device);
  const ownerCurrent = (): boolean => epoch === app.auth.sessionEpoch && ledgerKey === app.newSessionWorktreeLedgerKey(device);
  const preparation = new NewSessionRuntimePreparation(app.client, app.pluginEngines);
  preparation.unavailableText = '所选模型不可用，请重新选择';
  params.prepareRecoveryModel = (selection: ModelRoute, current: () => boolean): Promise<void> =>
    preparation.applyRoutingCreation(params, selection, current);
  let ticket: ModelRoutingTicket | null = null;
  params.cancelRuntime = (): void => {
    if (ticket !== null) app.modelRouting.cancel(ticket);
    ticket = null;
    params.beforeFirstInput = undefined; params.onFirstInputAccepted = undefined;
  };
  params.prepareRuntime = async (current: () => boolean): Promise<void> => {
    if (!intent.routeId) {
      if (intent.createAttempted) return;
      if (params.session.agentKind !== 'acp') {
        await preparation.validateOrdinary(params, current);
      } else {
        const host = params.session.agentDeviceId || device;
        const engines = params.session.providerId.includes('@byok-') && !params.session.agentDeviceId
          ? await app.pluginEngines.readBound(host, current) : await app.pluginEngines.load(host);
        if (!current()) return;
        const engine = findPluginEngine(engines, params.session.providerId, !!params.session.agentDeviceId);
        if (engine === undefined || engine.availability !== 'available' || (params.session.agentDeviceId && !engine.remoteEnabled)
          || (engine.boundByok && !!params.session.effort && !engine.models.some((model: PluginEngineModel) =>
            model.id === params.session.model && model.efforts.includes(params.session.effort)))
          || (engine.providerId.includes('@') ? !acceptsPluginModel(engine, params.session.model)
            : !engine.models.some((model: PluginEngineModel): boolean => model.id === params.session.model))) {
          throw new NewSessionModelUnavailable(preparation.unavailableText);
        }
      }
      return;
    }
    params.cancelRuntime?.();
    const routeContext = new ModelRoutingContext();
    routeContext.hasImages = params.firstMessageImages.length > 0;
    routeContext.effort = intent.routeEffort; routeContext.fastMode = intent.routeFastMode;
    const selected = await app.modelRouting.prepare(device, intent.routeId, routeContext);
    ticket = selected;
    if (!current()) { app.modelRouting.cancel(selected); return; }
    const route = app.modelRouting.routeFor(selected);
    if (!intent.createAttempted && !route && selected.result.blocksFallback(params.session.agentKind, params.session.providerId, params.session.agentDeviceId)) {
      app.modelRouting.cancel(selected);
      ticket = null;
      throw new NewSessionModelUnavailable(harmonyV12String(context, 'v171_selectedRouteUnavailable'));
    }
    if (!intent.createAttempted && route !== null) await preparation.applyRoutingCreation(params, route, current);
    else if (!intent.createAttempted) await preparation.validateOrdinary(params, current, selected.result,
      harmonyV12String(context, 'v171_selectedRouteUnavailable'));
    else if (route !== null && (route.agentKind !== params.session.agentKind || route.model !== params.session.model
      || route.providerId !== params.session.providerId || (route.agentDeviceId || '') !== params.session.agentDeviceId)) {
      app.modelRouting.cancel(selected);
      throw new Error('原路由模型已变更，请核对电脑上的任务后重试');
    }
    if (!current()) { app.modelRouting.cancel(selected); return; }
    const note = buildModelRoutingNote(selected.result, intent.keptModelName, modelRoutingReason(selected.result,
      (key: string, args: string[]): string => harmonyV12String(context, key, ...args)), (id: string): string =>
      app.modelRouteDeviceName(device, id,
        (key: string, args: string[]): string => harmonyV12String(context, key, ...args)));
    params.beforeFirstInput = (): Promise<void> => app.modelRouting.bindBeforeFirstInput(selected, sessionId);
    params.onFirstInputAccepted = (): Promise<void> => app.modelRouting.accepted(selected, sessionId, note)
      .finally((): void => app.modelRouting.release(selected));
  };
  const files = new CreationAttachmentFiles(context);
  params.releaseAssets = (): void => files.remove(sessionId);
  const reservation = intent.worktree;
  if (reservation === undefined) return;
  const treeLedgerKey = JSON.stringify([ledgerKey, sessionId]);
  const ledger = new WorktreeRecoveryLedger(context, treeLedgerKey);
  const invoke: NewSessionWorktreeInvoke = (channel, args): Promise<Object | undefined> =>
    app.newSessionWorktree(device, ownerCurrent)(channel, args);
  const workingDir = params.session.workingDir;
  let worktree: WorktreePreparation | undefined = undefined;
  params.prepareWorktree = async (current: () => boolean): Promise<string> => {
    if (intent.worktreePath) return intent.worktreePath;
    await verifyWorktreeReservation(invoke, workingDir, reservation.baseRepo);
    if (!current()) throw new Error('新任务创建已取消');
    worktree = new WorktreePreparation(context, treeLedgerKey, invoke, reservation);
    return worktree.prepare(current);
  };
  params.finishWorktree = async (claimed: boolean): Promise<void> => {
    if (worktree !== undefined) {
      const handled = worktree; worktree = undefined;
      await handled.finish(claimed);
    } else if (claimed) {
      if (ownerCurrent()) await ledger.clear(reservation);
    } else await params.discardWorktree?.();
  };
  params.suspendWorktree = (): void => { worktree?.suspend(); worktree = undefined; };
  params.discardWorktree = async (): Promise<void> => {
    const previous = await ledger.read();
    if (previous === null || previous.sessionId !== sessionId || previous.recoveryKey !== reservation.recoveryKey) return;
    await cancelWorktreeReservation(invoke, previous, false);
    if (ownerCurrent()) await ledger.clear(previous);
  };
}
