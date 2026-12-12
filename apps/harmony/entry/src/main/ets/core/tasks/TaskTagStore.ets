import { TaskTag, normalizeTaskTags, reconcileTaskTags, TASK_TAG_COLORS } from './homeActions';
import { AppServices } from '../AppServices';
import { readStr, recordOrEmpty, RemoteSession } from './TaskModels';

export class TagCatalog {
  tags: TaskTag[] = [];
  colors: string[] = TASK_TAG_COLORS.slice(0, 7);
}
const catalogs = new Map<string, TagCatalog>();
let owner = '';

export function tagCatalog(device: string): TagCatalog {
  const scope = AppServices.instance.moduleScope;
  if (scope !== owner) { catalogs.clear(); owner = scope; }
  return catalogs.get(device) ?? new TagCatalog();
}

export function acceptTags(device: string, value: Object | undefined): TagCatalog {
  const raw = recordOrEmpty(value), current = tagCatalog(device);
  if (!Array.isArray(raw['tags'])) return current;
  const next = new TagCatalog();
  next.tags = normalizeTaskTags(raw['tags'], (raw['tags'] as Object[]).length);
  next.colors = Array.isArray(raw['supportedColors']) ? raw['supportedColors'] as string[] : current.colors;
  catalogs.set(device, next);
  const tasks = AppServices.instance.tasks;
  const selected = new Map<string, TaskTag[]>();
  if (Array.isArray(raw['sessions'])) {
    for (const item of raw['sessions'] as Object[]) {
      const row = recordOrEmpty(item);
      selected.set(readStr(row, 'sessionId'), normalizeTaskTags(row['tags']));
    }
  }
  for (const session of tasks.getSessions(device)) {
    const tags = selected.get(session.id) ?? reconcileTaskTags(session.tags, next.tags);
    if (JSON.stringify(tags) === JSON.stringify(session.tags)) continue;
    const patch: Record<string, Object> = { 'tags': tags };
    tasks.applyHomePatch(device, session.id, patch);
  }
  return next;
}

export async function runTags(device: string, request: Record<string, Object>, current: () => boolean): Promise<Record<string, Object>> {
  const raw = await AppServices.instance.invokeOwnedModule(device, 'local-db:task-tags:execute', [request], undefined, current);
  if (current()) acceptTags(device, raw);
  return recordOrEmpty(raw);
}

export function tagColor(color: string): string {
  const index = TASK_TAG_COLORS.indexOf(color);
  return index < 0 ? '#ffffff' : ['#ed615f', '#eea34e', '#e5c744', '#70b568', '#609bd4', '#ab7bc6',
    '#969696', '#df83b0', '#de8970', '#53a89d', '#7c83cf', '#ffffff'][index];
}
