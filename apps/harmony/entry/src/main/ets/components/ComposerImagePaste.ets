import { pasteboard } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { saveComposerImage, discardComposerImage } from '../core/attachments/ComposerImageFiles';
import { readFileBytes } from '../core/attachments/ImagePreprocess';
import { uiToast } from './common/UiOverlay';

@Component
export struct ComposerImagePaste {
  slots: () => number = () => 0;
  insert: (path: string) => boolean = () => false;
  finish: () => void = () => {};
  @State private loading: boolean = false;
  private active: boolean = false;

  aboutToAppear(): void { this.active = true; }
  aboutToDisappear(): void { this.active = false; }

  private async materialize(record: pasteboard.PasteDataRecord, dir: string): Promise<string> {
    if (record.mimeType === pasteboard.MIMETYPE_TEXT_URI) {
      const match = record.uri.match(/\.(jpe?g|png|gif|webp)(?:[?#].*)?$/i);
      const bytes = await readFileBytes(record.uri);
      if (match) return saveComposerImage(dir, bytes, match[1].toLowerCase());
      const source = image.createImageSource(bytes);
      const converter = image.createImagePacker();
      try {
        const jpeg = await converter.packing(source, { format: 'image/jpeg', quality: 92 });
        return saveComposerImage(dir, jpeg, 'jpg');
      } finally {
        await converter.release();
        await source.release();
      }
    }
    if (record.mimeType !== pasteboard.MIMETYPE_PIXELMAP) return '';
    const packer = image.createImagePacker();
    try {
      const bytes = await packer.packing(record.pixelMap, { format: 'image/png', quality: 100 });
      return saveComposerImage(dir, bytes, 'png');
    } finally { await packer.release(); }
  }

  private async pasteImages(): Promise<void> {
    this.loading = true;
    try {
      const data = await pasteboard.getSystemPasteboard().getData();
      let added = 0;
      for (let i = 0; this.active && i < data.getRecordCount(); i++) {
        if (this.slots() <= 0) {
          uiToast(this.getUIContext(), $r('app.string.v160_detail_paste_limit'));
          return;
        }
        const path = await this.materialize(data.getRecord(i), getContext(this).cacheDir);
        if (!path) continue;
        if (!this.active || !this.insert(path)) {
          discardComposerImage(path);
          return;
        }
        added++;
      }
      if (this.active && added > 0) this.finish();
      else if (this.active) uiToast(this.getUIContext(), $r('app.string.v160_detail_paste_empty'));
    } catch (_) {
      if (this.active) uiToast(this.getUIContext(), $r('app.string.v160_detail_paste_error'));
    } finally {
      if (this.active) this.loading = false;
    }
  }

  build() {
    Row({ space: 12 }) {
      PasteButton().onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
        if (result === PasteButtonOnClickResult.SUCCESS && !this.loading) void this.pasteImages();
      })
      Text(this.loading ? $r('app.string.v160_detail_paste_loading') : $r('app.string.v160_detail_paste_title')).fontColor($r('app.color.text_primary')).fontSize('16fp')
    }.width('100%').padding({ left: 16, top: 8, bottom: 8 })
  }
}
