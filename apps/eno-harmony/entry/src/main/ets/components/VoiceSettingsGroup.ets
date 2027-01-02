import { AppServices } from '../core/AppServices';
import { readTaskDetail } from '../core/tasks/TaskDetails';
import { readStr } from '../core/tasks/TaskModels';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { VoiceState } from '../core/voice-call/VoiceCallController';
import { VoiceChoice, VoiceModel, VoiceSettings, VoiceProtocol, voiceChoices, voiceSettings } from '../core/voice-call/voiceSettings';
import { UiIconButton, UiActionButton } from './common/UiActions';
import { uiAccessibleString } from './common/UiAccessibility';
import { uiToast } from './common/UiOverlay';
import { SETTINGS_INLINE_CHOICES } from './common/UiSurfaceTokens';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../core/settings/ReadingAppearance';
import { UI_FONT_BODY, UI_ICON_SIZE_STANDARD } from './UiKit';
import { SettingsCustomRow, SettingsNote, SettingsRow, SettingsSection, SettingsTextRow } from './settings/SettingsList';
import { SettingsScaffold } from './settings/SettingsScaffold';

type VoicePage = 'main' | 'hosts' | 'models' | 'protocols' | 'voices';

@Component
export struct VoiceSettingsGroup {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop backHidden: boolean = false;
  @Prop heading: string = '';
  onClose: () => void = () => {};
  registerBack: (handler: () => boolean) => void = (_handler: () => boolean): void => {};
  @BuilderParam localSettings: () => void = this.emptySlot;
  @Prop @Watch('syncHosts') revision: number = 0;
  @Prop @Watch('syncVisibility') visible: boolean = false;
  hosts: () => PresenceSnapshot[] = () => [];
  @State private computers: PresenceSnapshot[] = [];
  @State private device: string = '';
  @State private settings: VoiceSettings | undefined = undefined;
  @State private failure: ResourceStr = '';
  @State private saving: boolean = false;
  @State private page: VoicePage = 'main';
  @State private choices: VoiceChoice[] = [];
  @State private playing: string = '';
  @State private previewError: ResourceStr = '';
  @State private custom: string = '';
  private confirmed?: Object;
  @State private incomplete: boolean = false;
  @State private calling: boolean = false;
  private offCall?: () => void;
  private owner: string = '';
  private generation: number = 0;
  private picker: number = 0;
  private previewTicket: number = 0;
  private unsubscribe?: () => void;
  private offPush?: () => void;

  @Builder
  private emptySlot() {}

  aboutToAppear(): void {
    this.registerBack((): boolean => this.closeSubpage());
    const app = AppServices.instance;
    this.offCall = app.voiceCall.subscribe((state: VoiceState): void => {
      this.calling = !['idle', 'paused', 'error'].includes(state.phase);
    });
    this.unsubscribe = app.voicePreview.subscribe((state: VoiceState): void => {
      if (this.page !== 'voices') return;
      this.playing = state.phase === 'reading' ? state.messageId : '';
      this.previewError = state.phase === 'error' ? state.error : '';
    });
    this.offPush = app.onModulePush((device: string, channel: string, value: Object | undefined): void => {
      if ((channel === 'app-foreground' && !value) || (channel === 'link-closed' && device === this.device)) this.close();
    });
    this.syncHosts();
  }

  aboutToDisappear(): void {
    this.offCall?.();
    this.unsubscribe?.();
    this.offPush?.();
    this.generation++;
    this.close();
  }

  private syncVisibility(): void {
    if (!this.visible) this.close();
    else this.syncHosts();
  }

  private syncHosts(): void {
    const app = AppServices.instance;
    this.computers = this.hosts().filter((host: PresenceSnapshot): boolean => host.online);
    const owner = app.moduleScope;
    if (owner && owner === this.owner && this.computers.some((h: PresenceSnapshot): boolean => h.deviceId === this.device)) return;
    this.owner = owner;
    this.selectHost(this.computers[0]?.deviceId ?? '');
  }

  private closeSubpage(): boolean {
    if (this.page === 'main') return false;
    if (this.page === 'voices') this.close();
    else this.page = 'main';
    return true;
  }

