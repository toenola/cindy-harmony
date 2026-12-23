import { SymbolGlyphModifier } from '@kit.ArkUI';
import { AppServices } from '../../core/AppServices';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { dispatchSnapshot, memberChange, OrcaMemberChange, OrcaMemberIdentity } from '../../core/tasks/OrcaAssignment';
import { OrcaWorker } from '../../core/tasks/OrcaCollaboration';
import { OrcaExecutionDevice, OrcaMemberAction, OrcaTeamCopy, OrcaTeamGroup, orcaCanAddToGroup, orcaEffortLabel,
  orcaExecutionSession, orcaMemberActionEnabled, orcaMemberActions, orcaMemberArchiveName, orcaMemberName,
  orcaMemberPermissionKey, orcaMemberProject, orcaMemberRole, orcaOtherComputers, orcaTeamColumns, orcaTeamGroups,
  orcaTeamMembers, orcaTeamRows, orcaWorkerStatusKey, parseOrcaExecutionDevices } from '../../core/tasks/OrcaTeam';
import { ORCA_ROLE_NAME_MAX_LENGTH } from '../../core/tasks/OrcaWorkerFormPresentation';
import { readTaskDetail } from '../../core/tasks/TaskDetails';
import { RemoteSession, safeErrorMessage } from '../../core/tasks/TaskModels';
import { usageModelName } from '../../core/usage/UsageHistory';
import { GlassCard } from '../common/GlassCard';
import { UiActionButton, UiIconButton, UiSheetPrimaryButton } from '../common/UiActions';
import { UiListGroup, UiListRow } from '../common/UiList';
import { uiConfirm, uiConfirmCopy, uiMenuOptions, uiToast } from '../common/UiOverlay';
import { UiPaneSheet } from '../common/UiPaneSheet';
import { UiInlineError } from '../common/UiStatus';
import { glassTint, LocalControl } from '../common/UiSurfaceModifiers';
import { SHEET_GLASS_LEVEL } from '../common/UiSurfaceTokens';
import { ModelProviderGroupHeading } from '../model-picker/ModelProviderGroupHeading';
import { getSystemFontSizeScale, UI_COLOR_MODE_STORAGE_KEY, UI_FONT_ACTION, UI_FONT_CAPTION, UI_FONT_SECONDARY,
  UI_RADIUS_PILL, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';

const TEAM_TASK_MIN_HEIGHT = 120;
const TEAM_TASK_MAX_HEIGHT = 220;
const TEAM_STATUS_DOT = 6;

class OrcaMemberFace {
  name: string = '';
  role: string = '';
  model: string = '';
  project: string = '';
  permission: string = '';
  statusKey: string = 'v138_idle';
  status: string = '';
  actions: OrcaMemberAction[] = [];
  enabled: OrcaMemberAction[] = [];
}

function memberStatusColor(key: string): Resource {
  if (key === 'v138_error') return $r('app.color.danger');
  if (key === 'v138_needs_interaction') return $r('app.color.warn');
  if (key === 'teammate_activity_running') return $r('app.color.accent');
  return key === 'v138_done' ? $r('app.color.success') : $r('app.color.text_tertiary');
}

function memberActionLabel(action: OrcaMemberAction): Resource {
  if (action === 'update') return $r('app.string.v167_team_edit');
  if (action === 'dispatch') return $r('app.string.v167_team_dispatch');
  if (action === 'model') return $r('app.string.v167_team_model');
  return action === 'idle' ? $r('app.string.v160_task_idle') : $r('app.string.v160_task_archive');
}

function memberActionGlyph(action: OrcaMemberAction): Resource {
  if (action === 'update') return $r('sys.symbol.square_and_pencil');
  if (action === 'dispatch') return $r('sys.symbol.paperplane');
  if (action === 'model') return $r('sys.symbol.slider_horizontal_2');
  return action === 'idle' ? $r('sys.symbol.moon') : $r('sys.symbol.archivebox');
}

@Component
struct OrcaMemberCard {
  @Prop face: OrcaMemberFace = new OrcaMemberFace();
  @Prop menuEnabled: boolean = true;
  onOpen: () => void = (): void => {};
  onAction: (action: OrcaMemberAction) => void = (_action: OrcaMemberAction): void => {};
  @State private menuOpen: boolean = false;

  private spoken(): string {
    return [this.face.name, this.face.role, this.face.status, this.face.model, this.face.project, this.face.permission]
      .filter((part: string): boolean => part.length > 0).join(' · ');
  }

  @Builder
  private actionItem(action: OrcaMemberAction) {
    MenuItem({ symbolStartIcon: new SymbolGlyphModifier(memberActionGlyph(action)), content: memberActionLabel(action) })
      .enabled(this.face.enabled.includes(action))
      .onClick(() => { this.menuOpen = false; this.onAction(action); })
  }

  @Builder
  private actionMenu() {
    Menu() {
      MenuItemGroup() {
        ForEach(this.face.actions.filter((action: OrcaMemberAction): boolean => action !== 'archive'),
          (action: OrcaMemberAction) => { this.actionItem(action) },
          (action: OrcaMemberAction): string => action + String(this.face.enabled.includes(action)))
      }
      MenuItemGroup() {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier(memberActionGlyph('archive')), content: memberActionLabel('archive') })
          .contentFontColor($r('app.color.danger'))
          .onClick(() => { this.menuOpen = false; this.onAction('archive'); })
      }
    }
  }

  @Builder
  private caption(text: string) {
    Text(text).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
      .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  @Builder
  private details() {
    Column({ space: UI_SPACE_TIGHT }) {
      Text(this.face.name).fontSize(UI_FONT_ACTION).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).width('100%')
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ right: UI_TOUCH_TARGET_MIN - UI_SPACE_GROUP })
      Row({ space: UI_SPACE_TIGHT }) {
        Row().width(TEAM_STATUS_DOT).height(TEAM_STATUS_DOT).borderRadius(UI_RADIUS_PILL)
          .backgroundColor(memberStatusColor(this.face.statusKey)).flexShrink(0)
        Text(this.face.status).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).layoutWeight(1)
      }.width('100%').padding({ right: UI_TOUCH_TARGET_MIN - UI_SPACE_GROUP })
      if (this.face.role) { this.caption(this.face.role) }
      if (this.face.model) { this.caption(this.face.model) }
      if (this.face.project) { this.caption(this.face.project) }
      if (this.face.permission) { this.caption(this.face.permission) }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_GROUP)
    .focusable(false).accessibilityLevel('no-hide-descendants')
  }

  build() {
    GlassCard() {
      Stack({ alignContent: Alignment.TopEnd }) {
        Button() { this.details() }
          .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL)
          .width('100%').padding(0).backgroundColor(Color.Transparent)
          .accessibilityLevel('yes').accessibilityText(this.spoken())
          .onClick(() => this.onOpen())
        Column() {
          UiIconButton({ glyph: $r('sys.symbol.ellipsis_circle'),
            label: harmonyV12String(this.getUIContext().getHostContext(), 'home_list_more'),
            actionEnabled: this.menuEnabled, onAction: (): void => { this.menuOpen = true; } })
        }
        .bindMenu(this.menuOpen, this.actionMenu(), uiMenuOptions(() => { this.menuOpen = false; }, Placement.BottomRight))
      }.width('100%')
    }
  }
}

