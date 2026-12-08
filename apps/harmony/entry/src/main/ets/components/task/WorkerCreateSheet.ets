import { GlassListDivider } from '../common/GlassListDivider';
import { GlassCard } from '../common/GlassCard';
import { LocalControl } from '../common/UiSurfaceModifiers';
import { ModelProviderGroupHeading } from '../model-picker/ModelProviderGroupHeading';
import { UiPaneSheet, UiPaneSheetDetent } from '../common/UiPaneSheet';
import { LengthMetrics, SymbolGlyphModifier } from '@kit.ArkUI';
import { ComposerModelOption, modelProviderKind } from '../../core/ComposerCatalog';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { OrcaWorkerDraft, OrcaWorkerFormState, OrcaWorkerModelChoice,
  resolveOrcaWorkerFormModel } from '../../core/tasks/OrcaWorkerCreation';
import { ORCA_PERMISSION_DEFAULT, ORCA_PRESET_ROLES, ORCA_ROLE_NAME_MAX_LENGTH, OrcaWorkerPermissionDefault,
  orcaWorkerCatalogDefault, orcaWorkerChoiceFromOption, orcaWorkerErrorString, orcaWorkerOptionAvailable,
  orcaWorkerOptionForChoice, orcaWorkerOptionKey, orcaWorkerPermissionKeys, orcaWorkerRoleStarterTask,
  orcaWorkerSubmittable, parseOrcaWorkerPermissionDefault } from '../../core/tasks/OrcaWorkerFormPresentation';
