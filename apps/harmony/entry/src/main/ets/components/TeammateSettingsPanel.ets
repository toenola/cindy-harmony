import { i18n } from '@kit.LocalizationKit';
import { GlassCard } from './common/GlassCard';
import { GlassListDivider } from './common/GlassListDivider';
import { UiListRow } from './common/UiList';
import { UiActionButton } from './common/UiActions';
import { uiConfirm, uiConfirmCopy, uiToast } from './common/UiOverlay';
import { TeammateAvatar } from './TeammateAvatar';
import { CompanionSettingsFields } from './companions/CompanionSettingsFields';
import { CompanionSettingsModels } from './companions/CompanionSettingsModels';
import { harmonyV12String } from '../core/HarmonyStrings';
import { AppServices } from '../core/AppServices';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';
import { companionLocale, normalizeTeammateName } from '../core/tasks/CompanionCreate';
import { CompanionEditorSection, CompanionProfileData, ProfileEntry, ProfileField, ProfilePanel, ProfileValues,
  companionEditorSections, companionRemoteText, profileFormDirty } from '../core/tasks/CompanionProfile';
import { companionActionConfirmed, companionActionFailure, companionSettingsConflict, companionSettingsInput } from '../core/tasks/CompanionSettingsPolicy';
import { readObj, readStr, recordOrEmpty } from '../core/tasks/TaskModels';

@Component
export struct TeammateSettingsPanel {
  @Prop deviceId: string = '';
  @Prop sessionId: string = '';
  @Prop @Watch('connectionChanged') deviceDisabled: boolean = false;
  @Prop @Watch('closeRequested') closeSignal: number = 0;
  onClose: () => void = () => {};
  @State private row?: TeammateRosterEntry;
  @State private root?: CompanionProfileData;
  @State private editor?: CompanionProfileData;
  @State private conflict?: CompanionProfileData;
  @State private target?: ProfilePanel;
  @State private confirmation?: ProfilePanel;
  @State private values: ProfileValues = {};
  @State private page: string = 'home';
  @State private busy: boolean = false;
  @State private notice: string = '';
  @State private modelSelection: boolean = false;
  @State private deleteUnconfirmed: boolean = false;
  private editorIds: string[] = [];
  private editorFrom: string = 'home';
  private epoch: number = -1;
  private generation: number = 0;
  private locale: string = companionLocale(i18n.System.getSystemLocale());