@Component
export struct OrcaTeamSheet {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  device: string = '';
  session: RemoteSession = new RemoteSession();
  @Prop @Watch('syncMembers') workers: OrcaWorker[] = [];
  @Prop modelNames: string[] = [];
  @Prop loadState: string = '';
  onReload: () => void = (): void => {};
  @Prop leadModel: string = '';
  @Prop leadEffort: string = '';
  @Prop ownerDevice: string = '';
  @Prop canAdd: boolean = false;
  @Prop keyboardInset: number = 0;
  @Prop @Watch('dismiss') closeSignal: number = 0;
  onClose: () => void = (): void => {};
  onOpenMember: (worker: OrcaWorker, model: boolean) => void = (_worker: OrcaWorker, _model: boolean): void => {};
  onAddMember: (deviceId: string, name: string) => void = (_deviceId: string, _name: string): void => {};
  @State private members: OrcaWorker[] = [];
  @State private computers: OrcaExecutionDevice[] = [];
  @State private computersReady: boolean = false;
  @State private taskFacts: string = '';
  @State private paneWidth: number = 0;
  @State private ownWorkers: OrcaWorker[] = [];
  @State private ownLoadState: string = '';
  @State private mode: string = 'list';
  @State private selected: string = '';
  @State private role: string = '';
  @State private label: string = '';
  @State private baseline: OrcaMemberIdentity = new OrcaMemberIdentity();
  @State private assignment: string = '';
  @State private notice: string = '';
  @State private busy: boolean = false;
  @State private menuOpen: boolean = false;
  private readonly copy: OrcaTeamCopy = (key: string, ...args: Array<string | number>): string =>
    harmonyV12String(this.getUIContext().getHostContext(), key, ...args);
  private alive: boolean = false;
  private epoch: number = 0;
  private reading: boolean = false;
  private readQueued: boolean = false;
  private detachWorkers?: () => void;
  private detachTasks?: () => void;
  private detachStatus?: () => void;

