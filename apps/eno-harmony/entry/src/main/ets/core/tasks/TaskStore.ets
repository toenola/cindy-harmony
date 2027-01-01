import { isTaskListSession, orcaLeadKey } from './TaskOrcaVisibility';
import { EARLIER_TASK_BATCHES_PER_TAP, EarlierTaskPages, readTaskPage, EarlierTasksState, TASK_PAGE_LIMIT, TaskPage, TaskPageCursor } from './EarlierTaskPages';
import { ErrorAttention, errorDeadline, reconcileErrorDeadline } from './ErrorAttention';
import { taskMissingFromActiveSnapshot } from './TaskReadState';
import { TaskMutationOutcome, taskMutationError, taskMutationReceipt, mutationAccessLost, unwrapTaskMutation } from './TaskMutationOutcome';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { invokePhysicalPeerId } from '../device-link/InvokeScheduler';
/**
 * 任务（会话）Store：设备列表 + 每设备的会话列表。
 *
 * - 设备列表来自 presence-changed 广播（relay 同账号设备在线状态）。
 * - 会话列表：打开设备时 invoke local-db:sessions:list 拉取一次，
 *   之后靠 `sessions` topic 的 push（created / patched / activity /
 *   error-persisted）增量维护。
 * - 桌面端是权威源：pull 失败或 push 语义不清时整表重拉（reload），
 *   鸿蒙端不做本地持久化真相。
 */

import { writeFastMode } from './ModelSpeed';
import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { PresenceSnapshot, DlChannels, Envelope } from '../device-link/DlProtocol';
import {
  RemoteSession, RemoteSessionRuntimeProfile, DeviceView, parseDeviceView, parseSession, sortSessionsByUpdatedAt,
  readStr, readObj, readNum, recordOrEmpty, remoteControlDecision, resolveRemoteControlDecision,
} from './TaskModels';
import { CachedTaskListDevice } from './TaskListSnapshotStore';
import { createSessionStartingTracker, SessionStartingSink, SessionStartingTracker,
  setSessionStartingSink, StartingBaseline } from './homeActions';

export class SessionMetaPatch {
  title: string | undefined = undefined;
  pinnedAt: string | null | undefined = undefined;
  status: string | undefined = undefined;
}

export class SessionLiveActivity {
  errorAttention?: ErrorAttention;
  turnInboxPolicy: string = '';
  phase: string = '';
  attention: boolean = false;
  compactDetail: string = '';
  completionToken: string = '';
  interactionKind: string = '';
}

interface IncomingTurn { epoch: number; token: string }

export class TaskStore {
  private client: DlClient | undefined = undefined;
  private listeners: Array<(snapshotChanged: boolean) => void> = [];
  private devices: Map<string, PresenceSnapshot> = new Map();
  private usageDeviceIds: Set<string> | null = null;
  private sourceDeviceNames: Map<string, string> = new Map();
  messageSourceDirectoryLoaded: boolean = false;
  private sessionsByDevice: Map<string, RemoteSession[]> = new Map();
  retainedDetailKey: string = '';
  accountOwner: () => string = (): string => '';
  onSessionUnavailable?: (deviceId: string, sessionId: string) => void;
  private botSessionDetails: Map<string, Map<string, RemoteSession>> = new Map();
  private completedLoads: Map<string, number> = new Map();

  completedSessionLoad(deviceId: string): number {
    return this.completedLoads.get(deviceId) ?? 0;
  }

  private sessionLoadRevisions: Map<string, number> = new Map();
  private earlierPages: Map<string, EarlierTaskPages> = new Map();
  /** 同一设备的列表恢复 single-flight；代次仍负责拒绝清理后的旧结果。 */
  private sessionLoadOperations: Map<string, Promise<boolean>> = new Map();
  /** 同一设备的运行态补快照 single-flight；撤权/重连通过 sessionLoadRevisions 使旧结果失效。 */
  private activeRefreshOperations: Map<string, Promise<void>> = new Map();
  private activeRefreshEvents: Map<string, Set<string>> = new Map();
  captureActiveSnapshot: (device: string) => (running: Map<string, boolean>, complete: boolean) => void =
    () => () => {};

  resumeSessionSnapshots(subscribed: Set<string>, refresh: (device: string) => Promise<void>): Promise<void[]> {
    const reads: Promise<void>[] = [];
    if (this.client?.getStatus() !== 'online') return Promise.all(reads);
    subscribed.forEach((device: string): void => { reads.push(refresh(device)); });
    return Promise.all(reads);
  }

  noteSessionTurnEnded(deviceId: string, sessionId: string): void {
    this.activeRefreshEvents.get(deviceId)?.add(sessionId);
    const key = liveActivityKey(deviceId, sessionId);
    const phase = this.liveActivityBySession.get(key)?.phase;
    if (phase !== 'running' && phase !== 'needs-interaction') return;
    this.liveActivityBySession.delete(key);
    this.notify(false);
  }

  resetSessionReads(): void {
    this.sessionLoadOperations.clear();
    this.activeRefreshOperations.clear();
    this.activeRefreshEvents.clear();
  }
  reconcileReadAttention: (deviceId: string, sessionId: string, phase: string, attention: boolean,
    token: string, marker: string) => boolean = (): boolean => false;
  needsReadAttentionMarker: (deviceId: string, sessionId: string) => boolean = (): boolean => false;
  onReadAttentionSnapshot: (deviceId: string, running: Map<string, boolean>, complete: boolean,
    events: Set<string>) => void = (): void => {};

  readActivityMarker(session: RemoteSession | undefined): string {
    return session?.updatedAt ? JSON.stringify([session.updatedAt, session.messageCount]) : '';
  }

  private readonly heldUnread: Set<string> = new Set();

  holdUnread(device: string, id: string, hold: boolean): void {
    const key = liveActivityKey(device, id);
    if (hold) this.heldUnread.add(key);
    else this.heldUnread.delete(key);
  }

  unreadHeld(device: string, id: string): boolean {
    return this.heldUnread.has(liveActivityKey(device, id));
  }

  applyManualUnread(device: string, id: string, token: string, previous: SessionLiveActivity | null): void {
    if (this.getLiveActivity(id, device) !== previous) return;
    const activity = new SessionLiveActivity();
    activity.phase = 'completed';
    activity.attention = true;
    activity.completionToken = token;
    this.activeRefreshEvents.get(device)?.add(id);
    const key = liveActivityKey(device, id);
    this.noteIncoming(key, activity.phase, token, previous ?? undefined);
    this.liveActivityBySession.set(key, activity);
    this.notify(false);
  }

  restoreReadAttention(deviceId: string, sessionId: string, activity: SessionLiveActivity | undefined): void {
    const key = liveActivityKey(deviceId, sessionId);
    if (activity === undefined || this.liveActivityBySession.has(key)) return;
    this.liveActivityBySession.set(key, activity);
    this.notify(false);
  }

  clearReadAttention(deviceId: string, sessionId: string): SessionLiveActivity | undefined {
    const key = liveActivityKey(deviceId, sessionId);
    const current = this.liveActivityBySession.get(key);
    if (!current?.attention || (current.phase !== 'completed' && current.phase !== 'error')) return undefined;
    this.activeRefreshEvents.get(deviceId)?.add(sessionId);
    if (current.turnInboxPolicy) {
      const kept = new SessionLiveActivity();
      kept.phase = current.phase; kept.turnInboxPolicy = current.turnInboxPolicy; kept.completionToken = current.completionToken;
      this.liveActivityBySession.set(key, kept);
    } else this.liveActivityBySession.delete(key);
    this.notify(false);
    return current;
  }

  private pendingActivityByDevice: Map<string, Map<string, string>> = new Map();
  /** sessionId 可能跨设备重复；运行态投影使用 deviceId + sessionId 复合键。 */
  private incomingEpochs: Map<string, IncomingTurn> = new Map();
  private nextIncomingEpoch: number = 0;

  incomingEpoch(device: string, id: string): number {
    return this.incomingEpochs.get(liveActivityKey(device, id))?.epoch ?? 0;
  }

  private noteIncoming(key: string, phase: string, token: string, previous?: SessionLiveActivity, attention: boolean = false): void {
    const last = this.incomingEpochs.get(key);
    if (((phase === 'running' || phase === 'needs-interaction' || (phase === 'error' && attention)) && phase !== previous?.phase)
      || (token.length > 0 && token !== last?.token)) {
      this.incomingEpochs.set(key, { epoch: ++this.nextIncomingEpoch, token: token || last?.token || '' });
    }
  }

  private liveActivityBySession: Map<string, SessionLiveActivity> = new Map();
  private readonly startingSessions: SessionStartingTracker =
    createSessionStartingTracker((_key: string): void => this.notify(false));
  private readonly startingBeforeOffline: Set<string> = new Set();
  isRuntimeRunning: (sessionId: string, deviceId: string) => boolean = (): boolean => false;

  isSessionStarting(sessionId: string, deviceId: string): boolean {
    return this.startingSessions.has(liveActivityKey(deviceId, sessionId));
  }

  wasStartingBeforeOffline(sessionId: string, deviceId: string): boolean {
    return this.startingBeforeOffline.has(liveActivityKey(deviceId, sessionId));
  }

  noteSessionRunning(deviceId: string, sessionId: string): void {
    const key = liveActivityKey(deviceId, sessionId);
    const settled = this.startingSessions.settle(key);
    if (this.startingBeforeOffline.delete(key) || settled) this.notify(false);
  }

