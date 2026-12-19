import { SHEET_GLASS_LEVEL } from '../common/UiSurfaceTokens';
import { MakerMemoryEntry, MakerMemoryError, MakerMemoryInvoke, MakerMemoryRead, MakerMemoryRemote,
  MemoryEntryTarget, MEMORY_TITLE_MAX, normalizedMemoryTitle, validateMemoryDraft } from '../../core/messages/MakerMemoryEntry';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_RADIUS_CONTROL, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../UiKit';
import { UiPaneSheet, UiPaneSheetDetent } from '../common/UiPaneSheet';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { glassTint, LocalControl } from '../common/UiSurfaceModifiers';

@Component
export struct MakerMemoryEntrySheet {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop target: MemoryEntryTarget = new MemoryEntryTarget();
  @Prop online: boolean = false;
  @Prop keyboardInset: number = 0;
  @Prop @Watch('externalClose') closeSignal: number = 0;
  invoke: MakerMemoryInvoke = (_channel: string, _args: Object[], _current: () => boolean): Promise<Object | undefined> =>
    Promise.reject(new MakerMemoryError('UNSUPPORTED_CAPABILITY'));
  scopeActive: () => boolean = (): boolean => false;
  onClose: () => void = (): void => {};
  @State private mode: string = 'loading';
  @State private loaded: MakerMemoryRead | null = null;
  @State private draftTitle: string = '';
  @State private draftBody: string = '';
  @State private editFailure: string = '';
  @State private deleteFailed: boolean = false;
  @State private changedNotice: boolean = false;
  @State private busy: boolean = false;
  @State private latest: MakerMemoryRead | null = null;
  private mounted: boolean = false;
  private leaving: boolean = false;

  aboutToAppear(): void {
    this.mounted = true;
    void this.load();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.loaded = null;
    this.latest = null;
    this.draftTitle = '';
    this.draftBody = '';
  }

  private externalClose(): void {
    void this.leave(this.mode !== 'edit');
  }

  private dismiss(): void {
    if (this.busy || (this.mode === 'edit' && this.dirty())) return;
    void this.leave(true);
  }

  private active(): boolean {
    return this.mounted && this.scopeActive();
  }

  private remote(): MakerMemoryRemote {
    return new MakerMemoryRemote(this.invoke, (): boolean => this.active());
  }

