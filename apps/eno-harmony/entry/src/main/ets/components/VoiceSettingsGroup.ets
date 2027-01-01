import { AppServices } from '../core/AppServices';
import { readTaskDetail } from '../core/tasks/TaskDetails';
import { readStr } from '../core/tasks/TaskModels';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { VoiceState } from '../core/voice-call/VoiceCallController';
import { VoiceChoice, VoiceModel, VoiceSettings, VoiceProtocol, voiceChoices, voiceSettings } from '../core/voice-call/voiceSettings';
import { UiListGroup, UiListRow } from './common/UiList';
import { UiIconButton, UiActionButton } from './common/UiActions';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from './common/UiWindowPaneSheet';
import { uiAccessibleString } from './common/UiAccessibility';
import { LocalControl, glassTint } from './common/UiSurfaceModifiers';
import { SHEET_GLASS_LEVEL } from './common/UiSurfaceTokens';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE } from './UiKit';

@Component
export struct VoiceSettingsGroup {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop @Watch('syncHosts') revision: number = 0;
  @Prop @Watch('syncVisibility') visible: boolean = false;
  hosts: () => PresenceSnapshot[] = () => [];
  @State private computers: PresenceSnapshot[] = [];
  @State private device: string = '';
  @State private settings: VoiceSettings | undefined = undefined;
  @State private failure: ResourceStr = '';
  @State private saving: boolean = false;
  @State private opened: boolean = false;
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