  aboutToAppear(): void {
    this.alive = true;
    const app = AppServices.instance;
    this.epoch = app.auth.sessionEpoch;
    this.syncMembers();
    if (!this.isLead()) {
      this.detachWorkers = app.orca.onChanged((device: string, lead: string): void => {
        if (device === this.device && lead === this.leadId()) void this.loadOwn();
      });
    }
    this.detachTasks = app.tasks.onChanged((): void => this.syncTaskFacts());
    this.detachStatus = app.onStatus((status: string): void => {
      if (status !== 'online') return;
      if (!this.isLead()) void this.loadOwn();
      this.loadComputers();
    });
    this.reload();
    this.loadComputers();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.detachWorkers?.();
    this.detachTasks?.();
    this.detachStatus?.();
  }

  private isLead(): boolean { return this.session.orcaRole === 'lead'; }

  private leadId(): string { return this.isLead() ? this.session.id : this.session.orcaLeadSessionId; }

  private current(): boolean { return this.alive && this.epoch === AppServices.instance.auth.sessionEpoch; }

  private visibleMembers(rows: OrcaWorker[]): OrcaWorker[] {
    return orcaTeamMembers(rows).filter((row: OrcaWorker): boolean => this.isLead() || row.sessionId === this.session.id);
  }

  private member(id: string): OrcaWorker | undefined {
    return this.members.find((row: OrcaWorker): boolean => row.id === id);
  }

  private execution(row: OrcaWorker): RemoteSession | undefined {
    return orcaExecutionSession(row, this.device, this.leadId(),
      AppServices.instance.tasks.findSessionById(row.sessionId, row.deviceId));
  }

  private awaiting(row: OrcaWorker): boolean {
    return AppServices.instance.tasks.getLiveActivity(row.sessionId, row.deviceId)?.phase === 'needs-interaction';
  }

  private syncTaskFacts(): void {
    const facts: string[] = [JSON.stringify(this.otherIds(''))];
    for (const group of orcaTeamGroups(this.device, this.members, AppServices.instance.tasks.deviceList)) {
      facts.push(JSON.stringify([group.deviceId, group.name, group.online]));
    }
    for (const row of this.members) {
      const session = this.execution(row);
      facts.push(JSON.stringify([row.id, this.awaiting(row), session?.permissionMode ?? '', session?.workspaceKind ?? '',
        session?.workingDir ?? '', session?.projectDir ?? '']));
    }
    const next = JSON.stringify(facts);
    if (next !== this.taskFacts) this.taskFacts = next;
  }

