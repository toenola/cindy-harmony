import { PaneSheetScrollConnection, paneSheetScroll } from './common/PaneSheetScroll';
import { UI_FONT_TITLE_S, UI_SPACE_PAGE } from './UiKit';
import { CompanionProfileArtifacts } from './companions/CompanionProfileArtifacts';
import { CompanionChannelTasks } from './companions/CompanionChannelTasks';
import { CompanionMessageSearchEntry } from './companions/CompanionMessageSearchEntry';
import { CompanionReplyTargetSetting } from './companions/CompanionReplyTargetSetting';
import { HomeTargets } from './companions/CloudHome';
import { WallEditor } from './WallpaperLayer';
import { CompanionMemoryPage } from './companions/CompanionMemoryPage';
import { CompanionMemoryHandle } from '../core/tasks/CompanionMemory';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { AppConfig } from '../AppConfig';
import { GlassCard } from './common/GlassCard';
import { GlassListDivider } from './common/GlassListDivider';
import { UiListRow } from './common/UiList';
import { UiActionButton, UiActionKind, UiIconButton } from './common/UiActions';
import { uiConfirm, uiConfirmCopy, uiToast } from './common/UiOverlay';
import { TeammateAvatar } from './TeammateAvatar';
import { CompanionSettingsFields } from './companions/CompanionSettingsFields';
import { CompanionSettingsModels } from './companions/CompanionSettingsModels';
import { harmonyV12String } from '../core/HarmonyStrings';
import { AppServices } from '../core/AppServices';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';
import { normalizeTeammateName } from '../core/tasks/CompanionCreate';
import { CompanionEditorSection, CompanionProfileData, ProfileEntry, ProfileField, ProfilePanel, ProfileValues,
  companionEditorSections, companionRemoteText, profileFormDirty } from '../core/tasks/CompanionProfile';
import { companionActionConfirmed, companionActionFailure, companionSettingsConflict, companionSettingsInput, companionSettingsExit, companionAutomationRollback } from '../core/tasks/CompanionSettingsPolicy';
import { readObj, readStr, recordOrEmpty } from '../core/tasks/TaskModels';

@Component
export struct TeammateSettingsPanel {
  sheetScroll?: PaneSheetScrollConnection;
  private readonly sheetScroller: Scroller = new Scroller();
  @Prop deviceId: string = '';
  @Prop sessionId: string = '';
  @Prop @Watch('connectionChanged') deviceDisabled: boolean = false;
  @Prop @Watch('backRequested') backSignal: number = 0;
  @Prop @Watch('closeRequested') closeSignal: number = 0;
  @Prop homeBot: string = '';
  @Prop wallKey: string = '';
  @Prop taskActionsVisible: boolean = false;
  @BuilderParam taskActions: () => void = this.emptyContent;
  onHomeArrived: (row: TeammateRosterEntry) => void = () => {};
  onClose: () => void = () => {};
  onDeleted: () => void = () => {};
  onOpenTask: (device: string, session: string) => void = () => {};
  onOpenFile: (device: string, session: string, path: string) => void = () => {};
  onOpenSearch?: () => void;
  private memoryHandle?: CompanionMemoryHandle;

  @State private row: TeammateRosterEntry | undefined = undefined;
  @State private root: CompanionProfileData | undefined = undefined;
  @State private editor: CompanionProfileData | undefined = undefined;
  @State private conflict: CompanionProfileData | undefined = undefined;
  @State private target: ProfilePanel | undefined = undefined;
  @State private confirmation: ProfilePanel | undefined = undefined;
  @State private values: ProfileValues = {};
  @State private page: string = 'home';
  @State private reading: boolean = false;
  @State private submitting: boolean = false;
  @State private saveFailed: boolean = false;
  @State private notice: string = '';
  @State private modelPickerIndex: number = -1;
  @State private modelSelection: boolean = false;
  @State private deleteUnconfirmed: boolean = false;
  private editorIds: string[] = [];
  private editorFrom: string = 'home';
  private epoch: number = -1;
  private generation: number = 0;
  private locale: string = AppConfig.locale;

  @Builder
  private emptyContent() {}

