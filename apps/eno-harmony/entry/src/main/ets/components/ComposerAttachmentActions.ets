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
