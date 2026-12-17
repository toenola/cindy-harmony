import { util } from '@kit.ArkTS';
import { ImportStore } from '../../core/tasks/ImportStore';
import { areCompanionImportEntriesSelected, ImportApi, ImportCheck, ImportItem, ImportPreview, ImportResult, ImportSource, remoteCompanionImportApi,
  compactCompanionImportSelection, toggleCompanionImportEntries } from '../../core/tasks/importActions';
import { pickCompanionAvatar } from '../../core/tasks/CompanionAvatar';
import { uiSheetOptions } from '../common/UiOverlay';

@Component
export struct CompanionImportControl {
  @Prop deviceId: string;
  @Prop online: boolean;
  @Prop portrait: string;
  onCreated: (bot: string) => void = () => {};
  @State shown: boolean = false;
  @Builder
  content() {
    CompanionImportPanel({ deviceId: this.deviceId, portrait: this.portrait, online: this.online,
      onCreated: (id: string) => { this.shown = false; this.onCreated(id); } })
  }
  build() {
    Button($r('app.string.vh_buddy')).enabled(this.online).onClick(() => { this.shown = true; })
      .bindSheet($$this.shown, this.content(), uiSheetOptions($r('app.string.vh_buddy'), () => { this.shown = false; }, SheetSize.LARGE))
  }
}