  aboutToAppear(): void {
    this.epoch = AppServices.instance.auth.sessionEpoch;
    this.row = AppServices.instance.teammateRoster.findConversation(this.deviceId, this.sessionId);
    void this.read();
  }
  aboutToDisappear(): void { this.generation++; }
  private backRequested(): void { void this.leave(this.page === 'home' && this.confirmation === undefined); }
  private cancelRead(): void { this.generation++; this.reading = false; }
  private closeRequested(): void { void this.leave(true); }
  private connectionChanged(): void { if (!this.deviceDisabled && !this.submitting) void this.read(); }
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), key); }
  private current(generation: number): boolean {
    return this.generation === generation && this.epoch === AppServices.instance.auth.sessionEpoch
      && this.row?.deviceId === this.deviceId && this.row?.session.id === this.sessionId;
  }
  private name(): string { return companionRemoteText(this.root?.display['title'], this.locale) ?? this.row?.name ?? ''; }
  private memoryList(): string { return this.rootPanel('memories')?.entries[0]?.resourceId ?? ''; }
  private deviceName(): string {
    return AppServices.instance.tasks.deviceList.find((row: PresenceSnapshot): boolean => row.deviceId === this.deviceId)?.deviceName ?? '';
  }
  private rootPanel(id: string): ProfilePanel | undefined {
    return this.root?.panels.find((panel: ProfilePanel): boolean => panel.id === id);
  }
  private updateTarget(panel?: ProfilePanel): void {
    this.saveFailed = false;
    this.target = panel; this.values = this.clone(panel?.values ?? {}); this.modelSelection = false;
  }
  private clone(values: ProfileValues): ProfileValues {
    const next: ProfileValues = {};
    for (const key of Object.keys(values)) next[key] = values[key];
    return next;
  }
  private change(key: string, value: Object): void {
    const next = this.clone(this.values); next[key] = value; this.values = next;
  }
  private dirty(): boolean { return this.modelSelection || profileFormDirty(this.target, this.values); }
  private activeProfile(): CompanionProfileData | undefined { return this.page === 'editor' ? this.editor : this.root; }

  private adopt(next: CompanionProfileData, selected: string): void {
    if (this.page === 'editor') {
      this.editor = next;
      const first = next.panels[0];
      this.updateTarget(selected ? next.panels.find((panel: ProfilePanel): boolean => panel.id === selected)
        : (next.panels.length === 1 || (next.panels.length === 2 && next.panels[1].id === 'remove')) && first?.action ? first : undefined);
    } else { this.root = next; this.updateTarget(this.rootPanel(this.page)); }
  }

  private async read(): Promise<void> {
    const row = this.row;
    if (this.deviceDisabled || row === undefined) return;
    const generation = ++this.generation, selected = this.target?.id ?? '';
    const previous = this.activeProfile()?.revision ?? '';
    this.reading = true;
    if (!this.saveFailed) this.notice = '';
    const resourceId = this.page === 'editor' ? this.editorIds[this.editorIds.length - 1] : row.id;
    try {
      const next = await AppServices.instance.teammateRoster.settings(row, this.locale, resourceId);
      if (!this.current(generation)) return;
      if (this.page !== 'editor' && !next.links.some((raw: Object): boolean => {
        const link = recordOrEmpty(raw), target = readObj(link, 'target');
        return readStr(link, 'rel') === 'conversation' && readStr(target, 'kind') === 'session'
          && readStr(target, 'sessionId') === row.session.id;
      })) throw new Error('Companion conversation changed');
      if (companionSettingsConflict(this.dirty(), previous, next.revision)) this.conflict = next;
      else if (!this.dirty()) this.adopt(next, selected);
    } catch (_) { if (this.current(generation)) this.notice = 'v138_load_failed'; }
    finally { if (this.current(generation)) this.reading = false; }
  }

  private open(page: string): void {
    this.cancelRead();
    this.modelPickerIndex = -1;
    this.page = page; this.editorIds = []; this.editor = undefined; this.notice = ''; this.conflict = undefined;
    this.updateTarget(this.rootPanel(page));
  }
  private openEditor(id: string): void {
    if (this.deviceDisabled || this.submitting || !id) return;
    if (this.page !== 'editor') this.editorFrom = this.page;
    this.page = 'editor'; this.editorIds.push(id); this.editor = undefined; this.conflict = undefined;
    this.updateTarget(); void this.read();
  }
  private confirm(panel: ProfilePanel): void {
    if (panel.action?.confirmation === undefined) { void this.submit(panel); return; }
    this.confirmation = panel;
    if (panel !== this.target) this.values = this.clone(panel.values);
  }
  private canSubmit(panel: ProfilePanel): boolean {
    return !this.submitting && !this.deviceDisabled && this.conflict === undefined && panel.action !== undefined
      && !panel.action.disabled && !(panel.id === 'delete' && this.deleteUnconfirmed)
      && companionActionConfirmed(panel, this.values, this.name());
  }
  private async submit(panel: ProfilePanel, confirmed: boolean = false): Promise<boolean> {
    const row = this.row, profile = this.activeProfile(), action = panel.action;
    if (row === undefined || profile === undefined || action === undefined || !this.canSubmit(panel)) return false;
    if (!confirmed && action.confirmation !== undefined) { this.confirm(panel); return false; }
    const name = readStr(this.values, 'name');
    if (panel.id === 'profile' && name !== readStr(panel.values, 'name')
      && AppServices.instance.teammateRoster.takenNames(this.deviceId).includes(normalizeTeammateName(name))
      && normalizeTeammateName(name) !== normalizeTeammateName(this.name())) {
      this.saveFailed = true; this.notice = 'v140_companion_create_name_taken'; return false;
    }
    const input = companionSettingsInput(panel, this.values, this.modelSelection);
    const generation = ++this.generation;
    this.reading = false; this.submitting = true; this.saveFailed = false; this.notice = '';
    try {
      const effects = await AppServices.instance.teammateRoster.saveSettings(row, profile, this.locale, action.id, input, () => {
        if (!this.current(generation) || this.deviceDisabled
          || AppServices.instance.teammateRoster.findConversation(row.deviceId, row.session.id)?.id !== row.id) {
          throw new Error('Companion changed');
        }
      });
      if (!this.current(generation)) return false;
      this.confirmation = undefined;
      const toast = effects.map((item: Object): Record<string, Object> => recordOrEmpty(item))
        .find((effect: Record<string, Object>): boolean => readStr(effect, 'kind') === 'toast');
      const message = companionRemoteText(toast?.['message'], this.locale);
      if (message) uiToast(this.getUIContext(), message);
      this.submitting = false;
      if (panel.id === 'delete') { this.onDeleted(); return true; }
      const accepted = this.clone(panel.values);
      for (const key of Object.keys(input)) accepted[key] = input[key];
      panel.values = accepted;
      this.updateTarget(this.target);
      if (panel.id === 'remove' || profile.ref['id'] === this.editorIds[this.editorIds.length - 1]
        && readStr(profile.ref, 'id').endsWith('/skills/new')) this.editorIds.pop();
      const read = this.read();
      const reloadGeneration = this.generation;
      await read;
      if (!this.current(reloadGeneration)) return false;
      return true;
    } catch (error) {
      if (!this.current(generation)) return false;
      this.confirmation = undefined;
      this.submitting = false;
      if (panel.id === 'automations') this.values = companionAutomationRollback(panel);
      this.saveFailed = this.dirty();
      const failure = companionActionFailure(error, panel.id === 'delete');
      if (panel.id === 'automations') {
        const reread = this.read();
        const refreshGeneration = this.generation;
        await reread;
        if (this.current(refreshGeneration) && !this.notice) this.notice = 'v138_save_unconfirmed';
      } else if (failure === 'conflict') await this.read();
      else if (failure === 'unconfirmed') { this.deleteUnconfirmed = true; this.notice = 'companion_settings_delete_unknown'; }
      else if (failure === 'delete-failed') this.notice = 'companion_settings_delete_failed';
      else this.notice = failure === 'name-taken' ? 'v140_companion_create_name_taken' : 'v138_save_unconfirmed';
      return false;
    } finally { if (this.current(generation)) this.submitting = false; }
  }

  private async leave(close: boolean): Promise<void> {
    if (this.submitting) return;
    if (!close && this.modelPickerIndex >= 0) { this.modelPickerIndex = -1; return; }
    if (this.page === 'saved-memory') {
      if (close) { if (this.memoryHandle === undefined || await this.memoryHandle.flush()) { this.cancelRead(); this.onClose(); } }
      else if (this.memoryHandle === undefined || !await this.memoryHandle.back()) this.open('memory');
      return;
    }
    if (this.confirmation !== undefined) {
      if (this.confirmation.id === 'automations') this.values = companionAutomationRollback(this.confirmation);
      else if (this.confirmation !== this.target) this.updateTarget(this.target);
      this.confirmation = undefined;
      if (!close) return;
    }
    await this.settle((): void => {
      this.cancelRead();
      if (close) this.onClose();
      else if (this.page === 'editor' && this.target && (this.editor?.panels.filter((p: ProfilePanel): boolean =>
        p.action !== undefined && p.id !== 'remove').length ?? 0) > 1) this.updateTarget();
      else if (this.page === 'editor' && this.editorIds.length > 1) {
        this.editorIds.pop(); this.editor = undefined; this.updateTarget(); void this.read();
      }
      else this.open(this.page === 'editor' ? this.editorFrom : 'home');
    });
  }
  private async settle(next: () => void): Promise<void> {
    if (this.confirmation !== undefined) return;
    const panel = this.target;
    const action = companionSettingsExit(this.submitting, this.dirty(), panel !== undefined && !this.saveFailed && this.canSubmit(panel),
      panel?.action?.confirmation !== undefined);
    if (action === 'blocked') return;
    if (action === 'save' && panel !== undefined) {
      if (!await this.submit(panel)) return;
    } else if (action === 'discard' && !await this.discard()) return;
    next();
  }
  private async discard(): Promise<boolean> {
    const generation = this.generation;
    const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy($r('app.string.v140_companion_create_unsaved_title'),
      $r('app.string.v140_companion_create_unsaved_body'), $r('app.string.v140_companion_create_discard'),
      $r('app.string.v140_companion_create_cancel'), true));
    if (!confirmed || !this.current(generation) || this.submitting) return false;
    if (this.conflict !== undefined) this.adopt(this.conflict, this.target?.id ?? '');
    else this.updateTarget(this.target);
    this.conflict = undefined; this.notice = '';
    return true;
  }
  private automation(panel: ProfilePanel, id: string, checked: boolean): void {
    if (!this.canSubmit(panel)) return;
    this.values = this.clone(panel.values); this.change(id, checked);
    if (!checked && panel.action?.confirmation !== undefined) this.confirm(panel);
    else void this.submit(panel, true);
  }
  private pageName(page: string): string {
    if (page === 'saved-memory') return this.copy('companion_mem_entries');
    if (page === 'artifacts') return this.copy('companion_artifacts_title');
    if (page === 'channels') return this.copy('companion_channels_title');
    if (page === 'wallpaper') return this.copy('vh_wall');
    if (page === 'home-device') return this.copy('vh_home');
    if (page === 'profile') return this.copy('v138_profile');
    if (page === 'memory') return this.copy('v138_memory');
    if (page === 'models') return this.copy('v138_models');
    if (page === 'skills') return this.copy('companion_settings_skills');
    if (page === 'permissions') return this.copy('companion_settings_permissions');
    return this.target?.title || companionRemoteText(this.editor?.display['title'], this.locale) || this.copy('v138_settings');
  }

  @Builder
  settingsRow(page: string) {
    UiListRow({ label: this.pageName(page), showChevron: true, rowEnabled: !this.submitting,
      onRowClick: () => this.open(page) })
  }
  @Builder
  entry(row: ProfileEntry) {
    UiListRow({ label: row.title, detail: row.subtitle || undefined, showChevron: true,
      rowEnabled: !this.submitting && !this.deviceDisabled, onRowClick: () => this.openEditor(row.resourceId) })
  }
  @Builder
  note(text: string) {
    Text(text).fontColor($r('app.color.text_secondary')).width('100%').padding(10)
  }
  @Builder
  home() {
    Row({ space: 12 }) {
      if (this.row !== undefined) TeammateAvatar({ teammate: this.row, online: !this.deviceDisabled, diameter: 44 })
      Text(this.name()).fontColor($r('app.color.text_primary')).fontWeight(FontWeight.Medium).maxLines(2)
    }.width('100%').padding(12)
    if (this.wallKey || this.homeBot) {
      GlassCard() {
        if (this.wallKey) this.settingsRow('wallpaper')
        if (this.wallKey && this.homeBot) GlassListDivider({ start: UI_SPACE_PAGE })
        if (this.homeBot) this.settingsRow('home-device')
      }
    }
    if (this.taskActionsVisible) {
      GlassCard() { this.taskActions() }
    }
    if (this.root !== undefined) {
      GlassCard() {
        this.settingsRow('profile')
        GlassListDivider({ start: UI_SPACE_PAGE })
        this.settingsRow('memory')
        GlassListDivider({ start: UI_SPACE_PAGE })
        this.settingsRow('models')
        GlassListDivider({ start: UI_SPACE_PAGE })
        this.settingsRow('skills')
      }
      GlassCard() { CompanionReplyTargetSetting() }
      ForEach(this.root.panels.filter((panel: ProfilePanel): boolean => ['projects', 'automations', 'followUp'].includes(panel.id)),
        (panel: ProfilePanel) => {
          ForEach(panel.entries, (entry: ProfileEntry) => { GlassCard() { this.entry(entry) } }, (entry: ProfileEntry) => JSON.stringify(entry))
        }, (panel: ProfilePanel) => JSON.stringify(panel))
      GlassCard() {
        this.settingsRow('channels')
        GlassListDivider({ start: UI_SPACE_PAGE })
        this.settingsRow('artifacts')
        if (this.onOpenSearch !== undefined) {
          GlassListDivider({ start: UI_SPACE_PAGE })
          CompanionMessageSearchEntry({ onOpenSearch: () => { void this.settle(() => this.onOpenSearch?.()); } })
        }
        GlassListDivider({ start: UI_SPACE_PAGE })
        this.settingsRow('permissions')
      }
      GlassCard() {
        ForEach(this.root.panels.filter((panel: ProfilePanel): boolean => ['restart', 'resume', 'delete'].includes(panel.id)
          && panel.action !== undefined), (panel: ProfilePanel) => {
          UiListRow({ label: panel.action?.label ?? '', destructive: panel.action?.tone === 'destructive',
            rowEnabled: !this.submitting && !this.deviceDisabled && !panel.action?.disabled && !(panel.id === 'delete' && this.deleteUnconfirmed),
            onRowClick: () => this.confirm(panel) })
        }, (panel: ProfilePanel) => JSON.stringify(panel))
      }
    }
  }
  @Builder
  entries(panel: ProfilePanel) {
    if (panel.entries.length > 0) {
      ForEach(panel.entries, (entry: ProfileEntry) => { this.entry(entry) }, (entry: ProfileEntry) => JSON.stringify(entry))
    } else if (panel.text) { this.note(panel.text) }
  }
  @Builder
  rootEntries(ids: string[]) {
    ForEach(this.root?.panels.filter((panel: ProfilePanel): boolean => ids.includes(panel.id)) ?? [],
      (panel: ProfilePanel) => { this.entries(panel) }, (panel: ProfilePanel) => JSON.stringify(panel))
  }
  @Builder
  form() {
    if (this.target !== undefined && this.target.action === undefined) { this.note(this.target.text || this.copy('companion_settings_upgrade')) }
    else if (this.target !== undefined && this.target.id === 'automations' && this.target.entries.length > 0) {
      if (this.target.text) this.note(this.target.text)
      ForEach(this.target.entries.filter((entry: ProfileEntry): boolean => typeof this.target?.values[entry.id] === 'boolean'), (entry: ProfileEntry) => {
        Row() {
          Column() { Text(entry.title); Text(entry.subtitle).fontColor($r('app.color.text_secondary')) }
            .alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.values[entry.id] === true })
            .enabled(!this.submitting && !this.deviceDisabled && !this.target?.action?.disabled)
            .onChange((checked: boolean) => { const current = this.target; if (current !== undefined && checked !== current.values[entry.id]) this.automation(current, entry.id, checked); })
        }.width('100%').padding(12)
      }, (entry: ProfileEntry) => JSON.stringify(entry))
    } else if (this.target !== undefined && this.target.action !== undefined) {
      if (['capability', 'follow-up', 'project', 'automation'].includes(this.target.id) && this.target.text) this.note(this.target.text)
      if (this.target.id === 'models') {
        CompanionSettingsModels({ deviceId: this.deviceId, panel: this.target, values: this.values, index: $modelPickerIndex,
          blocked: this.submitting || this.deviceDisabled || this.target.action.disabled,
          onChange: (values: ProfileValues) => { this.values = values; this.modelSelection = true; } })
      } else {
        CompanionSettingsFields({ fields: this.target.action.fields, portraits: this.target.portraits, values: this.values,
          blocked: this.submitting || this.deviceDisabled || this.target.action.disabled, onChange: (key: string, value: Object) => this.change(key, value) })
      }
      if (!this.headerSaveVisible() && this.modelPickerIndex < 0) {
        Row() {
          UiActionButton({ label: $r('app.string.v138_save'), kind: UiActionKind.Primary,
            actionEnabled: this.canSubmit(this.target) && this.dirty(),
            onAction: () => { if (this.target !== undefined) void this.submit(this.target); } })
        }.width('100%').justifyContent(FlexAlign.End).padding(12)
      }
    }
  }
  @Builder
  content() {
    if (this.confirmation !== undefined) {
      GlassCard() {
        this.note(this.confirmation.action?.confirmation?.body || this.confirmation.action?.label || '')
        CompanionSettingsFields({ fields: this.confirmation.action?.fields ?? [], values: this.values,
          blocked: this.submitting || this.deviceDisabled, onChange: (key: string, value: Object) => this.change(key, value) })
        Row({ space: 8 }) {
          UiActionButton({ label: $r('app.string.v140_companion_create_cancel'), actionEnabled: !this.submitting,
            onAction: () => { void this.leave(false); } })
          UiActionButton({ label: this.confirmation.action?.confirmation?.confirmLabel || this.confirmation.action?.label || '',
            kind: this.confirmation.action?.tone === 'destructive' ? UiActionKind.Danger : UiActionKind.Primary,
            actionEnabled: this.canSubmit(this.confirmation),
            onAction: () => { if (this.confirmation !== undefined) void this.submit(this.confirmation, true); } })
        }.width('100%').justifyContent(FlexAlign.End).padding(12)
      }
    } else if (this.page === 'home') {
      this.home()
    } else if (this.page === 'wallpaper') {
      WallEditor({ buddyKey: this.wallKey, close: () => this.open('home') })
    } else if (this.page === 'home-device') {
      HomeTargets({ botId: this.homeBot, deviceId: this.deviceId, onArrived: this.onHomeArrived })
    } else if (this.page === 'saved-memory') {
      if (this.memoryList()) CompanionMemoryPage({ deviceId: this.deviceId, listResourceId: this.memoryList(), botName: this.name(),
        binding: JSON.stringify([this.epoch, this.deviceId, this.row?.id ?? '']), online: !this.deviceDisabled,
        memoryEnabled: this.rootPanel('memory')?.values['memory'] !== false,
        registerHandle: (handle: CompanionMemoryHandle | undefined) => { this.memoryHandle = handle; } })
      else this.note(this.copy('companion_settings_upgrade'))
    } else if (this.page === 'channels' && this.row !== undefined) {
      CompanionChannelTasks({ deviceId: this.deviceId, botId: this.row.id, deviceName: this.deviceName(), online: !this.deviceDisabled,
        onOpenTask: (device: string, session: string) => { void this.settle(() => this.onOpenTask(device, session)); } })
    } else if (this.page === 'artifacts' && this.row !== undefined) {
      CompanionProfileArtifacts({ deviceId: this.deviceId, botId: this.row.id, sessionId: this.sessionId, online: !this.deviceDisabled,
        onOpenTask: (device: string, session: string) => { void this.settle(() => this.onOpenTask(device, session)); },
        onOpenFile: (device: string, session: string, path: string) => { void this.settle(() => this.onOpenFile(device, session, path)); } })
    } else if (this.page === 'skills') {
      GlassCard() { this.rootEntries(['skills', 'connections']) }
    } else if (this.target !== undefined || this.page === 'memory') {
      if (this.page === 'memory') {
        GlassCard() {
          UiListRow({ label: $r('app.string.companion_mem_entries'), showChevron: true, rowEnabled: !this.submitting,
            onRowClick: () => { void this.settle(() => this.open('saved-memory')); } })
        }
      }
      if (this.page === 'profile' && (this.rootPanel('avatar')?.entries.length ?? 0) > 0) {
        GlassCard() { this.rootEntries(['avatar']) }
      }
      if (this.target !== undefined) {
        GlassCard() { this.form() }
      }
      if (this.page === 'editor') {
        ForEach(this.editor?.panels.filter((panel: ProfilePanel): boolean => panel.id === 'remove' && panel.action !== undefined) ?? [],
          (panel: ProfilePanel) => {
            GlassCard() {
              UiListRow({ label: panel.action?.label ?? '', destructive: true, rowEnabled: !this.submitting && !this.deviceDisabled && !panel.action?.disabled,
                onRowClick: () => { void this.settle(() => this.confirm(panel)); } })
            }
          }, (panel: ProfilePanel) => JSON.stringify(panel))
      }
    } else if (this.editor !== undefined) {
      ForEach(companionEditorSections(this.editor.panels), (section: CompanionEditorSection) => {
        if (section.title) this.note(section.title)
        GlassCard() {
          ForEach(section.panels, (panel: ProfilePanel) => {
            if (panel.entries.length > 0) this.entries(panel)
            else if (panel.action !== undefined) {
              UiListRow({ label: panel.title || panel.action.label, showChevron: true, rowEnabled: !this.submitting,
                onRowClick: () => this.updateTarget(panel) })
            } else this.note(panel.text)
          }, (panel: ProfilePanel) => JSON.stringify(panel))
        }
      }, (section: CompanionEditorSection) => JSON.stringify(section))
    } else if (!this.submitting && !this.reading && !this.notice) this.note(this.copy('companion_settings_upgrade'))
  }

  private headerSaveVisible(): boolean {
    return this.confirmation === undefined && this.modelPickerIndex < 0 && this.target?.action !== undefined
      && (['profile', 'memory', 'models', 'permissions'].includes(this.page)
        || (this.page === 'editor' && this.target.id === 'avatar'));
  }

  private heading(): string {
    if (this.confirmation !== undefined) return this.confirmation.action?.confirmation?.title || this.confirmation.action?.label || '';
    if (this.modelPickerIndex >= 0) return this.copy('companion_settings_pick_model');
    return this.pageName(this.page);
  }

  @Builder
  header() {
    Row({ space: 4 }) {
      if (this.page !== 'home' || this.confirmation !== undefined) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.copy('companion_settings_back'),
          actionEnabled: !this.submitting, onAction: () => { void this.leave(false); } })
      }
      Text(this.heading()).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(2)
      if (this.headerSaveVisible() && this.target !== undefined) {
        UiActionButton({ label: $r('app.string.v138_save'), kind: UiActionKind.Primary,
          actionEnabled: this.canSubmit(this.target) && this.dirty(),
          onAction: () => { if (this.target !== undefined) void this.submit(this.target); } })
      }
      UiIconButton({ glyph: $r('sys.symbol.xmark'), label: this.copy('v131_close'), actionEnabled: !this.submitting,
        onAction: () => { void this.leave(true); } })
    }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: UI_SPACE_PAGE, right: 12 })
  }

  @Builder
  body() {
    Column({ space: 10 }) {
      if (this.deviceDisabled) this.note(this.copy('v138_offline'))
      if (this.submitting || this.reading) LoadingProgress().width(24).height(24)
      if (this.notice) {
        this.note(this.copy(this.notice))
        UiActionButton({ label: $r('app.string.v138_workers_retry'),
          actionEnabled: !this.submitting && !this.reading && !this.deviceDisabled, onAction: () => { void this.read(); } })
        if (this.dirty()) UiActionButton({ label: $r('app.string.v140_companion_create_discard'),
          actionEnabled: !this.submitting, onAction: () => { void this.discard().then((discarded: boolean) => {
            if (discarded) { this.cancelRead(); this.onClose(); }
          }); } })
      }
      if (this.conflict !== undefined) {
        this.note(this.copy('v138_profile_changed'))
        UiActionButton({ label: $r('app.string.companion_settings_reload'), onAction: () => { void this.discard(); } })
      }
      this.content()
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 8, bottom: 16 })
      .onAreaChange(() => this.sheetScroll?.measure())
  }

  build() {
    Column() {
      this.header()
      Scroll(this.sheetScroller) { this.body() }
        .attributeModifier(paneSheetScroll(this.sheetScroll, this.sheetScroller))
        .width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
    }.width('100%').layoutWeight(1)
  }
}
