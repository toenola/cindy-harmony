import { HomeGroupRow } from '../core/chat/HomeGroupRows';
import { RemoteSession, readNum, sessionProjectDirectory } from '../core/tasks/TaskModels';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';
import { sortPartnerWorkspaceTasks, TaskListEntry, taskActivityAt, taskIsAutomation, taskProjectKey, TaskProjectGroup, TaskProjectProjection,
  TaskRightStatusKind,
  taskVisibleInTaskList } from './TaskListPresentation';

import { AutoRunTask, InboxAutomationFacts, autoRunHoldUntil } from '../core/scheduler/automationPortable';
import { getSessionInboxActivityAt, InboxActivityTimes, InboxOwner, InboxTaskSignals, InboxTaskState, isTeammateOwnInboxTask,
  taskInboxSection } from '../core/tasks/homeActions';

const IM_SOURCES: string[] = ['feishu', 'slack', 'telegram', 'x', 'discord', 'discord-hook', 'wechat',
  'dingtalk', 'wecom', 'imessage'];

function sameInputs(a: Object[], b: Object[]): boolean {
  return a.length === b.length && a.every((value: Object, index: number): boolean => value === b[index]);
}

export function keepList(previous: string[], next: string[]): string[] {
  return sameInputs(previous, next) ? previous : next;
}

export function keepSet(previous: Set<string>, next: Set<string>): Set<string> {
  return previous.size === next.size && Array.from(next).every((key: string): boolean => previous.has(key)) ? previous : next;
}

export function keepRows(previous: Map<string, TaskListEntry[]>, next: Map<string, TaskListEntry[]>): Map<string, TaskListEntry[]> {
  const same = previous.size === next.size && Array.from(next.keys()).every((key: string): boolean =>
    previous.has(key) && sameInputs(previous.get(key) as TaskListEntry[], next.get(key) as TaskListEntry[]));
  return same ? previous : next;
}

export function keepAutomation(previous: Map<string, InboxAutomationFacts>,
  next: Map<string, InboxAutomationFacts>): Map<string, InboxAutomationFacts> {
  const same = previous.size === next.size && Array.from(next.keys()).every((key: string): boolean =>
    JSON.stringify(previous.get(key)) === JSON.stringify(next.get(key)));
  return same ? previous : next;
}

export class HomeLists {
  private inputs: Object[];
  device?: TaskListEntry[];
  scoped?: TaskListEntry[];
  regular?: TaskListEntry[];
  pinned?: TaskListEntry[];
  inboxPinned?: TaskListEntry[];
  automations?: TaskProjectGroup;
  dialogues?: TaskProjectGroup;
  folders?: TaskProjectProjection;
  folderOrder: string = '';
  constructor(inputs: Object[] = []) { this.inputs = inputs; }
  matches(inputs: Object[]): boolean { return sameInputs(this.inputs, inputs); }
}

export class HomeFilterFacts {
  now: number = 0;
  teammates: TeammateRosterEntry[] = [];
  groupTasks: Set<string> = new Set();
  pendingCounts: Map<string, number> = new Map();
}

export class HomeRowSnapshot {
  private entry: TaskListEntry;
  private session: RemoteSession;
  private preview: string;
  private creating: boolean;
  private signals: string;
  private text: string = '';
  constructor(entry: TaskListEntry, signals: string) {
    this.entry = entry;
    this.session = entry.session;
    this.preview = entry.session.preview;
    this.creating = entry.session.pendingLocalCreation;
    this.signals = signals;
  }
  private content(): string {
    if (!this.text) this.text = JSON.stringify(this.session);
    return this.text;
  }
  same(other: HomeRowSnapshot): boolean {
    return !this.creating && !other.creating && this.entry.key === other.entry.key && this.entry.deviceName === other.entry.deviceName
      && this.entry.running === other.entry.running && this.preview === other.preview && this.signals === other.signals
      && (this.session === other.session || this.content() === other.content());
  }
}

