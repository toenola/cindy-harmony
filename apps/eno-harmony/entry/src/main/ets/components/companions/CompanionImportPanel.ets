import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from '../common/UiWindowPaneSheet';
import { paneSheetNodeId } from '../common/UiPaneSheet';
import { util } from '@kit.ArkTS';
import { ImportStore } from '../../core/tasks/ImportStore';
import { areCompanionImportEntriesSelected, ImportApi, ImportCheck, ImportItem, ImportPreview, ImportResult, ImportSource, remoteCompanionImportApi,
  compactCompanionImportSelection, toggleCompanionImportEntries } from '../../core/tasks/importActions';
import { pickCompanionAvatar } from '../../core/tasks/CompanionAvatar';
import { UiActionButton, UiActionKind, UiIconButton, UiSheetPrimaryButton } from '../common/UiActions';
import { UiCard, UiListRow } from '../common/UiList';
import { UiEmptyState } from '../common/UiStatus';
import { GlassListDivider } from '../common/GlassListDivider';
import { uiAccessibleString } from '../common/UiAccessibility';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct CompanionImportControl {
  @Prop deviceId: string;
  @Prop online: boolean;
  @Prop portrait: string;
  onCreated: (bot: string) => void = () => {};
  @State shown: boolean = false;
  @Builder
  private contentOverlay() {
    CompanionImportPanel({ deviceId: this.deviceId, portrait: this.portrait, online: this.online,
      onRequestClose: (): void => { this.shown = false; },
      onCreated: (id: string) => { this.shown = false; this.onCreated(id); } })
  }

  build() {
    Column() {
      UiCard({ inset: 0, outlined: true }) {
        UiListRow({ label: $r('app.string.vh_buddy'), showChevron: true, rowEnabled: this.online, onRowClick: () => { this.shown = true; } })
      }
    }.width('100%')
      .bindContentCover($$this.shown, this.contentOverlay(), uiWindowPaneSheetOptions((): void => { this.shown = false; }))
  }
}

