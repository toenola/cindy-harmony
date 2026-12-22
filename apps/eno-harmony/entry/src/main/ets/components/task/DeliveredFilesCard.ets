import { DeliveredFile, FILE_SHARE_BATCH_LIMIT } from '../../core/messages/DeliveredFiles';
import { attachmentSizeLabel } from '../../core/attachments/ComposerFileCandidate';
import { UiActionButton, UiIconButton } from '../common/UiActions';
import { uiAccessibleString } from '../common/UiAccessibility';
import { UiListGroup, UiListRow } from '../common/UiList';
import { UI_FONT_CAPTION, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { CONVERSATION_CONTEXT_HEADER_DIVIDER } from '../common/UiSurfaceTokens';

@Component
export struct DeliveredFilesCard {
  @Require @Prop files: DeliveredFile[] = [];
  onOpen: (file: DeliveredFile) => void = () => {};
  onShare: (files: DeliveredFile[], current: () => boolean, progress: (index: number) => void) => Promise<void> =
    () => Promise.resolve();
  @State private expanded: boolean = false;
  @State private sharing: boolean = false;
  @State private progress: string = '';
  @State private failed: string = '';
  private shareGeneration: number = 0;

  aboutToDisappear(): void {
    this.shareGeneration += 1;
    this.sharing = false;
    this.progress = '';
  }

  private detail(file: DeliveredFile): string {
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

  private async share(selection: DeliveredFile[]): Promise<void> {
    if (this.sharing) return;
    const generation = ++this.shareGeneration;
    const current = (): boolean => generation === this.shareGeneration;
    let position = 0;
    this.sharing = true;
    this.failed = '';
    this.progress = `1/${selection.length}`;
    try {
      await this.onShare(selection, current, (index: number): void => {
        position = index;
        if (current()) this.progress = `${index + 1}/${selection.length}`;
      });
    } catch (_error) {
      if (current()) this.failed = selection[position].name;
    } finally {
      if (current()) {
        this.sharing = false;
        this.progress = '';
      }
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
            UiListRow({ label: file.title, detail: this.detail(file) || undefined, showChevron: true,
              onRowClick: (): void => this.onOpen(file) })
              .layoutWeight(1)
            UiIconButton({ label: this.text($r('app.string.v167_delivery_share')) + ' ' + file.name,
              glyph: $r('sys.symbol.share'), actionEnabled: !this.sharing,
              onAction: (): void => { void this.share([file]); } })
          }
          .width('100%')
          .padding({ right: UI_SPACE_INLINE })
        }, (file: DeliveredFile): string => JSON.stringify([file.url, file.title, file.bytes]))
        if (!this.expanded && this.files.length > 5) {
          UiActionButton({ compact: true,
            label: this.text($r('app.string.v167_delivery_show_all')) + ' (' + this.files.length + ')',
            onAction: (): void => { this.expanded = true; } })
        }
        if (this.failed.length > 0) {
          Text(this.failed + ' · ' + this.text($r('app.string.v167_delivery_share_failed')))
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.danger'))
            .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_INLINE })
        }
        if (this.sharing) {
          Text(this.text($r('app.string.v167_delivery_exporting')) + ' ' + this.progress)
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .padding(UI_SPACE_INLINE)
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
