import { i18n } from '@kit.LocalizationKit';
import { AppServices } from '../../core/AppServices';
import { companionLocale } from '../../core/tasks/CompanionCreate';
import { CompanionMemoryController, CompanionMemoryHandle,
  CompanionMemoryState } from '../../core/tasks/CompanionMemory';
import { ProfileEntry, ProfileField, ProfilePanel } from '../../core/tasks/CompanionProfile';
import { MEMORY_TITLE_MAX, validateMemoryDraft } from '../../core/messages/MakerMemoryEntry';
import { GlassCard } from '../common/GlassCard';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiListGroup, UiListRow } from '../common/UiList';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';

@Component
export struct CompanionMemoryPage {
  @Require @Prop @Watch('bindPage') deviceId: string = '';
  @Require @Prop @Watch('bindPage') listResourceId: string = '';
  @Prop @Watch('bindPage') collectionId: string = 'teammates';
  @Prop @Watch('bindPage') resourceKind: string = 'bot';
  @Prop @Watch('bindPage') binding: string = '';
  @Require @Prop botName: string = '';
  @Require @Prop @Watch('onlineChanged') online: boolean = false;
  @Prop memoryEnabled: boolean = true;
  @Require registerHandle: (handle: CompanionMemoryHandle | undefined) => void = (): void => {};
  onStatusChange: (dirty: boolean, busy: boolean) => void = (): void => {};
  @State private state: CompanionMemoryState = new CompanionMemoryState();
  private controller?: CompanionMemoryController;
  private mounted: boolean = false;
  private locale: string = companionLocale(i18n.System.getSystemLocale());

  aboutToAppear(): void {
    this.mounted = true;
    this.bindPage();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.controller?.dispose();
    this.controller = undefined;
    this.registerHandle(undefined);
  }

  private bindPage(): void {
    if (!this.mounted) return;
    this.controller?.dispose();
    this.state = new CompanionMemoryState();
    const app = AppServices.instance;
    const ownerScope = app.catalogOwnerScope;
    this.controller = new CompanionMemoryController(this.state,
      (device, channel, request, current) => app.invokeOwnedModule(device, channel, [request], undefined,
        (): boolean => current() && app.catalogOwnerScope === ownerScope),
      this.deviceId, this.collectionId, this.resourceKind, this.listResourceId, this.locale,
      (): boolean => this.online,
      (): Promise<boolean> => uiConfirm(this.getUIContext(), uiConfirmCopy($r('app.string.companion_mem_unsaved_title'),
        $r('app.string.companion_mem_unsaved_body'), $r('app.string.companion_mem_discard'),
        $r('app.string.v151_memory_cancel'), true)),
      (): void => this.onStatusChange(this.controller?.dirty ?? false, this.controller?.busy ?? false));
    this.registerHandle(this.controller);
    this.onStatusChange(false, false);
    this.controller.onOnline();
  }

  private onlineChanged(): void {
    this.controller?.onOnline();
  }

  private groups(): ProfilePanel[] {
    return this.state.list?.panels.filter((panel: ProfilePanel): boolean =>
      panel.primitive === 'list' && panel.entries.length > 0) ?? [];
  }

  private searchPanel(): ProfilePanel | undefined {
    return this.state.list?.panels.find((panel: ProfilePanel): boolean => panel.primitive === 'search');
  }

  private editBlocked(): boolean {
    return this.state.busy || !this.online || this.state.saveState === 'conflict';
  }

  private validation(): string {
    return validateMemoryDraft(this.state.title, this.state.body);
  }

  private fieldLabel(id: string): string {
    return this.state.detail?.form?.action?.fields.find((field: ProfileField): boolean => field.id === id)?.label ?? '';
  }

