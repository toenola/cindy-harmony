import { readNum, readObj, readStr, recordOrEmpty } from './TaskModels';

export type ProfileValues = Record<string, Object>;

export class ProfileOption {
  value: string = '';
  label: string = '';
}

export class ProfileField {
  id: string = '';
  label: string = '';
  kind: string = '';
  required: boolean = false;
  options: ProfileOption[] = [];
}

export class ProfileConfirmation {
  title: string = '';
  body: string = '';
  confirmLabel: string = '';
}

export class ProfileAction {
  id: string = '';
  label: string = '';
  disabled: boolean = false;
  tone: string = '';
  fields: ProfileField[] = [];
  confirmation?: ProfileConfirmation;
}

export class ProfileEntry {
  id: string = '';
  title: string = '';
  resourceId: string = '';
  subtitle: string = '';
  timestamp?: number;
}

export class ProfilePortrait {
  value: string = '';
  uri: string = '';
}

export class CompanionModelGroupCandidate {
  agentKind: string = '';
  providerId: string = '';
  model: string = '';
  agentDeviceId: string = '';
  effort: string = '';
  mergedId: string = '';
  mergedModel: string = '';
}

export class CompanionModelGroup {
  id: string = '';
  name: string = '';
  note: string = '';
  sources: number = 0;
  strategy: string = '';
  effort: string = '';
  mixedEffort: boolean = false;
  routeEffort: string = '';
  candidateEfforts: CompanionModelGroupCandidate[] = [];
  fallback?: CompanionModelGroupCandidate;
}

export class ProfilePanel {
  id: string = '';
  title: string = '';
  text: string = '';
  primitive: string = '';
  values: ProfileValues = {};
  action?: ProfileAction;
  dismissAction?: ProfileAction;
  entries: ProfileEntry[] = [];
  portraits: ProfilePortrait[] = [];
  modelGroups: CompanionModelGroup[] = [];
  invitationAvailable: boolean = false;
  acceptsModelSelection: boolean = false;
  followsDefault?: boolean;
  creationModelChain: string = '';
  count?: number;
  query?: string;
  placeholder?: string;
}

export class CompanionProfileData {
  ref: Record<string, Object> = {};
  display: Record<string, Object> = {};
  links: Object[] = [];
  revision: string = '';
  panels: ProfilePanel[] = [];
}

export class CompanionEditorSection {
  key: string = '';
  title: string = '';
  panels: ProfilePanel[] = [];
}

export const COMPANION_PROFILE_PRIMITIVES: string[] = ['status', 'session-link', 'markdown', 'form', 'action', 'list', 'search'];

function bounded(value: Object | undefined, max: number = 20000): boolean {
  return typeof value === 'string' && value.length <= max;
}

function isRecord(value: Object | undefined): boolean {
  return value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value);
}

function array(value: Object | undefined, max: number): Object[] {
  return Array.isArray(value) ? (value as Object[]).slice(0, max) : [];
}

export function companionRemoteText(value: Object | undefined, locale: string): string | undefined {
  if (bounded(value)) return value as string;
  const row = recordOrEmpty(value);
  if (!bounded(row['fallback'])) return undefined;
  const raw = row['translations'];
  const translations = recordOrEmpty(raw);
  if (raw !== undefined && (!isRecord(raw) || Object.values(translations).some((item: Object): boolean => !bounded(item)))) return undefined;
  const modern = locale === 'zh-Hant-x-lzh' ? 'zh-TW' : locale === 'zh-Hans-x-lzh' ? 'zh-CN' : '';
  return readStr(translations, locale) || (modern ? readStr(translations, modern) : '')
    || readStr(translations, locale.split('-')[0]) || readStr(row, 'fallback');
}

function parseAction(value: Object, locale: string): ProfileAction | undefined {
  const row = recordOrEmpty(value), action = new ProfileAction();
  const id = readStr(row, 'id'), label = companionRemoteText(row['label'], locale);
  if (!id || id.length > 160 || label === undefined) return undefined;
  action.id = id;
  action.label = label;
  action.disabled = row['disabled'] === true;
  action.tone = row['tone'] === 'destructive' ? 'destructive' : 'neutral';
  const fields = row['fields'];
  if (fields !== undefined) {
    if (!Array.isArray(fields) || fields.length > 20) return undefined;
    for (const item of fields as Object[]) {
      const data = recordOrEmpty(item), field = new ProfileField();
      const text = companionRemoteText(data['label'], locale);
      field.kind = readStr(data, 'kind');
      if (!bounded(data['id'], 160) || text === undefined || !['text', 'multiline', 'toggle', 'select'].includes(field.kind)) return undefined;
      field.id = readStr(data, 'id'); field.label = text; field.required = data['required'] === true;
      if (field.kind === 'select') {
        const options = data['options'];
        if (!Array.isArray(options) || options.length > 2000) return undefined;
        for (const raw of options as Object[]) {
          const choice = recordOrEmpty(raw), label = companionRemoteText(choice['label'], locale);
          if (!bounded(choice['value'], 160) || label === undefined) return undefined;
          const option = new ProfileOption(); option.value = readStr(choice, 'value'); option.label = label;
          field.options.push(option);
        }
      }
      action.fields.push(field);
    }
  }
  if (row['confirmation'] !== undefined) {
    const raw = readObj(row, 'confirmation'), confirmation = new ProfileConfirmation();
    const title = companionRemoteText(raw['title'], locale), body = companionRemoteText(raw['body'], locale);
    const label = companionRemoteText(raw['confirmLabel'], locale);
    if (title === undefined || (raw['body'] !== undefined && body === undefined)
      || (raw['confirmLabel'] !== undefined && label === undefined)) return undefined;
    confirmation.title = title; confirmation.body = body ?? ''; confirmation.confirmLabel = label ?? '';
    action.confirmation = confirmation;
  }
  return action;
}

