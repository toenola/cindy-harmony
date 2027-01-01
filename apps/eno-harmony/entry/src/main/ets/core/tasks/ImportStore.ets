import { AppConfig } from '../../AppConfig';
import { AppServices } from '../AppServices';
import { DlInvokeOptions } from '../device-link/DlClient';
import { unwrapInvokeResult } from './TaskStore';
import { recordOrEmpty } from './TaskModels';

export interface Candidate {
  key: string; source: string; title: string; group: string; groupName: string; dialogue: boolean;
  archived: boolean; sizeBytes: number; missingDir: boolean; directoryUnconfirmed?: boolean; unsupported: boolean;
}
export interface SessionItem {
  key: string; title: string; status: string; step: string; messagesWritten: number; mode: string;
  harness: string; harnessLabel: string; issue: string; sessionId: string;
}
export interface SessionJob { requestId: string; status: string; items: SessionItem[] }
export interface SessionScan { candidates: Candidate[]; hiddenTotal: number }
export interface ImportGroup { id: string; title: string; rows: Candidate[] }

export function groupCandidates(rows: Candidate[], search: string): ImportGroup[] {
  const groups = new Map<string, ImportGroup>();
  const needle = search.trim().toLocaleLowerCase();
  for (const row of rows) {
    if (needle && !row.title.toLocaleLowerCase().includes(needle) && !row.groupName.toLocaleLowerCase().includes(needle)) continue;
    if (!groups.has(row.group)) groups.set(row.group, { id: row.group, title: row.groupName, rows: [] });
    groups.get(row.group)!.rows.push(row);
  }
  return Array.from(groups.values()).sort((a: ImportGroup, b: ImportGroup) => Number(a.id === 'dialogue') - Number(b.id === 'dialogue'));
}

export function importConfirmation(rows: Candidate[]): boolean {
  return rows.length > 50 || rows.reduce((sum: number, row: Candidate) => sum + row.sizeBytes, 0) > 1073741824;
}

export class ImportStore {
  private device: string;
  private collection: string;
  private epoch: number = AppServices.instance.auth.sessionEpoch;
  constructor(device: string, buddy: boolean) {
    this.device = device;
    this.collection = buddy ? 'companion-import' : 'session-import';
  }
  current(): boolean { return this.epoch === AppServices.instance.auth.sessionEpoch; }
  async request(id: string, action: string = '', input?: Object): Promise<Object> {
    const app = AppServices.instance;
    if (!this.current()) throw new Error('OWNER_CHANGED');
    await app.openLink(this.device);
    if (!this.current()) throw new Error('OWNER_CHANGED');
    const opts = new DlInvokeOptions();
    opts.channel = 'maker:remote-resources:' + (action ? 'invoke' : 'get');
    const data: Record<string, Object> = {};
    const client: Record<string, Object> = {};
    client['protocolVersion'] = 1;
    client['locale'] = AppConfig.locale;
    client['primitives'] = this.collection === 'session-import' ? ['session-import','session-import-sources-v2'] :
      ['companion-import','companion-import-chunks-v1','companion-import-bots-v1','companion-import-grok-bot-v1'];
    data['client'] = client;
    if (id) {
      const ref: Record<string, Object> = {};
      ref['collectionId'] = this.collection;
      ref['kind'] = 'import';
      ref['id'] = id;
      data[action ? 'resourceRef' : 'ref'] = ref;
    }
    if (action) {
      data['collectionId'] = this.collection;
      data['actionId'] = action;
      data['input'] = input!;
    }
    opts.args = [data];
    const value = recordOrEmpty(unwrapInvokeResult(await app.client.invoke(this.device, opts)));
    if (!this.current()) throw new Error('OWNER_CHANGED');
    return value;
  }
  async session(id: string, action: string = '', input?: Object): Promise<Object | undefined> {
    const value = recordOrEmpty(await this.request(id, action, input));
    if (action) return value['result'];
    const blocks = value['blocks'] as Record<string, Object>[];
    return blocks?.find((b: Record<string, Object>) => b['primitive'] === 'session-import')?.['data'];
  }
}