  private date(timestamp: number | undefined, withTime: boolean = false): string {
    if (timestamp === undefined || !Number.isFinite(timestamp)) return '';
    const date = new Date(timestamp);
    if (Number.isNaN(date.getTime())) return '';
    const day = date.toDateString() === new Date().toDateString()
      ? this.getUIContext().getHostContext()?.resourceManager.getStringSync($r('app.string.companion_mem_today').id) ?? ''
      : date.toLocaleDateString(this.locale, { month: 'short', day: 'numeric' });
    return withTime ? `${day} ${date.toLocaleTimeString(this.locale, { hour: '2-digit', minute: '2-digit' })}` : day;
  }

  private async confirmRemove(): Promise<void> {
    const detail = this.state.detail;
    if (detail === null) return;
    const controller = this.controller;
    const action = detail.remove?.action;
    if (controller === undefined || action === undefined) return;
    const confirm = action.confirmation;
    if (await uiConfirm(this.getUIContext(), uiConfirmCopy(confirm?.title || action.label, confirm?.body ?? '',
      confirm?.confirmLabel || action.label, $r('app.string.v151_memory_cancel'), true))
      && this.controller === controller) {
      await controller.remove(detail);
    }
  }

  @Builder
  private note(label: ResourceStr, error: boolean = false) {
    Text(label).width('100%').fontSize(UI_FONT_SECONDARY)
      .fontColor(error ? $r('app.color.danger') : $r('app.color.text_secondary'))
  }

  @Builder
  private retry() {
    this.note($r('app.string.companion_mem_load_failed'), true)
    UiListRow({ label: $r('app.string.v151_memory_retry'), rowEnabled: this.online,
      onRowClick: (): void => this.controller?.retry() })
  }

  @Builder
  private loading() {
    LoadingProgress().width(28).height(28).accessibilityText($r('app.string.v151_memory_loading'))
  }

  @Builder
  private listPage() {
    if (!this.memoryEnabled) {
      this.note($r('app.string.companion_mem_disabled'))
    }
    if (this.state.receipt) {
      this.note(this.state.receipt)
    }
    if (this.searchPanel() !== undefined && (this.groups().length > 0 || this.state.query.length > 0)) {
      Search({ value: this.state.query, placeholder: this.searchPanel()?.placeholder || $r('app.string.companion_mem_search') })
        .accessibilityText($r('app.string.companion_mem_search')).width('100%')
        .onChange((query: string): void => this.controller?.setQuery(query))
    }
    if (this.state.listFailed) {
      this.retry()
    } else if (this.state.list === null) {
      if (this.online) {
        this.loading()
      }
    } else if (this.groups().length > 0) {
      ForEach(this.groups(), (group: ProfilePanel) => {
        UiListGroup({ heading: `${group.title} ${group.count ?? group.entries.length}` }) {
          ForEach(group.entries, (entry: ProfileEntry) => {
            UiListRow({ label: entry.title, value: this.date(entry.timestamp), detail: entry.subtitle || undefined,
              showChevron: true, onRowClick: (): void => { void this.controller?.open(entry.resourceId); } })
          }, (entry: ProfileEntry): string => JSON.stringify(entry))
        }
      }, (group: ProfilePanel): string => JSON.stringify([group.id, group.title, group.count, group.entries]))
    } else {
      this.note(this.state.query.trim() ? $r('app.string.companion_mem_no_results') : $r('app.string.companion_mem_empty'))
    }
  }