  private subpageFilled(): boolean {
    if (this.page === 'hosts') return this.computers.length > 0;
    if (this.page === 'models') return !!this.settings?.models.length;
    if (this.page === 'protocols') return !!this.settings?.protocols.length;
    return this.settings?.available === true && this.settings.selection !== undefined;
  }

  private leaveEmptySubpage(): void {
    if (this.page !== 'main' && !this.subpageFilled()) this.closeSubpage();
  }

  private selectHost(id: string): void {
    this.close();
    this.generation++;
    this.saving = false;
    this.settings = undefined;
    this.confirmed = undefined;
    this.incomplete = false;
    this.failure = '';
    this.device = id;
    this.leaveEmptySubpage();
    if (id && this.owner) void this.update({ 'op': 'get-settings' });
  }

  private current(token: number): boolean {
    return token === this.generation && this.owner === AppServices.instance.moduleScope;
  }

  private async update(request: Record<string, Object>): Promise<void> {
    if (this.saving) return;
    const token = this.generation;
    this.saving = true;
    this.failure = '';
    try {
      const result = await readTaskDetail(this.device, 'device-link:voice:call', [request], (): boolean => this.current(token));
      if (!this.current(token)) return;
      this.settings = voiceSettings(result as Object);
      this.confirmed = result;
      this.incomplete = false;
    } catch (error) {
      if (!this.current(token)) return;
      if (this.confirmed) this.settings = voiceSettings(this.confirmed);
      this.incomplete = false;
      this.failure = request['op'] === 'set-settings' ? $r('app.string.v171_voice_saveFailed') :
        (error as Error).message === 'UNSUPPORTED_VOICE_SETTINGS' ?
          $r('app.string.v171_voice_hostUpgrade', this.computers.find((h: PresenceSnapshot): boolean =>
            h.deviceId === this.device)?.deviceName ?? '') : $r('app.string.v171_voice_loadFailed');
      if (this.page !== 'main') uiToast(this.getUIContext(), this.failure);
    } finally {
      if (this.current(token)) {
        this.saving = false;
        this.leaveEmptySubpage();
      }
    }
  }

  private currentVoice(): string {
    return this.settings?.selection ? readStr(this.settings.selection, 'voice') : '';
  }

  private hostName(): string {
    const host = this.computers.find((row: PresenceSnapshot): boolean => row.deviceId === this.device);
    return host ? host.deviceName || host.selfName : '';
  }

  private modelTitle(model: VoiceModel): ResourceStr {
    if (model.key === 'standard') return $r('app.string.v171_voice_realtimeTierStandard');
    return model.key === 'pro' ? $r('app.string.v171_voice_realtimeTierPro') : model.name;
  }

  private modelCount(): number {
    return this.settings!.models.length + (this.settings!.showDefault ? 1 : 0);
  }

  private modelLabel(): ResourceStr {
    const model = this.settings!.models.find((row: VoiceModel): boolean => row.selected);
    if (model) return this.modelTitle(model);
    return this.settings!.showDefault ? $r('app.string.v171_voice_followDefault') : $r('app.string.v171_voice_choose');
  }

  private protocolSelected(protocol: VoiceProtocol): boolean {
    return this.settings?.selection?.['protocol'] === protocol.id;
  }

  private protocolLabel(): ResourceStr {
    return this.settings!.protocols.find((row: VoiceProtocol): boolean => this.protocolSelected(row))?.title
      ?? $r('app.string.v171_voice_choose');
  }

  private changeMode(mode: string): void {
    if (mode === this.settings?.mode) return;
    void this.update({ 'op': 'set-settings', 'scope': 'global', 'mode': mode });
  }

  private savePatch(patch: Record<string, Object | null>): void {
    if (this.saving || !this.confirmed) return;
    const speech = patch['speechSelection'] as Record<string, Object> | undefined;
    if (speech && (!speech['voice'] || !speech['protocol'])) {
      this.incomplete = true;
      this.settings = voiceSettings(this.confirmed, speech);
      return;
    }
    const request: Record<string, Object | null> = { 'op': 'set-settings', 'scope': 'global' };
    for (const key of Object.keys(patch)) request[key] = patch[key];
    void this.update(request as Record<string, Object>);
  }