  aboutToAppear(): void {
    const app = AppServices.instance;
    this.offCall = app.voiceCall.subscribe((state: VoiceState): void => {
      this.calling = !['idle', 'paused', 'error'].includes(state.phase);
    });
    this.unsubscribe = app.voicePreview.subscribe((state: VoiceState): void => {
      if (!this.opened) return;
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

  private selectHost(id: string): void {
    this.close();
    this.generation++;
    this.saving = false;
    this.settings = undefined;
    this.confirmed = undefined;
    this.incomplete = false;
    this.failure = '';
    this.device = id;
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
    } finally {
      if (this.current(token)) this.saving = false;
    }
  }

  private currentVoice(): string {
    return this.settings?.selection ? readStr(this.settings.selection, 'voice') : '';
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

  private close(): void {
    this.picker++;
    this.previewTicket++;
    this.opened = false;
    this.playing = '';
    this.custom = '';
    this.previewError = '';
    this.choices = [];
    void AppServices.instance.voicePreview.end();
  }

  private async choose(): Promise<void> {
    const model = this.settings;
    if (!model?.selection || this.saving) return;
    const token = this.generation, ticket = ++this.picker;
    this.opened = true;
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
    this.close();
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
      if (ticket !== this.previewTicket || !this.opened || !app.appInForeground) return;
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

  @Builder
  private chooserBody() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.settings?.preview) {
        Text(this.calling ? $r('app.string.v171_voice_previewAfterCall') : $r('app.string.v171_voice_previewCost'))
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
      }
      if (this.previewError) {
        Text(this.previewError).fontColor($r('app.color.danger')).width('100%')
      }
      if (this.settings?.custom) {
        UiListGroup({ heading: '', headingHidden: true }) {
          TextInput({ text: this.custom, placeholder: $r('app.string.v171_voice_enterVoiceId') })
            .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode)))
            .margin(UI_SPACE_GROUP)
            .onChange((value: string): void => { this.custom = value; })
          if (this.custom.trim()) {
            Row() {
              UiListRow({ label: $r('app.string.v171_voice_useVoiceId', this.custom.trim()),
                onRowClick: (): void => this.pick(this.custom.trim()) }).layoutWeight(1)
              if (this.settings?.preview && !this.calling) { this.previewButton(this.custom.trim(), this.custom.trim()) }
            }
          }
        }
      }
      if (this.choices.length) {
        UiListGroup({ heading: '', headingHidden: true }) {
          ForEach(this.choices, (choice: VoiceChoice) => {
            Row() {
              UiListRow({ label: choice.title, detail: choice.detail,
                checkedRow: choice.id === this.currentVoice(),
                onRowClick: (): void => this.pick(choice.id) }).layoutWeight(1)
              if (this.settings?.preview && !this.calling) { this.previewButton(choice.id, choice.title) }
            }
          }, (choice: VoiceChoice): string => choice.id)
        }
      }
    }.padding(UI_SPACE_PAGE).width('100%')
  }

  @Builder
  private chooser() {
    UiWindowPaneSheet({ heading: $r('app.string.v171_voice_voiceLabel'), onRequestClose: (): void => this.close(),
      content: (): void => { this.chooserBody(); } })
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      UiListGroup({ outlined: true, heading: $r('app.string.v171_voice_hostSection'),
        footer: this.device ? $r('app.string.v171_voice_hostHint') : $r('app.string.v171_voice_noOnlineHost') }) {
        ForEach(this.computers, (host: PresenceSnapshot) => {
          UiListRow({ label: host.deviceName || host.selfName, checkedRow: this.device === host.deviceId,
            onRowClick: (): void => { if (host.deviceId !== this.device) this.selectHost(host.deviceId); } })
        }, (host: PresenceSnapshot): string => host.deviceId)
      }
      if (this.failure) {
        Text(this.failure).fontColor($r('app.color.danger')).width('100%')
        if (!this.settings) {
          UiActionButton({ label: $r('app.string.v171_voice_retry'), onAction: (): void => this.selectHost(this.device) })
        }
      }
      if (this.settings) {
        UiListGroup({ outlined: true, heading: $r('app.string.v171_voice_modeLabel') }) {
          UiListRow({ label: $r('app.string.v171_voice_modeRealtime'), checkedRow: this.settings.mode === 'realtime',
            rowEnabled: !this.saving && this.settings.hasRealtime, onRowClick: (): void => this.changeMode('realtime') })
          UiListRow({ label: $r('app.string.v171_voice_modeSpeech'), checkedRow: this.settings.mode === 'speech',
            rowEnabled: !this.saving, onRowClick: (): void => this.changeMode('speech') })
        }
        UiListGroup({ outlined: true, heading: $r('app.string.v171_voice_modelLabel') }) {
          if (!this.settings.models.length) {
            Text($r('app.string.v171_voice_defaultNone')).padding(UI_SPACE_PAGE).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          } else if (this.settings.showDefault) {
            UiListRow({ label: $r('app.string.v171_voice_followDefault'), rowEnabled: !this.saving,
              checkedRow: !this.settings.models.some((row: VoiceModel): boolean => row.selected),
              onRowClick: (): void => this.defaultModel() })
          }
          ForEach(this.settings.models, (model: VoiceModel) => {
            UiListRow({ label: model.key === 'standard' ? $r('app.string.v171_voice_realtimeTierStandard') :
              model.key === 'pro' ? $r('app.string.v171_voice_realtimeTierPro') : model.name,
              detail: model.provider, checkedRow: model.selected, rowEnabled: !this.saving,
              onRowClick: (): void => this.savePatch(model.patch) })
          }, (model: VoiceModel): string => JSON.stringify([this.settings?.mode, model]))
        }
        if (this.settings.protocols.length) {
          UiListGroup({ outlined: true, heading: $r('app.string.v171_voice_protocolLabel') }) {
            ForEach(this.settings.protocols, (protocol: VoiceProtocol) => {
              UiListRow({ label: protocol.title, checkedRow: this.settings?.selection?.['protocol'] === protocol.id,
                rowEnabled: !this.saving, onRowClick: (): void => this.savePatch(protocol.patch) })
            }, (protocol: VoiceProtocol): string => JSON.stringify(protocol))
          }
        }
        if (this.incomplete) {
          Text($r('app.string.v171_voice_speechDraftHint')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
        if (this.settings.available && this.settings.selection) {
          UiListGroup({ outlined: true, heading: '', headingHidden: true }) {
            UiListRow({ label: $r('app.string.v171_voice_voiceLabel'), showChevron: true, rowEnabled: !this.saving,
              value: this.currentVoice() || $r('app.string.v171_voice_choose'),
              onRowClick: (): void => { void this.choose(); } })
          }
        }
      }
    }.width('100%')
    .bindContentCover($$this.opened, this.chooser(), uiWindowPaneSheetOptions((): void => this.close()))
  }
}
