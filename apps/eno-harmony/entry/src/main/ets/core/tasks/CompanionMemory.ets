import { CompanionProfileData, ProfilePanel, companionRemoteText, loadCompanionProfile } from './CompanionProfile';
import { readNum, readStr, recordOrEmpty } from './TaskModels';
import { invokeErrorCode } from '../device-link/InvokeError';
import { normalizedMemoryTitle, validateMemoryDraft } from '../messages/MakerMemoryEntry';

export type CompanionMemoryInvoke = (device: string, channel: string, request: Record<string, Object>,
  current: () => boolean) => Promise<Object | undefined>;

export class CompanionMemoryDetail {
  readonly data: CompanionProfileData;
  readonly title: string;
  readonly body: string;
  readonly kind: string;
  readonly timestamp: number;
  readonly form?: ProfilePanel;
  readonly remove?: ProfilePanel;

  constructor(data: CompanionProfileData, title: string, body: string,
    kind: string, timestamp: number, form?: ProfilePanel, remove?: ProfilePanel) {
    this.data = data;
    this.title = title;
    this.body = body;
    this.kind = kind;
    this.timestamp = timestamp;
    this.form = form;
    this.remove = remove;
  }
}

@Observed
export class CompanionMemoryState {
  view: string = 'list';
  query: string = '';
  list: CompanionProfileData | null = null;
  listFailed: boolean = false;
  detail: CompanionMemoryDetail | null = null;
  detailFailed: boolean = false;
  missing: boolean = false;
  changed: boolean = false;
  deleteFailed: boolean = false;
  title: string = '';
  body: string = '';
  saveState: string = 'idle';
  latest: CompanionMemoryDetail | null = null;
  busy: boolean = false;
  receipt: string = '';
}

export interface CompanionMemoryHandle {
  flush(): Promise<boolean>;
  back(): Promise<boolean>;
  readonly dirty: boolean;
  readonly busy: boolean;
}

function sameContent(left: CompanionMemoryDetail, title: string, body: string): boolean {
  return normalizedMemoryTitle(left.title) === normalizedMemoryTitle(title) && left.body.trim() === body.trim();
}

function missingError(error: Error): boolean {
  return invokeErrorCode(error) === 'NOT_FOUND' || /(^|\[|\s)NOT_FOUND(\]|\s|:|$)/.test(error.message);
}

export class CompanionMemoryController implements CompanionMemoryHandle {
  private generation: number = 0;
  private listSequence: number = 0;
  private detailSequence: number = 0;
  private searchTimer: number = -1;
  private listStale: boolean = false;
  private detailId: string = '';
  private acceptedTitle?: string;
  private acceptedBody: string = '';

  readonly state: CompanionMemoryState;
  private readonly invoke: CompanionMemoryInvoke;
  private readonly device: string;
  private readonly collection: string;
  private readonly kind: string;
  private readonly listId: string;
  private readonly locale: string;
  private readonly online: () => boolean;
  private readonly confirmDiscard: () => Promise<boolean>;
  private readonly statusChanged: () => void;

  constructor(state: CompanionMemoryState, invoke: CompanionMemoryInvoke,
    device: string, collection: string, kind: string,
    listId: string, locale: string, online: () => boolean,
    confirmDiscard: () => Promise<boolean>, statusChanged: () => void) {
    this.state = state;
    this.invoke = invoke;
    this.device = device;
    this.collection = collection;
    this.kind = kind;
    this.listId = listId;
    this.locale = locale;
    this.online = online;
    this.confirmDiscard = confirmDiscard;
    this.statusChanged = statusChanged;
  }

  get busy(): boolean { return this.state.busy; }

  get dirty(): boolean {
    const detail = this.state.detail;
    return this.state.view === 'edit' && detail !== null && !sameContent(detail, this.state.title, this.state.body);
  }

  dispose(): void {
    ++this.generation;
    this.cancelSearch();
  }

  onOnline(): void {
    if (this.online() && this.state.view === 'list') void this.loadList();
  }