  private defaultModel(): void {
    if (this.settings?.mode === 'speech') this.savePatch({ 'speechSelection': null });
    else this.savePatch({ 'realtimeSelection': null });
  }

  private stopPreview(): void {
    this.previewTicket++;
    this.playing = '';
    this.previewError = '';
    void AppServices.instance.voicePreview.end();
  }

  private close(): void {
    this.picker++;
    if (this.page === 'voices') this.page = 'main';
    this.custom = '';
    this.choices = [];
    this.stopPreview();
  }

  private shownVoices(): VoiceChoice[] {
    const voice = this.currentVoice();
    if (!voice || this.choices.some((choice: VoiceChoice): boolean => choice.id === voice)) return this.choices;
    const current: VoiceChoice = { id: voice, title: voice };
    return [current].concat(this.choices);
  }

  private async choose(): Promise<void> {
    const model = this.settings;
    if (!model?.selection || this.saving) return;
    const token = this.generation, ticket = ++this.picker;
    this.page = 'voices';
    this.choices = model.voices;
    if (model.mode !== 'speech') return;
    const request: Record<string, Object> = { 'op': 'get-voices' };
    for (const key of ['providerId', 'agent', 'modelId', 'protocol']) {
      if (model.selection[key]) request[key] = model.selection[key];
    }
    const current = (): boolean => this.current(token) && this.picker === ticket;
    try {
      const result = await readTaskDetail(this.device, 'device-link:voice:call', [request], current);
      if (!current()) return;
      const list = voiceChoices(result as Object, this.currentVoice());
      if (list.length) this.choices = list;
    } catch {
      if (current()) this.previewError = $r('app.string.v171_voice_loadFailed');
    }
  }

  private withVoice(id: string): Record<string, Object> {
    const selection = this.settings!.selection!;
    const copy: Record<string, Object> = {};
    for (const key of Object.keys(selection)) copy[key] = selection[key];
    copy['voice'] = id;
    return copy;
  }

  private pick(id: string): void {
    const selection = this.withVoice(id);
    this.stopPreview();
    if (this.settings?.mode === 'speech') this.savePatch({ 'speechSelection': selection });
    else if (this.settings?.tier) {
      const change: Record<string, Object> = { 'voice': id };
      this.savePatch({ 'realtimeTier': this.settings.tier, 'realtimeTierVoice': change });
    } else this.savePatch({ 'realtimeSelection': selection });
  }

  private async listen(id: string): Promise<void> {
    const app = AppServices.instance;
    const ticket = ++this.previewTicket;
    if (id === this.playing) { void app.voicePreview.end(); return; }
    const device = this.device;
    this.previewError = '';
    try {
      await app.openLink(device);
      if (ticket !== this.previewTicket || this.page !== 'voices' || !app.appInForeground) return;
      await app.voicePreview.preview(device, this.withVoice(id),
        uiAccessibleString(this.getUIContext(), $r('app.string.v171_voice_previewText')));
    } catch {
      if (ticket === this.previewTicket) this.previewError = $r('app.string.v171_voice_previewFailed');
    }
  }

  @Builder
  private previewButton(id: string, title: string) {
    UiIconButton({ glyph: this.playing === id ? $r('sys.symbol.square_fill') : $r('sys.symbol.play_fill'),
      label: uiAccessibleString(this.getUIContext(), this.playing === id ? $r('app.string.v171_voice_stopPreviewVoice', title) :
        $r('app.string.v171_voice_previewVoice', title)), onAction: (): void => { void this.listen(id); } })
  }

  private canPreview(): boolean {
    return this.settings?.preview === true && !this.calling;
  }

  @Builder
  private voiceRow(id: string, title: ResourceStr, name: string, detail: string | undefined, checked: boolean | undefined) {
    if (this.canPreview()) {
      SettingsRow({ label: title, detail: detail, checkedRow: checked, rowEnabled: !this.saving, onRowClick: (): void => this.pick(id),
        accessory: (): void => this.previewButton(id, name) })
    } else {
      SettingsRow({ label: title, detail: detail, checkedRow: checked, rowEnabled: !this.saving,
        onRowClick: (): void => this.pick(id) })
    }
  }