  aboutToAppear(): void {
    this.epoch = AppServices.instance.auth.sessionEpoch;
    this.row = AppServices.instance.teammateRoster.findConversation(this.deviceId, this.sessionId);
    void this.read();
  }
  aboutToDisappear(): void { this.generation++; }
  private closeRequested(): void { void this.leave(true); }
  private connectionChanged(): void { if (!this.deviceDisabled && !this.busy) void this.read(); }
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), key); }
  private current(generation: number): boolean {
    return this.generation === generation && this.epoch === AppServices.instance.auth.sessionEpoch
      && this.row?.deviceId === this.deviceId && this.row?.session.id === this.sessionId;
  }
  private name(): string { return companionRemoteText(this.root?.display['title'], this.locale) ?? this.row?.name ?? ''; }
  private rootPanel(id: string): ProfilePanel | undefined {
    return this.root?.panels.find((panel: ProfilePanel): boolean => panel.id === id);
  }
  private updateTarget(panel?: ProfilePanel): void {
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
    this.busy = true; this.notice = '';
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
    finally { if (this.current(generation)) this.busy = false; }
  }

  private open(page: string): void {
    this.page = page; this.editorIds = []; this.editor = undefined; this.notice = ''; this.conflict = undefined;
    this.updateTarget(this.rootPanel(page));
  }
  private openEditor(id: string): void {
    if (this.deviceDisabled || this.busy || !id) return;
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
    return !this.busy && !this.deviceDisabled && this.conflict === undefined && panel.action !== undefined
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
      this.notice = 'v140_companion_create_name_taken'; return false;
    }
    const input = companionSettingsInput(panel, this.values, this.modelSelection);
    const generation = ++this.generation;
    this.busy = true; this.notice = '';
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
      if (panel.id === 'delete') { this.onClose(); return true; }
      this.updateTarget();
      if (panel.id === 'remove' || profile.ref['id'] === this.editorIds[this.editorIds.length - 1]
        && readStr(profile.ref, 'id').endsWith('/skills/new')) this.editorIds.pop();
      await this.read();
      return true;
    } catch (error) {
      if (!this.current(generation)) return false;
      this.confirmation = undefined;
      const failure = companionActionFailure(error, panel.id === 'delete');
      if (failure === 'conflict') await this.read();
      else if (failure === 'unconfirmed') { this.deleteUnconfirmed = true; this.notice = 'companion_settings_delete_unknown'; }
      else if (failure === 'delete-failed') this.notice = 'companion_settings_delete_failed';
      else this.notice = failure === 'name-taken' ? 'v140_companion_create_name_taken' : 'v138_save_unconfirmed';
      return false;
    } finally { if (this.current(generation)) this.busy = false; }
  }

  private async leave(close: boolean): Promise<void> {
    if (this.busy) return;
    if (this.confirmation !== undefined) {
      if (this.confirmation !== this.target) this.updateTarget(this.target);
      this.confirmation = undefined; return;
    }
    await this.settle((): void => {
      if (close) this.onClose();
      else if (this.page === 'editor' && this.editorIds.length > 1) {
        this.editorIds.pop(); this.editor = undefined; this.updateTarget(); void this.read();
      } else if (this.page === 'editor' && this.target && (this.editor?.panels.filter((p: ProfilePanel): boolean =>
        p.action !== undefined && p.id !== 'remove').length ?? 0) > 1) this.updateTarget();
      else this.open(this.page === 'editor' ? this.editorFrom : 'home');
    });
  }
  private async settle(next: () => void): Promise<void> {
    if (this.busy || this.confirmation !== undefined) return;
    const panel = this.target;
    if (panel !== undefined && this.dirty()) {
      if (this.canSubmit(panel)) {
        if (!await this.submit(panel)) return;
      } else if (!await this.discard()) return;
    }
    next();
  }
  private async discard(): Promise<boolean> {
    const generation = this.generation;
    const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy($r('app.string.v140_companion_create_unsaved_title'),
      $r('app.string.v140_companion_create_unsaved_body'), $r('app.string.v140_companion_create_discard'),
      $r('app.string.v140_companion_create_cancel'), true));
    if (!confirmed || !this.current(generation) || this.busy) return false;
    if (this.conflict !== undefined) this.adopt(this.conflict, this.target?.id ?? '');
    else this.updateTarget(this.target);
    this.conflict = undefined; this.notice = '';
    return true;
  }
  private automation(panel: ProfilePanel, id: string, checked: boolean): void {
    this.values = this.clone(panel.values); this.change(id, checked); this.confirm(panel);
  }
  private pageName(page: string): string {
    if (page === 'profile') return this.copy('v138_profile');
    if (page === 'memory') return this.copy('v138_memory');
    if (page === 'models') return this.copy('v138_models');
    if (page === 'skills') return this.copy('companion_settings_skills');
    if (page === 'permissions') return this.copy('companion_settings_permissions');
    return this.target?.title || companionRemoteText(this.editor?.display['title'], this.locale) || this.copy('v138_settings');
  }

  @Builder
  settingsRow(page: string) {
    UiListRow({ label: this.pageName(page), showChevron: true, rowEnabled: !this.busy,
      onRowClick: () => this.open(page) })
  }
  @Builder
  entry(row: ProfileEntry) {
    UiListRow({ label: row.title, detail: row.subtitle || undefined, showChevron: true,
      rowEnabled: !this.busy && !this.deviceDisabled, onRowClick: () => this.openEditor(row.resourceId) })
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
    if (this.root !== undefined) {
      GlassCard() {
        this.settingsRow('profile')
        GlassListDivider()
        this.settingsRow('memory')
        GlassListDivider()
        this.settingsRow('models')
        GlassListDivider()
        this.settingsRow('skills')
      }
      ForEach(this.root.panels.filter((panel: ProfilePanel): boolean => ['projects', 'automations', 'followUp'].includes(panel.id)),
        (panel: ProfilePanel) => {
          ForEach(panel.entries, (entry: ProfileEntry) => { GlassCard() { this.entry(entry) } }, (entry: ProfileEntry) => entry.id)
        }, (panel: ProfilePanel) => panel.id)
      GlassCard() { this.settingsRow('permissions') }
      GlassCard() {
        ForEach(this.root.panels.filter((panel: ProfilePanel): boolean => ['restart', 'resume', 'delete'].includes(panel.id)
          && panel.action !== undefined), (panel: ProfilePanel) => {
          UiListRow({ label: panel.action?.label ?? '', destructive: panel.action?.tone === 'destructive',
            rowEnabled: !this.busy && !this.deviceDisabled && !panel.action?.disabled && !(panel.id === 'delete' && this.deleteUnconfirmed),
            onRowClick: () => this.confirm(panel) })
        }, (panel: ProfilePanel) => panel.id)
      }
    }
  }
  @Builder
  entries(panel: ProfilePanel) {
    if (panel.entries.length > 0) {
      ForEach(panel.entries, (entry: ProfileEntry) => { this.entry(entry) }, (entry: ProfileEntry) => entry.id)
    } else if (panel.text) { this.note(panel.text) }
  }
  @Builder
  form(panel: ProfilePanel) {
    if (panel.action === undefined) { this.note(panel.text || this.copy('companion_settings_upgrade')) }
    else if (panel.id === 'automations' && panel.entries.length > 0) {
      if (panel.text) this.note(panel.text)
      ForEach(panel.entries.filter((entry: ProfileEntry): boolean => typeof panel.values[entry.id] === 'boolean'), (entry: ProfileEntry) => {
        Row() {
          Column() { Text(entry.title); Text(entry.subtitle).fontColor($r('app.color.text_secondary')) }
            .alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: panel.values[entry.id] === true })
            .enabled(!this.busy && !this.deviceDisabled && !panel.action?.disabled)
            .onChange((checked: boolean) => { if (checked !== panel.values[entry.id]) this.automation(panel, entry.id, checked); })
        }.width('100%').padding(12)
      }, (entry: ProfileEntry) => entry.id)
    } else {
      if (['capability', 'follow-up', 'project', 'automation'].includes(panel.id) && panel.text) this.note(panel.text)
      if (panel.id === 'models') {
        CompanionSettingsModels({ deviceId: this.deviceId, panel: panel, values: this.values,
          blocked: this.busy || this.deviceDisabled || panel.action.disabled,
          onChange: (values: ProfileValues) => { this.values = values; this.modelSelection = true; } })
      } else {
        CompanionSettingsFields({ fields: panel.action.fields, portraits: panel.portraits, values: this.values,
          blocked: this.busy || this.deviceDisabled || panel.action.disabled, onChange: (key: string, value: Object) => this.change(key, value) })
      }
      UiListRow({ label: $r('app.string.v138_save'), rowEnabled: this.canSubmit(panel) && this.dirty(),
        onRowClick: () => { void this.submit(panel); } })
    }
  }
  @Builder
  content() {
    if (this.confirmation !== undefined) {
      this.note(this.confirmation.action?.confirmation?.title ?? '')
      this.note(this.confirmation.action?.confirmation?.body || this.confirmation.action?.label || '')
      CompanionSettingsFields({ fields: this.confirmation.action?.fields ?? [], values: this.values,
        blocked: this.busy || this.deviceDisabled, onChange: (key: string, value: Object) => this.change(key, value) })
      UiListRow({ label: this.confirmation.action?.confirmation?.confirmLabel || this.confirmation.action?.label || '',
        destructive: this.confirmation.action?.tone === 'destructive', rowEnabled: this.canSubmit(this.confirmation),
        onRowClick: () => { if (this.confirmation !== undefined) void this.submit(this.confirmation, true); } })
      UiListRow({ label: $r('app.string.v140_companion_create_cancel'), onRowClick: () => { void this.leave(false); } })
    } else if (this.page === 'home') {
      this.home()
    } else if (this.page === 'skills') {
      if (this.rootPanel('skills') !== undefined) this.entries(this.rootPanel('skills')!)
      if (this.rootPanel('connections') !== undefined) this.entries(this.rootPanel('connections')!)
    } else if (this.target !== undefined) {
      if (this.page === 'profile' && (this.rootPanel('avatar')?.entries.length ?? 0) > 0) this.entries(this.rootPanel('avatar')!)
      this.form(this.target)
      if (this.page === 'editor') {
        ForEach(this.editor?.panels.filter((panel: ProfilePanel): boolean => panel.id === 'remove' && panel.action !== undefined) ?? [],
          (panel: ProfilePanel) => {
            UiListRow({ label: panel.action?.label ?? '', destructive: true, rowEnabled: !this.busy && !this.deviceDisabled && !panel.action?.disabled,
              onRowClick: () => { void this.settle(() => this.confirm(panel)); } })
          }, (panel: ProfilePanel) => panel.id)
      }
    } else if (this.editor !== undefined) {
      ForEach(companionEditorSections(this.editor.panels), (section: CompanionEditorSection) => {
        if (section.title) this.note(section.title)
        GlassCard() {
          ForEach(section.panels, (panel: ProfilePanel) => {
            if (panel.entries.length > 0) this.entries(panel)
            else if (panel.action !== undefined) {
              UiListRow({ label: panel.title || panel.action.label, showChevron: true, rowEnabled: !this.busy,
                onRowClick: () => this.updateTarget(panel) })
            } else this.note(panel.text)
          }, (panel: ProfilePanel) => panel.id)
        }
      }, (section: CompanionEditorSection) => section.key)
    } else if (!this.busy && !this.notice) this.note(this.copy('companion_settings_upgrade'))
  }

  build() {
    Column({ space: 10 }) {
      if (this.page !== 'home') {
        UiListRow({ label: this.pageName(this.page), value: $r('app.string.companion_settings_back'),
          rowEnabled: !this.busy, onRowClick: () => { void this.leave(false); } })
      }
      if (this.deviceDisabled) this.note(this.copy('v138_offline'))
      if (this.busy) LoadingProgress().width(24).height(24)
      if (this.notice) {
        this.note(this.copy(this.notice))
        if (!this.deleteUnconfirmed) UiActionButton({ label: $r('app.string.v138_workers_retry'),
          actionEnabled: !this.busy && !this.deviceDisabled, onAction: () => { void this.read(); } })
      }
      if (this.conflict !== undefined) {
        this.note(this.copy('v138_profile_changed'))
        UiActionButton({ label: $r('app.string.companion_settings_reload'), onAction: () => { void this.discard(); } })
      }
      this.content()
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
