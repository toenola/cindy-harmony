import { publicationLimit } from '../messages/portable/taskPresentation';
import { AppConfig } from '../../AppConfig';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';

export class AudienceOption {
  group: string;
  id: string;
  name: string;

  constructor(group: string, id: string, name: string) {
    this.group = group;
    this.id = id;
    this.name = name || id;
  }

  key(): string { return this.group + ':' + this.id; }
}

export function audienceRows(value: Object | undefined, group: string): AudienceOption[] {
  const result: AudienceOption[] = [];
  if (!Array.isArray(value)) return result;
  for (const item of value as Object[]) {
    const row = recordOrEmpty(item);
    if (group === 'departmentIds') result.push(new AudienceOption(group, readStr(row, 'id'), readStr(row, 'name')));
    else if (row['active'] !== false) result.push(new AudienceOption(group, readStr(row, 'membershipId'),
      readStr(row, 'displayName') || readStr(row, 'email')));
  }
  return result;
}

export function initialAudience(audience: Record<string, Object>): AudienceOption[] {
  const initial = readObj(audience, 'initial');
  const members = audienceRows(audience['members'], 'membershipIds');
  const selected: AudienceOption[] = [];
  for (const group of ['departmentIds', 'membershipIds', 'emails', 'roles']) {
    const ids = initial[group];
    if (!Array.isArray(ids)) continue;
    for (const id of ids as string[]) {
      selected.push(group === 'membershipIds' ? members.find((row: AudienceOption) => row.id === id)
        ?? new AudienceOption(group, id, id) : new AudienceOption(group, id, id));
    }
  }
  return selected;
}

export function audienceScope(all: boolean, selected: AudienceOption[]): Record<string, Object> | null {
  const result: Record<string, Object> = { 'type': all ? 'all' : 'matchAny' };
  if (all) return result;
  if (!selected.length) return null;
  for (const group of ['departmentIds', 'membershipIds', 'emails', 'roles']) {
    const ids = selected.filter((row: AudienceOption) => row.group === group).map((row: AudienceOption) => row.id);
    if (ids.length) result[group] = ids;
  }
  return result;
}

export function publishAudience(all: boolean, selected: AudienceOption[], facts?: Object, audience?: Object): Record<string, Object> | null {
  const scope = audienceScope(all, selected);
  return scope && !publicationLimit(scope, facts, audience) ? scope : null;
}

export async function audienceDirectory(token: string, query: string): Promise<AudienceOption[]> {
  const path = query ? '/api/me/colleagues?q=' + encodeURIComponent(query) : '/api/me/skill-audience-departments';
  const headers: Record<string, string> = { 'Authorization': 'Bearer ' + token };
  const response = await new HarmonyHttp().requestJson(AppConfig.authApiBaseUrl + path, 'GET', headers, undefined, 12000, true);
  if (response.statusCode !== 200) throw new Error('AUDIENCE_UNAVAILABLE');
  const result = JSON.parse(response.body) as Record<string, Object>;
  return query ? audienceRows(result['members'], 'membershipIds') : audienceRows(result['departments'], 'departmentIds');
}