  @Builder
  private voiceRows() {
    if (this.settings?.preview) {
      SettingsNote({ message: this.calling ? $r('app.string.v171_voice_previewAfterCall') : $r('app.string.v171_voice_previewCost') })
    }
    if (this.previewError) {
      SettingsNote({ message: this.previewError, tint: $r('app.color.danger') })
    }
    if (this.settings?.custom) {
      SettingsSection() {
        SettingsCustomRow() {
          TextInput({ text: this.custom, placeholder: $r('app.string.v171_voice_enterVoiceId') })
            .fontSize(readingFont(UI_FONT_BODY, this.readingSize))
            .onChange((value: string): void => { this.custom = value; })
        }
        if (this.custom.trim()) {
          this.voiceRow(this.custom.trim(), $r('app.string.v171_voice_useVoiceId', this.custom.trim()), this.custom.trim(),
            undefined, undefined)
        }
      }
    }
    if (this.shownVoices().length) {
      SettingsSection() {
        ForEach(this.shownVoices(), (choice: VoiceChoice) => {
          this.voiceRow(choice.id, choice.title, choice.title, choice.detail, choice.id === this.currentVoice())
        }, (choice: VoiceChoice): string => JSON.stringify([choice, choice.id === this.currentVoice()]))
      }
    }
  }

  @Builder
  private hostRows() {
    ForEach(this.computers, (host: PresenceSnapshot) => {
      SettingsRow({ label: host.deviceName || host.selfName, checkedRow: this.device === host.deviceId,
        onRowClick: (): void => { if (host.deviceId !== this.device) this.selectHost(host.deviceId); } })
    }, (host: PresenceSnapshot): string => host.deviceId)
  }

  @Builder
  private modelRows() {
    if (this.settings?.showDefault) {
      SettingsRow({ label: $r('app.string.v171_voice_followDefault'), rowEnabled: !this.saving,
        checkedRow: !this.settings.models.some((row: VoiceModel): boolean => row.selected),
        onRowClick: (): void => this.defaultModel() })
    }
    ForEach(this.settings?.models ?? [], (model: VoiceModel) => {
      SettingsRow({ label: this.modelTitle(model), detail: model.provider, checkedRow: model.selected, rowEnabled: !this.saving,
        onRowClick: (): void => this.savePatch(model.patch) })
    }, (model: VoiceModel): string => JSON.stringify([this.settings?.mode, model]))
  }

  @Builder
  private protocolRows() {
    ForEach(this.settings?.protocols ?? [], (protocol: VoiceProtocol) => {
      SettingsRow({ label: protocol.title, checkedRow: this.protocolSelected(protocol), rowEnabled: !this.saving,
        onRowClick: (): void => this.savePatch(protocol.patch) })
    }, (protocol: VoiceProtocol): string => JSON.stringify(protocol))
  }

  @Builder
  private modelSection() {
    if (!this.settings!.models.length) {
      SettingsSection({ heading: $r('app.string.v171_voice_modelLabel') }) {
        SettingsTextRow({ message: $r('app.string.v171_voice_defaultNone') })
      }
    } else if (this.modelCount() > SETTINGS_INLINE_CHOICES) {
      SettingsSection() {
        SettingsRow({ label: $r('app.string.v171_voice_modelLabel'), value: this.modelLabel(), chevron: true,
          rowEnabled: !this.saving, onRowClick: (): void => { this.page = 'models'; } })
      }
    } else {
      SettingsSection({ heading: $r('app.string.v171_voice_modelLabel') }) {
        this.modelRows()
      }
    }
  }

  @Builder
  private protocolSection() {
    if (this.settings!.protocols.length > SETTINGS_INLINE_CHOICES) {
      SettingsSection() {
        SettingsRow({ label: $r('app.string.v171_voice_protocolLabel'), value: this.protocolLabel(), chevron: true,
          rowEnabled: !this.saving, onRowClick: (): void => { this.page = 'protocols'; } })
      }
    } else if (this.settings!.protocols.length) {
      SettingsSection({ heading: $r('app.string.v171_voice_protocolLabel') }) {
        this.protocolRows()
      }
    }
  }

