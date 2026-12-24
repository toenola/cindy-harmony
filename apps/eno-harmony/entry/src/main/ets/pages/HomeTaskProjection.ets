import { RemoteSession, readNum, sessionProjectDirectory } from '../core/tasks/TaskModels';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';
import { TaskListEntry, taskActivityAt, taskIsAutomation, taskProjectKey, taskVisibleInTaskList } from './TaskListPresentation';

import { AutoRunTask, InboxAutomationFacts, autoRunHoldUntil } from '../core/scheduler/automationPortable';

const IM_SOURCES: string[] = ['feishu', 'slack', 'telegram', 'x', 'discord', 'discord-hook', 'wechat',
  'dingtalk', 'wecom', 'imessage'];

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

export function homeMatches(entry: TaskListEntry, filters: string[], now: number, partner: string, status: string, shared: boolean = false): boolean {
  if (!filters.length) return true;
  const s = entry.session;
  const bot = s.source === 'bot';
  if (filters.includes('hide:automation') && (taskIsAutomation(s) || (bot && s.companionRole === 'routine'))) return false;
  if (filters.includes('hide:im') && (s.imChannel.trim() || IM_SOURCES.includes(s.source) || (bot && s.companionRole === 'channel'))) return false;
  if (filters.includes('hide:created') && s.createdBySession && status !== 'waiting' && status !== 'error') return false;
  if (filters.includes('partner:none')) {
    if (!shared && (partner || s.taskTeammateId || s.companionId || s.createdBySession?.botId || s.groupSourced)) return false;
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
  if (s.status === 'archived') return 'archived';
  if (snoozeUntil(s) > now) return 'snoozed';
  if (signals.status === 'waiting' || signals.status === 'error') return 'pending';
  if (signals.status === 'running') return 'working';
  if (s.source === 'bot' && ['routine', 'channel', 'group'].includes(s.companionRole)) return '';
  if (s.source === 'scheduler' && /[\\/]owners[\\/][^\\/]+[\\/]bots[\\/][^\\/]+[\\/]workspace[\\/]*$/.test(sessionProjectDirectory(s))) return '';
  if (signals.policy === 'silent' || (signals.muted && signals.policy !== 'notify')) return '';
  if (signals.automation?.failed) return 'pending';
  if (inboxAutoRunWakeAt(s, signals) > now) return 'working';
  if (signals.status === 'done') return 'pending';
  const handled = Date.parse(s.inboxHandledAt ?? '');
  const shown = Date.parse(s.lastActivityAt || s.userSendAt);
  const processed = s.inboxHandledAt === undefined || (Number.isFinite(handled) && (!Number.isFinite(shown) || handled >= shown));
  if (signals.following) return processed ? 'working' : 'pending';
  return s.pinnedAt && processed ? '' : 'pending';
}

export function inboxActivity(s: RemoteSession): string {
  return s.status === 'archived' && s.archivedAt ? s.archivedAt : taskActivityAt(s);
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