  private text(key: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), key, ...args);
  }

  private setDraft(detail: MakerMemoryEntry): void {
    this.draftTitle = detail.title;
    this.draftBody = detail.body;
  }

  private applyLoaded(value: MakerMemoryRead): void {
    this.loaded = value;
    this.setDraft(value.detail);
    this.latest = null;
    this.editFailure = '';
    this.deleteFailed = false;
  }

  private async load(current?: MakerMemoryRead): Promise<void> {
    this.mode = 'loading';
    try {
      const remote = this.remote();
      const value = current === undefined ? await remote.read(this.target)
        : await remote.readLatest(current.scopeKey, current.detail.filename);
      if (!this.active()) return;
      this.applyLoaded(value);
      this.mode = 'detail';
    } catch (error) {
      if (!this.active()) return;
      const code = error instanceof MakerMemoryError ? error.code : '';
      this.loaded = null;
      this.mode = code === 'UNSUPPORTED_CAPABILITY' ? 'unsupported'
        : (code === 'NOT_FOUND' || code === 'INVALID_PARAMS') ? 'missing' : 'error';
    }
  }

  private dirty(): boolean {
    const detail = this.loaded?.detail;
    return detail !== undefined && (normalizedMemoryTitle(this.draftTitle) !== detail.title
      || this.draftBody.trim() !== detail.body);
  }

  private validation(): string {
    return validateMemoryDraft(this.draftTitle, this.draftBody);
  }

  private beginEdit(): void {
    if (this.loaded === null || this.busy || !this.online) return;
    this.setDraft(this.loaded.detail);
    this.latest = null;
    this.editFailure = '';
    this.changedNotice = false;
    this.mode = 'edit';
  }

  private async save(base: MakerMemoryRead): Promise<boolean> {
    if (!this.active() || this.busy || !this.online || this.validation()) return false;
    this.busy = true;
    this.editFailure = '';
    try {
      const detail = await this.remote().update(base.scopeKey, base.detail, this.draftTitle, this.draftBody);
      if (!this.active()) return false;
      base.detail = detail;
      this.applyLoaded(base);
      this.mode = 'detail';
      return true;
    } catch (error) {
      if (!this.active()) return false;
      if (error instanceof MakerMemoryError && error.conflict) {
        this.editFailure = 'conflict';
        this.latest = await this.readLatest(base);
      } else {
        this.editFailure = 'failed';
      }
      return false;
    } finally {
      if (this.active()) this.busy = false;
    }
  }

  private async readLatest(base: MakerMemoryRead): Promise<MakerMemoryRead | null> {
    try {
      const latest = await this.remote().readLatest(base.scopeKey, base.detail.filename);
      return this.active() ? latest : null;
    } catch (_) {
      return null;
    }
  }

  private async resolveConflict(keepDraft: boolean): Promise<void> {
    const base = this.loaded;
    if (base === null || this.busy || this.leaving || (keepDraft && !this.online) || !this.active()) return;
    this.busy = true;
    const latest = this.latest ?? await this.readLatest(base);
    if (!this.active()) return;
    this.busy = false;
    if (latest === null) {
      this.editFailure = 'conflict-load';
      return;
    }
    if (keepDraft) {
      this.loaded = latest;
      await this.save(latest);
    } else {
      this.applyLoaded(latest);
    }
  }

  private done(): void {
    if (this.busy || this.leaving || this.loaded === null) return;
    if (!this.dirty()) {
      this.mode = 'detail';
      return;
    }
    void this.save(this.loaded);
  }

  private async leave(close: boolean): Promise<void> {
    if (!this.active() || this.busy || this.leaving) return;
    this.leaving = true;
    try {
      const base = this.loaded;
      if (this.mode === 'edit' && base !== null && this.dirty()) {
        const saved = !this.conflict() && await this.save(base);
        if (!this.active()) return;
        if (!saved) {
          const discard = await uiConfirm(this.getUIContext(),
            uiConfirmCopy($r('app.string.v151_memory_discard_title'), $r('app.string.v151_memory_discard_body'),
              $r('app.string.v151_memory_discard'), $r('app.string.v151_memory_cancel'), true));
          if (!discard || !this.active()) return;
          this.setDraft(base.detail);
          this.latest = null;
          this.editFailure = '';
        }
      }
      if (close) this.onClose();
      else this.mode = 'detail';
    } finally {
      this.leaving = false;
    }
  }

  private conflict(): boolean {
    return this.editFailure === 'conflict' || this.editFailure === 'conflict-load';
  }

  private async remove(): Promise<void> {
    const base = this.loaded;
    if (base === null || this.busy || !this.online || !this.active()) return;
    this.busy = true;
    this.deleteFailed = false;
    try {
      const confirmed = await uiConfirm(this.getUIContext(),
        uiConfirmCopy($r('app.string.v151_memory_delete_title'), this.text('v151_memory_delete_confirm', base.detail.title),
          $r('app.string.v151_memory_delete'), $r('app.string.v151_memory_cancel'), true));
      if (!confirmed || !this.active() || !this.online) return;
      await this.remote().remove(base.scopeKey, base.detail);
      if (this.active()) this.onClose();
    } catch (error) {
      if (!this.active()) return;
      if (error instanceof MakerMemoryError && error.conflict) {
        this.changedNotice = true;
        await this.load(base);
      } else if (error instanceof MakerMemoryError && error.code === 'NOT_FOUND') {
        this.onClose();
      } else {
        this.deleteFailed = true;
      }
    } finally {
      if (this.active()) this.busy = false;
    }
  }

  private heading(): ResourceStr {
    if (this.loaded?.scopeKind === 'user' || this.target.scope === 'user') return $r('app.string.v151_memory_scope_user');
    return this.loaded?.scopeName || this.text('v151_memory_scope_project');
  }

  private typeCaption(): string {
    const detail = this.loaded?.detail;
    if (detail === undefined) return '';
    const type = this.text('v151_memory_type_' + detail.type);
    const timestamp = Date.parse(detail.updatedAt);
    return Number.isFinite(timestamp)
      ? type + ' · ' + this.text('v151_memory_updated', new Date(timestamp).toLocaleString())
      : type;
  }

  @Builder
  note(label: ResourceStr, error: boolean = false) {
    Text(label)
      .fontSize(UI_FONT_SECONDARY)
      .fontColor(error ? $r('app.color.danger') : $r('app.color.text_secondary'))
      .width('100%')
  }

  @Builder
  detailBody() {
    if (this.changedNotice) {
      this.note($r('app.string.v151_memory_changed'))
    }
    Text(this.loaded?.detail.title ?? this.target.title)
      .fontSize(UI_FONT_TITLE_S)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_primary'))
      .width('100%')
      .copyOption(CopyOptions.LocalDevice)
    this.note(this.typeCaption())
    Text(this.loaded?.detail.body ?? '')
      .fontSize(UI_FONT_BODY)
      .fontColor($r('app.color.text_primary'))
      .width('100%')
      .copyOption(CopyOptions.LocalDevice)
    if (this.deleteFailed) {
      this.note($r('app.string.v151_memory_delete_failed'), true)
    }
    Flex({ wrap: FlexWrap.Wrap }) {
      UiActionButton({ label: $r('app.string.v151_memory_edit'), actionEnabled: this.online && !this.busy,
        onAction: () => this.beginEdit() })
      UiActionButton({ label: $r('app.string.v151_memory_delete'), kind: UiActionKind.Danger,
        actionEnabled: this.online && !this.busy, onAction: () => { void this.remove(); } })
    }
  }

  @Builder
  editBody() {
    if (this.conflict()) {
      this.note($r('app.string.v151_memory_changed'), true)
      if (this.editFailure === 'conflict-load') {
        this.note($r('app.string.v151_memory_load_failed'), true)
      }
      if (this.latest !== null) {
        this.note(this.latest?.detail.title ?? '')
        this.note(this.latest?.detail.body ?? '')
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        UiActionButton({ label: $r('app.string.v151_memory_use_latest'), actionEnabled: !this.busy,
          onAction: () => { void this.resolveConflict(false); } })
        UiActionButton({ label: $r('app.string.v151_memory_keep_mine'),
          actionEnabled: this.online && !this.busy && !this.validation(),
          onAction: () => { void this.resolveConflict(true); } })
      }
    }
    this.note($r('app.string.v151_memory_title'))
    TextInput({ text: this.draftTitle, placeholder: $r('app.string.v151_memory_title') })
      .width('100%')
      .maxLength(MEMORY_TITLE_MAX)
      .borderRadius(UI_RADIUS_CONTROL)
      .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode)))
      .enabled(!this.busy && this.online && !this.conflict())
      .onChange((value: string) => { this.draftTitle = value; })
    this.note($r('app.string.v151_memory_body'))
    TextArea({ text: this.draftBody, placeholder: $r('app.string.v151_memory_body') })
      .width('100%')
      .constraintSize({ minHeight: 120, maxHeight: 320 })
      .fontSize(UI_FONT_BODY)
      .borderRadius(UI_RADIUS_CONTROL)
      .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode)))
      .enabled(!this.busy && this.online && !this.conflict())
      .onChange((value: string) => { this.draftBody = value; })
    if (this.validation()) {
      this.note(this.validation() === 'required' ? $r('app.string.v151_memory_required') : $r('app.string.v151_memory_too_long'))
    }
    if (this.editFailure === 'failed') {
      this.note($r('app.string.v151_memory_save_failed'), true)
    }
    Flex({ wrap: FlexWrap.Wrap }) {
      UiActionButton({ label: $r('app.string.v151_memory_back'), actionEnabled: !this.busy,
        onAction: () => { void this.leave(false); } })
      UiActionButton({ label: $r('app.string.v151_memory_done'), kind: UiActionKind.Primary,
        actionEnabled: this.online && !this.busy && !this.conflict() && !this.validation(), onAction: () => this.done() })
    }
  }

  @Builder
  sheetBody() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.mode === 'loading') {
        LoadingProgress()
          .width(24)
          .height(24)
          .color($r('app.color.text_secondary'))
          .accessibilityText($r('app.string.v151_memory_loading'))
      } else if (this.mode === 'unsupported') {
        this.note($r('app.string.v151_memory_unsupported'))
      } else if (this.mode === 'missing') {
        this.note($r('app.string.v151_memory_missing'))
      } else if (this.mode === 'error') {
        this.note($r('app.string.v151_memory_load_failed'), true)
        UiActionButton({ label: $r('app.string.v151_memory_retry'), actionEnabled: this.online,
          onAction: () => { void this.load(); } })
      } else if (this.mode === 'edit') {
        this.editBody()
      } else {
        this.detailBody()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
  }

  build() {
    UiPaneSheet({ heading: this.heading(), detent: UiPaneSheetDetent.Large, canExpand: true,
      alignToKeyboardTop: true, keyboardInset: this.keyboardInset, showHeaderClose: this.mode !== 'edit',
      onRequestClose: () => this.dismiss(),
      content: (): void => { this.sheetBody(); } })
  }
}
