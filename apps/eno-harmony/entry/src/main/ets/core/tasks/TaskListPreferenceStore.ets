/** 任务列表的隐藏 last-view override；默认值不落盘。 */
import { common } from '@kit.AbilityKit';
import { SecureStore } from '../storage/SecureStore';

const KEY = 'task.list.view.v1';
const MAX_KEYS = 200;

export class TaskListPreferences {
  selectionOwner: string = '';
  selectedDeviceId: string = '';
  selectedDeviceName: string = '';
  activeListTab: string = 'projects';
  sortMode: string = 'recency';
  /** 所有电脑范围下的本机项目顺序；单台电脑范围优先使用被控端正本。 */
  projectOrder: string = 'activity';
  manualProjectOrder: string[] = [];
  searchQuery: string = '';
  openProjectKeys: string[] = [];
  fullyExpandedProjectKeys: string[] = [];
  pinnedCollapsed: boolean = true;
  hidePartnerTasks: boolean = false;
  inboxMode: boolean = false;
  filterOwner: string = '';
  taskFilters: string[] = [];
  inboxFilters: string[] = [];
  pinnedView: string = 'list';
  pinnedSort: string = 'manual';
  lastViewed: Map<string, string[]> = new Map();
  lastGroupViewed: Map<string, string[]> = new Map();
  pinnedOrders: Record<string, string[]> = {};
}

function safeString(record: Record<string, Object>, key: string, max: number): string {
  const value = record[key];
  return typeof value === 'string' ? value.slice(0, max) : '';
}

function safeKeys(value: Object | undefined): string[] {
  if (!Array.isArray(value)) return [];
  const seen = new Set<string>();
  const out: string[] = [];
  const list = value as Object[];
  for (let i = 0; i < list.length && out.length < MAX_KEYS; i++) {
    if (typeof list[i] !== 'string') continue;
    const key = (list[i] as string).slice(0, 512);
    if (key.length === 0 || seen.has(key)) continue;
    seen.add(key);
    out.push(key);
  }
  return out;
}

function readLastViews(value: Object | undefined, result: Map<string, string[]>): void {
  const viewed = value as Record<string, Object>;
  if (viewed && typeof viewed === 'object') {
    for (const owner of Object.keys(viewed)) {
      const target = viewed[owner];
      if (Array.isArray(target) && target.length === 2 && typeof target[0] === 'string' && typeof target[1] === 'string') {
        result.set(owner, target as string[]);
      }
    }
  }
}

export function parseTaskListPreferences(raw: string): TaskListPreferences {
  const out = new TaskListPreferences();
  if (raw.length === 0) return out;
  try {
    const parsed = JSON.parse(raw) as Object;
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) return out;
    const record = parsed as Record<string, Object>;
    out.selectionOwner = safeString(record, 'selectionOwner', 2048);
    out.selectedDeviceId = safeString(record, 'selectedDeviceId', 512);
    out.selectedDeviceName = safeString(record, 'selectedDeviceName', 256);
    const tab = safeString(record, 'activeListTab', 20);
    if (tab === 'projects' || tab === 'dialogues' || tab === 'automations') out.activeListTab = tab;
    const sortMode = safeString(record, 'sortMode', 20);
    if (sortMode === 'default' || sortMode === 'recency' || sortMode === 'alphabetic') {
      out.sortMode = sortMode;
    }
    if (safeString(record, 'projectOrder', 20) === 'custom') out.projectOrder = 'custom';
    out.manualProjectOrder = safeKeys(record['manualProjectOrder']);
    // 自动化对话现在统一归入沟通；旧页签和更早的筛选值都迁移到对话列表。
    if (safeString(record, 'statusFilter', 20) === 'automation') out.activeListTab = 'dialogues';
    out.searchQuery = safeString(record, 'searchQuery', 256);
    out.openProjectKeys = safeKeys(record['openProjectKeys']);
    out.fullyExpandedProjectKeys = safeKeys(record['fullyExpandedProjectKeys']);
    if (typeof record['pinnedCollapsed'] === 'boolean') out.pinnedCollapsed = record['pinnedCollapsed'] as boolean;
    out.hidePartnerTasks = record['hidePartnerTasks'] === true;
    out.filterOwner = safeString(record, 'filterOwner', 256);
    out.taskFilters = safeKeys(record['taskFilters']);
    if (out.hidePartnerTasks && !out.taskFilters.includes('partner:none')) out.taskFilters.push('partner:none');
    out.inboxFilters = safeKeys(record['inboxFilters']);
    out.inboxMode = record['inboxMode'] === true;
    const view = record['pinnedView'];
    if (view === 'text' || view === 'card') out.pinnedView = view as string;
    if (record['pinnedSort'] === 'activity') out.pinnedSort = 'activity';
    readLastViews(record['lastViewed'], out.lastViewed);
    readLastViews(record['lastGroupViewed'], out.lastGroupViewed);
    const orders = record['pinnedOrders'] as Record<string, Object>;
    if (orders && typeof orders === 'object' && !Array.isArray(orders)) for (const owner of Object.keys(orders)) out.pinnedOrders[owner] = safeKeys(orders[owner]);
  } catch (e) {
    return new TaskListPreferences();
  }
  return out;
}

