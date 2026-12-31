/**
 * 任务内跨 Agent 切换的公开契约适配。
 *
 * 被控端持有 pending intent 的唯一真相；Harmony 只展示公开投影，绝不在
 * sessions:patched 回流前伪造 RemoteSession.agentKind / model。
 */

import { isFastModeWireValue, readFastEnabled, readFastTier, sameFastSpeed } from './ModelSpeed';
import { RemoteSession, readStr } from './TaskModels';
import { PluginEngine, pluginEngineKey } from '../plugin-engines/PluginEngines';
import { modelNeedsReselection } from '../ComposerCatalog';

export const SESSION_AGENT_KINDS: string[] = ['claude-code', 'codex', 'pi', 'acp'];

export function isRuntimeRouteMutation(channel: string): boolean {
  return ['maker:set-model', 'maker:set-effort', 'maker:set-fast-mode',
    'maker:switch-session-agent'].indexOf(channel) >= 0;
}

export class SessionAgentSwitchIntent {
  targetAgentKind: string = '';
  model: string = '';
  providerId: string = '';
  hasProviderId: boolean = false;
  effort: string = '';
  fastMode: boolean = false;
  fastModeTier: string = '';
  hasFastMode: boolean = false;
  agentDeviceId: string | null | undefined = undefined;
}

export function effectiveAgentDeviceId(
  session: RemoteSession | undefined,
  intent: SessionAgentSwitchIntent | null,
): string | null {
  if ((session?.remoteHostId.length ?? 0) > 0) return null;
  if (intent !== null && intent.agentDeviceId !== undefined) return intent.agentDeviceId;
  return session !== undefined && session.agentDeviceId.length > 0 ? session.agentDeviceId : null;
}

export function runtimeRouteNeedsRemoteCatalog(
  session: RemoteSession | undefined,
  intent: SessionAgentSwitchIntent | null,
): boolean {
  if ((session?.remoteHostId.length ?? 0) > 0) return false;
  return (session?.agentDeviceId.length ?? 0) > 0 || effectiveAgentDeviceId(session, intent) !== null;
}

export function sessionAgentSwitchIntentApplied(session: RemoteSession,
  intent: SessionAgentSwitchIntent): boolean {
  const profile = session.runtimeEffective ?? session;
  const agentKind = session.agentKind === 'codex' || session.agentKind === 'pi' || session.agentKind === 'acp'
    ? session.agentKind : 'claude-code';
  const currentLocation = session.agentDeviceId.length > 0 ? session.agentDeviceId : null;
  return intent.targetAgentKind === agentKind && intent.model === profile.model
    && (intent.agentDeviceId === undefined || intent.agentDeviceId === currentLocation)
    && (!intent.hasProviderId || intent.providerId === profile.providerId)
    && (intent.effort.length === 0 || intent.effort === profile.effort)
    && (!intent.hasFastMode
      || sameFastSpeed(intent.fastMode, intent.fastModeTier, profile.fastMode, profile.fastModeTier));
}

export function sessionSendNeedsModelReselection(visibility: Map<string, boolean>,
  session: RemoteSession, intent: SessionAgentSwitchIntent | null): boolean {
  if (runtimeRouteNeedsRemoteCatalog(session, intent)) return false;
  const agentKind = session.agentKind === 'codex' || session.agentKind === 'pi' || session.agentKind === 'acp'
    ? session.agentKind : 'claude-code';
  return modelNeedsReselection(visibility, intent?.targetAgentKind ?? agentKind,
    intent?.model ?? session.model, intent?.providerId ?? session.providerId);
}

export function agentLocationLabel(
  session: RemoteSession | undefined,
  intent: SessionAgentSwitchIntent | null,
  deviceNames: Map<string, string>,
): string {
  const deviceId = effectiveAgentDeviceId(session, intent);
  return deviceId === null ? '' : deviceNames.get(deviceId)?.trim() || deviceId;
}

/** SSH and managed bots do not expose Agent switching. Orca is gated separately for relocation. */
export function supportsSessionAgentSwitch(
  session: RemoteSession | undefined,
  capabilitySupported: boolean,
): boolean {
  return session !== undefined
    && capabilitySupported
    && session.remoteHostId.length === 0
    && session.source !== 'bot';
}

