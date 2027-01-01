import { ChatRoom } from './ChatModels';
import { ChatConversationSummary, ChatSummaryFailure } from './ChatConversationSummary';
import { parseResourceItem } from '../resources/ResourceModels';
import { TeammateRosterEntry } from '../tasks/TeammateRoster';
import { readStr, readNum, recordOrEmpty } from '../tasks/TaskModels';

export class HomeGroupRow {
  id: string = '';
  deviceId: string = '';
  title: string = '';
  subtitle: string = '';
  preview?: string;
  previewUnavailable: boolean = false;
  picture: string = '';
  timestamp: number = 0;
  unread: number = 0;
  mentioned: boolean = false;
  working: boolean = false;
  assistantSessions: string[] = [];
  members: TeammateRosterEntry[] = [];
  key(): string { return JSON.stringify(['group', this.deviceId, this.id]); }
}

function groupPicture(value: string): string {
  return /^https:\/\/[^/@\s]+\/[^\s]*$/i.test(value) ? value : '';
}

export function hostedGroupRow(device: string, raw: Object, locale: string): HomeGroupRow | undefined {
  const item = parseResourceItem(raw, 'bot-groups', locale);
  if (!item || item.ref.kind !== 'bot-group') return undefined;
  const display = recordOrEmpty(recordOrEmpty(raw)['display']);
  const avatar = recordOrEmpty(display['avatar']);
  const row = new HomeGroupRow();
  row.deviceId = device;
  row.id = item.ref.id;
  row.title = item.title;
  row.subtitle = item.subtitle;
  row.preview = item.preview.replace(/\s+/g, ' ').trim();
  row.picture = readStr(avatar, 'kind') === 'image' ? groupPicture(readStr(avatar, 'value')) : '';
  row.timestamp = readNum(display, 'timestamp', item.lastReplyAt);
  row.unread = item.lastReplyAt > item.lastReadAt ? 1 : 0;
  row.working = readStr(recordOrEmpty(display['teammateActivity']), 'phase') === 'running';
  for (const link of item.links) {
    if (link.rel === 'assistant-session' && link.kind === 'session') row.assistantSessions.push(link.sessionId);
    if (link.rel !== 'member' || link.ref?.collectionId !== 'teammates') continue;
    const member = new TeammateRosterEntry();
    member.id = link.ref.id;
    member.deviceId = device;
    member.name = link.label;
    member.avatarFallback = Array.from(link.label)[0] ?? '';
    row.members.push(member);
  }
  return row;
}

export function homeGroups(hosted: HomeGroupRow[], rooms: ChatRoom[], summaries: ChatConversationSummary[],
  query: string, summaryFailures?: Map<string, ChatSummaryFailure>): HomeGroupRow[] {
  const serverIds = new Set(rooms.map((room: ChatRoom): string => room.id));
  const rows = hosted.filter((row: HomeGroupRow): boolean => !serverIds.has(row.id));
  for (const room of rooms) {
    if (room.kind !== 'group' || room.archived || room.dissolved_at) continue;
    const summary = summaries.find((item: ChatConversationSummary): boolean => item.roomId === room.id);
    const row = new HomeGroupRow();
    row.id = room.id;
    row.title = room.name;
    row.preview = summary?.text.replace(/\s+/g, ' ').trim();
    row.previewUnavailable = !summary && summaryFailures?.has(room.id) === true;
    row.picture = groupPicture(room.avatar ?? '');
    row.timestamp = summary?.timestamp ?? (Date.parse(room.created_at) || 0);
    row.unread = summary?.unread ?? 0;
    row.mentioned = summary?.mentioned ?? false;
    row.members = summary?.members ?? [];
    rows.push(row);
  }
  return mergeHomeGroups(rows, [], query);
}

export function mergeHomeGroups(hosted: HomeGroupRow[], cloud: HomeGroupRow[], query: string): HomeGroupRow[] {
  const cloudIds = new Set(cloud.map((row: HomeGroupRow): string => row.id));
  const seen = new Set(cloudIds);
  const rows = hosted.filter((row: HomeGroupRow): boolean => {
    if (seen.has(row.id)) return false;
    seen.add(row.id);
    return true;
  }).concat(cloud);
  const needle = homeSearchNeedle(query);
  return rows.filter((row: HomeGroupRow): boolean => matchesHomeGroup(row, needle));
}

export function homeSearchNeedle(text: string, locale: string = 'en'): string {
  return text.normalize('NFKC').trim().toLocaleLowerCase(locale);
}

export function matchesHomeGroup(row: HomeGroupRow, needle: string, locale: string = 'en'): boolean {
  return !needle || homeSearchNeedle(
    [row.title, row.subtitle, ...row.members.map((member: TeammateRosterEntry): string => member.name)].join('\n'), locale).includes(needle);
}

export class HomeCompanionOrder {
  readonly key: string;
  readonly pin: number;
  readonly timestamp: number;
  readonly group: boolean;

  constructor(key: string, pin: number, timestamp: number, group: boolean = false) {
    this.key = key;
    this.pin = pin;
    this.timestamp = timestamp;
    this.group = group;
  }
}

export function orderHomeCompanions(rows: HomeCompanionOrder[]): string[] {
  return rows.sort((a: HomeCompanionOrder, b: HomeCompanionOrder): number =>
    Number(a.group) - Number(b.group) || b.pin - a.pin || b.timestamp - a.timestamp || a.key.localeCompare(b.key)).map((row: HomeCompanionOrder): string => row.key);
}

export class GroupAvatarSlot {
  readonly index: number;
  readonly size: number;
  readonly x: number;
  readonly y: number;
  readonly ring: number;

  constructor(index: number, size: number, x: number, y: number, ring: number) {
    this.index = index;
    this.size = size;
    this.x = x;
    this.y = y;
    this.ring = ring;
  }
}

export function groupAvatarSlots(count: number, box: number, duo: number): GroupAvatarSlot[] {
  if (count === 0) return [];
  if (count === 1) return [new GroupAvatarSlot(0, box, 0, 0, 0)];
  const ring = 2;
  if (count === 2) {
    const front = box - duo - 2 * ring;
    return [new GroupAvatarSlot(1, duo, 0, 0, 0), new GroupAvatarSlot(0, duo, front, front, ring)];
  }
  const visible = Math.min(count, 5);
  const diameter = box * (visible === 3 ? 0.6 : visible === 4 ? 0.55 : 0.5);
  const orbit = (box - diameter) / 2;
  const slots: GroupAvatarSlot[] = [];
  for (let i = 0; i < visible; i++) {
    const angle = -3 * Math.PI / 4 + i * 2 * Math.PI / visible;
    slots.push(new GroupAvatarSlot(visible - 1 - i, diameter - 2 * ring,
      orbit * (1 + Math.cos(angle)), orbit * (1 + Math.sin(angle)), ring));
  }
  return slots;
}