import { ModelPickerListRow } from '../ModelPickerListRow';
import { uiConfirm, uiConfirmCopy, uiToast } from '../common/UiOverlay';
import { UI_FONT_ACTION, UI_FONT_CAPTION, UI_FONT_SECONDARY,
  UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';

const ROLE_CHIP_HEIGHT = 36;
const SUBMIT_HEIGHT = 50;
const TASK_MIN_HEIGHT = 88;
const TASK_MAX_HEIGHT = 160;

@Component
export struct WorkerCreateSheet {
  @Prop keyboardInset: number = 0;
  onClose: () => void = (): void => {};
  @Prop isLead: boolean = false;
  @Prop @Watch('catalogChanged') options: ComposerModelOption[] = [];
  @Prop @Watch('catalogChanged') catalogReady: boolean = false;
  @Prop leadChoice: OrcaWorkerModelChoice | null = null;
  @Prop leadAgent: string = '';
  loadRemembered: () => Promise<OrcaWorkerModelChoice | null> = (): Promise<OrcaWorkerModelChoice | null> =>
    Promise.resolve<OrcaWorkerModelChoice | null>(null);
  loadPermission: () => Promise<Object | undefined> = (): Promise<Object | undefined> =>
    Promise.resolve<Object | undefined>(undefined);
  submit: (draft: OrcaWorkerDraft) => Promise<string> = (_draft: OrcaWorkerDraft): Promise<string> =>
    Promise.resolve('');
  remember: (draft: OrcaWorkerDraft) => Promise<void> = (_draft: OrcaWorkerDraft): Promise<void> => Promise.resolve();
  onCreated: (workerSessionId: string) => void = (_workerSessionId: string): void => {};
  @State private role: string = 'developer';
  @State private customRole: boolean = false;
  @State private initialTask: string = '';
  @State private choiceKey: string = '';
  @State private modelState: string = 'loading';
  @State private modelListOpen: boolean = false;
  @State private permissionMode: string = ORCA_PERMISSION_DEFAULT;
  @State private permissionDefault: OrcaWorkerPermissionDefault = new OrcaWorkerPermissionDefault();
  @State private submitting: boolean = false;
  @State private errorText: string = '';
  private choice: OrcaWorkerModelChoice | null = null;
  private remembered: OrcaWorkerModelChoice | null = null;
  private rememberedLoaded: boolean = false;
  private taskEdited: boolean = false;
  private userPickedModel: boolean = false;
  private alive: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    void this.loadDefaults();
  }

  aboutToDisappear(): void {
    this.alive = false;
  }

  private text(name: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private async loadDefaults(): Promise<void> {
    const remembered = this.loadRemembered().catch((): OrcaWorkerModelChoice | null => null);
    const permission = this.loadPermission().catch((): Object | undefined => undefined);
    this.remembered = await remembered;
    this.permissionDefault = parseOrcaWorkerPermissionDefault(await permission);
    if (!this.alive) return;
    this.rememberedLoaded = true;
    this.resolveModel();
  }

  private catalogChanged(): void {
    if (!this.userPickedModel) this.resolveModel();
  }

  private workerOptions(): ComposerModelOption[] {
    return this.options.filter((option: ComposerModelOption): boolean => option.pickerHarness !== 'acp');
  }

  private resolveModel(): void {
    const options = this.workerOptions();
    const available = (choice: OrcaWorkerModelChoice): boolean => {
      const option = orcaWorkerOptionForChoice(options, choice);
      return option !== undefined && orcaWorkerOptionAvailable(option);
    };
    const state: OrcaWorkerFormState = resolveOrcaWorkerFormModel(this.catalogReady && this.rememberedLoaded,
      this.remembered, this.leadChoice, orcaWorkerCatalogDefault(options, this.leadAgent), available);
    const firstResolution = this.modelState === 'loading' && state.state !== 'loading';
    this.modelState = state.state;
    const option = state.state === 'ready' ? orcaWorkerOptionForChoice(options, state.choice) : undefined;
    this.choice = option === undefined ? null : state.choice;
    this.choiceKey = option === undefined ? '' : orcaWorkerOptionKey(option);
    if (firstResolution && state.state === 'unavailable') this.modelListOpen = true;
  }

  private selectedOption(): ComposerModelOption | undefined {
    if (!this.choiceKey) return undefined;
    return this.workerOptions().find((option: ComposerModelOption): boolean => orcaWorkerOptionKey(option) === this.choiceKey);
  }

  private pickModel(option: ComposerModelOption): void {
    this.userPickedModel = true;
    this.choice = orcaWorkerChoiceFromOption(option);
    this.choiceKey = orcaWorkerOptionKey(option);
    this.modelState = 'ready';
    this.modelListOpen = false;
  }

  private roleName(role: string): string {
    return ORCA_PRESET_ROLES.indexOf(role) >= 0 ? this.text('v143_ui_worker_role_' + role) : role;
  }

  private selectRole(role: string): void {
    this.customRole = false;
    this.role = role;
    if (!this.taskEdited) {
      this.initialTask = orcaWorkerRoleStarterTask(role, (value: string): string => this.text('v143_ui_worker_task_' + value));
    }
  }

  private startCustomRole(): void {
    this.customRole = true;
    this.role = '';
    if (!this.taskEdited) this.initialTask = '';
  }

  private permissionLabel(mode: string): string {
    if (mode === ORCA_PERMISSION_DEFAULT) {
      return this.permissionDefault.defaultMode
        ? this.text('v143_ui_worker_permission_follow', this.permissionLabel(this.permissionDefault.defaultMode))
        : this.text('v143_ui_worker_permission_auto');
    }
    return this.text(mode === 'bypassPermissions' ? 'v143_ui_worker_permission_full' : 'v143_ui_worker_permission_auto');
  }

  private modelLabel(): string {
    const option = this.selectedOption();
    if (option !== undefined) return option.label || option.id;
    if (this.modelState === 'loading') return '';
    return this.text(this.workerOptions().some((row: ComposerModelOption): boolean => orcaWorkerOptionAvailable(row))
      ? 'v143_ui_worker_model_unavailable' : 'v143_ui_worker_model_none');
  }

  private async confirmFullAccess(): Promise<boolean> {
    if (this.permissionMode !== 'bypassPermissions' || this.permissionDefault.canSkipFullAccessConfirmation) return true;
    return uiConfirm(this.getUIContext(), uiConfirmCopy(this.text('v143_ui_worker_full_title'),
      this.text('v143_ui_worker_full_body'), this.text('v143_ui_worker_full_confirm'),
      this.text('v143_ui_worker_full_cancel'), true));
  }

  private async create(): Promise<void> {
    const option = this.selectedOption();
    const choice = this.choice;
    if (!orcaWorkerSubmittable(this.role, option, this.submitting) || choice === null) return;
    if (!await this.confirmFullAccess() || !this.alive) return;
    const draft = new OrcaWorkerDraft();
    draft.role = this.role.trim();
    draft.initialTask = this.initialTask;
    draft.model = choice;
    draft.followPermissionDefault = this.permissionMode === ORCA_PERMISSION_DEFAULT;
    draft.permissionMode = draft.followPermissionDefault ? '' : this.permissionMode;
    draft.fullAccessConfirmed = this.permissionMode === 'bypassPermissions';
    this.submitting = true;
    this.errorText = '';
    try {
      const workerSessionId = await this.submit(draft);
      const context = this.getUIContext();
      const rememberFailed = this.text('v143_ui_worker_remember_failed');
      void this.remember(draft).catch((): void => uiToast(context, rememberFailed));
      if (this.alive) this.onCreated(workerSessionId);
    } catch (error) {
      if (!this.alive) return;
      const name = orcaWorkerErrorString(error instanceof Error ? error.message : '', this.isLead);
      this.errorText = name ? this.text(name) : '';
    } finally {
      if (this.alive) this.submitting = false;
    }
  }

  @Builder
  roleChip(label: string, selected: boolean, glyph: Resource | undefined, action: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: UI_SPACE_TIGHT }) {
        if (selected) {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(14)
            .fontColor([$r('app.color.accent')]).accessibilityLevel('no')
        } else if (glyph !== undefined) {
          SymbolGlyph(glyph).fontSize(14)
            .fontColor([$r('app.color.text_secondary')]).accessibilityLevel('no')
        }
        Text(label)
          .fontSize(UI_FONT_SECONDARY)
          .fontColor(selected ? $r('app.color.accent') : $r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .height(ROLE_CHIP_HEIGHT)
    .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP })
    .attributeModifier(new LocalControl(false, true, selected))
    .responseRegion({ x: 0, y: (ROLE_CHIP_HEIGHT - UI_TOUCH_TARGET_MIN) / 2, width: '100%', height: UI_TOUCH_TARGET_MIN })
    .enabled(!this.submitting)
    .accessibilityGroup(true)
    .accessibilityText(label)
    .accessibilitySelected(selected)
    .onClick(action)
  }

  @Builder
  roleSection() {
    Column() {
      ModelProviderGroupHeading({ title: this.text('v143_ui_worker_role_label') })
      GlassCard() {
        Column({ space: UI_SPACE_INLINE }) {
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(UI_SPACE_INLINE), cross: LengthMetrics.vp(UI_SPACE_INLINE) } }) {
            ForEach(ORCA_PRESET_ROLES, (role: string) => {
              this.roleChip(this.roleName(role), !this.customRole && this.role === role, undefined, (): void => this.selectRole(role))
            }, (role: string) => role + (!this.customRole && this.role === role ? ':on' : ''))
            if (this.customRole) {
              this.roleChip(this.text('v143_ui_worker_add_role'), true, $r('sys.symbol.plus'),
                (): void => this.startCustomRole())
            } else {
              this.roleChip(this.text('v143_ui_worker_add_role'), false, $r('sys.symbol.plus'),
                (): void => this.startCustomRole())
            }
          }
          .width('100%')
          if (this.customRole) {
            TextInput({ text: this.role, placeholder: this.text('v143_ui_worker_role_label') })
              .maxLength(ORCA_ROLE_NAME_MAX_LENGTH)
              .height(UI_TOUCH_TARGET_MIN)
              .fontSize(UI_FONT_ACTION)
              .attributeModifier(new LocalControl(true))
              .enabled(!this.submitting)
              .defaultFocus(true)
              .onChange((value: string) => { this.role = value; })
          }
        }
        .width('100%').padding(UI_SPACE_GROUP)
      }
    }
    .width('100%')
  }

  @Builder
  taskSection() {
    Column() {
      ModelProviderGroupHeading({ title: this.text('v143_ui_worker_task_label') })
      GlassCard() {
        Column() {
          TextArea({ text: this.initialTask, placeholder: this.text('v143_ui_worker_task_placeholder') })
            .width('100%')
            .constraintSize({ minHeight: TASK_MIN_HEIGHT, maxHeight: TASK_MAX_HEIGHT })
            .fontSize(UI_FONT_ACTION)
            .attributeModifier(new LocalControl(true))
            .enabled(!this.submitting)
            .onChange((value: string) => {
              this.initialTask = value;
              this.taskEdited = true;
            })
        }
        .width('100%').padding(UI_SPACE_GROUP)
      }
    }
    .width('100%')
  }

  @Builder
  settingRow(model: boolean) {
    Row({ space: UI_SPACE_INLINE }) {
      Text(model ? $r('app.string.v138_models') : this.text('v143_ui_worker_permission'))
        .fontSize(UI_FONT_ACTION)
        .fontColor($r('app.color.text_primary'))
        .flexShrink(0)
      if (model && this.modelState === 'loading' && !this.choiceKey) {
        Blank().layoutWeight(1)
        LoadingProgress().width(20).height(20).color($r('app.color.text_tertiary'))
      } else {
        Text(model ? this.modelLabel() : this.permissionLabel(this.permissionMode))
          .layoutWeight(1)
          .textAlign(TextAlign.End)
          .fontSize(UI_FONT_SECONDARY)
          .fontColor((model ? this.modelState === 'unavailable' && !this.choiceKey : this.permissionMode === 'bypassPermissions')
            ? $r('app.color.warn') : $r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      SymbolGlyph(model && this.modelListOpen ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
        .fontSize(14)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN + 4 })
    .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP })
  }

  @Builder
  modelList() {
    Column() {
      ForEach(this.workerOptions(), (option: ComposerModelOption, index: number) => {
        if (index > 0) GlassListDivider()
        ModelPickerListRow({
          modelName: option.label || option.id, providerName: option.providerName, providerKind: modelProviderKind(option),
          harness: option.pickerHarness, showConfigure: false,
          selected: orcaWorkerOptionKey(option) === this.choiceKey,
          available: orcaWorkerOptionAvailable(option) && !this.submitting,
          onPick: (): void => this.pickModel(option),
        })
      }, (option: ComposerModelOption) => orcaWorkerOptionKey(option) + (orcaWorkerOptionKey(option) === this.choiceKey ? ':on' : ''))
    }
    .width('100%')
    .padding({ bottom: UI_SPACE_TIGHT })
  }

  @Builder
  permissionMenu() {
    Menu() {
      ForEach(orcaWorkerPermissionKeys(this.permissionDefault.defaultMode), (mode: string) => {
        MenuItem({ content: this.permissionLabel(mode),
          symbolEndIcon: mode === this.permissionMode ? new SymbolGlyphModifier($r('sys.symbol.checkmark')) : undefined })
          .onClick(() => { this.permissionMode = mode; })
      }, (mode: string) => mode + (mode === this.permissionMode ? ':on' : ''))
    }
  }

  @Builder
  settingsCard() {
    Column() {
      ModelProviderGroupHeading({ title: this.text('v138_models') + ' · ' + this.text('v143_ui_worker_permission') })
      GlassCard() {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          this.settingRow(true)
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .enabled(!this.submitting && this.modelState !== 'loading')
        .accessibilityText(this.text('v143_ui_worker_model_a11y', this.modelLabel()))
        .onClick(() => { this.modelListOpen = !this.modelListOpen; })
        if (this.modelListOpen) {
          this.modelList()
        }
        Divider().strokeWidth(0.5).color($r('app.color.border')).margin({ left: UI_SPACE_GROUP })
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          this.settingRow(false)
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .enabled(!this.submitting)
        .bindMenu(this.permissionMenu())
      }
    }
    .width('100%')
  }

  @Builder
  submitButton() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: UI_SPACE_INLINE }) {
        if (this.submitting) {
          LoadingProgress().width(20).height(20).color($r('app.color.chat_cta_text'))
        }
        Text(this.text(this.isLead ? 'v143_ui_worker_create_submit' : 'v143_ui_worker_enable_title'))
          .fontSize(UI_FONT_ACTION)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.chat_cta_text'))
      }
    }
    .width('100%')
    .height(SUBMIT_HEIGHT)
    .backgroundColor($r('app.color.chat_cta'))
    .enabled(orcaWorkerSubmittable(this.role, this.selectedOption(), this.submitting))
    .opacity(orcaWorkerSubmittable(this.role, this.selectedOption(), this.submitting) || this.submitting ? 1 : 0.4)
    .onClick(() => { void this.create(); })
  }

  @Builder
  formBody() {
    Column({ space: UI_SPACE_PAGE }) {
      if (!this.isLead) {
        Text(this.text('v143_ui_worker_enable_hint'))
          .width('100%')
          .fontSize(UI_FONT_SECONDARY)
          .fontColor($r('app.color.text_secondary'))
      }
      this.roleSection()
      this.taskSection()
      this.settingsCard()
      if (this.errorText.length > 0) {
        Text(this.errorText)
          .width('100%')
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.danger'))
      }
    }
    .width('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE })
  }
  @Builder
  formFooter() {
    Column() { this.submitButton() }
      .width('100%')
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
  }

  build() {
    UiPaneSheet({
      heading: this.text(this.isLead ? 'v143_ui_worker_create_title' : 'v143_ui_worker_enable_title'),
      detent: UiPaneSheetDetent.Medium,
      canExpand: true,
      cappedAtTwoThirds: true,
      hasFooter: true,
      keyboardInset: this.keyboardInset,
      onRequestClose: this.onClose,
      content: (): void => { this.formBody(); },
      footer: (): void => { this.formFooter(); },
    })
  }

}