@Component
struct CompanionImportPanel {
  private readonly nameInputId: string = paneSheetNodeId();
  private readonly searchInputId: string = paneSheetNodeId();
  @State private focusedInputId: string = '';
  deviceId: string = '';
  portrait: string = '';
  @Prop online: boolean;
  onRequestClose: () => void = (): void => {};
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
  private categories(): string[] {
    return ['personality', 'memory', 'skills', 'bots', 'connections', 'automations']
      .filter((category: string) => this.items(category).length > 0);
  }
  @Builder
  note(text: ResourceStr) {
    Text(text).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
  }
  @Builder
  private importBody() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.error) { Text(this.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger')).width('100%') }
      if (this.busy) { LoadingProgress().width(32).height(32).color($r('app.color.text_secondary')) }
      if (this.result) {
        Text(this.result.checks.length + ' / ' + this.selected.length).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).width('100%')
        if (!this.busy) {
          if (this.outstanding().length) {
            this.note($r('app.string.vh_attention'))
            UiCard({ inset: 0, outlined: true }) {
              ForEach(this.outstanding(), (item: ImportItem, index: number) => {
                if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
                UiListRow({ label: item.name })
              }, (item: ImportItem, index: number) => JSON.stringify([index, item.id, item.name]))
            }
          }
          if (this.result.canonicalSessionId) {
            UiSheetPrimaryButton({ label: $r('app.string.vh_open'), onAction: () => this.onCreated(this.result!.botId) })
          }
          UiActionButton({ label: $r('app.string.vh_retry'), actionEnabled: this.online, onAction: () => { void this.submit(); } })
        }
      } else if (!this.preview) {
        if (!this.busy && !this.sources.length) {
          UiEmptyState({ heading: $r('app.string.vh_empty'), actionLabel: $r('app.string.vh_retry'), onAction: () => { void this.load(''); } })
        }
        if (this.sources.length) {
          UiCard({ inset: 0, outlined: true }) {
            ForEach(this.sources, (source: ImportSource, index: number) => {
              if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
              UiListRow({ label: source.name, showChevron: true, rowEnabled: this.online && !this.busy,
                onRowClick: () => { void this.load(source.id); } })
            }, (source: ImportSource, index: number) => JSON.stringify([index, source.id, source.name]))
          }
        }
      } else if (this.category) {
        Row() {
          Text(this.label(this.category)).fontSize(UI_FONT_BODY).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary')).layoutWeight(1)
          UiActionButton({ label: $r('app.string.vh_confirm'), kind: UiActionKind.Primary, compact: true,
            onAction: () => { this.category = ''; } })
        }.width('100%')
        TextInput({ text: this.query, placeholder: $r('app.string.vh_search') }).height(UI_TOUCH_TARGET_MIN)
          .id(this.searchInputId)
          .onFocus(() => { this.focusedInputId = this.searchInputId; })
          .onBlur(() => { if (this.focusedInputId === this.searchInputId) this.focusedInputId = ''; })
          .onChange((v: string) => { this.query = v; this.page = 0; })
        UiCard({ inset: 0, outlined: true }) {
          Row({ space: UI_SPACE_INLINE }) {
            Text($r('app.string.vh_all')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: areCompanionImportEntriesSelected(this.items(this.category), this.selected) })
              .enabled(this.online && !this.locked).onChange((value: boolean) => {
                if (value === areCompanionImportEntriesSelected(this.items(this.category), this.selected)) return;
                this.selected = toggleCompanionImportEntries(this.preview!.entries, this.selected,
                  this.items(this.category).map((item: ImportItem) => item.id), value);
              })
          }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
          ForEach(this.matches().slice(this.page * 20, (this.page + 1) * 20), (item: ImportItem) => {
            GlassListDivider({ start: UI_SPACE_PAGE })
            Row({ space: UI_SPACE_INLINE }) {
              Checkbox().select(this.selected.includes(item.id)).enabled(this.online && !this.locked).onChange((on: boolean) => {
                if (on === this.selected.includes(item.id)) return;
                this.selected = toggleCompanionImportEntries(this.preview!.entries, this.selected, [item.id], on);
              })
              Column({ space: UI_SPACE_TIGHT }) {
                Text(item.name).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
                if (item.description) { Text(item.description).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
                if (item.enabled === false) { Text($r('app.string.vh_paused')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_tertiary')) }
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
            .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
          }, (item: ImportItem) => JSON.stringify([this.preview?.id, item.id, item.name, item.description, item.enabled]))
        }
        if (this.matches().length > 20) {
          Row({ space: UI_SPACE_INLINE }) {
            UiActionButton({ label: $r('app.string.vh_prev'), compact: true, actionEnabled: this.page > 0, onAction: () => { this.page--; } })
            Text(String(this.page + 1) + ' / ' + Math.ceil(this.matches().length / 20))
              .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            UiActionButton({ label: $r('app.string.vh_next'), compact: true, actionEnabled: (this.page + 1) * 20 < this.matches().length,
              onAction: () => { this.page++; } })
          }.width('100%').justifyContent(FlexAlign.Center)
        }
      } else {
        Column({ space: UI_SPACE_GROUP }) {
          if (this.sources.length > 1) {
            Row() {
              UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: uiAccessibleString(this.getUIContext(), $r('app.string.vh_back')),
                onAction: () => { this.preview = null; this.error = ''; } })
            }.width('100%')
          }
          Image('data:image/jpeg;base64,' + this.avatar).width(68).height(68).borderRadius(34).onClick(() => { void this.pick(); })
          TextInput({ text: this.name, placeholder: $r('app.string.vh_name') }).maxLength(200).height(UI_TOUCH_TARGET_MIN)
            .id(this.nameInputId)
            .onFocus(() => { this.focusedInputId = this.nameInputId; })
            .onBlur(() => { if (this.focusedInputId === this.nameInputId) this.focusedInputId = ''; })
            .onChange((v: string) => { this.name = v; })
          if (this.categories().length) {
            UiCard({ inset: 0, outlined: true }) {
              ForEach(this.categories(), (category: string, index: number) => {
                if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
                UiListRow({ label: this.label(category), showChevron: true,
                  value: this.items(category).filter((item: ImportItem) => this.selected.includes(item.id)).length + ' / ' + this.items(category).length,
                  onRowClick: () => { this.query = ''; this.page = 0; this.category = category; } })
              })
            }
          }
          if (this.preview.source.kind === 'grok-bot' && this.hasAutomation()) {
            this.note($r('app.string.vh_grok'))
          } else if (this.hasAutomation()) {
            UiCard({ inset: 0, outlined: true }) {
              Row({ space: UI_SPACE_INLINE }) {
                Text($r('app.string.vh_takeover')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.takeover }).onChange((v: boolean) => { if (v !== this.takeover) this.takeover = v; })
              }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
            }
          }
        }.enabled(this.online && !this.locked && !this.busy)
      }
    }.padding(UI_SPACE_PAGE).width('100%')
  }

  @Builder
  private importFooter() {
    if (this.preview !== null && !this.category && this.result === null) {
      Column() {
        UiSheetPrimaryButton({ label: this.locked ? $r('app.string.vh_retry') : $r('app.string.vh_submit'),
          actionEnabled: this.online && !!this.name.trim() && !!this.avatar && !this.busy, onAction: () => { void this.submit(); } })
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
    }
  }

  build() {
    UiWindowPaneSheet({ heading: $r('app.string.vh_buddy'), hasFooter: true, onRequestClose: this.onRequestClose,
      focusedInputId: this.focusedInputId,
      content: (): void => { this.importBody(); }, footer: (): void => { this.importFooter(); } })
  }
}