@Component
struct CompanionImportPanel {
  deviceId: string = '';
  portrait: string = '';
  @Prop online: boolean;
  onCreated: (bot: string) => void = () => {};
  private store!: ImportStore;
  private api!: ImportApi;
  private intent?: Record<string, Object>;
  private alive: boolean = true;
  private timer: number = -1;
  @State sources: ImportSource[] = [];
  @State preview: ImportPreview | null = null;
  @State selected: string[] = [];
  @State takeover: boolean = false;
  @State busy: boolean = false;
  @State locked: boolean = false;
  @State error: ResourceStr = '';
  @State name: string = '';
  @State avatar: string = '';
  @State category: string = '';
  @State query: string = '';
  @State page: number = 0;
  @State result: ImportResult | null = null;
  aboutToAppear(): void {
    this.store = new ImportStore(this.deviceId, true);
    this.api = remoteCompanionImportApi((id: string) => this.store.request(id),
      (id: string, input: Object) => this.store.request('preview:' + id, 'import', input));
    void this.load('');
  }
  aboutToDisappear(): void { this.alive = false; clearTimeout(this.timer); }
  private async load(source: string): Promise<void> {
    this.busy = true;
    this.error = '';
    try {
      if (!source) this.sources = await this.api.sources();
      else {
        const item = await this.api.preview(source);
        this.preview = item;
        this.name = item.name;
        this.avatar = item.avatarImageBase64 || this.portrait;
        this.selected = item.entries.filter((e: ImportItem) => e.selected).map((e: ImportItem) => e.id);
        this.takeover = item.source.kind !== 'grok-bot';
      }
    } catch { this.error = $r('app.string.vh_error'); }
    finally { this.busy = false; }
  }
  private async pick(): Promise<void> {
    try {
      const bytes = await pickCompanionAvatar(() => this.alive);
      if (bytes) this.avatar = bytes;
    } catch { this.error = $r('app.string.vh_media'); }
  }
  private async submit(poll: boolean = false): Promise<void> {
    if (!this.alive || !this.preview || (!poll && (this.busy || !this.online))) return;
    this.busy = true;
    this.error = '';
    try {
      if (!this.intent) {
        const request = compactCompanionImportSelection(this.preview, this.selected);
        request['requestId'] = util.generateRandomUUID();
        request['previewId'] = this.preview.id;
        request['name'] = this.name.trim();
        request['avatarImageBase64'] = this.avatar;
        request['takeover'] = this.preview.source.kind !== 'grok-bot' && this.takeover;
        request['deferSetup'] = true;
        this.intent = request;
        this.locked = true;
      }
      let result = await this.api.status(this.intent['requestId'] as string);
      if (!this.alive) return;
      if (!poll && (!result || result.status === 'needs-attention')) result = await this.api.start(this.intent);
      if (!this.alive || !result) throw new Error('missing');
      this.result = result;
      if (result.status === 'running') {
        this.timer = setTimeout(() => { void this.submit(true); }, 1000);
        return;
      }
      const saved = result.savedEntryIds;
      const incomplete = saved ? this.selected.some((id: string) => !saved.includes(id)) :
        result.checks.some((c: ImportCheck) => c.status === 'needs-attention' && c.message === 'IMPORT_ITEM_FAILED');
      if ((result.saved || result.status === 'complete') && !incomplete && result.canonicalSessionId) this.onCreated(result.botId);
    } catch (e) {
      const message = (e as Error).message;
      if (/PREVIEW_EXPIRED|SELECTION_CHANGED|INVALID_SELECTION|PROFILE_TEXT_TOO_LARGE|IMPORT_NAME_EXISTS|SOURCE_/.test(message)) {
        this.intent = undefined;
        this.locked = false;
        this.result = null;
      }
      if (/PREVIEW_EXPIRED|SELECTION_CHANGED/.test(message)) {
        this.preview = null;
        await this.load('');
        this.error = $r('app.string.vh_expired');
      } else this.error = message.includes('IMPORT_NAME_EXISTS') ? $r('app.string.vh_duplicate') : $r('app.string.vh_error');
    }
    this.busy = false;
  }
  private items(category: string): ImportItem[] {
    return (this.preview?.entries ?? []).filter((item: ImportItem) => item.category === category);
  }
  private hasAutomation(): boolean {
    return this.items('automations').some((entry: ImportItem) => this.selected.includes(entry.id));
  }
  private matches(): ImportItem[] {
    return this.items(this.category).filter((item: ImportItem) =>
      (item.name + ' ' + (item.description ?? '')).toLocaleLowerCase().includes(this.query.trim().toLocaleLowerCase()));
  }
  private label(key: string): Resource {
    if (key === 'personality') return $r('app.string.vh_personality');
    if (key === 'memory') return $r('app.string.vh_memory');
    if (key === 'skills') return $r('app.string.vh_skills');
    if (key === 'bots') return $r('app.string.vh_bots');
    if (key === 'connections') return $r('app.string.vh_connections');
    return $r('app.string.vh_automations');
  }
  private outstanding(): ImportItem[] {
    const result = this.result!;
    return (this.preview?.entries ?? []).filter((item: ImportItem) => this.selected.includes(item.id) &&
      (result.savedEntryIds ? !result.savedEntryIds.includes(item.id) :
        result.checks.some((check: ImportCheck) => check.entryId === item.id && check.status === 'needs-attention')));
  }
  build() {
    Scroll() {
      Column({ space: 12 }) {
        if (this.error) { Text(this.error) }
        if (this.busy) { LoadingProgress().width(32) }
        if (this.result) {
          Text(this.result.checks.length + ' / ' + this.selected.length)
          if (!this.busy) {
            if (this.outstanding().length) {
              Text($r('app.string.vh_attention'))
              ForEach(this.outstanding(), (item: ImportItem) => { Text(item.name) }, (item: ImportItem) => JSON.stringify([item.id, item.name]))
            }
            if (this.result.canonicalSessionId) {
              Button($r('app.string.vh_open')).onClick(() => this.onCreated(this.result!.botId))
            }
            Button($r('app.string.vh_retry')).enabled(this.online).onClick(() => { void this.submit(); })
          }
        } else if (!this.preview) {
          if (!this.busy && !this.sources.length) {
            Text($r('app.string.vh_empty'))
            Button($r('app.string.vh_retry')).onClick(() => { void this.load(''); })
          }
          ForEach(this.sources, (source: ImportSource) => {
            Button(source.name).enabled(this.online && !this.busy).onClick(() => { void this.load(source.id); })
          }, (source: ImportSource) => JSON.stringify([source.id, source.name]))
        } else if (this.category) {
          Button($r('app.string.vh_confirm')).onClick(() => { this.category = ''; })
          TextInput({ text: this.query, placeholder: $r('app.string.vh_search') }).onChange((v: string) => { this.query = v; this.page = 0; })
          Row() {
            Text($r('app.string.vh_all')).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: areCompanionImportEntriesSelected(this.items(this.category), this.selected) })
              .enabled(this.online && !this.locked).onChange((value: boolean) => {
                if (value === areCompanionImportEntriesSelected(this.items(this.category), this.selected)) return;
                this.selected = toggleCompanionImportEntries(this.preview!.entries, this.selected,
                  this.items(this.category).map((item: ImportItem) => item.id), value);
              })
          }
          ForEach(this.matches().slice(this.page * 20, (this.page + 1) * 20), (item: ImportItem) => {
            Row() {
              Checkbox().select(this.selected.includes(item.id)).enabled(this.online && !this.locked).onChange((on: boolean) => {
                if (on === this.selected.includes(item.id)) return;
                this.selected = toggleCompanionImportEntries(this.preview!.entries, this.selected, [item.id], on);
              })
              Column() {
                Text(item.name)
                if (item.description) { Text(item.description).fontColor($r('app.color.text_secondary')) }
                if (item.enabled === false) { Text($r('app.string.vh_paused')) }
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.constraintSize({ minHeight: 44 })
          }, (item: ImportItem) => JSON.stringify([this.preview?.id, item.id, item.name, item.description, item.enabled]))
          if (this.matches().length > 20) {
            Row({ space: 6 }) {
              Button($r('app.string.vh_prev')).enabled(this.page > 0).onClick(() => { this.page--; })
              Text(String(this.page + 1) + ' / ' + Math.ceil(this.matches().length / 20))
              Button($r('app.string.vh_next')).enabled((this.page + 1) * 20 < this.matches().length).onClick(() => { this.page++; })
            }
          }
        } else {
          Column({ space: 10 }) {
            if (this.sources.length > 1) {
              Button($r('app.string.vh_back')).onClick(() => { this.preview = null; this.error = ''; })
            }
            Image('data:image/jpeg;base64,' + this.avatar).width(68).height(68).borderRadius(34).onClick(() => { void this.pick(); })
            TextInput({ text: this.name, placeholder: $r('app.string.vh_name') }).maxLength(200).onChange((v: string) => { this.name = v; })
            ForEach(['personality','memory','skills','bots','connections','automations'], (category: string) => {
              if (this.items(category).length) {
                Row() {
                  Text(this.label(category)).layoutWeight(1)
                  Text(this.items(category).filter((item: ImportItem) => this.selected.includes(item.id)).length + ' / ' + this.items(category).length)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                }.height(48).onClick(() => { this.query = ''; this.page = 0; this.category = category; })
              }
            })
            if (this.preview.source.kind === 'grok-bot' && this.hasAutomation()) {
              Text($r('app.string.vh_grok'))
            } else if (this.hasAutomation()) {
              Row() {
                Text($r('app.string.vh_takeover')).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.takeover }).onChange((v: boolean) => { if (v !== this.takeover) this.takeover = v; })
              }
            }
          }.enabled(this.online && !this.locked && !this.busy)
          Button(this.locked ? $r('app.string.vh_retry') : $r('app.string.vh_submit'))
            .enabled(this.online && !!this.name.trim() && !!this.avatar && !this.busy).onClick(() => { void this.submit(); })
        }
      }.padding(16).width('100%')
    }
  }
}
