import { router } from '@kit.ArkUI';
import { UiActionButton, UiActionKind, UiIconButton, UiSheetPrimaryButton } from '../common/UiActions';
import { GlassListDivider } from '../common/GlassListDivider';
import { UiCard, UiListRow } from '../common/UiList';
import { UiSegmented } from '../common/UiSegmented';
import { UiEmptyState, UiInlineError } from '../common/UiStatus';
import { UI_FONT_TITLE_S, UI_FONT_LIST_TITLE, UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_PAGE, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { SharedTasksStore } from '../../core/shared-tasks/SharedTasksStore';
import { UnavailableSharedTasksHost, SharedTaskDetail, SharedTaskItem, SharedTaskMember } from '../../core/shared-tasks/SharedTaskModels';
import { SharedTaskAccess } from '../../core/shared-tasks/SharedTaskAccess';
import { SharedTaskLabels } from './SharedTaskStrings';

/** A management surface; the original task screen owns messages, queue and composer. */
@Component
export struct SharedTasksPanel {
  store: SharedTasksStore = new SharedTasksStore(new UnavailableSharedTasksHost());
  labels: SharedTaskLabels = new SharedTaskLabels();
  ownerDeviceId: string = '';
  ownerSessionId: string = '';
  initialInvitation: string = '';
  onClose: () => void = (): void => {};
  onOpenGuest: (access: SharedTaskAccess) => void = (): void => {};
  onCopy: (invitation: string) => Promise<void> = async (): Promise<void> => {};
  private transportIssue(): Resource | string {
    switch (this.issue) {
      case 'host-offline': return $r('app.string.v151_shared_host_offline');
      case 'connection-failed': return $r('app.string.v171_shared_connection_failed');
      case 'agent-net-update': return $r('app.string.v151_shared_update');
      case 'agent-net-required': return $r('app.string.v151_shared_required');
      case 'legacy-blocked': return $r('app.string.v151_shared_legacy_blocked');
      case 'agent-net-identity': return $r('app.string.v151_shared_identity');
      default: return this.labels.issue(this.issue);
    }
  }

  private needsConnectionSettings(): boolean {
    return this.issue === 'agent-net-required' || this.issue === 'legacy-blocked' || this.issue === 'agent-net-identity';
  }

  @State private loading: boolean = false;
  @State private loaded: boolean = false;
  @State private busy: boolean = false;
  @State private issue: string = '';
  @State private ended: boolean = false;
  @State private invitation: string = '';
  @State private detail: SharedTaskDetail | null = null;
  @State private ownedRows: SharedTaskItem[] = [];
  @State private joinedRows: SharedTaskItem[] = [];

  private syncStore(): void {
    this.loading = this.store.loading;
    this.loaded = this.store.loaded;
    this.busy = this.store.busy;
    this.issue = this.store.issue;
    this.ended = this.store.ended;
    this.invitation = this.store.invitation;
    this.detail = this.store.detail;
    this.ownedRows = this.store.owned();
    this.joinedRows = this.store.joined();
  }
  @State private tabOwned: boolean = true;
  @State private input: string = '';
  @State private joinOpen: boolean = false;
  @State private selected: boolean = false;
  private unsubscribe: (() => void) | null = null;
  private lastAccess: SharedTaskAccess | null = null;
  aboutToAppear(): void {
    this.unsubscribe = this.store.onChanged((): void => {
      this.syncStore();
      if (this.store.access && this.lastAccess !== this.store.access) {
        this.lastAccess = this.store.access; this.store.setTaskVisible(true); this.onOpenGuest(this.store.access);
      }
    });
    // An explicit incoming link only prefills the form; joining still requires the button.
    if (this.initialInvitation) { this.input = this.initialInvitation; this.joinOpen = true; }
    if (this.ownerDeviceId && this.ownerSessionId) { this.selected = true; this.store.selectOwnerTask(this.ownerDeviceId, this.ownerSessionId); }
    this.store.setVisible(true);
    this.syncStore();
  }
  aboutToDisappear(): void { this.unsubscribe?.(); this.unsubscribe = null; this.store.setVisible(false); this.input = ''; this.joinOpen = false; }
  private confirm(title: string, action: () => void): void {
    void uiConfirm(this.getUIContext(), uiConfirmCopy(title, this.labels.confirmBody, this.labels.confirm, this.labels.cancel, true)).then((confirmed: boolean): void => { if (confirmed) action(); });
  }
  build() {
    Column({ space: UI_SPACE_GROUP }) {
      Row({ space: 4 }) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.labels.back, onAction: (): void => {
          if (this.selected && !this.ownerSessionId) { this.selected = false; this.store.showList(); }
          else this.onClose();
        } })
        Text(this.labels.title).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        UiIconButton({
          glyph: $r('sys.symbol.arrow_clockwise'), label: this.labels.refresh,
          actionEnabled: !this.loading && !this.busy,
          onAction: (): void => { void this.store.refresh(true); },
        })
        UiIconButton({
          glyph: $r('sys.symbol.plus'), label: this.labels.join,
          actionEnabled: !this.busy,
          onAction: (): void => { this.joinOpen = !this.joinOpen; this.input = ''; },
        })
      }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 4, right: UI_SPACE_PAGE })
      Column({ space: UI_SPACE_GROUP }) {
        if (!this.selected) {
          UiSegmented({
            labels: [this.labels.owned, this.labels.joined],
            selectedIndex: this.tabOwned ? 0 : 1,
            onSelectionChange: (index: number): void => { this.tabOwned = index === 0; },
          }).width('100%')
        }
        if (this.issue) {
          UiInlineError({ message: this.transportIssue(),
            actionLabel: this.needsConnectionSettings() ? $r('app.string.v151_shared_connection_settings') : this.labels.refresh,
            onAction: !this.loading && !this.busy ? (): void => {
              if (this.needsConnectionSettings()) {
                router.pushUrl({ url: 'pages/SettingsPage', params: { connection: true } });
              } else {
                void this.store.refresh(true);
              }
            } : undefined,
          })
        }
        if (this.loading || this.busy) {
          LoadingProgress().width(24).height(24).color($r('app.color.text_secondary'))
        }
        if (this.joinOpen) {
          TextArea({ text: this.input, placeholder: this.labels.invitation }).height(100).maxLength(8192).enabled(!this.busy)
            .onChange((value: string): void => { this.input = value; })
          Row({ space: UI_SPACE_INLINE }) {
            UiActionButton({ label: this.labels.cancel, onAction: (): void => { this.input = ''; this.joinOpen = false; } })
            UiActionButton({ label: this.labels.join, kind: UiActionKind.Primary, actionEnabled: !this.busy && !!this.input.trim(),
              onAction: (): void => {
                void this.store.join(this.input).then((): void => { if (this.store.access) { this.input = ''; this.joinOpen = false; } });
              } })
          }.width('100%').justifyContent(FlexAlign.End)
        }
        if (this.selected && this.detail) {
          Text(this.detail.title).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            .width('100%')
          UiCard({ inset: 0, outlined: true }) {
            UiListRow({ label: this.labels.open, showChevron: true, rowEnabled: !this.busy,
              onRowClick: (): void => { if (this.detail) void this.store.open(this.detail.sharedTaskId); } })
            if (this.store.isOwner()) {
              GlassListDivider({ start: UI_SPACE_PAGE })
              UiListRow({ label: this.labels.invite, rowEnabled: !this.busy, onRowClick: (): void => { void this.store.invite(); } })
              if (this.invitation) {
                GlassListDivider({ start: UI_SPACE_PAGE })
                UiListRow({ label: this.labels.copy, onRowClick: (): void => {
                  void this.onCopy(this.invitation).catch((): void => { this.store.issue = 'failed'; this.syncStore(); });
                } })
              }
            }
          }
          if (this.store.isOwner()) {
            Text(this.labels.members).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
              .width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
            List() {
              if ((this.detail?.guests ?? []).length > 0) {
                ListItem() {
                  UiCard({ inset: 0, outlined: true }) {
                    ForEach(this.detail?.guests ?? [], (member: SharedTaskMember, index: number) => {
                      if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
                      Row({ space: UI_SPACE_INLINE }) {
                        Text(member.displayName).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
                          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        UiActionButton({ label: this.labels.remove, kind: UiActionKind.Danger, compact: true, actionEnabled: !this.busy,
                          onAction: (): void => this.confirm(this.labels.remove, (): void => { void this.store.remove(member.memberId); }) })
                      }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
                      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_TIGHT })
                    }, (member: SharedTaskMember, index: number): string => index + ':' + member.memberId)
                  }
                }
              }
            }.layoutWeight(1).width('100%')
            UiCard({ inset: 0, outlined: true }) {
              UiListRow({ label: this.labels.stop, destructive: true, rowEnabled: !this.busy,
                onRowClick: (): void => this.confirm(this.labels.stop, (): void => { void this.store.closeSharing(); }) })
            }
          } else {
            UiCard({ inset: 0, outlined: true }) {
              UiListRow({ label: this.labels.leave, destructive: true, rowEnabled: !this.busy,
                onRowClick: (): void => this.confirm(this.labels.leave, (): void => { void this.store.leave(); }) })
            }
          }
        } else if (this.selected && this.ownerSessionId && !this.ended && !this.issue) {
          UiSheetPrimaryButton({ label: this.labels.share, actionEnabled: !this.busy && this.loaded,
            onAction: (): void => { void this.store.start(); } })
        } else if (!this.selected) {
          if (this.loaded && !this.issue && !this.loading &&
            (this.tabOwned ? this.ownedRows : this.joinedRows).length === 0) {
            UiEmptyState({ heading: this.labels.empty })
          }
          List() {
            if ((this.tabOwned ? this.ownedRows : this.joinedRows).length > 0) {
              ListItem() {
                UiCard({ inset: 0, outlined: true }) {
                  ForEach(this.tabOwned ? this.ownedRows : this.joinedRows, (item: SharedTaskItem, index: number) => {
                    if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
                    Row({ space: UI_SPACE_TIGHT }) {
                      Text(item.title).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
                      UiActionButton({ label: this.labels.manage, compact: true,
                        onAction: (): void => { this.selected = true; this.store.select(item.sharedTaskId); } })
                      UiActionButton({ label: this.labels.open, kind: UiActionKind.Primary, compact: true, actionEnabled: !this.busy,
                        onAction: (): void => { void this.store.open(item.sharedTaskId); } })
                    }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
                    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_TIGHT })
                  }, (item: SharedTaskItem, index: number): string => index + ':' + item.sharedTaskId)
                }
              }
            }
          }.layoutWeight(1).width('100%')
        }
      }.width('100%').constraintSize({ maxWidth: 680 }).layoutWeight(1).padding(UI_SPACE_PAGE)
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
