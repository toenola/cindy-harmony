import { readStr, recordOrEmpty } from './TaskModels';

export class CompanionArtifactRow {
  id: string = '';
  title: string = '';
  childSessionId: string | null = null;
  files: string[] = [];
}

function boundedString(value: Object | undefined, max: number): boolean {
  return typeof value === 'string' && value.length <= max;
}

export function companionArtifactRows(value: Object | undefined, botId: string): CompanionArtifactRow[] {
  const data = recordOrEmpty(value);
  const delegations = data['delegations'];
  if (data['ok'] !== true || !Array.isArray(delegations)) return [];
  const rows: CompanionArtifactRow[] = [];
  for (const candidate of (delegations as Object[]).slice(0, 200)) {
    const raw = recordOrEmpty(candidate);
    const artifacts = raw['artifacts'];
    if (raw['requestingBotId'] !== botId || !boundedString(raw['id'], 160) || !Array.isArray(artifacts)) continue;
    const row = new CompanionArtifactRow();
    row.id = readStr(raw, 'id');
    row.title = boundedString(raw['title'], 2000) ? readStr(raw, 'title') : '';
    row.childSessionId = boundedString(raw['childSessionId'], 160) ? readStr(raw, 'childSessionId') : null;
    for (const artifact of (artifacts as Object[]).slice(0, 200)) {
      const file = recordOrEmpty(artifact);
      const path = file['path'];
      if (['added', 'modified', 'renamed'].includes(String(file['status'])) && typeof path === 'string'
        && path.length <= 1024 && !/^(?:[/\\]|[A-Za-z]:)/.test(path) && !path.split(/[/\\]/).includes('..')) {
        row.files.push(path);
      }
    }
    if (row.files.length > 0) rows.push(row);
  }
  return rows;
}