  @Builder
  private details() {
    GlassCard() {
      Column({ space: UI_SPACE_INLINE }) {
        Text(this.state.detail?.title ?? '').fontSize(UI_FONT_TITLE_S).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
        if (this.state.detail?.kind) {
          Text(this.state.detail?.kind ?? '').width('100%').fontSize(UI_FONT_SECONDARY)
            .fontColor($r('app.color.text_secondary'))
        }
        if (Number.isFinite(this.state.detail?.timestamp ?? NaN)) {
          Text($r('app.string.companion_mem_updated', this.date(this.state.detail?.timestamp, true)))
            .width('100%').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
        Text(this.state.detail?.body ?? '').width('100%').fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          .copyOption(CopyOptions.LocalDevice)
      }
      .width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_PAGE)
    }
    if (this.state.deleteFailed) {
      this.note($r('app.string.companion_mem_delete_failed'), true)
    }
    if (this.state.detail?.form?.action !== undefined || this.state.detail?.remove?.action !== undefined) {
      UiListGroup({ heading: '', headingHidden: true }) {
        if (this.state.detail?.form?.action !== undefined) {
          UiListRow({ label: $r('app.string.companion_mem_edit'),
            rowEnabled: !this.state.busy && this.online && this.state.detail?.form?.action?.disabled === false,
            onRowClick: (): void => this.controller?.edit() })
        }
        if (this.state.detail?.remove?.action !== undefined) {
          UiListRow({ label: this.state.detail?.remove?.action?.label ?? '', destructive: true,
            rowEnabled: !this.state.busy && this.online && this.state.detail?.remove?.action?.disabled === false,
            onRowClick: (): void => { void this.confirmRemove(); } })
        }
      }
    }
  }

  @Builder
  private detailPage() {
    if (this.state.receipt) {
      this.note(this.state.receipt)
    }
    if (this.state.changed) {
      this.note($r('app.string.companion_mem_changed', this.botName), true)
    }
    if (this.state.missing) {
      this.note($r('app.string.companion_mem_missing'), true)
    } else if (this.state.detailFailed) {
      this.retry()
    } else if (this.state.detail === null) {
      this.loading()
    } else {
      this.details()
    }
  }

  @Builder
  private editPage() {
    if (this.state.missing) {
      this.note($r('app.string.companion_mem_missing'), true)
    }
    if (this.state.saveState === 'conflict') {
      UiListGroup({ heading: $r('app.string.companion_mem_changed', this.botName) }) {
        Text(this.state.latest?.body ?? '').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .copyOption(CopyOptions.LocalDevice).maxLines(8).textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE }).width('100%')
        UiListRow({ label: $r('app.string.companion_mem_use_latest'), rowEnabled: !this.state.busy,
          onRowClick: (): void => this.controller?.useLatest() })
        UiListRow({ label: $r('app.string.companion_mem_keep_mine'), rowEnabled: this.online && !this.state.busy,
          onRowClick: (): void => { void this.controller?.keepMine(); } })
      }
    }
    GlassCard() {
      Column({ space: UI_SPACE_INLINE }) {
        Text(this.fieldLabel('title')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        TextInput({ text: this.state.title }).maxLength(MEMORY_TITLE_MAX).width('100%').enabled(!this.editBlocked())
          .accessibilityText(this.fieldLabel('title'))
          .onChange((title: string): void => this.controller?.change(title, this.state.body))
        Text(this.fieldLabel('body')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        TextArea({ text: this.state.body }).width('100%').constraintSize({ minHeight: 144, maxHeight: 384 })
          .enabled(!this.editBlocked()).accessibilityText(this.fieldLabel('body'))
          .onChange((body: string): void => this.controller?.change(this.state.title, body))
        if (this.validation() === 'too-long') {
          this.note($r('app.string.companion_mem_too_long'), true)
        } else if (this.validation() === 'required') {
          this.note($r('app.string.companion_mem_required'))
        }
        if (this.state.saveState === 'saving') {
          this.loading()
        } else if (this.state.saveState === 'saved') {
          this.note(this.state.receipt || $r('app.string.companion_mem_saved'))
        } else if (this.state.saveState === 'error') {
          this.note($r('app.string.companion_mem_save_failed'), true)
        }
      }
      .width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_PAGE)
    }
    UiActionButton({ label: $r('app.string.companion_mem_done'), kind: UiActionKind.Primary,
      actionEnabled: !this.editBlocked() && (!(this.controller?.dirty ?? false) || !this.validation()),
      onAction: (): void => { void this.controller?.done(); } })
      .alignSelf(ItemAlign.End)
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.state.view === 'list') {
        this.listPage()
      } else if (this.state.view === 'detail') {
        this.detailPage()
      } else {
        this.editPage()
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding({ top: UI_SPACE_INLINE, bottom: UI_SPACE_PAGE })
  }
}