  private syncMembers(): void {
    this.members = this.visibleMembers(this.isLead() ? this.workers : this.ownWorkers);
    this.syncTaskFacts();
    if (!this.selected) return;
    const row = this.member(this.selected);
    if (row !== undefined) {
      this.followLatest(row);
      return;
    }
    this.showList();
    uiToast(this.getUIContext(), this.copy('v160_task_removed'));
  }

  private followLatest(row: OrcaWorker): void {
    const roleKept = this.role === this.baseline.role;
    const labelKept = this.label === this.baseline.label;
    if (roleKept) this.role = row.role;
    if (labelKept) this.label = row.label;
    this.baseline = new OrcaMemberIdentity(roleKept ? row.role : this.baseline.role, labelKept ? row.label : this.baseline.label);
  }

  private identityChange(row: OrcaWorker): OrcaMemberChange {
    return memberChange(new OrcaMemberIdentity(this.role, this.label), this.baseline, new OrcaMemberIdentity(row.role, row.label));
  }

  private reload(): void {
    if (this.isLead()) this.onReload();
    else void this.loadOwn();
  }

  private listState(): string { return this.isLead() ? this.loadState : this.ownLoadState; }

  private async loadOwn(): Promise<void> {
    if (this.reading) { this.readQueued = true; return; }
    this.reading = true;
    this.ownLoadState = 'loading';
    try {
      const rows = await AppServices.instance.orca.list(this.device, this.leadId(), this.epoch);
      if (!this.current()) return;
      this.ownWorkers = rows;
      this.ownLoadState = 'ready';
      this.syncMembers();
    } catch (_error) {
      if (this.current()) this.ownLoadState = 'error';
    } finally {
      this.reading = false;
      if (this.readQueued) {
        this.readQueued = false;
        if (this.current()) void this.loadOwn();
      }
    }
  }

  private loadComputers(): void {
    if (this.isLead() && this.canAdd && this.ownerDevice) void this.readComputers();
  }

  private async readComputers(): Promise<void> {
    try {
      const reply = await readTaskDetail(this.ownerDevice, 'maker:orca:execution-devices', [], (): boolean => this.current());
      if (!this.current()) return;
      this.computers = parseOrcaExecutionDevices(reply);
      this.computersReady = true;
      this.syncTaskFacts();
    } catch (error) {
      if (this.current() && !safeErrorMessage(error as Error).includes('CHANNEL_NOT_ALLOWED')) {
        uiToast(this.getUIContext(), this.copy('v160_task_devices_error'));
      }
    }
  }

  private groups(_facts: string): OrcaTeamGroup[] {
    const groups = orcaTeamGroups(this.device, this.members, AppServices.instance.tasks.deviceList);
    return this.isLead() ? groups : groups.filter((group: OrcaTeamGroup): boolean => group.members.length > 0);
  }

  private group(id: string): OrcaTeamGroup {
    return this.groups(this.taskFacts).find((group: OrcaTeamGroup): boolean => group.deviceId === id) ?? new OrcaTeamGroup();
  }

  private others(): OrcaExecutionDevice[] {
    const presences = AppServices.instance.tasks.deviceList;
    return orcaOtherComputers(orcaTeamGroups(this.device, this.members, presences), this.computers, presences);
  }

  private otherIds(_facts: string): string[] {
    return this.others().map((device: OrcaExecutionDevice): string => device.deviceId);
  }

  private computerName(id: string): string {
    return this.computers.find((device: OrcaExecutionDevice): boolean => device.deviceId === id)?.name ?? '';
  }

  private groupName(id: string): string {
    return this.group(id).name || this.copy(id === this.device ? 'v160_task_lead_device' : 'v167_team_unknown_device');
  }

  private groupIds(): string[] {
    return this.groups(this.taskFacts).map((group: OrcaTeamGroup): string => group.deviceId);
  }