export class HomeProjectionSnapshot {
  private scope: string;
  private inputs: Object[];
  private rows: HomeRowSnapshot[];
  constructor(scope: string, inputs: Object[], rows: HomeRowSnapshot[]) {
    this.scope = scope; this.inputs = inputs; this.rows = rows;
  }
  same(other: HomeProjectionSnapshot): boolean {
    return this.scope === other.scope && sameInputs(this.inputs, other.inputs) && this.rows.length === other.rows.length
      && this.rows.every((row: HomeRowSnapshot, index: number): boolean => row.same(other.rows[index]));
  }
}

export function homeCost(s: RemoteSession): string {
  const money = s.totalMoney;
  const amount = readNum(money, 'amount', 0);
  const usable = money && Number.isFinite(amount) && amount > 0 &&
    (money['currency'] === 'USD' || money['currency'] === 'CNY') && typeof money['approximate'] === 'boolean' &&
    (money['kind'] === 'actual-cost' || money['kind'] === 'value-estimate');
  const value = usable ? amount : s.totalCostUsd;
  if (!Number.isFinite(value) || value <= 0) return '';
  const symbol = usable && money?.['currency'] === 'CNY' ? '¥' : '$';
  if (value >= 10) return symbol + Math.round(value);
  return value >= 0.01 ? symbol + value.toFixed(2) : '<' + symbol + '0.01';
}

export function homeProject(entry: TaskListEntry): string {
  const path = sessionProjectDirectory(entry.session);
  return !path || entry.session.workspaceKind === 'dialogue' ? 'dialogue' : taskProjectKey(entry.deviceId, path);
}

export function homeHarness(session: RemoteSession): string {
  if (session.source === 'plugin-page') return '';
  if (session.agentKind === 'codex' || session.agentKind === 'pi') return session.agentKind;
  if (session.agentKind !== 'acp') return 'cc';
  return session.providerId.startsWith('acp-plugin:') ? session.providerId : 'acp';
}

export function homeTitleOnly(filters: string[], inbox: boolean, pinned: boolean, pinnedView: string): boolean {
  return !inbox && pinned ? pinnedView === 'text' : filters.includes('info:text');
}

export function homeProjectChoices(rows: string[], expanded: boolean): string[] {
  return expanded ? rows : rows.slice(0, 6);
}

export function toggleHomeOption(filters: string[], key: string): string[] {
  if (filters.includes(key)) return filters.filter((value: string): boolean => value !== key);
  const group = key.split(':')[0];
  const single = group === 'days' || key === 'partner:none' || key === 'plugin:ordinary' || key === 'plugin:plugins';
  const next = filters.filter((value: string): boolean => {
    if (!value.startsWith(group + ':')) return true;
    return !single && value !== 'partner:none' && value !== 'plugin:ordinary' && value !== 'plugin:plugins';
  });
  return next.concat([key]);
}

function qualifiedGroupKey(id: string, device: string): string {
  const split = id.indexOf('::');
  return split > 0 && split + 2 < id.length ? id.slice(0, split) + ':' + id.slice(split + 2) : device + ':' + id;
}

export function groupAssistantKeys(entries: TaskListEntry[], groups: HomeGroupRow[], partners: Set<string>): Set<string> {
  const keys = new Set<string>();
  if (!groups.length) return keys;
  const ids = new Set<string>();
  for (const group of groups) {
    ids.add(group.id);
    for (const ref of group.assistantSessions) keys.add(qualifiedGroupKey(ref, group.deviceId));
  }
  const candidates = entries.filter((entry: TaskListEntry): boolean => !partners.has(entry.key));
  for (const entry of candidates) {
    if (ids.has(entry.session.originGroupId)) keys.add(entry.key);
  }
  for (let hop = 0; hop < 3; hop++) {
    const size = keys.size;
    for (const entry of candidates) {
      const origin = entry.session.createdBySession;
      if (!origin?.sessionId || keys.has(entry.key)) continue;
      if (keys.has(qualifiedGroupKey(origin.sessionId, origin.deviceId || entry.deviceId)) ||
        keys.has(entry.deviceId + ':' + origin.sessionId)) keys.add(entry.key);
    }
    if (keys.size === size) break;
  }
  return keys;
}