function groupEffort(value: Object | undefined): string {
  if (!bounded(value, 32)) return '';
  const effort = (value as string).trim();
  if (effort === 'minimal') return 'low';
  if (effort === 'ultra') return 'max';
  return ['low', 'medium', 'high', 'xhigh', 'max'].includes(effort) ? effort : '';
}

export function parseCompanionModelGroups(value: Object | undefined): CompanionModelGroup[] {
  const groups: CompanionModelGroup[] = [];
  const strategies = ['expiring', 'order', 'rotate', 'cheapest', 'drain', 'headroom', 'weighted'];
  for (const item of array(recordOrEmpty(value)['routes'], 32)) {
    const route = recordOrEmpty(item), group = new CompanionModelGroup();
    group.id = readStr(route, 'id'); group.name = readStr(route, 'name');
    if (!group.id || group.id.length > 64 || group.name.length > 40 || !group.name.trim()) continue;
    group.name = group.name.trim();
    group.note = readStr(route, 'note').replace(/\r\n?/g, '\n')
      .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '').trim().slice(0, 300).trim();
    group.strategy = strategies.find((name: string): boolean => name === route['pick'])
      ?? strategies.find((name: string): boolean => name === route['strategy']) ?? '';
    group.routeEffort = groupEffort(route['effort']);
    const effective: string[] = [];
    let first = true;
    for (const raw of array(route['candidates'], 16)) {
      const item = recordOrEmpty(raw);
      if (!isRecord(raw) || item['off'] === true) continue;
      const candidate = new CompanionModelGroupCandidate();
      candidate.agentKind = readStr(item, 'agentKind'); candidate.providerId = readStr(item, 'providerId');
      candidate.model = readStr(item, 'model'); candidate.effort = groupEffort(item['effort']);
      if (bounded(item['agentDeviceId'], 256)) candidate.agentDeviceId = readStr(item, 'agentDeviceId');
      const merged = readObj(item, 'merged');
      if (bounded(merged['id'], 64) && bounded(merged['model'], 256) && merged['id'] && merged['model']) {
        candidate.mergedId = readStr(merged, 'id'); candidate.mergedModel = readStr(merged, 'model');
      }
      group.sources++;
      effective.push(candidate.effort || group.routeEffort);
      const valid = candidate.model.length > 0 && candidate.model.length <= 256
        && candidate.providerId.length > 0 && candidate.providerId.length <= 256;
      if (['cc', 'codex', 'pi'].includes(candidate.agentKind) && first) {
        if (valid) group.fallback = candidate;
        first = false;
      }
      if (valid && candidate.effort && ['cc', 'codex', 'pi', 'acp'].includes(candidate.agentKind)) group.candidateEfforts.push(candidate);
    }
    group.effort = effective.length === 0 ? group.routeEffort
      : effective.every((effort: string): boolean => effort === effective[0]) ? effective[0] : '';
    group.mixedEffort = !group.effort && (group.sources > 0 || !group.routeEffort);
    groups.push(group);
  }
  return groups;
}

