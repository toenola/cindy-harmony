import { PickerController } from '@kit.MediaLibraryKit';
import { ComposerRecentPhotos } from './ComposerRecentPhotos';
import { UiActionButton, UiActionKind } from './common/UiActions';
import { UI_SPACE_INLINE } from './UiKit';
import { UiSheetActionRow } from './common/UiOverlay';

@Component
export struct ComposerAttachmentActions {
  @Prop actionEnabled: boolean = true;
  onPhotos: () => void = () => {};
  onCamera: () => void = () => {};
  onFiles: () => void = () => {};

  build() {
    Column() {
      UiSheetActionRow({ label: $r('app.string.g1_attachment_photos'), symbol: $r('sys.symbol.picture'),
        actionEnabled: this.actionEnabled, onAction: this.onPhotos })
      UiSheetActionRow({ label: $r('app.string.g1_attachment_camera'), symbol: $r('sys.symbol.camera'),
        actionEnabled: this.actionEnabled, onAction: this.onCamera })
      UiSheetActionRow({ label: $r('app.string.g1_attachment_file'), symbol: $r('sys.symbol.doc'),
        actionEnabled: this.actionEnabled, onAction: this.onFiles })
    }.width('100%')
  }
}

@Component
export struct ConversationAttachmentPicker {
  @Prop actionEnabled: boolean = true;
  @Prop remaining: number = 0;
  onPhotos: () => void = () => {};
  onCamera: () => void = () => {};
  onFiles: () => void = () => {};
  onRecent: (uris: string[]) => void = (_uris: string[]) => {};
  @State private controller: PickerController = new PickerController();
  @State private selected: string[] = [];

  build() {
    Scroll() {
      Column() {
        ComposerRecentPhotos({ controller: $controller, takePhoto: this.onCamera,
          selectImage: (uri: string): void => {
            if (this.selected.length < this.remaining && !this.selected.includes(uri)) this.selected = this.selected.concat([uri]);
          },
          deselectImage: (uri: string): void => { this.selected = this.selected.filter((value: string): boolean => value !== uri); },
        }).enabled(this.actionEnabled)
        if (this.selected.length) {
          UiActionButton({ label: $r('app.string.composer_add_selected_images', this.selected.length),
            kind: UiActionKind.Primary, actionEnabled: this.actionEnabled, onAction: (): void => this.onRecent(this.selected) })
            .margin({ bottom: UI_SPACE_INLINE })
        }
        ComposerAttachmentActions({ actionEnabled: this.actionEnabled,
          onPhotos: this.onPhotos, onCamera: this.onCamera, onFiles: this.onFiles })
      }.width('100%')
    }.width('100%').align(Alignment.TopStart)
  }
}
