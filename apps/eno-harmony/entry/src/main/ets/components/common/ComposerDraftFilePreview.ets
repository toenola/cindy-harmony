import { PaneSheetScrollConnection, paneSheetScroll } from './PaneSheetScroll';
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { presignGet } from '../../core/attachments/AttachmentUpload';
import { parseAttachmentOssRef } from '../../core/attachments/AttachmentOssRef';
import { ComposerFile } from '../../core/attachments/ComposerAttachmentItems';
import { loadTextAttachmentPreview } from '../../core/files/TextAttachmentPreview';
import { attachmentSizeLabel } from '../../core/attachments/ComposerFileCandidate';
import { AppServices } from '../../core/AppServices';
import { RelayRoute } from '../../core/device-link/RelayRoute';
import { isTextFileReference } from '../../core/files/FileReference';
import { exceedsAgentNetFileLimit } from '../../core/files/InlineFile';
import { WorkdirDownload } from '../../core/files/WorkdirDownload';
import { attachmentPreviewKind } from '../../core/chat/groupCards';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../UiKit';
import { UiSheetActionRow, uiToast } from './UiOverlay';
import { FileMediaPlayer } from './FileMediaPlayer';
import { PagedTextDocument } from './PagedTextDocument';
import { TextPreviewPages } from '../../core/files/TextPreviewPages';

export interface DraftFileSource {
  url: string;
  mimeType: string;
  size: number;
}

@Component
export struct ComposerDraftFilePreview {
  sheetScroll?: PaneSheetScrollConnection;
  private readonly previewScroller: Scroller = new Scroller();
  @Require file: ComposerFile;
  resolve?: (file: ComposerFile) => Promise<DraftFileSource>;
  @State private loading: boolean = true;
  @State private failed: boolean = false;
  @State private overLimit: boolean = false;
  @State private saving: boolean = false;
  @State private media: string = '';
  @State private text: string = '';
  @State private truncated: boolean = false;
  @State private pages: TextPreviewPages | null = null;
  @State private fileBytes: number = 0;
  private handle?: fileIo.File;
  private alive: boolean = false;
  private authEpoch: number = 0;
  private routeGeneration: number = 0;

  aboutToAppear(): void {
    this.alive = true;
    this.authEpoch = AppServices.instance.auth.sessionEpoch;
    this.routeGeneration = RelayRoute.instance.generation;
    this.fileBytes = this.file.size;
    void this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
    if (this.handle) fileIo.closeSync(this.handle);
    this.pages?.release();
    this.pages = null;
  }

  private current(): boolean {
    return this.alive && AppServices.instance.auth.sessionEpoch === this.authEpoch
      && RelayRoute.instance.generation === this.routeGeneration;
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private async resolveSource(): Promise<DraftFileSource> {
    const file = this.file;
    if (file.pickerUri) {
      return { url: file.pickerUri, mimeType: file.mimeType, size: file.size };
    }
    const ref = parseAttachmentOssRef(file.ref?.path ?? '');
    if (!ref && this.resolve) return await this.resolve(file);
    const token = await AppServices.instance.auth.getAccessToken();
    if (!this.current() || !ref || !token) throw new Error('ATTACHMENT_UNAVAILABLE');
    const url = await presignGet(ref.ossKey, token);
    return { url, mimeType: ref.mimeType, size: ref.size };
  }

  private async load(): Promise<void> {
    try {
      const source = await this.resolveSource();
      if (!this.current()) return;
      this.fileBytes = source.size;
      const kind = attachmentPreviewKind(this.file.name, source.mimeType);
      if (kind === 'video' || kind === 'audio') {
        if (this.file.pickerUri) {
          this.handle = fileIo.openSync(source.url, fileIo.OpenMode.READ_ONLY);
          this.media = `fd://${this.handle.fd}`;
        } else {
          this.media = source.url;
        }
      } else if (isTextFileReference(this.file.name)) {
        const preview = await loadTextAttachmentPreview(this.context(), source.url, (): boolean => this.current());
        if (this.current()) {
          this.text = preview.text;
          this.truncated = preview.truncated;
          this.pages = preview.pages ?? null;
        } else {
          preview.pages?.release();
        }
      }
    } catch (error) {
      if (this.current()) {
        this.overLimit = error instanceof Error && exceedsAgentNetFileLimit(error.message);
        this.failed = true;
      }
    } finally {
      if (this.current()) this.loading = false;
    }
  }

  private async save(): Promise<void> {
    if (this.saving) return;
    this.saving = true;
    const download = new WorkdirDownload(this.context());
    const current = (): boolean => this.current();
    try {
      const source = await this.resolveSource();
      if (this.file.pickerUri) await download.receiveLocal(source.url, current);
      else await download.receive(source.url, current, (): void => {});
      await download.save(this.context(), this.file.name, current);
    } catch (_) {
      if (current()) uiToast(this.getUIContext(), $r('app.string.generated_file_failed'));
    } finally {
      download.state.finish();
      this.saving = false;
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.loading) {
        Column() { LoadingProgress().width(UI_SPACE_PAGE).height(UI_SPACE_PAGE) }
          .layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else if (this.media) {
        Column() { FileMediaPlayer({ source: this.media }) }.layoutWeight(1).width('100%').onAppear(() => this.sheetScroll?.setIndependentPreview(true))
      } else if (this.pages !== null) {
        Column() {
          PagedTextDocument({ pages: this.pages, sheetScroll: this.sheetScroll, onFailure: (): void => {
            this.pages?.release();
            this.pages = null;
            this.failed = true;
          } })
        }.layoutWeight(1).width('100%')
      } else if (this.text) {
        if (this.truncated) {
          Text($r('app.string.attachment_preview_truncated')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
        Scroll(this.previewScroller) {
          Text(this.text).fontSize(UI_FONT_BODY).width('100%').copyOption(CopyOptions.LocalDevice)
            .onSizeChange(() => this.sheetScroll?.measure())
        }
          .attributeModifier(paneSheetScroll(this.sheetScroll, this.previewScroller))
          .layoutWeight(1).width('100%')
      } else {
        Column({ space: UI_SPACE_GROUP }) {
          SymbolGlyph($r('sys.symbol.doc')).fontSize(UI_FONT_BODY).fontColor([$r('app.color.text_secondary')])
          Text(this.overLimit ? $r('app.string.v170_agent_net_file_limit') : this.failed ? $r('app.string.composer_attachment_read_failed') : $r('app.string.workdir_download_no_preview'))
            .fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
          if (this.fileBytes > 0) {
            Text(attachmentSizeLabel(this.fileBytes)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      }
      UiSheetActionRow({ label: $r('app.string.workdir_download_save_action'), symbol: $r('sys.symbol.arrow_down'),
        actionEnabled: !this.loading && !this.saving, onAction: (): void => { void this.save(); } })
    }.width('100%').height('100%').padding(UI_SPACE_PAGE)
  }
}
