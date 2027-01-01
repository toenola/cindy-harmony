import { DeliveredFile, FILE_SHARE_BATCH_LIMIT } from '../../core/messages/DeliveredFiles';
import { attachmentCategoryForName } from '../../core/attachments/AttachmentFileTypes';
import { attachmentSizeLabel } from '../../core/attachments/ComposerFileCandidate';
import { RemoteMediaViewState } from '../../core/messages/RemoteMediaState';
import { UiActionButton, UiIconButton } from '../common/UiActions';
import { uiAccessibleString } from '../common/UiAccessibility';
import { UiListGroup, UiListRow } from '../common/UiList';
import { UI_FONT_CAPTION, UI_ICON_SIZE_STANDARD, UI_RADIUS_SMALL_CONTROL, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { CONVERSATION_CONTEXT_HEADER_DIVIDER } from '../common/UiSurfaceTokens';

const THUMBNAIL_SIZE: number = 36;
const ROW_MIN_HEIGHT: number = 48;

function isImageFile(file: DeliveredFile): boolean {
  return attachmentCategoryForName(file.name || file.title) === 'image';
}

interface PendingDelivery {
  files: DeliveredFile[];
  save: boolean;
}

@Component
export struct DeliveredFilesCard {
  @Require @Prop files: DeliveredFile[] = [];
  @Require @Prop thumbnailStates: Map<string, RemoteMediaViewState> = new Map();
  onOpen: (file: DeliveredFile) => void = () => {};
  onSave: (file: DeliveredFile, current: () => boolean) => Promise<boolean> = async (): Promise<boolean> => false;
  @State private activeFile: string = '';
  @Prop @Watch('runNext') offline: boolean = false;
  @State private waiting: PendingDelivery[] = [];
  @State private completed: string[] = [];
  onShare: (files: DeliveredFile[], current: () => boolean, progress: (index: number) => void) => Promise<void> =
    () => Promise.resolve();
  onExpand: (files: DeliveredFile[]) => void = () => {};
  onThumbnailError: (file: DeliveredFile) => void = () => {};
  @State private expanded: boolean = false;
  @State private sharing: boolean = false;
  @State private progress: string = '';
  @State private failed: Map<string, boolean> = new Map();
  private shareGeneration: number = 0;

  aboutToDisappear(): void {
    this.shareGeneration += 1;
    this.waiting = [];
    this.completed = [];
    this.activeFile = '';
    this.sharing = false;
    this.progress = '';
  }

  private thumbnailSource(file: DeliveredFile): string {
    return this.thumbnailStates.get(file.url)?.resolvedUrl ?? '';
  }

  private thumbnailState(file: DeliveredFile): string {
    return this.thumbnailStates.get(file.url)?.status ?? 'idle';
  }

  private detail(file: DeliveredFile): string {
    if (this.failed.has(file.url)) return this.text(this.failed.get(file.url)
      ? $r('app.string.vh_failed') : $r('app.string.v167_delivery_share_failed'));
    if (this.pendingFile(file.url)) return this.text(this.offline ? $r('app.string.v171_downloadPaused') : $r('app.string.v171_downloadWaiting'));
    if (this.completed.includes(file.url) && this.activeFile !== file.url) return this.text($r('app.string.v171_downloadReady'));
    if (this.activeFile === file.url) return this.text($r('app.string.v167_delivery_exporting'));
    const dot = file.name.lastIndexOf('.');
    const kind = file.title !== file.name ? file.name : (dot > 0 ? file.name.slice(dot + 1).toUpperCase() : '');
    const size = file.bytes > 0 ? attachmentSizeLabel(file.bytes) : '';
    return [kind, size].filter((part: string): boolean => part.length > 0).join(' · ');
  }

  private text(value: Resource): string {
    return uiAccessibleString(this.getUIContext(), value);
  }

  private batchLabel(): string {
    return this.text($r('app.string.v167_delivery_share_all')) + ' (' + this.files.length + ')'
      + (this.files.length > FILE_SHARE_BATCH_LIMIT ? ' · ZIP' : '');
  }

  private pendingFile(key: string): boolean {
    return this.waiting.some((job: PendingDelivery): boolean => (job.files.length > 1 ? 'batch' : job.files[0].url) === key);
  }

  private runNext(): void {
    if (this.offline || this.sharing || !this.waiting.length) return;
    const next = this.waiting[0];
    this.waiting = this.waiting.slice(1);
    void this.share(next.files, next.save);
  }

  private cancelDelivery(key: string): void {
    this.failed.delete(key);
    if (this.activeFile === key) {
      this.shareGeneration++;
      this.sharing = false;
      this.activeFile = '';
      this.progress = '';
    } else {
      this.waiting = this.waiting.filter((job: PendingDelivery): boolean => (job.files.length > 1 ? 'batch' : job.files[0].url) !== key);
    }
    this.runNext();
  }

  private async share(selection: DeliveredFile[], save: boolean = false): Promise<void> {
    const key = selection.length > 1 ? 'batch' : selection[0].url;
    if (this.activeFile === key || this.pendingFile(key)) return;
    for (const file of selection) this.failed.delete(file.url);
    const job: PendingDelivery = { files: selection, save };
    if (this.sharing || this.offline) {
      this.waiting = this.waiting.concat(job);
      return;
    }
    this.activeFile = key;
    const generation = ++this.shareGeneration;
    const current = (): boolean => generation === this.shareGeneration;
    let position = 0;
    this.sharing = true;
    this.progress = `1/${selection.length}`;
    try {
      if (save) {
        if (!await this.onSave(selection[0], current)) return;
      }
      else await this.onShare(selection, current, (index: number): void => {
        position = index;
        if (current()) this.progress = `${index + 1}/${selection.length}`;
      });
      if (current()) this.completed = Array.from(new Set(this.completed.concat(selection.map((file: DeliveredFile): string => file.url))));
    } catch (_error) {
      if (current() && this.offline) this.waiting = [job].concat(this.waiting);
      else if (current()) this.failed.set(selection[position].url, save);
    } finally {
      if (current()) {
        this.sharing = false;
        this.activeFile = '';
        this.progress = '';
        this.runNext();
      }
    }
  }

  private hasImages(): boolean {
    for (let i = 0; i < this.files.length; i++) {
      if (this.thumbnailStates.has(this.files[i].url) || isImageFile(this.files[i])) return true;
    }
    return false;
  }

  @Builder
  leadingSlot(file: DeliveredFile) {
    if (this.thumbnailSource(file).length > 0) {
      Image(this.thumbnailSource(file))
        .width(THUMBNAIL_SIZE)
        .height(THUMBNAIL_SIZE)
        .objectFit(ImageFit.Cover)
        .borderRadius(UI_RADIUS_SMALL_CONTROL)
        .clip(true)
        .onError(() => this.onThumbnailError(file))
    } else if (this.thumbnailStates.has(file.url) && this.thumbnailState(file) !== 'error') {
      Stack()
        .width(THUMBNAIL_SIZE)
        .height(THUMBNAIL_SIZE)
        .borderRadius(UI_RADIUS_SMALL_CONTROL)
        .backgroundColor($r('app.color.bg_chip'))
    } else {
      SymbolGlyph($r('sys.symbol.doc'))
        .fontSize(UI_ICON_SIZE_STANDARD)
        .fontColor([$r('app.color.text_secondary')])
    }
  }

  build() {
    UiListGroup({ outlined: true, heading: '', headingHidden: true }) {
      Column() {
        ForEach(this.expanded ? this.files : this.files.slice(0, 5), (file: DeliveredFile, index: number) => {
          if (index > 0) {
            Divider().strokeWidth(CONVERSATION_CONTEXT_HEADER_DIVIDER).color($r('app.color.border'))
          }
          Row() {
            Stack() {
              this.leadingSlot(file)
            }
            .width(UI_SPACE_PAGE + (this.hasImages() ? THUMBNAIL_SIZE : UI_ICON_SIZE_STANDARD))
            .height(ROW_MIN_HEIGHT)
            .padding({ left: UI_SPACE_PAGE })
            .accessibilityLevel('no-hide-descendants')
            .onClick((): void => this.onOpen(file))
            UiListRow({ label: file.title, detail: this.detail(file) || undefined, showChevron: true,
              detailError: this.failed.has(file.url), rowMinHeight: ROW_MIN_HEIGHT,
              onRowClick: (): void => this.onOpen(file) })
              .layoutWeight(1)
            UiIconButton({ label: this.text($r('app.string.v171_saveToPhone')) + ' ' + file.name,
              glyph: $r('sys.symbol.arrow_down_to_line'), actionEnabled: this.activeFile !== file.url && !this.pendingFile(file.url),
              onAction: (): void => { void this.share([file], true); } })
            if (this.activeFile === file.url || this.pendingFile(file.url)) {
              UiIconButton({ label: this.text($r('app.string.v171_cancelDownload')) + ' ' + file.name,
                glyph: $r('sys.symbol.xmark'), onAction: (): void => this.cancelDelivery(file.url) })
            } else {
              UiIconButton({ label: this.text($r('app.string.v167_delivery_share')) + ' ' + file.name,
                glyph: $r('sys.symbol.share'), onAction: (): void => { void this.share([file]); } })
            }
          }
          .width('100%')
          .padding({ right: UI_SPACE_INLINE })
        }, (file: DeliveredFile): string => JSON.stringify([file.url, file.title, file.bytes]))
        if (!this.expanded && this.files.length > 5) {
          UiActionButton({ compact: true,
            label: this.text($r('app.string.v167_delivery_show_all')) + ' (' + this.files.length + ')',
            onAction: (): void => { this.expanded = true; this.onExpand(this.files); } })
        }
        if (this.sharing) {
          Text(this.text($r('app.string.v167_delivery_exporting')) + ' ' + this.progress)
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .padding(UI_SPACE_INLINE)
        }
        if (this.activeFile === 'batch' || this.pendingFile('batch')) {
          UiActionButton({ compact: true, label: $r('app.string.v171_cancelDownload'),
            onAction: (): void => this.cancelDelivery('batch') })
        } else if (this.files.length > 1) {
          Divider().strokeWidth(CONVERSATION_CONTEXT_HEADER_DIVIDER).color($r('app.color.border'))
          UiActionButton({ compact: true, label: this.batchLabel(),
            onAction: (): void => { void this.share(this.files); } })
        }
      }
      .width('100%')
    }
  }
}