export function parseCompanionProfileData(value: Object | undefined, ref: Record<string, Object>, locale: string): CompanionProfileData {
  const raw = recordOrEmpty(value), result = new CompanionProfileData();
  result.ref = readObj(raw, 'ref'); result.display = readObj(raw, 'display'); result.revision = readStr(raw, 'revision');
  if (!result.revision || result.revision.length > 1024 || !companionRemoteText(result.display['title'], locale)
    || ['collectionId', 'kind', 'id'].some((key: string): boolean => !readStr(result.ref, key) || result.ref[key] !== ref[key])) {
    throw new Error('Invalid companion resource');
  }
  result.links = array(raw['links'], 256);
  const actions = new Map<string, ProfileAction>();
  for (const item of array(raw['actions'], 512)) {
    const action = parseAction(item, locale);
    if (action !== undefined) actions.set(action.id, action);
  }
  for (const item of array(raw['blocks'], 512)) {
    const block = recordOrEmpty(item), panel = new ProfilePanel();
    if (!bounded(block['id'], 160) || !bounded(block['fallbackMarkdown'], 64000)) continue;
    panel.id = readStr(block, 'id'); panel.text = readStr(block, 'fallbackMarkdown');
    panel.title = companionRemoteText(block['title'], locale) ?? '';
    if (bounded(block['primitive'], 64)) panel.primitive = readStr(block, 'primitive');
    const data = readObj(block, 'data'), values = readObj(data, 'values');
    if ((panel.primitive === 'form' || panel.primitive === 'action') && bounded(data['actionId'], 160)) {
      panel.action = actions.get(readStr(data, 'actionId'));
      for (const field of panel.action?.fields ?? []) {
        const value = values[field.id];
        if (value === undefined && panel.primitive === 'action') continue;
        if (field.kind === 'toggle' ? typeof value !== 'boolean' : !bounded(value, 65536)) {
          panel.action = undefined; break;
        }
        panel.values[field.id] = value;
      }
    }
    for (const item of array(data['entries'], 2000)) {
      const raw = recordOrEmpty(item), entry = new ProfileEntry(), title = companionRemoteText(raw['title'], locale);
      if (!bounded(raw['id'], 160) || !bounded(raw['resourceId'], 256) || title === undefined) continue;
      entry.id = readStr(raw, 'id'); entry.resourceId = readStr(raw, 'resourceId'); entry.title = title;
      entry.subtitle = companionRemoteText(raw['subtitle'], locale) ?? '';
      const time = readNum(raw, 'timestamp', NaN);
      if (Number.isFinite(time)) entry.timestamp = time;
      panel.entries.push(entry);
    }
    for (const item of array(data['portraits'], 16)) {
      const raw = recordOrEmpty(item), portrait = new ProfilePortrait();
      if (!bounded(raw['value'], 160) || !bounded(raw['uri'], 200000)) continue;
      portrait.uri = readStr(raw, 'uri');
      if (!/^data:image\/png;base64,[A-Za-z0-9+/]+=*$/.test(portrait.uri)) continue;
      portrait.value = readStr(raw, 'value'); panel.portraits.push(portrait);
    }
    if (panel.id === 'follow-up') {
      panel.invitationAvailable = data['invitationAvailable'] === true;
      panel.dismissAction = actions.get(readStr(readObj(data, 'operationActions'), 'dismiss'));
    }
    panel.acceptsModelSelection = panel.id === 'models' && panel.action !== undefined && data['acceptsModelSelection'] === true;
    if (panel.id === 'create' && bounded(data['creationModelChain'], 4000)) panel.creationModelChain = readStr(data, 'creationModelChain');
    if (panel.id === 'models' || panel.id === 'create') panel.modelGroups = parseCompanionModelGroups(data['modelGroups']);
    if (typeof data['followsDefault'] === 'boolean') panel.followsDefault = data['followsDefault'] as boolean;
    const count = readNum(data, 'count', NaN);
    if (Number.isSafeInteger(count) && count >= 0) panel.count = count;
    if (panel.primitive === 'search') {
      if (bounded(data['query'], 1000)) panel.query = readStr(data, 'query');
      panel.placeholder = companionRemoteText(data['placeholder'], locale);
    }
    result.panels.push(panel);
  }
  return result;
}

export function companionProfileClient(locale: string): Record<string, Object> {
  const client: Record<string, Object> = {};
  client['protocolVersion'] = 1; client['primitives'] = COMPANION_PROFILE_PRIMITIVES.slice(); client['locale'] = locale;
  return client;
}

export async function loadCompanionProfile(invoke: (device: string, channel: string, request: Record<string, Object>) => Promise<Object | undefined>,
  device: string, ref: Record<string, Object>, locale: string, query?: string): Promise<CompanionProfileData> {
  const request: Record<string, Object> = {};
  request['client'] = companionProfileClient(locale); request['ref'] = ref;
  const trimmed = query?.trim() ?? '';
  if (trimmed) request['query'] = trimmed;
  return parseCompanionProfileData(await invoke(device, 'maker:remote-resources:get', request), ref, locale);
}

export function companionEditorSections(panels: ProfilePanel[]): CompanionEditorSection[] {
  const sections: CompanionEditorSection[] = [];
  for (const panel of panels) {
    const last = sections[sections.length - 1];
    if (!panel.title || panel.action !== undefined) {
      if (last !== undefined && !last.title) { last.panels.push(panel); continue; }
    }
    const section = new CompanionEditorSection();
    section.key = panel.id; section.title = panel.action === undefined ? panel.title : '';
    section.panels.push(panel); sections.push(section);
  }
  return sections;
}

export function profileFormDirty(panel: ProfilePanel | undefined, values: ProfileValues): boolean {
  if (panel === undefined) return false;
  return panel.action?.fields.some((field: ProfileField): boolean =>
    (values[field.id] ?? '') !== (panel.values[field.id] ?? '')) === true;
}