  private markSessionStarting(key: string, clientId: string): void {
    const separator = key.indexOf('\u0000');
    const deviceId = key.slice(0, separator);
    const sessionId = key.slice(separator + 1);
    const live = this.liveActivityBySession.get(key);
    if (live?.phase === 'running' || live?.phase === 'needs-interaction' || this.isRuntimeRunning(sessionId, deviceId)) return;
    const baseline: StartingBaseline = {
      completionToken: live?.completionToken || this.incomingEpochs.get(key)?.token,
      userSendAtMs: Date.parse(this.findSessionById(sessionId, deviceId)?.userSendAt ?? '') || 0,
    };
    if (this.startingSessions.mark(key, clientId, baseline)) this.notify(false);
  }

  private clearDeviceStarting(deviceId: string, offline: boolean): void {
    const ids = this.getSessions(deviceId).map((session: RemoteSession): string => session.id);
    this.botSessionDetails.get(deviceId)?.forEach((_session: RemoteSession, id: string): void => { ids.push(id); });
    for (const id of ids) {
      const key = liveActivityKey(deviceId, id);
      const cleared = this.startingSessions.clear(key);
      if (!offline) this.startingBeforeOffline.delete(key);
      else if (cleared) this.startingBeforeOffline.add(key);
    }
  }
  /** 同一任务的元数据写使用字段级代次；旧响应/旧失败不能覆盖新操作。 */
  private metaWriteGenerations: Map<string, number> = new Map();
  private pendingTitles: Map<string, Map<string, string>> = new Map();
  private titleReadRevisions: Map<string, number> = new Map();
  /**
   * 整个任务投影的单调代次。登出/换号只递增、不复用；所有异步响应写回前
   * 都必须校验，避免旧账号与新账号恰好使用相同 deviceId/sessionId 时串数据。
   */
  private stateGeneration: number = 0;
  /** 本机 deviceId（hello-ack 返回）；presence / REST 里的自己一律不进列表。 */
  private selfDeviceId: string = '';
  /** 冷启动快照种入、尚未被 REST / presence 权威设备状态对账的设备。 */
  private loadedDevices: Set<string> = new Set();
  inboxReady(scope: string): boolean {
    let ready = false;
    for (const row of this.deviceList) {
      if (!row.remoteControlEnabled || (scope && scope !== row.deviceId)) continue;
      if (this.loadedDevices.has(row.deviceId) || (!row.online && this.cachedDeviceIds.has(row.deviceId))) ready = true;
      else if (row.online) return false;
    }
    return ready;
  }
  directoryRevision: number = 0;
  confirmedDirectory?: Set<string>;
  removedDevices: Set<string> = new Set();
  private cachedDeviceIds: Set<string> = new Set();
  private connectionDeviceEvidence: Set<string> = new Set();
  private orcaWorkerActivityHosts: Set<string> = new Set();
  private orcaTeamActivity: Map<string, Set<string>> = new Map();
  onPendingSignalChanged: (deviceId: string, sessionId: string) => void = () => {};
  onOrcaLeadSnapshot: (device: string, leads: string[]) => void = () => {};

  noteOrcaTeamActivity(device: string, lead: string, running: boolean): void {
    const leads = this.orcaTeamActivity.get(device) ?? new Set<string>();
    if (running === leads.has(lead)) return;
    if (running) {
      leads.add(lead);
      this.orcaTeamActivity.set(device, leads);
    } else {
      leads.delete(lead);
      if (leads.size === 0) this.orcaTeamActivity.delete(device);
    }
    this.notify(false);
  }

  clearOrcaTeamActivity(device: string = ''): void {
    if (device) {
      if (this.orcaTeamActivity.delete(device)) this.notify(false);
    } else if (this.orcaTeamActivity.size > 0) {
      this.orcaTeamActivity.clear();
      this.notify(false);
    }
  }


  setOrcaWorkerActivityHost(deviceId: string, supported: boolean): void {
    if (supported) {
      if (this.orcaWorkerActivityHosts.has(deviceId)) return;
      this.orcaWorkerActivityHosts.add(deviceId);
    } else {
      if (!this.orcaWorkerActivityHosts.delete(deviceId)) return;
      this.clearOrcaWorkerActivity(deviceId);
    }
    this.notify(false);
  }

  clearOrcaWorkerActivityHosts(): void {
    if (this.orcaWorkerActivityHosts.size === 0) return;
    this.orcaWorkerActivityHosts.forEach((deviceId: string) => this.clearOrcaWorkerActivity(deviceId));
    this.orcaWorkerActivityHosts.clear();
    this.notify(false);
  }

  private clearOrcaWorkerActivity(deviceId: string): void {
    for (const session of this.getSessions(deviceId)) {
      if (!isTaskListSession(session)) {
        this.liveActivityBySession.delete(liveActivityKey(deviceId, session.id));
      }
    }
  }

  orcaRunningLeadKeys(): Set<string> {
    const leads = new Set<string>();
    this.orcaTeamActivity.forEach((ids: Set<string>, deviceId: string): void => {
      ids.forEach((id: string): void => { leads.add(liveActivityKey(deviceId, id)); });
    });
    this.orcaWorkerActivityHosts.forEach((deviceId: string): void => {
      for (const session of this.getSessions(deviceId)) {
        const lead = orcaLeadKey(session, deviceId, '\u0000');
        if (!lead) continue;
        const phase = this.getLiveActivity(session.id, deviceId)?.phase;
        if (phase !== 'running' && phase !== 'needs-interaction') continue;
        leads.add(lead);
        if (!session.orcaRemoteLead && session.canonicalDeviceId) {
          leads.add(liveActivityKey(session.canonicalDeviceId, session.orcaLeadSessionId));
        }
      }
    });
    return leads;
  }

  isOrcaLeadRunning(session: RemoteSession, deviceId: string, leads: Set<string>): boolean {
    return session.status === 'active' && session.orcaRole === 'lead' && isTaskListSession(session)
      && (leads.has(liveActivityKey(deviceId, session.id)) || (!!session.canonicalDeviceId
        && leads.has(liveActivityKey(session.canonicalDeviceId, session.id))));
  }


  clearConnectionDeviceEvidence(): void {
    this.connectionDeviceEvidence.clear();
  }

  remoteControlDecisionFor(deviceId: string): boolean | undefined {
    const device = this.devices.get(deviceId);
    return device === undefined ? undefined : remoteControlDecision(device.remoteControlKnown, device.remoteControlEnabled);
  }

  confirmedComputerOnline(deviceId: string): boolean {
    const device = this.devices.get(deviceId);
    return this.connectionDeviceEvidence.has(deviceId) && device?.online === true && device.remoteControlEnabled;
  }

  confirmedComputerOffline(deviceId: string): boolean {
    const device = this.devices.get(deviceId);
    return this.connectionDeviceEvidence.has(deviceId) && device?.online === false
      && device.remoteControlEnabled;
  }

  attach(client: DlClient): void {
    this.client = client;
    const sink: SessionStartingSink = {
      mark: (key: string, clientId: string): void => this.markSessionStarting(key, clientId),
      clear: (key: string, clientId?: string): void => {
        if (this.startingSessions.clear(key, clientId)) this.notify(false);
      },
    };
    setSessionStartingSink(sink);
  }

  /** 设置本机 deviceId（AppServices 在 hello-ack 时调用）。 */
  setSelfDeviceId(deviceId: string): void {
    this.selfDeviceId = deviceId;
  }

  /** 订阅变更；返回退订函数（页面 aboutToDisappear 调用）。 */
  onChanged(listener: (snapshotChanged: boolean) => void): () => void {
    this.listeners.push(listener);
    return () => {
      const idx = this.listeners.indexOf(listener);
      if (idx >= 0) {
        this.listeners.splice(idx, 1);
      }
    };
  }

  private notify(snapshotChanged: boolean = true): void {
    for (const l of this.listeners) {
      l(snapshotChanged);
    }
  }

  // ─── 设备 ───────────────────────────────────────────────────────────────────

  /** 在线设备列表（online 优先，lastSeenAt 降序）。 */
  get deviceList(): PresenceSnapshot[] {
    const list: PresenceSnapshot[] = [];
    this.devices.forEach((snap: PresenceSnapshot) => {
      list.push(snap);
    });
    list.sort((a: PresenceSnapshot, b: PresenceSnapshot) => {
      if (a.online !== b.online) return a.online ? -1 : 1;
      return b.lastSeenAt - a.lastSeenAt;
    });
    return list;
  }

  getDeviceName(deviceId: string): string {
    const snap = this.devices.get(deviceId);
    return snap ? snap.deviceName : deviceId.slice(0, 8);
  }

  get usageDevices(): PresenceSnapshot[] {
    return this.deviceList.filter((row: PresenceSnapshot): boolean => this.usageDeviceIds === null || this.usageDeviceIds.has(row.deviceId));
  }

  get messageSourceDeviceNames(): Map<string, string> {
    return new Map(this.sourceDeviceNames);
  }

  /**
   * 合并 REST /api/device-link/devices 的全量快照（登录连接后的初始设备列表）。
   * presence-changed 继续做增量补丁；这里的快照可能旧于在途 presence 补丁，
   * 用「presence 已见过的设备不降级」策略避免把刚上线的设备打回离线。
   */
  forgetManagedDevice(id: string): void {
    this.usageDeviceIds?.delete(id);
    this.sourceDeviceNames.delete(id);
    this.connectionDeviceEvidence.delete(id);
    this.cachedDeviceIds.delete(id);
    this.removedDevices.add(id);
    this.devices.delete(id);
    this.invalidateSessions(id);
    this.notify();
  }