  private memberRows(id: string): string[][] {
    return orcaTeamRows(this.group(id).members, this.columns())
      .map((row: OrcaWorker[]): string[] => row.map((member: OrcaWorker): string => member.id));
  }

  private columns(): number { return orcaTeamColumns(this.paneWidth, getSystemFontSizeScale()); }

  private modelText(row: OrcaWorker): string {
    const names = AppServices.instance.modelDisplayNames;
    const agent = row.agentKind === 'cc' ? 'claude-code' : row.agentKind;
    const read = (provider: string): string => names.read(row.deviceId, provider, agent, row.modelId)
      || names.read(this.device, provider, agent, row.modelId);
    const listed = this.modelNames[this.workers.findIndex((worker: OrcaWorker): boolean => worker.id === row.id)] ?? '';
    return [row.modelRouteName || listed || read(row.providerId) || read('') || usageModelName(row.modelId), orcaEffortLabel(row.effort, this.copy)]
      .filter((part: string): boolean => part.length > 0).join(' · ');
  }

  private face(id: string, _facts: string): OrcaMemberFace {
    const face = new OrcaMemberFace();
    const row = this.member(id);
    if (row === undefined) return face;
    const lead = AppServices.instance.tasks.findSessionById(this.leadId(), this.device);
    const execution = this.execution(row);
    const permission = orcaMemberPermissionKey(row, execution);
    face.name = orcaMemberName(row, this.members, this.copy);
    face.role = row.botName ? orcaMemberRole(row, this.copy) : '';
    face.model = this.modelText(row);
    face.project = orcaMemberProject(row, lead, execution, this.copy);
    face.permission = permission ? this.copy('v167_team_permission', this.copy(permission)) : '';
    const online = this.group(row.deviceId).online;
    face.statusKey = online ? orcaWorkerStatusKey(row, this.awaiting(row)) : 'v138_offline';
    face.status = this.copy(face.statusKey);
    face.actions = orcaMemberActions(this.isLead());
    face.enabled = face.actions.filter((action: OrcaMemberAction): boolean => orcaMemberActionEnabled(action, row, online));
    return face;
  }

  private showList(): void {
    this.mode = 'list';
    this.selected = '';
    this.notice = '';
    this.getUIContext().getFocusController().clearFocus();
  }

  private dismiss(): void {
    if (this.menuOpen) this.menuOpen = false;
    else if (this.mode !== 'list') this.showList();
    else this.onClose();
  }

  private act(action: OrcaMemberAction, id: string): void {
    const row = this.member(id);
    if (row === undefined || this.busy) return;
    if (action === 'model') { this.onOpenMember(row, true); return; }
    if (action === 'update' || action === 'dispatch') {
      this.selected = id;
      this.role = row.role;
      this.label = row.label;
      this.baseline = new OrcaMemberIdentity(row.role, row.label);
      this.assignment = '';
      this.notice = '';
      this.mode = action;
      return;
    }
    void this.apply(action, row);
  }

  private async confirmed(action: string, row: OrcaWorker): Promise<boolean> {
    const context = this.getUIContext();
    if (action === 'end') {
      return uiConfirm(context, uiConfirmCopy(this.copy('v167_team_end_title'), this.copy('v167_team_end_body'),
        this.copy('v167_team_end_confirm'), this.copy('v167_team_end_cancel'), true));
    }
    if (action === 'archive') {
      const computer = row.executionDeviceName || this.copy('v167_team_unknown_device');
      const body = !row.remote ? this.copy('v167_team_archive_body') : row.worktreeBranch
        ? this.copy('v167_team_archive_remote_worktree', computer) : this.copy('v167_team_archive_remote', computer);
      return uiConfirm(context, uiConfirmCopy(
        this.copy('v167_team_archive_title', orcaMemberArchiveName(row, this.members, this.copy)), body,
        this.copy('v167_team_archive_confirm'), this.copy('v167_team_archive_cancel'), true));
    }
    if (action === 'dispatch') {
      if (!AppServices.instance.orca.assignmentUnconfirmed(this.device, this.leadId(), this.epoch, row, this.assignment.trim())) return true;
      return uiConfirm(context, uiConfirmCopy(this.copy('v167_team_dispatch_again_title'),
        this.copy('v167_team_dispatch_again_body', orcaMemberName(row, this.members, this.copy)),
        this.copy('v167_team_dispatch_again_confirm'), this.copy('v160_task_cancel')));
    }
    return uiConfirm(context, uiConfirmCopy(this.copy('v160_task_idle'), orcaMemberName(row, this.members, this.copy),
      this.copy('v160_task_idle'), this.copy('v160_task_cancel'), true));
  }