  private cancelSearch(): void {
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  setQuery(query: string): void {
    this.state.query = query;
    this.cancelSearch();
    this.searchTimer = setTimeout((): void => {
      this.searchTimer = -1;
      void this.loadList();
    }, 300);
  }

  private read(id: string, current: () => boolean, query?: string): Promise<CompanionProfileData> {
    const ref: Record<string, Object> = {};
    ref['collectionId'] = this.collection;
    ref['kind'] = this.kind;
    ref['id'] = id;
    return loadCompanionProfile((device, channel, request) => this.invoke(device, channel, request, current),
      this.device, ref, this.locale, query);
  }

  async loadList(): Promise<void> {
    if (!this.online()) return;
    const generation = this.generation;
    const sequence = ++this.listSequence;
    const current = (): boolean => generation === this.generation && sequence === this.listSequence;
    this.state.listFailed = false;
    try {
      const data = await this.read(this.listId, current, this.state.query);
      if (current()) {
        this.listStale = false;
        this.state.list = data;
      }
    } catch (_error) {
      if (current()) this.state.listFailed = true;
    }
  }

  private async readDetail(id: string, current: () => boolean): Promise<CompanionMemoryDetail> {
    const data = await this.read(id, current);
    const block = data.panels.find((panel: ProfilePanel): boolean => panel.id === 'entry');
    const remove = data.panels.find((panel: ProfilePanel): boolean => panel.id === 'remove' && panel.action !== undefined);
    const title = typeof block?.values['title'] === 'string' ? readStr(block?.values, 'title')
      : companionRemoteText(data.display['title'], this.locale) ?? '';
    const body = typeof block?.values['body'] === 'string' ? readStr(block?.values, 'body') : block?.text ?? '';
    return new CompanionMemoryDetail(data, title, body, companionRemoteText(data.display['subtitle'], this.locale) ?? '',
      readNum(data.display, 'timestamp', NaN), block?.action ? block : undefined, remove);
  }

  private adopt(detail: CompanionMemoryDetail): void {
    this.state.detail = detail;
    this.acceptedTitle = undefined;
  }

  private async loadDetail(): Promise<void> {
    const generation = this.generation;
    const sequence = ++this.detailSequence;
    const current = (): boolean => generation === this.generation && sequence === this.detailSequence;
    this.state.detailFailed = false;
    try {
      const detail = await this.readDetail(this.detailId, current);
      if (current()) this.adopt(detail);
    } catch (error) {
      if (!current()) return;
      if (missingError(error as Error)) this.state.missing = true;
      else this.state.detailFailed = true;
    }
  }

  async open(id: string): Promise<void> {
    if (this.busy) return;
    this.detailId = id;
    this.state.detail = null;
    this.state.missing = false;
    this.state.changed = false;
    this.state.deleteFailed = false;
    this.state.latest = null;
    this.state.saveState = 'idle';
    this.state.receipt = '';
    this.state.view = 'detail';
    await this.loadDetail();
  }

  edit(): void {
    const detail = this.state.detail;
    if (!detail?.form?.action || this.busy) return;
    this.state.title = detail.title;
    this.state.body = detail.body;
    this.state.latest = null;
    this.state.saveState = 'idle';
    this.state.receipt = '';
    this.state.view = 'edit';
    this.statusChanged();
  }

  change(title: string, body: string): void {
    if (this.busy || !this.online() || this.state.saveState === 'conflict') return;
    this.state.title = title;
    this.state.body = body;
    if (this.state.saveState === 'error' || this.state.saveState === 'saved') this.state.saveState = 'idle';
    this.statusChanged();
  }

  private conflict(latest: CompanionMemoryDetail): void {
    this.state.latest = latest;
    this.state.saveState = 'conflict';
  }

  private markMissing(): void {
    this.state.missing = true;
    this.state.saveState = 'idle';
  }

  private setBusy(busy: boolean): void {
    this.state.busy = busy;
    this.statusChanged();
  }

  private async action(detail: CompanionMemoryDetail, action: string, input: Record<string, Object>,
    current: () => boolean): Promise<void> {
    const client: Record<string, Object> = {};
    client['protocolVersion'] = 1;
    client['primitives'] = ['status', 'session-link', 'session-controls'];
    client['locale'] = this.locale;
    const request: Record<string, Object> = {};
    request['client'] = client;
    request['collectionId'] = this.collection;
    request['resourceRef'] = detail.data.ref;
    request['actionId'] = action;
    request['input'] = input;
    const raw = recordOrEmpty(await this.invoke(this.device, 'maker:remote-resources:invoke', request, current));
    if (!current()) return;
    const effects = raw['effects'] as Object[];
    const toast = effects.find((effect: Object): boolean => readStr(recordOrEmpty(effect), 'kind') === 'toast');
    this.state.receipt = companionRemoteText(recordOrEmpty(toast)['message'], this.locale) ?? '';
  }

  async save(): Promise<boolean> {
    const base = this.state.detail;
    if (!this.dirty || base === null) return true;
    const s = this.state;
    if (this.busy || s.saveState === 'conflict' || !this.online() || validateMemoryDraft(s.title, s.body)) return false;
    this.setBusy(true);
    s.saveState = 'saving';
    s.receipt = '';
    const generation = this.generation;
    const current = (): boolean => generation === this.generation;
    const id = readStr(base.data.ref, 'id');
    const title = normalizedMemoryTitle(s.title);
    const body = s.body.trim();
    let expected = base.data.revision;
    try {
      const fresh = await this.readDetail(id, current);
      if (!current()) return false;
      if (fresh.data.revision !== expected && !(this.acceptedTitle !== undefined
        && sameContent(fresh, this.acceptedTitle, this.acceptedBody))) {
        this.conflict(fresh);
        return false;
      }
      this.adopt(fresh);
      expected = fresh.data.revision;
      const action = fresh.form?.action;
      if (!action || action.disabled) {
        s.saveState = 'error';
        return false;
      }
      const input: Record<string, Object> = {};
      if (title !== normalizedMemoryTitle(fresh.title)) input['title'] = title;
      if (body !== fresh.body.trim()) input['body'] = body;
      if (Object.keys(input).length > 0) {
        await this.action(fresh, action.id, input, current);
        if (!current()) return false;
        this.acceptedTitle = title;
        this.acceptedBody = body;
        this.listStale = true;
        try {
          const next = await this.readDetail(id, current);
          if (current()) this.adopt(next);
        } catch (_error) {}
        if (!current()) return false;
      }
      s.saveState = 'saved';
      return true;
    } catch (error) {
      if (!current()) return false;
      if (missingError(error as Error)) {
        this.markMissing();
        return false;
      }
      try {
        const next = await this.readDetail(id, current);
        if (!current()) return false;
        if (sameContent(next, title, body)) {
          this.adopt(next);
          this.listStale = true;
          s.saveState = 'saved';
          return true;
        }
        if (next.data.revision !== expected) {
          this.conflict(next);
          return false;
        }
      } catch (readError) {
        if (!current()) return false;
        if (missingError(readError as Error)) {
          this.markMissing();
          return false;
        }
      }
      s.saveState = 'error';
      return false;
    } finally {
      if (current()) this.setBusy(false);
    }
  }

  useLatest(): void {
    const latest = this.state.latest;
    if (latest === null || this.busy) return;
    this.adopt(latest);
    this.state.title = latest.title;
    this.state.body = latest.body;
    this.state.latest = null;
    this.state.saveState = 'idle';
    this.statusChanged();
  }

  async keepMine(): Promise<void> {
    const latest = this.state.latest;
    if (latest === null || this.busy || !this.online()) return;
    this.adopt(latest);
    this.state.latest = null;
    this.state.saveState = 'idle';
    await this.save();
    this.statusChanged();
  }

  async flush(): Promise<boolean> {
    if (this.state.view !== 'edit') return !this.busy;
    const generation = this.generation;
    if (await this.save()) return generation === this.generation;
    if (this.busy || generation !== this.generation) return false;
    const discard = await this.confirmDiscard();
    return discard && generation === this.generation;
  }

  private finishEdit(): void {
    this.state.latest = null;
    this.state.saveState = 'idle';
    this.state.view = 'detail';
    this.statusChanged();
  }

  async done(): Promise<void> {
    if (this.busy || !this.online() || this.state.saveState === 'conflict') return;
    if (await this.save()) this.finishEdit();
  }

  private finishDeleted(): void {
    this.state.detail = null;
    this.listStale = true;
    this.state.view = 'list';
    void this.loadList();
  }

  async remove(base: CompanionMemoryDetail): Promise<void> {
    if (this.busy || !this.online() || this.state.view !== 'detail' || this.state.detail !== base) return;
    this.setBusy(true);
    this.state.deleteFailed = false;
    this.state.changed = false;
    this.state.receipt = '';
    const generation = this.generation;
    const current = (): boolean => generation === this.generation;
    const id = readStr(base.data.ref, 'id');
    const changed = (next: CompanionMemoryDetail): boolean => {
      if (base.data.revision === next.data.revision) return false;
      this.adopt(next);
      this.state.changed = true;
      return true;
    };
    try {
      const fresh = await this.readDetail(id, current);
      if (!current() || changed(fresh)) return;
      const action = fresh.remove?.action;
      if (!action || action.disabled) {
        this.state.deleteFailed = true;
        return;
      }
      await this.action(fresh, action.id, {}, current);
      if (current()) this.finishDeleted();
    } catch (error) {
      if (!current()) return;
      if (missingError(error as Error)) {
        this.finishDeleted();
        return;
      }
      try {
        const next = await this.readDetail(id, current);
        if (!current() || changed(next)) return;
      } catch (readError) {
        if (!current()) return;
        if (missingError(readError as Error)) {
          this.finishDeleted();
          return;
        }
      }
      this.state.deleteFailed = true;
    } finally {
      if (current()) this.setBusy(false);
    }
  }

  async back(): Promise<boolean> {
    if (this.busy) return true;
    if (this.state.view === 'edit') {
      if (await this.flush()) this.finishEdit();
      return true;
    }
    if (this.state.view === 'detail') {
      ++this.detailSequence;
      this.state.view = 'list';
      this.state.detail = null;
      this.state.missing = false;
      this.state.changed = false;
      this.state.deleteFailed = false;
      if (this.listStale || this.state.list === null) void this.loadList();
      return true;
    }
    return false;
  }

  retry(): void {
    if (this.busy) return;
    if (this.state.view === 'list') void this.loadList();
    else void this.loadDetail();
  }
}