  mergeServerDevices(views: DeviceView[], connectionCurrent: boolean = false, completeDirectory: boolean = true,
    completeAccount: boolean = completeDirectory): Map<string, boolean | undefined> {
    const decisions = new Map<string, boolean | undefined>();
    const usageIds = completeAccount ? new Set<string>() : this.usageDeviceIds ?? new Set<string>(this.devices.keys());
    this.usageDeviceIds = usageIds;
    this.sourceDeviceNames.clear();
    for (const view of views) {
      const decision = resolveRemoteControlDecision(view.online, view.remoteControlKnown, view.remoteControlEnabled,
        this.remoteControlDecisionFor(view.deviceId));
      decisions.set(view.deviceId, decision);
      if (decision === false) usageIds.delete(view.deviceId);
      else usageIds.add(view.deviceId);
      if (view.deviceId.length > 0) this.sourceDeviceNames.set(view.deviceId, view.name);
    }
    this.messageSourceDirectoryLoaded = true;
    const serverDeviceIds: Set<string> = new Set();
    for (let i = 0; i < views.length; i++) serverDeviceIds.add(views[i].deviceId);
    for (const view of views) this.removedDevices.delete(view.deviceId);
    this.confirmedDirectory = completeDirectory ? serverDeviceIds : undefined;
    if (completeDirectory) {
      this.directoryRevision += 1;
      this.cachedDeviceIds.forEach((deviceId: string) => {
        if (serverDeviceIds.has(deviceId)) return;
        this.devices.delete(deviceId);
        this.invalidateSessions(deviceId);
      });
      this.cachedDeviceIds.clear();
      if (connectionCurrent) {
        this.connectionDeviceEvidence.forEach((deviceId: string): void => {
          if (!serverDeviceIds.has(deviceId)) this.connectionDeviceEvidence.delete(deviceId);
        });
      }
    }
    for (let i = 0; i < views.length; i++) {
      const v = views[i];
      // 自己、非桌面平台（iOS/Android/Harmony 控制端）不进列表：
      // 设备列表只展示「提供服务的桌面电脑」。
      if (v.isSelf || v.deviceId === this.selfDeviceId) {
        continue;
      }
      if (!isDesktopPlatform(v.platform)) {
        continue;
      }
      const existing = this.devices.get(v.deviceId);
      if (existing !== undefined && existing.online && !v.online) {
        continue; // presence 已见过该设备在线，REST 旧快照不回退
      }
      const snap = new PresenceSnapshot();
      snap.deviceId = v.deviceId;
      snap.deviceName = v.name;
      snap.selfName = v.selfName || existing?.selfName || '';
      snap.platform = v.platform;
      snap.appVersion = v.appVersion;
      snap.online = v.online;
      snap.busy = v.busy;
      this.applyRemoteControlDecision(snap, decisions.get(v.deviceId), existing);
      snap.lastSeenAt = v.lastSeenAt;
      this.devices.set(v.deviceId, snap);
      if (connectionCurrent) this.connectionDeviceEvidence.add(v.deviceId);
      else this.connectionDeviceEvidence.delete(v.deviceId);
      if (decisions.get(v.deviceId) === false) this.invalidateSessions(v.deviceId);
    }
    this.notify();
    return decisions;
  }

  handlePresence(snap: PresenceSnapshot): boolean | undefined {
    if (snap.deviceId.length === 0) return undefined;
    const decision = resolveRemoteControlDecision(snap.online, snap.remoteControlKnown, snap.remoteControlEnabled,
      this.remoteControlDecisionFor(snap.deviceId));
    this.usageDeviceIds?.add(snap.deviceId);
    this.sourceDeviceNames.set(snap.deviceId, snap.deviceName);
    if (snap.deviceId === this.selfDeviceId || !isDesktopPlatform(snap.platform)) {
      this.notify();
      return decision;
    }
    const previous = this.devices.get(snap.deviceId);
    if (!snap.selfName) snap.selfName = previous?.selfName ?? '';
    this.applyRemoteControlDecision(snap, decision, previous);
    this.devices.set(snap.deviceId, snap);
    this.confirmedDirectory?.add(snap.deviceId);
    this.removedDevices.delete(snap.deviceId);
    this.connectionDeviceEvidence.add(snap.deviceId);
    if (!snap.online || !snap.remoteControlEnabled) this.setOrcaWorkerActivityHost(snap.deviceId, false);
    if (!snap.online) {
      this.clearDeviceStarting(snap.deviceId, true);
      this.earlierPages.delete(snap.deviceId);
    }
    if (decision === false) this.invalidateSessions(snap.deviceId);
    this.notify();
    return decision;
  }

  private applyRemoteControlDecision(snap: PresenceSnapshot, decision: boolean | undefined,
    previous: PresenceSnapshot | undefined): void {
    snap.remoteControlKnown = decision !== undefined;
    snap.remoteControlEnabled = decision === true
      || (decision === undefined && !snap.online && previous?.remoteControlEnabled === true);
  }

  // ─── 会话 ───────────────────────────────────────────────────────────────────

  private invalidateSessions(deviceId: string): void {
    this.clearDeviceStarting(deviceId, false);
    const revision = (this.sessionLoadRevisions.get(deviceId) ?? 0) + 1;
    this.sessionLoadRevisions.set(deviceId, revision);
    this.sessionLoadOperations.delete(deviceId);
    this.activeRefreshOperations.delete(deviceId);
    this.activeRefreshEvents.delete(deviceId);
    const activityPrefix = liveActivityKeyPrefix(deviceId);
    this.incomingEpochs.forEach((_turn: IncomingTurn, key: string): void => {
      if (key.startsWith(activityPrefix)) this.incomingEpochs.delete(key);
    });
    const ownedActivityKeys: string[] = [];
    this.liveActivityBySession.forEach((_activity: SessionLiveActivity, key: string) => {
      if (key.startsWith(activityPrefix)) ownedActivityKeys.push(key);
    });
    for (let i = 0; i < ownedActivityKeys.length; i++) {
      this.liveActivityBySession.delete(ownedActivityKeys[i]);
    }
    this.loadedDevices.delete(deviceId);
    this.completedLoads.delete(deviceId);
    this.earlierPages.delete(deviceId);
    this.sessionsByDevice.delete(deviceId);
    this.botSessionDetails.delete(deviceId);
    this.pendingTitles.delete(deviceId);
    this.titleReadRevisions.delete(deviceId);
    this.pendingActivityByDevice.delete(deviceId);
  }

  getSessions(deviceId: string): RemoteSession[] {
    return this.sessionsByDevice.get(deviceId) ?? [];
  }

  /**
   * 跨设备按 id 查任务快照。消息驻留策略用它读取权威 `source`；
   * 快照尚未到达时返回 undefined，调用方按普通任务保守处理。
   */
  findSessionById(sessionId: string, deviceId: string = ''): RemoteSession | undefined {
    if (sessionId.length === 0) return undefined;
    if (deviceId.length > 0) {
      const scoped = this.sessionsByDevice.get(deviceId) ?? [];
      for (let i = 0; i < scoped.length; i++) {
        if (scoped[i].id === sessionId) return scoped[i];
      }
      return this.botSessionDetails.get(deviceId)?.get(sessionId);
    }
    let found: RemoteSession | undefined = undefined;
    this.sessionsByDevice.forEach((sessions: RemoteSession[]) => {
      if (found !== undefined) return;
      for (let i = 0; i < sessions.length; i++) {
        if (sessions[i].id === sessionId) {
          found = sessions[i];
          return;
        }
      }
    });
    return found;
  }

  /**
   * 冷启动先种入 last-known 列表；设备一律标离线，避免缓存伪造实时可用性。
   * REST / presence 到达后 mergeServerDevices / handlePresence 会完成权威对账。
   */
  hydrateTaskListSnapshot(snapshot: CachedTaskListDevice[]): void {
    if (this.devices.size > 0 || this.sessionsByDevice.size > 0) return;
    for (let i = 0; i < snapshot.length; i++) {
      const cached = snapshot[i];
      if (cached.deviceId.length === 0 || cached.sessions.length === 0) continue;
      const device = new PresenceSnapshot();
      device.deviceId = cached.deviceId;
      device.deviceName = cached.deviceName.length > 0 ? cached.deviceName : cached.deviceId;
      device.online = false;
      device.remoteControlEnabled = true;
      const latestAt = cached.sessions[0].updatedAt.length > 0
        ? cached.sessions[0].updatedAt : cached.sessions[0].createdAt;
      const parsedAt = Date.parse(latestAt);
      device.lastSeenAt = Number.isNaN(parsedAt) ? 0 : parsedAt;
      this.devices.set(device.deviceId, device);
      this.sessionsByDevice.set(device.deviceId, cached.sessions.slice());
      this.cachedDeviceIds.add(device.deviceId);
    }
    if (this.cachedDeviceIds.size > 0) this.notify();
  }

  /** 显式登出时同时清掉内存镜像，防止下一账号看到上一账号的 last-known 列表。 */
  clearAll(): void {
    this.stateGeneration += 1;
    this.usageDeviceIds = null;
    this.devices.clear();
    this.clearConnectionDeviceEvidence();
    this.sourceDeviceNames.clear();
    this.messageSourceDirectoryLoaded = false;
    this.directoryRevision = 0;
    this.confirmedDirectory = undefined;
    this.removedDevices.clear();
    this.loadedDevices.clear();
    this.completedLoads.clear();
    this.sessionsByDevice.clear();
    this.earlierPages.clear();
    this.retainedDetailKey = '';
    this.botSessionDetails.clear();
    this.sessionLoadRevisions.clear();
    this.resetSessionReads();
    this.pendingActivityByDevice.clear();
    this.heldUnread.clear();
    this.liveActivityBySession.clear();
    this.startingSessions.reset();
    this.startingBeforeOffline.clear();
    this.incomingEpochs.clear();
    this.orcaWorkerActivityHosts.clear();
    this.orcaTeamActivity.clear();
    this.metaWriteGenerations.clear();
    this.pendingTitles.clear();
    this.titleReadRevisions.clear();
    this.cachedDeviceIds.clear();
    this.notify();
  }