  private failureText(action: string, message: string): string {
    if (message === 'v160_task_unknown') return this.copy(message);
    if (action !== 'update') return this.copy('v160_action_failed');
    if (message.includes('DUPLICATE_LABEL')) return this.copy('v167_team_label_duplicate', this.label.trim().toLowerCase());
    return this.copy(message.includes('WORKER_STATE_CHANGED') ? 'v167_team_label_locked' : 'v167_team_save_failed');
  }

  private async dispatch(row: OrcaWorker): Promise<void> {
    const app = AppServices.instance;
    const session = app.tasks.findSessionById(this.session.id, this.device) ?? this.session;
    await app.orca.dispatch(this.device, this.leadId(), this.epoch, row, this.assignment.trim(), (previous: number): number =>
      dispatchSnapshot(app.messages.getMessages(session.id, this.device), session,
        app.messages.hasMore(session.id, this.device), previous, Date.now(), Math.floor(Math.random() * 0x7fffffff)),
      (): boolean => this.current());
  }

  private async apply(action: string, row: OrcaWorker): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.notice = '';
    const app = AppServices.instance;
    try {
      let patch: Record<string, Object> = {};
      if (action === 'update') patch = this.identityChange(row).patch;
      else if (!await this.confirmed(action, row)) return;
      if (!this.current()) return;
      if (action === 'dispatch') await this.dispatch(row);
      else await app.orca.manage(this.device, this.leadId(), row, action, patch, (): boolean => this.current());
      if (!this.current()) return;
      if (action === 'end' || (action === 'archive' && !this.isLead())) {
        await app.tasks.loadSession(this.device, this.session.id);
        if (this.current()) this.onClose();
        return;
      }
      if (action === 'update' || action === 'dispatch') this.showList();
    } catch (error) {
      if (!this.current()) return;
      const text = this.failureText(action, safeErrorMessage(error as Error));
      if (this.mode === 'list') uiToast(this.getUIContext(), text);
      else this.notice = text;
    } finally {
      this.busy = false;
    }
  }

  private labelValid(): boolean {
    const label = this.label.trim();
    return !label || /^[a-z0-9_-]+$/i.test(label);
  }

  private formReady(): boolean {
    const row = this.member(this.selected);
    if (row === undefined || this.busy) return false;
    if (this.mode === 'dispatch') {
      return orcaMemberActionEnabled('dispatch', row, this.group(row.deviceId).online) && this.assignment.trim().length > 0;
    }
    const change = this.identityChange(row);
    return this.labelValid() && !change.conflict && Object.keys(change.patch).length > 0;
  }

  private identityConflict(): boolean {
    const row = this.member(this.selected);
    return row !== undefined && this.identityChange(row).conflict;
  }

  private heading(): string {
    const row = this.member(this.selected);
    if (this.mode === 'list' || row === undefined) return this.copy('v167_team_members');
    return this.copy(this.mode === 'update' ? 'v167_team_edit' : 'v167_team_dispatch')
      + ' · ' + orcaMemberName(row, this.members, this.copy);
  }

  private summary(): string {
    const computers = this.groupIds().length;
    const members = this.members.length;
    return this.copy(computers === 1 ? 'v167_team_computers_one' : 'v167_team_computers_other', computers)
      + ' · ' + this.copy(members === 1 ? 'v167_team_count_one' : 'v167_team_count_other', members);
  }

  @Builder
  private teamMenu() {
    Menu() {
      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.xmark')), content: $r('app.string.v160_task_end') })
        .contentFontColor($r('app.color.danger'))
        .onClick(() => { this.menuOpen = false; void this.apply('end', new OrcaWorker()); })
    }
  }

  @Builder
  private headerMenu() {
    if (this.mode === 'list' && this.isLead()) {
      Column() {
        UiIconButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: this.copy('home_list_more'),
          actionEnabled: !this.busy, onAction: (): void => { this.menuOpen = true; } })
      }
      .bindMenu(this.menuOpen, this.teamMenu(), uiMenuOptions(() => { this.menuOpen = false; }, Placement.BottomRight))
    }
  }

  @Builder
  private leadCard() {
    GlassCard() {
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.copy('v167_team_lead', this.session.title)).fontSize(UI_FONT_ACTION).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).width('100%')
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text([this.leadModel, this.leadEffort].filter((part: string): boolean => part.length > 0).join(' · '))
          .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).width('100%')
        Text(this.groupName(this.device)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).width('100%')
      }
      .width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_GROUP)
      .accessibilityGroup(true)
    }
  }

  @Builder
  private computerSection(id: string) {
    Column({ space: UI_SPACE_INLINE }) {
      ModelProviderGroupHeading({ title: this.groupName(id),
        computer: this.copy(this.group(id).online ? 'v167_team_online' : 'v167_team_offline') })
      ForEach(this.memberRows(id), (ids: string[]) => {
        Row({ space: UI_SPACE_INLINE }) {
          ForEach(ids, (memberId: string) => {
            Column() {
              OrcaMemberCard({ face: this.face(memberId, this.taskFacts), menuEnabled: !this.busy,
                onOpen: (): void => {
                  const row = this.member(memberId);
                  if (row !== undefined) this.onOpenMember(row, false);
                },
                onAction: (action: OrcaMemberAction): void => this.act(action, memberId) })
            }.layoutWeight(1)
          }, (memberId: string): string => memberId)
          if (ids.length < this.columns()) { Column().layoutWeight(1) }
        }.width('100%').alignItems(VerticalAlign.Top)
      }, (ids: string[]): string => ids.join('|'))
      if (this.canAdd && this.isLead() && orcaCanAddToGroup(this.group(id), this.computers)) {
        UiActionButton({ label: this.copy('v167_team_add'), actionEnabled: !this.busy && this.group(id).online,
          onAction: (): void => this.onAddMember(id === this.device ? '' : id, this.groupName(id)) })
      }
    }.width('100%')
  }

  @Builder
  private otherComputers() {
    if (this.otherIds(this.taskFacts).length > 0) {
      UiListGroup({ heading: this.copy('v167_team_another'), footer: this.copy('v167_team_another_hint') }) {
        Column() {
          ForEach(this.otherIds(this.taskFacts), (id: string) => {
            UiListRow({ label: this.computerName(id) || this.copy('v167_team_unknown_device'), showChevron: true, rowEnabled: !this.busy,
              onRowClick: (): void => this.onAddMember(id, this.computerName(id)) })
          }, (id: string): string => JSON.stringify([id, this.computerName(id)]))
        }
      }
    } else if (this.computersReady && this.groupIds().length === 1) {
      Text(this.copy('v167_team_only_computer')).fontSize(UI_FONT_CAPTION)
        .fontColor($r('app.color.text_secondary')).width('100%')
        .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP })
    }
  }

  @Builder
  private listBody() {
    Column({ space: UI_SPACE_PAGE }) {
      if (this.isLead()) {
        Text(this.summary()).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
      }
      if (this.listState() === 'error') {
        UiInlineError({ message: this.copy('v138_workers_error'), actionLabel: this.copy('v138_workers_retry'),
          onAction: (): void => this.reload() })
      }
      if (this.isLead()) { this.leadCard() }
      if (this.members.length === 0) {
        if (this.listState() === 'loading') {
          Text(this.copy('v138_workers_loading')).fontSize(UI_FONT_SECONDARY)
            .fontColor($r('app.color.text_secondary')).width('100%')
        } else if (this.listState() !== 'error') {
          Text(this.copy('v167_team_empty')).fontSize(UI_FONT_SECONDARY)
            .fontColor($r('app.color.text_secondary')).width('100%')
        }
      }
      ForEach(this.groupIds(), (id: string) => { this.computerSection(id) }, (id: string): string => id)
      if (this.isLead() && this.canAdd) { this.otherComputers() }
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  private field(text: string, hint: string, onChange: (value: string) => void) {
    TextInput({ text: text, placeholder: hint })
      .maxLength(ORCA_ROLE_NAME_MAX_LENGTH)
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .fontSize(UI_FONT_ACTION)
      .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode)))
      .enabled(!this.busy)
      .accessibilityText(hint)
      .onChange(onChange)
  }

  @Builder
  private updateBody() {
    Column({ space: UI_SPACE_INLINE }) {
      Column() {
        ModelProviderGroupHeading({ title: this.copy('v160_task_role') })
        GlassCard() {
          Column() { this.field(this.role, this.copy('v160_task_role'), (value: string): void => { this.role = value; }) }
            .width('100%').padding(UI_SPACE_GROUP)
        }
      }.width('100%')
      Column() {
        ModelProviderGroupHeading({ title: this.copy('v160_task_member_label') })
        GlassCard() {
          Column() { this.field(this.label, this.copy('v160_task_member_label'), (value: string): void => { this.label = value; }) }
            .width('100%').padding(UI_SPACE_GROUP)
        }
      }.width('100%')
      if (!this.labelValid()) { UiInlineError({ message: this.copy('v167_team_label_invalid') }) }
      if (this.identityConflict()) { UiInlineError({ message: this.copy('v167_team_identity_conflict') }) }
    }.width('100%')
  }

  @Builder
  private dispatchBody() {
    GlassCard() {
      Column() {
        TextArea({ text: this.assignment, placeholder: this.copy('v160_task_assignment') })
          .width('100%')
          .constraintSize({ minHeight: TEAM_TASK_MIN_HEIGHT, maxHeight: TEAM_TASK_MAX_HEIGHT })
          .fontSize(UI_FONT_ACTION)
          .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode)))
          .enabled(!this.busy)
          .accessibilityText(this.copy('v160_task_assignment'))
          .onChange((value: string) => { this.assignment = value; })
      }.width('100%').padding(UI_SPACE_GROUP)
    }
  }

  @Builder
  private sheetBody() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.notice) { UiInlineError({ message: this.notice }) }
      if (this.mode === 'update') {
        this.updateBody()
      } else if (this.mode === 'dispatch') {
        this.dispatchBody()
      } else {
        this.listBody()
      }
    }
    .width('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_PAGE })
    .onAreaChange((_old: Area, area: Area) => { this.paneWidth = Number(area.width); })
  }

  @Builder
  private sheetFooter() {
    if (this.mode !== 'list') {
      Column() {
        UiSheetPrimaryButton({ label: this.copy(this.mode === 'update' ? 'v160_task_save' : 'v160_task_dispatch'),
          actionEnabled: this.formReady(), onAction: (): void => {
            const row = this.member(this.selected);
            if (row !== undefined) void this.apply(this.mode, row);
          } })
      }.width('100%').padding(UI_SPACE_PAGE)
    }
  }

  build() {
    UiPaneSheet({ heading: this.heading(),
      hasFooter: this.mode !== 'list', keyboardInset: this.keyboardInset,
      onRequestClose: (): void => this.dismiss(),
      headerAction: (): void => { this.headerMenu(); },
      content: (): void => { this.sheetBody(); },
      footer: (): void => { this.sheetFooter(); } })
  }
}