export function homeMatches(entry: TaskListEntry, filters: string[], now: number, partner: string, status: string, shared: boolean = false, groupAssistant: boolean = false): boolean {
  if (!filters.length) return true;
  const s = entry.session;
  const bot = s.source === 'bot';
  if (filters.includes('hide:automation') && (taskIsAutomation(s) || (bot && s.companionRole === 'routine'))) return false;
  if (filters.includes('hide:im') && (s.imChannel.trim() || IM_SOURCES.includes(s.source) || (bot && s.companionRole === 'channel'))) return false;
  if (filters.includes('hide:group') && !shared && (groupAssistant || s.originGroupId || s.namedGroupOrigin ||
    (bot && s.companionRole === 'group'))) return false;
  if (filters.includes('hide:created') && s.createdBySession && status !== 'waiting' && status !== 'error') return false;
  if (filters.includes('partner:none')) {
    if (!shared && (groupAssistant || partner || s.taskTeammateId || s.companionId || s.createdBySession?.botId || s.groupSourced)) return false;
  } else if (filters.some((v: string) => v.startsWith('partner:')) && !filters.includes('partner:' + partner)) return false;
  if (filters.some((v: string) => v.startsWith('project:')) && !filters.includes('project:' + homeProject(entry))) return false;
  const page = s.source === 'plugin-page';
  if (filters.some((v: string) => v.startsWith('plugin:'))) {
    if (!page && !filters.includes('plugin:ordinary')) return false;
    if (page && !filters.includes('plugin:plugins') && !filters.includes('plugin:id:' + s.pluginInstanceId)) return false;
  }
  if (filters.some((v: string) => v.startsWith('agent:'))) {
    const harness = homeHarness(s);
    if (!filters.includes('agent:' + harness) && !(harness.startsWith('acp-plugin:') && filters.includes('agent:acp'))
      && !(harness === 'acp' && filters.some((v: string) => v.startsWith('agent:acp-plugin:')))) return false;
  }
  const days = filters.find((v: string) => v.startsWith('days:'));
  return !days || Date.parse(taskActivityAt(s)) >= now - Number(days.slice(5)) * 86400000;
}

export function homeFollowers(roster: TeammateRosterEntry[]): Map<string, TeammateRosterEntry[]> {
  const result = new Map<string, TeammateRosterEntry[]>();
  for (const row of roster) {
    for (const ref of row.followingSessionRefs) {
      const split = ref.indexOf('::');
      const key = split > 0 ? ref.slice(0, split) + ':' + ref.slice(split + 2) : row.deviceId + ':' + ref;
      const rows = result.get(key) ?? [];
      rows.push(row);
      result.set(key, rows);
    }
  }
  result.forEach((rows: TeammateRosterEntry[]): void => {
    rows.sort((a: TeammateRosterEntry, b: TeammateRosterEntry) => a.name.localeCompare(b.name));
  });
  return result;
}

export function snoozeUntil(s: RemoteSession): number {
  const until = Date.parse(s.snoozedUntil);
  if (!Number.isFinite(until) || Date.parse(s.userSendAt) > Date.parse(s.snoozedAt)) return 0;
  return s.snoozedUntil === '9999-12-31T23:59:59.999Z' ? Infinity : until;
}

export class InboxSection {
  id: string;
  rows: TaskListEntry[] = [];
  constructor(id: string) { this.id = id; }
}

export class InboxSignals {
  status: string = 'time';
  visibleWorker: boolean = false;
  following: boolean = false;
  muted: boolean = false;
  policy: string = '';
  automation?: InboxAutomationFacts;
}