export function isOrcaAgentSession(session: RemoteSession | undefined): boolean {
  return session !== undefined && (session.orcaRole.length > 0 || session.orcaRemoteLead);
}

/** Same-engine changes stage on hosts that can rebuild the model window. Older hosts retain set-model. */
export function usesSessionModelIntent(session: RemoteSession, switchSupported: boolean,
  rebuildSupported: boolean, scopedPeer: boolean): boolean {
  if (!supportsSessionAgentSwitch(session, switchSupported) || scopedPeer) return false;
  if (isOrcaAgentSession(session)) return true;
  return rebuildSupported && !session.agentDeviceId.startsWith('share:')
    && !(session.agentDeviceId && session.agentKind === 'pi');
}

/** Show the authoritative target separately from the current label without mutating the active model. */
export function pendingSessionModelLabel(active: string, intent: SessionAgentSwitchIntent | null,
  pendingLabel: string, pendingName: string): string {
  return intent === null ? active : pendingLabel + ' · ' + pendingName;
}

export enum SessionModelPickAction {
  Keep,
  Select,
  CancelPending,
}

export function sessionModelPickAction(selectsActive: boolean, pending: boolean,
  plainSelection: boolean): SessionModelPickAction {
  if (!selectsActive || !plainSelection) return SessionModelPickAction.Select;
  return pending ? SessionModelPickAction.CancelPending : SessionModelPickAction.Keep;
}

export function pendingRuntimeModelName(session: RemoteSession | undefined): string {
  const pending = session?.runtimePending?.profile;
  if (session === undefined || pending === undefined) return '';
  const active = session.runtimeEffective ?? session;
  if (pending.model === active.model && pending.providerId === active.providerId
    && pending.effort === active.effort
    && sameFastSpeed(pending.fastMode, pending.fastModeTier, active.fastMode, active.fastModeTier)) return '';
  return pending.model;
}

export async function cancelPendingSessionModel(send: SendSessionAgentIntent, host: string,
  session: RemoteSession, agent: string, intent: SessionAgentSwitchIntent | null): Promise<void> {
  const active = session.runtimeEffective ?? session;
  if (intent !== null) {
    const location = effectiveAgentDeviceId(session, null);
    const args: Object[] = [session.id, agent, active.model, active.providerId, active.effort,
      active.fastModeTier === 'ultrafast' ? 'ultrafast' : active.fastMode];
    if (effectiveAgentDeviceId(session, intent) !== location) {
      const target = new SwitchLocation();
      target.agentDeviceId = location;
      args.push(target);
    }
    const result = await send(host, 'maker:switch-session-agent', args);
    const reply = result as Record<string, Object> | undefined;
    if (reply?.['sameEngineSuperseded'] === true || reply?.['superseded'] === true
      || reply?.['previousSettingsRetained'] === true || reply?.['accepted'] === false) {
      throw new Error('MODEL_ROUTING_SWITCH_REJECTED');
    }
  }
  if (intent === null || agent === 'acp') {
    const args: Object[] = active.providerId ? [session.id, active.model, active.providerId] : [session.id, active.model];
    await send(host, 'maker:set-model', args);
  }
}

export function supportsAgentRelocation(session: RemoteSession | undefined, switchSupported: boolean,
  locationSupported: boolean, orcaRelocation: boolean, remoteWorkerRelocation: boolean): boolean {
  return session !== undefined && locationSupported && supportsSessionAgentSwitch(session, switchSupported)
    && (!session.orcaRole || orcaRelocation) && (!session.orcaRemoteLead || remoteWorkerRelocation);
}

class SwitchLocation {
  agentDeviceId: string | null = null;
}

export type SendSessionAgentIntent = (host: string, channel: string, args: Object[]) => Promise<Object | undefined>;

/** Same ACP provider and execution device: mutate the model, not the Agent intent. */
export function usesPluginSetModel(session: RemoteSession, agent: string, provider: string,
  executionDevice: string | null): boolean {
  return agent === 'acp' && session.agentKind === 'acp' && !!provider
    && session.providerId === provider && (session.agentDeviceId || null) === executionDevice;
}