  nextErrorExpiry(now: number): number {
    let earliest = 0;
    this.liveActivityBySession.forEach((row: SessionLiveActivity): void => {
      const at = row.errorAttention?.expiresAt ?? 0;
      if (at > now && (!earliest || at < earliest)) earliest = at;
    });
    return earliest;
  }

  private reconcileErrorTurn(deviceId: string, session: RemoteSession): void {
    const activity = this.liveActivityBySession.get(liveActivityKey(deviceId, session.id));
    if (activity?.errorAttention) {
      activity.errorAttention = reconcileErrorDeadline(activity.errorAttention,
        session.activeTurnStartedAt, session.lastTurnEndedAt);
    }
  }

  getLiveActivity(sessionId: string, deviceId: string = ''): SessionLiveActivity | null {
    if (deviceId.length > 0) {
      return this.liveActivityBySession.get(liveActivityKey(deviceId, sessionId)) ?? null;
    }
    const suffix = liveActivityKeySuffix(sessionId);
    let found: SessionLiveActivity | undefined = undefined;
    this.liveActivityBySession.forEach((activity: SessionLiveActivity, key: string) => {
      if (found === undefined && key.endsWith(suffix)) found = activity;
    });
    return found ?? null;
  }

  /** 新建任务拿到 sessionId 后先占位，避免 sessions:created push 晚到导致详情页空壳。 */
  upsertSession(deviceId: string, session: RemoteSession): void {
    if (session.status === 'deleted') {
      // deleted 是终态；搜索结果、created push 或本地占位都不能把墓碑重新
      // 投影成可见任务。
      this.removeSession(deviceId, session.id);
      return;
    }
    if (session.status === 'archived') this.onSessionUnavailable?.(deviceId, session.id);
    this.reconcileErrorTurn(deviceId, session);
    const list = this.sessionsByDevice.get(deviceId) ?? [];
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === session.id) {
        list[i] = session;
        list.sort(sortSessionsByUpdatedAt);
        this.sessionsByDevice.set(deviceId, list);
        this.notify();
        return;
      }
    }
    list.push(session);
    list.sort(sortSessionsByUpdatedAt);
    this.sessionsByDevice.set(deviceId, list);
    this.notify();
  }

  /** 拉取某设备的 active + archived 列表；deleted 永不进入本地投影。 */
  async loadSessions(deviceId: string): Promise<boolean> {
    const existing = this.sessionLoadOperations.get(deviceId);
    if (existing !== undefined) {
      return await existing;
    }
    const operation = this.loadSessionsOnce(deviceId);
    this.sessionLoadOperations.set(deviceId, operation);
    try {
      return await operation;
    } finally {
      if (this.sessionLoadOperations.get(deviceId) === operation) {
        this.sessionLoadOperations.delete(deviceId);
      }
    }
  }

  private async loadSessionsOnce(deviceId: string): Promise<boolean> {
    const client = this.client;
    if (!client) return false;
    const owner = this.accountOwner();
    const stateGeneration = this.stateGeneration;
    const revision = (this.sessionLoadRevisions.get(deviceId) ?? 0) + 1;
    const titleRevision = this.titleReadRevisions.get(deviceId) ?? 0;
    const connection = client.connectionIdentity(deviceId);
    this.sessionLoadRevisions.set(deviceId, revision);
    try {
      const opts = new DlInvokeOptions();
      opts.channel = DlChannels.SESSIONS_LIST;
      const includePinned: Record<string, Object> = {};
      includePinned['includePinned'] = true;
      if (invokePhysicalPeerId(deviceId) === deviceId) includePinned['taskPage'] = true;
      const limit = TASK_PAGE_LIMIT;
      opts.args = [limit, 'all', includePinned];
      const env = await client.invoke(deviceId, opts);
      if (owner !== this.accountOwner() || stateGeneration !== this.stateGeneration
        || client.connectionIdentity(deviceId) !== connection
        || this.sessionLoadRevisions.get(deviceId) !== revision
        || titleRevision !== (this.titleReadRevisions.get(deviceId) ?? 0)) return false;
      const device = this.devices.get(deviceId);
      if (device !== undefined && !device.remoteControlEnabled) return false;
      const result = unwrapInvokeResult(env);
      // 空数组是权威的“当前没有任务”；其它形态代表旧端/异常响应，不能
      // 被 parseSessionList 当成空列表从而覆盖当前可用快照。
      let page: TaskPage | undefined;
      if (!Array.isArray(result)) {
        if (includePinned['taskPage'] !== true) return false;
        page = readTaskPage(result);
      }
      const sessions = this.parseSessionList(page?.rows ?? result);
      const previous = this.sessionsByDevice.get(deviceId) ?? [];
      const cutoff = page ? (page.next ? new Date(page.next.updatedAt).toISOString() : '') : sessions[limit - 1]?.updatedAt;
      const loadedPages = this.earlierPages.get(deviceId);
      const keepsEarlier = page?.next !== undefined && loadedPages !== undefined
        && (loadedPages.expanded || loadedPages.state === 'loading') && loadedPages.connection === connection;
      if (!keepsEarlier) {
        if (page?.next) this.earlierPages.set(deviceId, new EarlierTaskPages(connection, page.next));
        else this.earlierPages.delete(deviceId);
      }
      const retainedById = new Map<string, RemoteSession>();
      for (let i = 0; i < previous.length; i++) {
        const row = previous[i];
        const outsideWindow = cutoff && row.updatedAt && !row.pinnedAt
          && ((keepsEarlier && row.updatedAt <= cutoff)
            || (row.updatedAt < cutoff && this.retainedDetailKey === deviceId + ':' + row.id));
        if (row.pendingLocalCreation || outsideWindow || (row.source === 'side-chat' && !row.sideChatPromoted)) {
          retainedById.set(row.id, row);
        }
      }
      for (let i = 0; i < sessions.length; i++) {
        if (sessions[i].status === 'archived') this.onSessionUnavailable?.(deviceId, sessions[i].id);
        sessions[i].title = this.pendingTitles.get(deviceId)?.get(sessions[i].id) ?? sessions[i].title;
        if (retainedById.has(sessions[i].id)) {
          const preview = retainedById.get(sessions[i].id);
          if (preview?.pendingLocalCreation && (preview.source !== 'side-chat'
            || sessions[i].parentSessionId !== preview.parentSessionId
            || (sessions[i].source !== 'side-chat' && !sessions[i].sideChatPromoted))) {
            sessions[i].pendingLocalCreation = true;
          }
          retainedById.delete(sessions[i].id);
        }
      }
      retainedById.forEach((session: RemoteSession) => sessions.push(session));
      sessions.sort(sortSessionsByUpdatedAt);
      this.applyPendingActivity(deviceId, sessions);
      for (const session of sessions) this.reconcileErrorTurn(deviceId, session);
      if ((page ? !page.next : (result as Object[]).length < limit) && this.retainedDetailKey) {
        const retained = previous.find((row: RemoteSession): boolean => deviceId + ':' + row.id === this.retainedDetailKey);
        if (retained && !sessions.some((row: RemoteSession): boolean => row.id === retained.id)) {
          this.onSessionUnavailable?.(deviceId, retained.id);
        }
      }
      this.completedLoads.set(deviceId, revision);
      this.loadedDevices.add(deviceId);
      this.sessionsByDevice.set(deviceId, sessions);
      this.syncOrcaLeads(deviceId, sessions);
      this.pendingActivityByDevice.delete(deviceId);
      this.notify();
      void this.refreshActiveSessions(deviceId);
      return true;
    } catch (e) {
      // 调用方根据 false 做有界退避；旧列表继续保留。
      return false;
    }
  }

  private syncOrcaLeads(deviceId: string, sessions: RemoteSession[]): void {
    const leads = sessions.filter((session: RemoteSession): boolean => session.status === 'active' && session.orcaRole === 'lead' && isTaskListSession(session))
      .map((session: RemoteSession): string => session.id);
    const runningLeads = this.orcaTeamActivity.get(deviceId);
    runningLeads?.forEach((id: string): void => { if (!leads.includes(id)) runningLeads.delete(id); });
    this.onOrcaLeadSnapshot(deviceId, leads);
  }

  earlierSessionsState(deviceId: string): EarlierTasksState | undefined {
    const pages = this.earlierPages.get(deviceId);
    return pages?.before === undefined ? undefined : pages.state;
  }

  async loadEarlierSessions(deviceId: string, matches: (session: RemoteSession) => boolean): Promise<void> {
    const client = this.client;
    const pages = this.earlierPages.get(deviceId);
    if (!client || pages?.before === undefined || pages.state === 'loading') return;
    const owner = this.accountOwner();
    const stateGeneration = this.stateGeneration;
    const current = (): boolean => owner === this.accountOwner() && stateGeneration === this.stateGeneration
      && this.earlierPages.get(deviceId) === pages
      && client.connectionIdentity(deviceId) === pages.connection;
    const found: RemoteSession[] = [];
    let before: TaskPageCursor | undefined = pages.before;
    pages.removed.clear();
    pages.state = 'loading';
    this.notify(false);
    for (let batch = 0; batch < EARLIER_TASK_BATCHES_PER_TAP && before !== undefined; batch++) {
      const options: Record<string, Object> = {};
      options['taskPage'] = true;
      options['before'] = before;
      const opts = new DlInvokeOptions();
      opts.channel = DlChannels.SESSIONS_LIST;
      opts.args = [TASK_PAGE_LIMIT, 'active', options];
      let page: TaskPage;
      try {
        page = readTaskPage(unwrapInvokeResult(await client.invoke(deviceId, opts)), before);
      } catch (_) {
        pages.state = current() ? 'retry' : 'idle';
        this.notify(false);
        return;
      }
      if (!current()) {
        pages.state = 'idle';
        this.notify(false);
        return;
      }
      before = page.next;
      const rows = this.parseSessionList(page.rows).filter((row: RemoteSession): boolean => row.source !== 'bot'
        || (!!row.companionId && ['routine', 'channel', 'group'].includes(row.companionRole)));
      found.push(...rows);
      if (rows.some(matches)) break;
    }
    const list = this.getSessions(deviceId);
    const known = new Set<string>(list.map((row: RemoteSession): string => row.id));
    const added = found.filter((row: RemoteSession): boolean => !known.has(row.id) && !pages.removed.has(row.id));
    pages.before = before;
    pages.expanded = true;
    pages.state = 'idle';
    this.applyPendingActivity(deviceId, added);
    for (const row of added) this.reconcileErrorTurn(deviceId, row);
    const sessions = list.concat(added);
    sessions.sort(sortSessionsByUpdatedAt);
    this.sessionsByDevice.set(deviceId, sessions);
    this.syncOrcaLeads(deviceId, sessions);
    this.notify();
  }

  /** Same-account roster seeds presentation only, never overwrites verified detail. */
  seedTeammateSession(deviceId: string, session: RemoteSession): boolean {
    if (!session.id || session.source !== 'bot' || !this.devices.get(deviceId)?.remoteControlEnabled) return false;
    const existing = this.findSessionById(session.id, deviceId);
    if (existing !== undefined) return existing.status !== 'deleted' && existing.source === 'bot';
    this.rememberBotSession(deviceId, session);
    return true;
  }

  private rememberBotSession(deviceId: string, session: RemoteSession): void {
    const details = this.botSessionDetails.get(deviceId) ?? new Map<string, RemoteSession>();
    details.delete(session.id);
    details.set(session.id, session);
    if (details.size > 32) {
      const oldest = details.keys().next();
      if (!oldest.done) details.delete(oldest.value);
    }
    this.botSessionDetails.set(deviceId, details);
    this.notify();
  }

  /** 读取通过搜索或伙伴名册定位的会话。 */
  async loadSession(deviceId: string, sessionId: string, expectedSource: string = '', onMissing?: () => void): Promise<RemoteSession | undefined> {
    const client = this.client;
    if (!client || sessionId.length === 0) return undefined;
    const permissionAtStart = expectedSource === 'bot' ? this.botSessionDetails.get(deviceId)?.get(sessionId)?.permissionMode : undefined;
    const owner = this.accountOwner();
    const stateGeneration = this.stateGeneration;
    const revision = this.sessionLoadRevisions.get(deviceId) ?? 0;
    const titleRevision = this.titleReadRevisions.get(deviceId) ?? 0;
    try {
      const opts = new DlInvokeOptions();
      opts.channel = DlChannels.SESSIONS_GET;
      opts.args = [sessionId];
      const result = unwrapInvokeResult(await client.invoke(deviceId, opts));
      if (owner !== this.accountOwner() || stateGeneration !== this.stateGeneration
        || titleRevision !== (this.titleReadRevisions.get(deviceId) ?? 0)
        || revision !== (this.sessionLoadRevisions.get(deviceId) ?? 0)) {
        if (expectedSource === 'bot') hilog.debug(0, 'CindyCompanionPerf', 'open_metadata_discard generation_or_list_revision');
        return undefined;
      }
      const device = this.devices.get(deviceId);
      if (device !== undefined && !device.remoteControlEnabled) return undefined;
      if (result === undefined || result === null || typeof result !== 'object'
        || Array.isArray(result)) return undefined;
      const session = parseSession(result as Record<string, Object>);
      if (session.id !== sessionId) return undefined;
      if (session.status === 'deleted') {
        this.removeSession(deviceId, sessionId);
        onMissing?.();
        return undefined;
      }
      if (expectedSource && session.source !== expectedSource) return undefined;
      session.title = this.pendingTitles.get(deviceId)?.get(sessionId) ?? session.title;
      if (session.source === 'bot') {
        const current = this.botSessionDetails.get(deviceId)?.get(sessionId);
        if (permissionAtStart !== undefined && current && current.permissionMode !== permissionAtStart) {
          session.permissionMode = current.permissionMode;
        }
        this.rememberBotSession(deviceId, session);
      } else {
        this.upsertSession(deviceId, session);
      }
      return session;
    } catch (_error) {
      if ((_error as Error).message.startsWith('[NOT_FOUND]') && owner === this.accountOwner() && stateGeneration === this.stateGeneration
        && revision === (this.sessionLoadRevisions.get(deviceId) ?? 0)) {
        this.removeSession(deviceId, sessionId);
        onMissing?.();
      }
      if (expectedSource === 'bot') hilog.debug(0, 'CindyCompanionPerf', 'open_metadata_discard invoke_failed');
      // 搜索结果仍可用摘要打开；详情页的消息 Store 会继续按 sessionId 拉历史。
      return undefined;
    }
  }

  /** maker:list-active 是列表运行态的权威补快照；只消费明确的 boolean 状态。 */
  async refreshActiveSessions(deviceId: string): Promise<void> {
    const existing = this.activeRefreshOperations.get(deviceId);
    if (existing !== undefined) {
      await existing;
      return;
    }
    const operation = this.refreshActiveSessionsOnce(deviceId);
    this.activeRefreshOperations.set(deviceId, operation);
    try {
      await operation;
    } finally {
      if (this.activeRefreshOperations.get(deviceId) === operation) {
        this.activeRefreshOperations.delete(deviceId);
      }
    }
  }

  private async refreshActiveSessionsOnce(deviceId: string): Promise<void> {
    const client = this.client;
    if (!client) return;
    const stateGeneration = this.stateGeneration;
    const device = this.devices.get(deviceId);
    if (device !== undefined && !device.remoteControlEnabled) return;
    const connection = client.connectionIdentity(deviceId);
    const events = new Set<string>();
    this.activeRefreshEvents.set(deviceId, events);
    const publish = this.captureActiveSnapshot(deviceId);
    try {
      const opts = new DlInvokeOptions();
      opts.channel = DlChannels.MAKER_LIST_ACTIVE;
      const request: Record<string, Object> = {};
      request['summary'] = true;
      request['snapshotVersion'] = 2;
      opts.args = [request];
      const result = unwrapInvokeResult(await client.invoke(deviceId, opts));
      const snapshotCurrent = (): boolean => stateGeneration === this.stateGeneration
        && connection === client.connectionIdentity(deviceId) && this.activeRefreshEvents.get(deviceId) === events;
      if (!snapshotCurrent()) return;
      const payload = recordOrEmpty(result);
      const complete = payload['format'] === 'active-sessions-v2' && Array.isArray(payload['sessions']);
      const rows = complete ? payload['sessions'] : result;
      if (!Array.isArray(rows)) return;
      const markers = new Map<string, string>();
      for (const item of rows as Object[]) {
        const row = recordOrEmpty(item);
        const sessionId = readStr(row, 'sessionId');
        if (!sessionId || events.has(sessionId) || row['isTurnRunning'] !== false || row['activityAttention'] !== true
          || readStr(row, 'activityCompletionToken') || readStr(row, 'completionToken')
          || !this.needsReadAttentionMarker(deviceId, sessionId)) continue;
        const session = await this.loadSession(deviceId, sessionId);
        if (!snapshotCurrent()) return;
        markers.set(sessionId, this.readActivityMarker(session));
      }
      const running = new Map<string, boolean>();
      let changed = false;
      for (const item of rows as Object[]) {
        const row = recordOrEmpty(item);
        const sessionId = readStr(row, 'sessionId');
        const current = row['isTurnRunning'];
        if (!sessionId || typeof current !== 'boolean') continue;
        running.set(sessionId, current);
        if (events.has(sessionId)) continue;
        const key = liveActivityKey(deviceId, sessionId);
        if (current && this.startingSessions.settle(key)) changed = true;
        const previous = this.liveActivityBySession.get(key);
        const phase = readStr(row, 'activityPhase');
        const token = readStr(row, 'activityCompletionToken') || readStr(row, 'completionToken');
        const hasAttention = row['activityAttention'] === true;
        const marker = markers.get(sessionId) ?? '';
        const suppressed = (typeof row['activityAttention'] === 'boolean' || current) &&
          this.reconcileReadAttention(deviceId, sessionId, current ? 'running' : phase, hasAttention, token, marker);
        const attention = hasAttention && !suppressed;
        this.noteIncoming(key, current ? 'running' : phase, token, previous, attention);
        const policy = snapshotInboxPolicy(phase, token, readStr(row, 'turnInboxPolicy'), previous);
        if (phase === 'needs-interaction' || (phase === 'error' && attention) || (phase === 'completed' && (attention || policy))) {
          if (phase !== 'error' && previous?.phase === phase && previous.attention === attention && previous.completionToken === token && previous.turnInboxPolicy === policy) continue;
          const activity = new SessionLiveActivity();
          activity.phase = phase;
          activity.attention = attention;
          activity.completionToken = token; activity.turnInboxPolicy = policy;
          if (phase === 'error') {
            activity.errorAttention = errorDeadline(row['worktreeProvisioningStatus'] === 'failed'
              ? 0 : readNum(row, 'activityLastActivityAtMs', 0), readNum(row, 'activityStartedAtMs',
              this.findSessionById(sessionId, deviceId)?.activeTurnStartedAt ?? 0), previous?.errorAttention);
          }
          this.liveActivityBySession.set(key, activity);
          changed = true;
        } else if (current || phase === 'running') {
          if (previous?.phase === 'running') continue;
          const activity = new SessionLiveActivity();
          activity.phase = 'running';
          this.liveActivityBySession.set(key, activity);
          changed = true;
        } else if (previous?.phase === 'running' || (complete && previous?.phase === 'needs-interaction')
          || (typeof row['activityAttention'] === 'boolean' && (previous?.phase === 'completed' || previous?.phase === 'error'))) {
          this.liveActivityBySession.delete(key);
          changed = true;
        }
      }
      const prefix = liveActivityKeyPrefix(deviceId);
      this.liveActivityBySession.forEach((_activity: SessionLiveActivity, key: string): void => {
        if (!key.startsWith(prefix)) return;
        const sessionId = key.slice(prefix.length);
        if (taskMissingFromActiveSnapshot(complete, running.has(sessionId), events.has(sessionId))) {
          this.liveActivityBySession.delete(key);
          changed = true;
        }
      });
      this.startingBeforeOffline.forEach((key: string): void => {
        if (key.startsWith(prefix) && this.startingBeforeOffline.delete(key)) changed = true;
      });
      publish(running, complete);
      if (changed) this.notify(false);
      this.onReadAttentionSnapshot(deviceId, running, complete, events);
    } catch (_error) {
    } finally {
      if (this.activeRefreshEvents.get(deviceId) === events) this.activeRefreshEvents.delete(deviceId);
    }
  }

  /**
   * 统一任务元数据写入口。先乐观更新，再用被控端完整 RemoteSession 对账；
   * 同任务旧响应不得覆盖后发操作，失败则恢复整行并重拉权威列表。
   */
  async patchSession(deviceId: string, sessionId: string, patch: SessionMetaPatch): Promise<boolean> {
    return (await this.patchSessionOutcome(deviceId, sessionId, patch)).state === 'confirmed';
  }

  async patchSessionOutcome(deviceId: string, sessionId: string, patch: SessionMetaPatch): Promise<TaskMutationOutcome> {
    if (this.devices.get(deviceId)?.online === false) return { state: 'rejected', code: 'DEVICE_OFFLINE', reason: '' };
    const status = patch.status;
    if (status !== 'deleted' && status !== 'archived') {
      const ok = await this.patchSessionLegacy(deviceId, sessionId, patch);
      return { state: ok ? 'confirmed' : 'rejected', code: '', reason: '' };
    }
    const key = JSON.stringify([this.stateGeneration, deviceId, sessionId]);
    if (this.pendingStatusMutations.has(key)) return { state: 'rejected', code: 'MUTATION_BUSY', reason: '' };
    this.pendingStatusMutations.add(key);
    try { return await this.mutateSessionStatus(deviceId, sessionId, patch, status); }
    finally { this.pendingStatusMutations.delete(key); }
  }

  flushArchivedSnapshot: () => Promise<void> = async (): Promise<void> => {};

  private readonly pendingStatusMutations: Set<string> = new Set();

  private async mutateSessionStatus(deviceId: string, sessionId: string, patch: SessionMetaPatch,
    status: string): Promise<TaskMutationOutcome> {
    const client = this.client;
    const unknown: TaskMutationOutcome = { state: 'unknown', code: '', reason: '' };
    if (!client) return { state: 'rejected', code: 'NOT_CONNECTED', reason: '' };
    if (!sessionId || !deviceId || deviceId.length > 128) return { state: 'rejected', code: 'INVALID_PARAMS', reason: '' };
    const generation = this.stateGeneration;
    const identity = client.connectionIdentity(deviceId);
    const current = (): boolean => this.client === client && this.stateGeneration === generation
      && client.connectionIdentity(deviceId) === identity && this.devices.get(deviceId)?.remoteControlEnabled === true;
    const guard = (): void => { if (!current()) throw new Error('[ACCESS_REVOKED]'); };
    if (!current()) return { state: 'rejected', code: 'REMOTE_DISABLED', reason: '' };
    let blockedBeforeSend = false;
    const opts = new DlInvokeOptions();
    opts.channel = 'local-db:sessions:patch-meta';
    opts.args = [sessionId, patch];
    opts.preSend = (): void => {
      if (!current()) { blockedBeforeSend = true; guard(); }
    };
    let result: Object | undefined;
    try {
      result = unwrapTaskMutation(await client.invoke(deviceId, opts));
    } catch (error) {
      if (blockedBeforeSend) return { state: 'rejected', code: 'REMOTE_DISABLED', reason: '' };
      if (!current()) return unknown;
      const outcome = taskMutationError(error as Object, status === 'archived');
      if (outcome.state === 'rejected' || mutationAccessLost(outcome.code)) return outcome;
    }
    if (!current()) return unknown;
    if (taskMutationReceipt(result, sessionId, status)) {
      if (status === 'deleted') this.removeSession(deviceId, sessionId);
      else {
        this.upsertSession(deviceId, parseSession(result as Record<string, Object>));
        await this.flushArchivedSnapshot();
      }
      return { state: 'confirmed', code: '', reason: '' };
    }
    if (status === 'deleted') {
      const read = new DlInvokeOptions();
      read.channel = 'local-db:sessions:delete-status:v1';
      read.args = [sessionId];
      read.timeoutMs = 12000;
      read.preSend = guard;
      try {
        const receipt = unwrapInvokeResult(await client.invoke(deviceId, read));
        if (current() && taskMutationReceipt(receipt, sessionId, status)) {
          this.removeSession(deviceId, sessionId);
          return { state: 'confirmed', code: '', reason: '' };
        }
      } catch (_) { /* Older hosts or an unavailable tombstone leave the result unknown. */ }
    }
    return unknown;
  }

  private async patchSessionLegacy(deviceId: string, sessionId: string, patch: SessionMetaPatch): Promise<boolean> {
    if (patch.title !== undefined && patch.pinnedAt === undefined && patch.status === undefined) {
      return await this.renameSessionTitle(deviceId, sessionId, patch);
    }
    const client = this.client;
    if (!client || sessionId.length === 0) return false;
    const stateGeneration = this.stateGeneration;
    const revision = this.sessionLoadRevisions.get(deviceId) ?? 0;
    const list = this.sessionsByDevice.get(deviceId) ?? [];
    let before: RemoteSession | undefined = undefined;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === sessionId) {
        before = list[i];
        break;
      }
    }
    if (before === undefined) return false;
    const writeKey = `${deviceId}:${sessionId}`;
    const generation = (this.metaWriteGenerations.get(writeKey) ?? 0) + 1;
    this.metaWriteGenerations.set(writeKey, generation);
    this.applyOptimisticMetaPatch(deviceId, before, patch);
    try {
      const opts = new DlInvokeOptions();
      opts.channel = 'local-db:sessions:patch-meta';
      opts.args = [sessionId, patch];
      const result = unwrapInvokeResult(await client.invoke(deviceId, opts));
      if (stateGeneration !== this.stateGeneration
        || revision !== (this.sessionLoadRevisions.get(deviceId) ?? 0)) return false;
      if (this.metaWriteGenerations.get(writeKey) !== generation) return true;
      if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)) {
        const session = parseSession(result as Record<string, Object>);
        if (session.status === 'deleted') this.removeSession(deviceId, sessionId);
        else this.upsertSession(deviceId, session);
      } else {
        void this.loadSessions(deviceId);
      }
      return true;
    } catch (e) {
      if (stateGeneration === this.stateGeneration
        && revision === (this.sessionLoadRevisions.get(deviceId) ?? 0)
        && this.metaWriteGenerations.get(writeKey) === generation) {
        this.upsertSession(deviceId, before);
        void this.loadSessions(deviceId);
      }
      return false;
    }
  }

  private async renameSessionTitle(deviceId: string, sessionId: string, patch: SessionMetaPatch): Promise<boolean> {
    const client = this.client;
    const before = this.findSessionById(sessionId, deviceId);
    if (!client || before === undefined || patch.title === undefined) return false;
    const titles = this.pendingTitles.get(deviceId) ?? new Map<string, string>();
    // Per-session serialization keeps a second surface from rolling back a newer rename.
    if (titles.has(sessionId)) return false;
    this.pendingTitles.set(deviceId, titles);
    titles.set(sessionId, patch.title);
    this.updateSessionTitle(deviceId, sessionId, patch.title);
    let confirmed = false;
    let title = before.title;
    try {
      const opts = new DlInvokeOptions();
      opts.channel = 'local-db:sessions:patch-meta';
      opts.args = [sessionId, patch];
      const result = unwrapInvokeResult(await client.invoke(deviceId, opts));
      if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)) {
        const row = result as Record<string, Object>;
        confirmed = readStr(row, 'id') === sessionId && typeof row['title'] === 'string';
        if (confirmed) title = readStr(row, 'title');
      }
    } catch (_error) {
      // Roll back only the title, leaving other fields received during the write untouched.
    }
    if (this.pendingTitles.get(deviceId) !== titles) return false;
    titles.delete(sessionId);
    if (titles.size === 0) this.pendingTitles.delete(deviceId);
    // A snapshot started before this acknowledgement can still contain the old title.
    // The next refresh starts normally and is authoritative again.
    this.titleReadRevisions.set(deviceId, (this.titleReadRevisions.get(deviceId) ?? 0) + 1);
    this.sessionLoadOperations.delete(deviceId);
    this.updateSessionTitle(deviceId, sessionId, title);
    return confirmed;
  }

  private updateSessionTitle(deviceId: string, sessionId: string, title: string): void {
    const patch: Record<string, Object> = {};
    patch['title'] = title;
    const payload: Record<string, Object> = {};
    payload['sessionId'] = sessionId;
    payload['patch'] = patch;
    this.applySessionPatch(deviceId, payload);
  }

  async regenerateTitle(deviceId: string, sessionId: string): Promise<string> {
    const client = this.client;
    if (!client || sessionId.length === 0) return '';
    const stateGeneration = this.stateGeneration;
    const revision = this.sessionLoadRevisions.get(deviceId) ?? 0;
    try {
      const request: Record<string, Object> = {};
      request['sessionId'] = sessionId;
      const opts = new DlInvokeOptions();
      opts.channel = 'maker:regenerate-title';
      opts.args = [request];
      const result = unwrapInvokeResult(await client.invoke(deviceId, opts));
      if (stateGeneration !== this.stateGeneration
        || revision !== (this.sessionLoadRevisions.get(deviceId) ?? 0)) return '';
      if (result === undefined || result === null || typeof result !== 'object' || Array.isArray(result)) return '';
      return readStr(result as Record<string, Object>, 'title');
    } catch (e) {
      return '';
    }
  }

  private applyOptimisticMetaPatch(
    deviceId: string,
    before: RemoteSession,
    patch: SessionMetaPatch,
  ): void {
    const emptyPatch: Record<string, Object> = {};
    const next = this.mergeSession(before, emptyPatch);
    if (patch.title !== undefined) next.title = patch.title;
    if (patch.pinnedAt !== undefined) next.pinnedAt = patch.pinnedAt ?? '';
    if (patch.status !== undefined) next.status = patch.status;
    next.updatedAt = new Date().toISOString();
    if (next.status === 'deleted') this.removeSession(deviceId, next.id);
    else this.upsertSession(deviceId, next);
  }

  /** A closed independent sharing scope cannot retain an owner-looking task. */
  forgetScopedSession(deviceId: string, sessionId: string): void {
    if (invokePhysicalPeerId(deviceId) !== deviceId) this.removeSession(deviceId, sessionId);
  }

  private removeSession(deviceId: string, sessionId: string): void {
    this.onSessionUnavailable?.(deviceId, sessionId);
    this.earlierPages.get(deviceId)?.removed.add(sessionId);
    const removedDetail = this.botSessionDetails.get(deviceId)?.delete(sessionId) ?? false;
    const list = this.getSessions(deviceId);
    const filtered = list.filter((item: RemoteSession) => item.id !== sessionId);
    const removedListEntry = filtered.length !== list.length;
    if (removedListEntry) this.sessionsByDevice.set(deviceId, filtered);
    this.clearLiveActivity(deviceId, sessionId);
    if (removedListEntry || removedDetail) this.notify();
  }

  private clearLiveActivity(deviceId: string, sessionId: string): void {
    this.liveActivityBySession.delete(liveActivityKey(deviceId, sessionId));
    this.incomingEpochs.delete(liveActivityKey(deviceId, sessionId));
    this.startingSessions.clear(liveActivityKey(deviceId, sessionId));
    this.startingBeforeOffline.delete(liveActivityKey(deviceId, sessionId));
  }

  setPendingLocalCreation(deviceId: string, sessionId: string, pending: boolean): void {
    const list = this.sessionsByDevice.get(deviceId);
    if (list === undefined) return;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id !== sessionId) continue;
      if (list[i].pendingLocalCreation === pending) return;
      list[i].pendingLocalCreation = pending;
      this.notify();
      return;
    }
  }

  /**
   * 新建任务成功收口：解除本地创建锁，并立即启动一轮更高代次的权威列表对账。
   * sessions:created 触发的旧请求可能早于 create-session 落库；这里的新请求会让
   * 旧响应失效，避免它在返回任务列表前把刚创建的行覆盖掉。
   */
  completeLocalCreation(deviceId: string, sessionId: string): void {
    this.setPendingLocalCreation(deviceId, sessionId, false);
    void this.loadSessions(deviceId);
  }

  removeLocalSession(deviceId: string, sessionId: string): void {
    this.removeSession(deviceId, sessionId);
  }

  /** sessions topic 的 push 分发。 */
  handleSessionsPush(deviceId: string, channel: string, payload: Object | undefined): void {
    const device = this.devices.get(deviceId);
    if (device !== undefined && !device.remoteControlEnabled) return;
    switch (channel) {
      case DlChannels.SESSIONS_CREATED:
        // 新会话行：整表重拉最可靠（列表通常不大）。
        void this.loadSessions(deviceId);
        break;
      case DlChannels.SESSIONS_PATCHED:
        this.applySessionPatch(deviceId, payload);
        break;
      case DlChannels.SESSION_ACTIVITY:
        this.applyActivity(deviceId, payload);
        break;
      case DlChannels.SESSION_ERROR_PERSISTED:
        void this.loadSessions(deviceId);
        break;
      default:
        break;
    }
  }

  applyHomePatch(deviceId: string, sessionId: string, patch: Record<string, Object>): void {
    const payload: Record<string, Object> = { 'sessionId': sessionId, 'patch': patch };
    this.applySessionPatch(deviceId, payload);
  }

  private applySessionPatch(deviceId: string, payload: Object | undefined): void {
    if (payload === undefined || typeof payload !== 'object') return;
    const p = payload as Record<string, Object>;
    const sessionId = readStr(p, 'sessionId');
    if (sessionId.length === 0) return;
    const patch = readObj(p, 'patch');
    const status = readStr(patch, 'status');
    if (status === 'archived') {
      this.onSessionUnavailable?.(deviceId, sessionId);
      this.startingSessions.clear(liveActivityKey(deviceId, sessionId));
    }
    if (status === 'deleted') {
      this.removeSession(deviceId, sessionId);
      return;
    }
    const details = this.botSessionDetails.get(deviceId);
    const detail = details?.get(sessionId);
    const pendingTitle = this.pendingTitles.get(deviceId)?.get(sessionId);
    if (detail !== undefined) {
      const next = this.mergeSession(detail, patch);
      if (pendingTitle !== undefined) next.title = pendingTitle;
      details?.set(sessionId, next);
    }
    const list = this.getSessions(deviceId);
    const index = list.findIndex((session: RemoteSession) => session.id === sessionId);
    if (index >= 0) {
      const previous = list[index];
      const next = this.mergeSession(previous, patch);
      if (next.orcaHasPendingQuestion === true && previous.orcaHasPendingQuestion !== true) {
        this.onPendingSignalChanged(deviceId, sessionId);
      }
      if (pendingTitle !== undefined) next.title = pendingTitle;
      list[index] = next;
      this.reconcileErrorTurn(deviceId, next);
      if (next.lastTurnEndedAt > previous.lastTurnEndedAt) {
        this.startingSessions.settleTurnEnd(liveActivityKey(deviceId, sessionId), Date.parse(next.userSendAt), next.lastTurnEndedAt);
      }
      if (next.updatedAt !== previous.updatedAt) list.sort(sortSessionsByUpdatedAt);
    }
    if (index >= 0 || detail !== undefined) {
      this.notify();
    } else if (status === 'active') {
      // 首次列表快照或 created push 尚未到达，重读电脑端列表以接住未知 active 会话。
      void this.loadSessions(deviceId);
    }
  }

  private applyActivity(deviceId: string, payload: Object | undefined): void {
    if (payload === undefined || typeof payload !== 'object') return;
    const p = payload as Record<string, Object>;
    const sessionId = readStr(p, 'sessionId');
    if (sessionId.length === 0) return;
    const activityKey = liveActivityKey(deviceId, sessionId);
    const device = this.devices.get(deviceId);
    if (device !== undefined && !device.remoteControlEnabled) return;
    const detail = readStr(p, 'compactDetail');
    const phase = readStr(p, 'phase');
    const attention = p['attention'] === true;
    const interactionKind = readStr(p, 'interactionKind');
    this.activeRefreshEvents.get(deviceId)?.add(sessionId);
    const previous = this.liveActivityBySession.get(activityKey);
    if (phase !== 'needs-interaction' || previous?.phase !== phase || previous.interactionKind !== interactionKind) {
      this.onPendingSignalChanged(deviceId, sessionId);
    }
    this.noteIncoming(activityKey, phase, readStr(p, 'completionToken'), previous, attention);
    const policy = phase === 'completed' ? readStr(p, 'turnInboxPolicy') : '';
    let startingChanged = this.startingBeforeOffline.delete(activityKey);
    if (phase === 'running' || phase === 'needs-interaction') {
      if (this.startingSessions.settle(activityKey)) startingChanged = true;
    } else if ((phase === 'error' || attention)
      && this.startingSessions.settleResult(activityKey, readStr(p, 'completionToken'))) startingChanged = true;
    let activityChanged = false;
    if (((phase === 'completed' || phase === 'error') && !attention && !policy) || phase === 'idle'
      || (!phase && p['isRunning'] === false)) {
      activityChanged = this.liveActivityBySession.delete(activityKey);
    } else if ((phase === 'running' || phase === 'needs-interaction' || phase === 'completed' || phase === 'error')
      && (phase === 'error' || previous === undefined || previous.phase !== phase || previous.attention !== attention
        || previous.turnInboxPolicy !== policy || previous.compactDetail !== detail || previous.interactionKind !== interactionKind
        || previous.completionToken !== readStr(p, 'completionToken'))) {
      const activity = new SessionLiveActivity();
      activity.phase = phase;
      activity.attention = attention;
      activity.turnInboxPolicy = policy;
      activity.compactDetail = detail;
      activity.completionToken = readStr(p, 'completionToken');
      activity.interactionKind = interactionKind;
      if (phase === 'error') {
        activity.errorAttention = errorDeadline(readNum(p, 'lastActivityAtMs', 0),
          this.findSessionById(sessionId, deviceId)?.activeTurnStartedAt ?? 0, previous?.errorAttention);
      }
      this.liveActivityBySession.set(activityKey, activity);
      activityChanged = true;
    }
    if (detail.length > 0) this.rememberActivity(deviceId, sessionId, detail);
    const session = this.sessionsByDevice.get(deviceId)?.find((row: RemoteSession): boolean => row.id === sessionId);
    if (session === undefined) {
      void this.loadSessions(deviceId);
      return;
    }
    const previewChanged = detail.length > 0 && session.preview !== detail;
    if (previewChanged) session.preview = detail;
    if (activityChanged || startingChanged || previewChanged) this.notify(previewChanged);
  }

  private rememberActivity(deviceId: string, sessionId: string, detail: string): void {
    let pending = this.pendingActivityByDevice.get(deviceId);
    if (pending === undefined) {
      pending = new Map<string, string>();
      this.pendingActivityByDevice.set(deviceId, pending);
    }
    pending.set(sessionId, detail);
  }

  private applyPendingActivity(deviceId: string, sessions: RemoteSession[]): void {
    const pending = this.pendingActivityByDevice.get(deviceId);
    if (pending === undefined) return;
    for (let i = 0; i < sessions.length; i++) {
      const detail = pending.get(sessions[i].id);
      if (detail !== undefined) sessions[i].preview = detail;
    }
  }

  private mergeSession(base: RemoteSession, patch: Record<string, Object>): RemoteSession {
    // 以 base 的完整记录为底，patch 只覆盖它携带的键；sessionToRecord 必须覆盖 parseSession
    // 读取的全部字段，否则一次改名 / 状态 patch 就会把未携带的字段清空。
    const record = this.sessionToRecord(base);
    if (Object.keys(patch).includes('fastMode')) record['fastModeTier'] = '';
    return parseSession(mergeFields(record, patch));
  }

  private sessionToRecord(s: RemoteSession): Record<string, Object> {
    const count: Record<string, Object> = {};
    count['messages'] = s.messageCount;
    const out: Record<string, Object> = {};
    out['id'] = s.id;
    out['userId'] = s.userId;
    if (s.taskMove !== undefined) out['taskMove'] = s.taskMove;
    out['title'] = s.title;
    out['workingDir'] = s.workingDir;
    if (s.projectDir.length > 0) out['projectDir'] = s.projectDir;
    out['worktreePath'] = s.worktreePath;
    out['extraDirs'] = s.extraDirs;
    out['remoteHostId'] = s.remoteHostId;
    out['agentDeviceId'] = s.agentDeviceId;
    out['workspaceKind'] = s.workspaceKind;
    out['model'] = s.model;
    out['providerId'] = s.providerId;
    out['effort'] = s.effort;
    out['permissionMode'] = s.permissionMode;
    out['planModeEnabled'] = s.planModeEnabled;
    writeFastMode(out, s.fastMode, s.fastModeTier);
    if (s.runtimeGeneration !== undefined) out['runtimeGeneration'] = s.runtimeGeneration;
    if (s.runtimeBaseline !== undefined) out['runtimeBaseline'] = runtimeProfileToRecord(s.runtimeBaseline);
    if (s.runtimeEffective !== undefined) out['runtimeEffective'] = runtimeProfileToRecord(s.runtimeEffective);
    // 消费方对 null 与 undefined 一视同仁，只回写确有内容的待生效档位。
    if (s.runtimePending !== undefined && s.runtimePending !== null) {
      const pending: Record<string, Object> = {};
      pending['generation'] = s.runtimePending.generation;
      pending['source'] = s.runtimePending.source;
      pending['profile'] = runtimeProfileToRecord(s.runtimePending.profile);
      out['runtimePending'] = pending;
    }
    out['sdkSessionId'] = s.sdkSessionId;
    if (s.totalMoney) out['totalMoney'] = s.totalMoney;
    out['totalCostUsd'] = s.totalCostUsd;
    out['totalTokenUsage'] = s.totalTokenUsage;
    out['contextTokens'] = s.contextTokens;
    out['contextWindow'] = s.contextWindow;
    out['status'] = s.status;
    out['agentKind'] = s.agentKind;
    out['source'] = s.source;
    out['orcaRole'] = s.orcaRole;
    if (s.orcaHasPendingQuestion !== undefined) out['orcaHasPendingQuestion'] = s.orcaHasPendingQuestion;
    out['orcaLeadSessionId'] = s.orcaLeadSessionId;
    out['canonicalDeviceId'] = s.canonicalDeviceId;
    if (s.orcaRemoteLead) {
      const remoteLead: Record<string, Object> = {};
      remoteLead['leadDeviceId'] = s.orcaRemoteLeadDeviceId;
      remoteLead['leadSessionId'] = s.orcaRemoteLeadSessionId;
      if (s.orcaRemoteLeadReleased) remoteLead['releasedAt'] = true;
      out['orcaRemoteLead'] = remoteLead;
    }
    if (s.createdBySession !== undefined) out['createdBySession'] = s.createdBySession;
    if (s.originGroupId) out['originGroupId'] = s.originGroupId;
    if (s.namedGroupOrigin) out['namedGroupOrigin'] = true;
    if (s.groupSourced) out['groupSourced'] = true;
    out['tags'] = s.tags;
    if (s.snoozedAt) out['snoozedAt'] = s.snoozedAt;
    if (s.snoozedUntil) out['snoozedUntil'] = s.snoozedUntil;
    if (s.archivedAt) out['archivedAt'] = s.archivedAt;
    if (s.imChannel) out['imChannel'] = s.imChannel;
    if (s.imInboxBound) out['imInboxBound'] = true;
    if (s.inboxHandledAt !== undefined) out['inboxHandledAt'] = s.inboxHandledAt;
    if (s.pluginInstanceId) {
      const plugin: Record<string, Object> = {};
      plugin['instanceId'] = s.pluginInstanceId; plugin['name'] = s.pluginSessionName;
      out['pluginSession'] = plugin;
    }
    if (s.companionId || s.companionRole) {
      const companion: Record<string, Object> = {};
      companion['id'] = s.companionId;
      companion['role'] = s.companionRole;
      if (s.companionChannel) companion['channel'] = s.companionChannel;
      out['companion'] = companion;
    }
    if (s.taskTeammateId) {
      const teammate: Record<string, Object> = {};
      teammate['id'] = s.taskTeammateId;
      out['taskTeammate'] = teammate;
    }
    out['sideChatPromoted'] = s.sideChatPromoted;
    out['sideChatCreationError'] = s.sideChatCreationError;
    out['parentSessionId'] = s.parentSessionId;
    out['pinnedAt'] = s.pinnedAt;
    out['userSendAt'] = s.userSendAt;
    if (!s.lastActivityAtMissing) out['lastActivityAt'] = s.lastActivityAt;
    out['lastTurnInboxPolicy'] = s.lastTurnInboxPolicy;
    out['createdAt'] = s.createdAt;
    out['updatedAt'] = s.updatedAt;
    out['clearedAt'] = s.clearedAt;
    out['interruptedAwaitingAnswerAt'] = s.interruptedAwaitingAnswerAt;
    out['interruptedTurnStartedAt'] = s.interruptedTurnStartedAt;
    out['activeTurnStartedAt'] = s.activeTurnStartedAt;
    out['lastTurnEndedAt'] = s.lastTurnEndedAt;
    out['preview'] = s.preview;
    out['pendingLocalCreation'] = s.pendingLocalCreation;
    out['_count'] = count;
    return out;
  }

  private parseSessionList(result: Object | undefined): RemoteSession[] {
    const out: RemoteSession[] = [];
    if (result === undefined) {
      return out;
    }
    const list: Object[] = result as Object[];
    for (let i = 0; i < list.length; i++) {
      const raw: Object = list[i];
      if (raw !== undefined && typeof raw === 'object' && !Array.isArray(raw)) {
        const session = parseSession(raw as Record<string, Object>);
        if (session.status !== 'deleted') out.push(session);
      }
    }
    out.sort(sortSessionsByUpdatedAt);
    return out;
  }
}