export function inboxAutoRunWakeAt(s: RemoteSession, signals: InboxSignals): number {
  if (!signals.automation || signals.automation.failed || signals.policy === 'notify') return 0;
  const task: AutoRunTask = { lastActivityAt: s.lastActivityAt || null, userSendAt: s.userSendAt };
  return autoRunHoldUntil(task, signals.automation.autoRuns);
}

export function inboxGroup(s: RemoteSession, signals: InboxSignals, now: number): string {
  if (!taskVisibleInTaskList(s, true, signals.visibleWorker)) return '';
  const task: InboxTaskState = {
    pinnedAt: s.pinnedAt || null, status: s.status, snoozedUntil: s.snoozedUntil || null, snoozedAt: s.snoozedAt || null,
    createdAt: s.createdAt || null, userSendAt: s.userSendAt || null, lastActivityAt: s.lastActivityAt || null,
    inboxHandledAt: s.inboxHandledAt, imInboxBound: s.imInboxBound, worktreePath: s.worktreePath, orcaRole: s.orcaRole,
    lastTurnInboxPolicy: s.lastTurnInboxPolicy,
  };
  const owner: InboxOwner = {
    source: s.source, companion: { role: s.companionRole }, projectDir: s.projectDir || null, workingDir: s.workingDir,
  };
  const facts: InboxTaskSignals = {
    waiting: signals.status === 'waiting' || signals.status === 'error',
    running: signals.status === 'running',
    unread: signals.status === 'done',
    following: signals.following,
    teammate: isTeammateOwnInboxTask(owner),
    projectMuted: signals.muted,
    turnInboxPolicy: signals.policy || undefined,
    autoRuns: signals.automation?.failed ? undefined : signals.automation?.autoRuns,
  };
  const section = taskInboxSection(task, facts, now);
  return section === 'inbox' ? 'pending' : section ?? '';
}

export function inboxActivity(s: RemoteSession): string {
  if (s.status === 'archived') return s.archivedAt || taskActivityAt(s);
  const times: InboxActivityTimes = {
    userSendAt: s.userSendAt || null, createdAt: s.createdAt || null, updatedAt: s.updatedAt,
  };
  if (!s.lastActivityAtMissing) times.lastActivityAt = s.lastActivityAt || null;
  return getSessionInboxActivityAt(times);
}

export function inboxSections(entries: TaskListEntry[], now: number, signals: (entry: TaskListEntry) => InboxSignals): InboxSection[] {
  const sections = ['pending', 'working', 'snoozed', 'archived'].map((id: string) => new InboxSection(id));
  for (const entry of entries) {
    const id = inboxGroup(entry.session, signals(entry), now);
    sections.find((section: InboxSection) => section.id === id)?.rows.push(entry);
  }
  const times = new Map<string, number>();
  for (const entry of entries) times.set(entry.key, Date.parse(inboxActivity(entry.session)) || 0);
  for (const section of sections) {
    section.rows.sort((a: TaskListEntry, b: TaskListEntry): number =>
      (times.get(b.key) ?? 0) - (times.get(a.key) ?? 0) || a.session.id.localeCompare(b.session.id));
  }
  return sections;
}

export function partnerHomeTasks(entries: TaskListEntry[], signals: (entry: TaskListEntry) => InboxSignals, now: number): TaskListEntry[] {
  const statuses = new Map<string, TaskRightStatusKind>();
  for (const entry of entries) {
    const session = entry.session;
    if (session.status !== 'active') continue;
    const facts = signals(entry);
    const group = inboxGroup(session, facts, now);
    const pinnedChannel = !group && session.source === 'bot' && session.companionRole === 'channel' && !!session.pinnedAt;
    if (group === 'working') statuses.set(entry.key, 'running');
    else if (group === 'pending' || pinnedChannel) statuses.set(entry.key, facts.status as TaskRightStatusKind);
  }
  return sortPartnerWorkspaceTasks(entries.filter((entry: TaskListEntry): boolean => statuses.has(entry.key)),
    (entry: TaskListEntry): TaskRightStatusKind => statuses.get(entry.key) as TaskRightStatusKind);
}