export async function setPluginSessionModel(send: SendSessionAgentIntent, taskHost: string,
  sessionId: string, model: string, provider: string, confirmed: (effort: string | undefined) => Promise<void>): Promise<void> {
  const result = await send(taskHost, 'maker:set-model', [sessionId, model, provider]);
  if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)) {
    const reply = result as Record<string, Object>;
    if (reply['superseded'] === true) throw new Error('模型设置已被更新，请重试');
    if (reply['previousSettingsRetained'] === true || reply['accepted'] === false) {
      throw new Error('MODEL_ROUTING_SWITCH_REJECTED');
    }
    if (reply['deferred'] === true || (typeof reply['effectiveModelId'] === 'string'
      && reply['effectiveModelId'] !== model)) throw new Error('电脑尚未确认所选模型');
  }
  const effort = (result as Record<string, Object> | undefined)?.['effectiveEffort'];
  await confirmed(typeof effort === 'string' ? effort : undefined);
}

/** Call before sending a routed ACP intent or same-provider model mutation. */
export function assertAcpSwitchCapabilities(provider: string, pluginCapabilities: PluginEngine | null = null): void {
  if (!pluginCapabilities || pluginCapabilities.providerId !== provider || pluginCapabilities.availability !== 'available'
    || !pluginCapabilities.permissionModes.some((mode: string): boolean => !!mode && mode !== 'plan' && mode !== 'bypassPermissions')) {
    throw new Error('MODEL_ROUTING_ACP_CAPABILITIES_UNAVAILABLE');
  }
}

/** Mutation always targets the task owner, never the execution peer from its provider row. */
export function sendSessionAgentIntent(send: SendSessionAgentIntent, taskHost: string, sessionId: string,
  agent: string, model: string, provider: string, effort: string, fast: boolean | string,
  relocation: string | null | undefined, pluginCapabilities: PluginEngine | null = null): Promise<Object | undefined> {
  if (agent === 'acp') assertAcpSwitchCapabilities(provider, pluginCapabilities);
  const args: Object[] = [sessionId, agent, model, provider, effort, fast];
  if (relocation !== undefined) {
    const location = new SwitchLocation();
    location.agentDeviceId = relocation;
    args.push(location);
  }
  return send(taskHost, 'maker:switch-session-agent', args);
}

/** 将不可信 device-link 返回收窄成公开 intent；非法值按“无意图”处理。 */
export function parseSessionAgentSwitchIntent(value: Object | undefined): SessionAgentSwitchIntent | null {
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) {
    return null;
  }
  const raw = value as Record<string, Object>;
  const targetAgentKind = readStr(raw, 'targetAgentKind');
  if (SESSION_AGENT_KINDS.indexOf(targetAgentKind) < 0) return null;
  const model = readStr(raw, 'model');
  if (model.length === 0) return null;

  const providerValue = raw['providerId'];
  if (providerValue !== undefined && providerValue !== null && typeof providerValue !== 'string') {
    return null;
  }
  if (targetAgentKind === 'acp' && (typeof providerValue !== 'string' || !pluginEngineKey(providerValue))) return null;
  const effortValue = raw['effort'];
  if (effortValue !== undefined && typeof effortValue !== 'string') return null;
  const locationValue = raw['agentDeviceId'];
  if (locationValue !== undefined && locationValue !== null
    && (typeof locationValue !== 'string' || locationValue.length === 0)) return null;
  const fastModeValue = raw['fastMode'];
  if (fastModeValue !== undefined && !isFastModeWireValue(fastModeValue)) return null;

  const intent = new SessionAgentSwitchIntent();
  intent.targetAgentKind = targetAgentKind;
  intent.model = model;
  intent.providerId = typeof providerValue === 'string' ? providerValue : '';
  intent.hasProviderId = providerValue === null || typeof providerValue === 'string';
  intent.effort = typeof effortValue === 'string' ? effortValue : '';
  intent.fastMode = readFastEnabled(raw);
  intent.fastModeTier = readFastTier(raw);
  intent.hasFastMode = isFastModeWireValue(fastModeValue);
  intent.agentDeviceId = locationValue === null ? null
    : typeof locationValue === 'string' ? locationValue : undefined;
  return intent;
}