function runtimeProfileToRecord(profile: RemoteSessionRuntimeProfile): Record<string, Object> {
  const out: Record<string, Object> = {};
  out['agentKind'] = profile.agentKind;
  out['model'] = profile.model;
  out['providerId'] = profile.providerId;
  out['effort'] = profile.effort;
  writeFastMode(out, profile.fastMode, profile.fastModeTier);
  return out;
}

function liveActivityKeyPrefix(deviceId: string): string {
  return `${deviceId}\u0000`;
}

export function liveActivityKey(deviceId: string, sessionId: string): string {
  return `${liveActivityKeyPrefix(deviceId)}${sessionId}`;
}

function liveActivityKeySuffix(sessionId: string): string {
  return `\u0000${sessionId}`;
}

/** 是否为桌面平台（darwin / win32 / linux）；控制端（ios/android/harmony）不算。 */
function isDesktopPlatform(platform: string): boolean {
  return platform === 'darwin' || platform === 'win32' || platform === 'linux';
}

/** 把 patch 合并进 base（仅覆盖 patch 中的键）。 */
function mergeFields(base: Record<string, Object>, patch: Record<string, Object>): Record<string, Object> {
  const out: Record<string, Object> = {};
  const baseKeys = Object.keys(base);
  for (let i = 0; i < baseKeys.length; i++) {
    out[baseKeys[i]] = base[baseKeys[i]];
  }
  const patchKeys = Object.keys(patch);
  for (let i = 0; i < patchKeys.length; i++) {
    out[patchKeys[i]] = patch[patchKeys[i]];
  }
  return out;
}

/** 解析 invoke-result 信封：ok=true 返回 result，否则抛错。 */
export function unwrapInvokeResult(env: Envelope): Object | undefined {
  env.releaseReadBuffer?.();
  const p = env.payload as Record<string, Object>;
  const ok = p['ok'];
  if (ok === true) {
    return p['result'] as Object | undefined;
  }
  const err = p['error'] as Record<string, Object> | undefined;
  const code = err !== undefined ? readStr(err, 'code') : 'IPC_ERROR';
  const message = err !== undefined ? readStr(err, 'message') : 'invoke failed';
  throw new Error(`[${code}] ${message}`);
}

export function snapshotInboxPolicy(phase: string, token: string, policy: string, previous?: SessionLiveActivity): string {
  if (phase !== 'completed') return '';
  if (policy === 'silent' || policy === 'notify') return policy;
  return previous?.phase === phase && (!token || previous.completionToken === token) ? previous.turnInboxPolicy : '';
}