export const PARTNER_TASK_PREVIEW = 3;

export class PartnerHomeRow {
  kind: string;
  owner: string;
  entry: TaskListEntry;
  constructor(kind: string, owner: string, entry: TaskListEntry = new TaskListEntry()) {
    this.kind = kind; this.owner = owner; this.entry = entry;
  }
}

export function partnerHomeRows(owners: string[], tasks: Map<string, TaskListEntry[]>, collapsed: string[],
  full: string[], topicOwners: string[]): PartnerHomeRow[] {
  const rows: PartnerHomeRow[] = [];
  for (const owner of owners) {
    rows.push(new PartnerHomeRow('partner', owner));
    if (collapsed.includes(owner)) continue;
    const entries = tasks.get(owner) ?? [];
    for (const entry of full.includes(owner) ? entries : entries.slice(0, PARTNER_TASK_PREVIEW)) {
      rows.push(new PartnerHomeRow('task', owner, entry));
    }
    if (entries.length > PARTNER_TASK_PREVIEW) rows.push(new PartnerHomeRow('more', owner));
    if (topicOwners.includes(owner)) rows.push(new PartnerHomeRow('topics', owner));
  }
  return rows;
}

export class InboxRow {
  kind: string;
  section: InboxSection;
  entry: TaskListEntry;
  constructor(kind: string, section: InboxSection, entry: TaskListEntry = new TaskListEntry()) {
    this.kind = kind; this.section = section; this.entry = entry;
  }
}

export function inboxRows(sections: InboxSection[], closed: string[], completing: string[], loaded: boolean): InboxRow[] {
  const rows: InboxRow[] = [];
  for (const source of sections) {
    const section = new InboxSection(source.id);
    section.rows = source.id === 'pending'
      ? source.rows.filter((entry: TaskListEntry): boolean => !completing.includes(entry.key)) : source.rows;
    rows.push(new InboxRow('header', section));
    if (closed.includes(section.id)) continue;
    if (section.id === 'pending' && !section.rows.length && loaded) rows.push(new InboxRow('empty', section));
    for (const entry of section.rows) rows.push(new InboxRow('task', section, entry));
  }
  return rows;
}

export function pinKey(entry: TaskListEntry): string {
  return entry.key + '\u0000' + entry.session.pinnedAt;
}

export function orderedPins(entries: TaskListEntry[], order: string[], sort: string): TaskListEntry[] {
  const rank = new Map<string, number>();
  order.forEach((key: string, i: number): void => { rank.set(key, i); });
  return entries.slice().sort((a: TaskListEntry, b: TaskListEntry): number => {
    const activity = sort === 'activity' ? (Date.parse(taskActivityAt(b.session)) || 0) - (Date.parse(taskActivityAt(a.session)) || 0) : 0;
    return activity || (rank.get(pinKey(a)) ?? -1) - (rank.get(pinKey(b)) ?? -1)
      || (Date.parse(b.session.pinnedAt) || 0) - (Date.parse(a.session.pinnedAt) || 0);
  });
}

export function movePin(entries: TaskListEntry[], order: string[], from: number, to: number): string[] {
  if (from === to || from < 0 || to < 0 || from >= entries.length || to >= entries.length) return order;
  const ids = new Set<string>(entries.map((e: TaskListEntry) => e.key));
  const visible = entries.map(pinKey);
  const current = new Set<string>(visible);
  const kept = order.filter((k: string) => !ids.has(k.split('\u0000')[0]) || current.has(k));
  const previous = new Set<string>(kept);
  const slots = visible.filter((k: string) => !previous.has(k)).concat(kept);
  visible.splice(to, 0, visible.splice(from, 1)[0]);
  let i = 0;
  return slots.map((k: string) => current.has(k) ? visible[i++] : k);
}

export function homeCreatorDevice(entry: TaskListEntry): string {
  const s = entry.session;
  return s.taskTeammateId || s.companionId ? entry.deviceId : s.createdBySession?.deviceId || entry.deviceId;
}