  @Builder
  private draftHint() {
    if (this.incomplete) {
      SettingsNote({ message: $r('app.string.v171_voice_speechDraftHint') })
    }
  }

  @Builder
  private failureNotice() {
    if (this.failure) {
      SettingsNote({ message: this.failure, tint: $r('app.color.danger') })
      if (!this.settings) {
        UiActionButton({ label: $r('app.string.v171_voice_retry'), fullWidth: true,
          onAction: (): void => this.selectHost(this.device) })
      }
    }
  }

  @Builder
  private updatingMark() {
    if (this.saving) {
      LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
        .accessibilityText($r('app.string.usage_loading'))
    }
  }

  @Builder
  private computerSettings() {
    SettingsSection({ heading: $r('app.string.v171_voice_modeLabel') }) {
      SettingsRow({ label: $r('app.string.v171_voice_modeRealtime'), checkedRow: this.settings?.mode === 'realtime',
        rowEnabled: !this.saving && this.settings?.hasRealtime === true, onRowClick: (): void => this.changeMode('realtime') })
      SettingsRow({ label: $r('app.string.v171_voice_modeSpeech'), checkedRow: this.settings?.mode === 'speech',
        rowEnabled: !this.saving, onRowClick: (): void => this.changeMode('speech') })
    }
    this.modelSection()
    this.protocolSection()
    this.draftHint()
    if (this.settings?.available && this.settings.selection) {
      SettingsSection() {
        SettingsRow({ label: $r('app.string.v171_voice_voiceLabel'), chevron: true, rowEnabled: !this.saving,
          value: this.currentVoice() || $r('app.string.v171_voice_choose'),
          onRowClick: (): void => { void this.choose(); } })
      }
    }
  }

  @Builder
  private mainContent() {
    SettingsSection({ heading: $r('app.string.v171_voice_hostSection'),
      footer: this.device ? $r('app.string.v171_voice_hostHint') : undefined }) {
      if (!this.computers.length) {
        SettingsTextRow({ message: $r('app.string.v171_voice_noOnlineHost') })
      } else if (this.computers.length > SETTINGS_INLINE_CHOICES) {
        SettingsRow({ label: $r('app.string.v171_voice_hostSection'), value: this.hostName(), chevron: true,
          onRowClick: (): void => { this.page = 'hosts'; } })
      } else {
        this.hostRows()
      }
    }
    this.failureNotice()
    if (this.settings) {
      this.computerSettings()
    }
    this.localSettings()
  }

  private subpageHeading(): Resource {
    if (this.page === 'hosts') return $r('app.string.v171_voice_hostSection');
    if (this.page === 'models') return $r('app.string.v171_voice_modelLabel');
    return this.page === 'protocols' ? $r('app.string.v171_voice_protocolLabel') : $r('app.string.v171_voice_voiceLabel');
  }

  @Builder
  private subpageContent() {
    this.failureNotice()
    this.draftHint()
    if (this.page === 'voices') {
      this.voiceRows()
    } else {
      SettingsSection() {
        if (this.page === 'hosts') {
          this.hostRows()
        } else if (this.page === 'models') {
          this.modelRows()
        } else {
          this.protocolRows()
        }
      }
    }
  }

  build() {
    Stack() {
      SettingsScaffold({ heading: this.heading, backHidden: this.backHidden, goBack: (): void => this.onClose(),
        content: (): void => this.mainContent() })
        .visibility(this.page === 'main' ? Visibility.Visible : Visibility.Hidden)
        .accessibilityLevel(this.page === 'main' ? 'auto' : 'no-hide-descendants')
      if (this.page !== 'main') {
        SettingsScaffold({ heading: this.subpageHeading(), goBack: (): void => { this.closeSubpage(); },
          trailing: (): void => this.updatingMark(), content: (): void => this.subpageContent() })
      }
    }.width('100%').height('100%')
  }
}