function lastViewsRecord(views: Map<string, string[]>): Record<string, string[]> {
  const record: Record<string, string[]> = {};
  views.forEach((target: string[], owner: string) => { record[owner] = target; });
  return record;
}

export function serializeTaskListPreferences(value: TaskListPreferences): string {
  const out: Record<string, Object> = {};
  if (value.selectionOwner) out['selectionOwner'] = value.selectionOwner;
  if (value.selectedDeviceId.length > 0) out['selectedDeviceId'] = value.selectedDeviceId;
  if (value.selectedDeviceName.length > 0) out['selectedDeviceName'] = value.selectedDeviceName;
  if (value.activeListTab !== 'projects') out['activeListTab'] = value.activeListTab;
  if (value.sortMode !== 'recency') out['sortMode'] = value.sortMode;
  if (value.projectOrder === 'custom') out['projectOrder'] = 'custom';
  if (value.manualProjectOrder.length > 0) out['manualProjectOrder'] = value.manualProjectOrder;
  if (value.searchQuery.length > 0) out['searchQuery'] = value.searchQuery;
  if (value.openProjectKeys.length > 0) out['openProjectKeys'] = value.openProjectKeys;
  if (value.fullyExpandedProjectKeys.length > 0) out['fullyExpandedProjectKeys'] = value.fullyExpandedProjectKeys;
  if (!value.pinnedCollapsed) out['pinnedCollapsed'] = false;
  if (value.hidePartnerTasks) out['hidePartnerTasks'] = true;
  if (value.filterOwner) out['filterOwner'] = value.filterOwner;
  if (value.taskFilters.length) out['taskFilters'] = value.taskFilters;
  if (value.inboxFilters.length) out['inboxFilters'] = value.inboxFilters;
  if (value.inboxMode) out['inboxMode'] = true;
  if (value.pinnedView !== 'list') out['pinnedView'] = value.pinnedView;
  if (value.pinnedSort !== 'manual') out['pinnedSort'] = value.pinnedSort;
  if (value.lastViewed.size) out['lastViewed'] = lastViewsRecord(value.lastViewed);
  if (value.lastGroupViewed.size) out['lastGroupViewed'] = lastViewsRecord(value.lastGroupViewed);
  if (Object.keys(value.pinnedOrders).length) out['pinnedOrders'] = value.pinnedOrders;
  return JSON.stringify(out);
}

export class TaskListPreferenceStore {
  private store: SecureStore = new SecureStore();
  private current: TaskListPreferences = new TaskListPreferences();
  private timer: number = -1;

  async init(context: common.Context): Promise<void> {
    await this.store.init(context);
    this.current = parseTaskListPreferences(await this.store.get(KEY, ''));
  }

  read(): TaskListPreferences {
    return this.current;
  }

  rememberView(owner: string, device: string, session: string): void {
    if (!owner) return;
    const previous = this.current.lastViewed.get(owner);
    const switchedFromGroup = session.length > 0 && this.current.lastGroupViewed.delete(owner);
    if (!switchedFromGroup && previous && previous[0] === device && previous[1] === session) return;
    if (session) this.current.lastViewed.set(owner, [device, session]);
    else this.current.lastViewed.delete(owner);
    this.save(this.current);
  }

  rememberGroupView(owner: string, device: string, group: string): void {
    if (!owner) return;
    const previous = this.current.lastGroupViewed.get(owner);
    if (group) {
      if (previous?.[0] === device && previous[1] === group) return;
      this.current.lastGroupViewed.set(owner, [device, group]);
    } else if (!this.current.lastGroupViewed.delete(owner)) return;
    this.save(this.current);
  }

  save(value: TaskListPreferences): void {
    this.current = value;
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = setTimeout(() => {
      this.timer = -1;
      const serialized = serializeTaskListPreferences(this.current);
      if (serialized === '{}') void this.store.remove(KEY);
      else void this.store.set(KEY, serialized);
    }, 350);
  }

  async flush(): Promise<void> {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
    const serialized = serializeTaskListPreferences(this.current);
    if (serialized === '{}') await this.store.remove(KEY);
    else await this.store.set(KEY, serialized);
  }
}

export function scopedHomeFilters(values: string[], stored: string, owner: string): string[] {
  if (owner && stored === owner) return values.slice();
  return values.filter((key: string): boolean => !key.startsWith('project:') &&
    (!key.startsWith('partner:') || key === 'partner:none') && !key.startsWith('plugin:id:'));
}
