import { PaneSheetScrollConnection } from './common/PaneSheetScroll';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from './common/UiWindowPaneSheet';
import { COMPOSER_FILE_EMPTY, COMPOSER_FILE_READ_FAILED, COMPOSER_FILE_TOO_LARGE, attachmentSizeLabel } from '../core/attachments/ComposerFileCandidate';
import { common } from '@kit.AbilityKit';
import { i18n } from '@kit.LocalizationKit';
import { AppServices } from '../core/AppServices';
import { toggleVoiceRecording, VoiceDraftPreview, VoiceDraftRange, VoiceLiveDraft, VoicePageRun, voiceIsProcessing, voiceIsRecording } from '../core/voice/VoicePageRun';
import { getVoiceInputService } from '../core/voice/VoiceInputService';
import { VoiceMicrophonePermission } from '../core/voice/VoiceCapture';
import { VOICE_END_CUE_KEY, VOICE_INPUT_ENABLED_KEY, VOICE_SETTING_DEFAULT } from '../core/voice/VoiceInputPreferences';
import { FLOATING_GLASS_LEVEL } from './common/UiSurfaceTokens';
import { DrawerGesture } from './common/TaskDrawer';
import { harmonyV12String } from '../core/HarmonyStrings';
import { imageDraftId } from '../core/attachments/ComposerDraftTray';
import { fileIo as markingFiles } from '@kit.CoreFileKit';
import { image as imageKit } from '@kit.ImageKit';
import { WorkdirAnnotation } from '../pages/files/WorkdirAnnotation';
import { uiToast } from './common/UiOverlay';
import { composerImageSource, annotationSource, discardComposerImage, saveComposerImage } from '../core/attachments/ComposerImageFiles';
import { glassTint, ComposerInputSurface, StatusSurface } from './common/UiSurfaceModifiers';
import { DictationMicrophone, followVoiceCaret } from './DictationMicrophone';
import { NativeVoiceFeedback } from './NativeVoiceFeedback';
import { VoiceFeedbackPort, VoiceFeedbackTiming } from './VoiceFeedbackTiming';
import { VoiceFailure, VoicePhase, VoiceSnapshot } from '../core/voice/VoiceContract';
import { builtinEngineMark } from './BuiltinEngineMark';
import { PluginEngineMark } from './PluginEngineMark';
import { composerBodyMinimum, composerEditingBodyLimit, composerEditorExpanded } from '../pages/TaskScrollState';
import { UiIconButton } from './common/UiActions';
import { collapsedComposerLayout, ComposerCollapsedLayout, ComposerCollapsedSpace, ComposerTeamPill, expandedTeamPill,
  COMPOSER_TEAM_ICON_WIDTH, COMPOSER_TEAM_PILL_PADDING, COMPOSER_COLLAPSED_ROW_GAP, COMPOSER_COLLAPSED_ROW_INSET,
  COMPOSER_MODEL_ICON_WIDTH, COMPOSER_MODEL_CHEVRON_WIDTH, COMPOSER_MODEL_PILL_GAP,
  COMPOSER_MODEL_LEFT_PADDING, COMPOSER_MODEL_SINGLE_RIGHT_PADDING, COMPOSER_MODEL_ICON_ONLY_FONT_SCALE, composerModelLabelLimit } from './ComposerModelPillLayout';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_BODY, UI_FONT_CAPTION, UI_TOUCH_TARGET_MIN, getSystemFontSizeScale } from './UiKit';
import { composerAttachmentRenderKey } from '../core/attachments/AttachmentModels';
import { ComposerDraftFilePreview, DraftFileSource } from './common/ComposerDraftFilePreview';
import { ComposerImage, ComposerFile } from '../core/attachments/ComposerAttachmentItems';
import {
  ComposerAtomPresentation,
  LONG_PASTE_MAX_CHARS,
} from '../core/messages/ComposerDocument';
import {
  UI_CLICK_EFFECT,
  UI_CURVE_MOVE,
  UI_MOTION_FAST,
  UI_SPACE_PAGE,
  UI_SPACE_GROUP,
  UI_SPACE_INLINE,
  UI_SPACE_TIGHT,
  UI_RADIUS_CONTROL,
  UI_RADIUS_PILL,
  uiFontSize,
  uiScaledMaxWidth,
  uiRevealTransition,
} from './UiKit';
export { ComposerImage } from '../core/attachments/ComposerAttachmentItems';

/** Keep input chrome and its replacement panel on the same corner radius. */
const COMPOSER_COLLAPSED_HEIGHT = 52; // Matches the floating HdsTabs bar in TaskListPage.
const COMPOSER_MODEL_BORDER = 1;
const COMPOSER_BODY_PADDING = 6;
const COMPOSER_BODY_LINE_RATIO = 1.5;
const COMPOSER_SURFACE_RADIUS = COMPOSER_COLLAPSED_HEIGHT / 2;

export function composerPermissionSymbol(mode: string): Resource {
  if (mode === 'bypassPermissions') return $r('sys.symbol.lock_open');
  if (mode === 'auto') return $r('sys.symbol.wand_and_stars');
  if (mode === 'ask' || mode === 'default') return $r('sys.symbol.hand_raised_fingers_spread');
  if (mode === 'plan') return $r('sys.symbol.text_clipboard');
  if (mode === 'acceptEdits') return $r('sys.symbol.code');
  return $r('sys.symbol.checkmark_shield');
}

export function composerPermissionTint(mode: string): Resource {
  return mode === 'bypassPermissions' ? $r('app.color.danger') : $r('app.color.text_secondary');
}

class ComposerPreviewExit<T> {
  item: T | null = null;
}

/**
 * 任务详情和新建任务共用的会话 Composer。
 *
 * 页面只注入状态与行为，输入胶囊、焦点展开、模型/权限/计划控件以及发送按钮
 * 由这里统一维护，避免新建任务再复制一套视觉和交互。
 */
@Component
export struct ConversationComposer {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop input: string = '';
  @Prop focused: boolean = false;
  /** 父页面在选择层打开期间保留完整 Composer，避免清焦后退回收起态。 */
  @Prop surfaceExpanded: boolean = false;
  @Prop @Watch('trimMarkingSources') images: ComposerImage[] = [];
  @Prop files: ComposerFile[] = [];
  @Prop atoms: ComposerAtomPresentation[] = [];
  @Prop sending: boolean = false;
  @Prop streaming: boolean = false;
  @Prop streamingElapsedText: string = '0s';
  @Prop hasContent: boolean = false;
  @Prop canSend: boolean = false;
  @Prop composerEnabled: boolean = true;
  @Prop remoteControlsEnabled: boolean = true;
  @Prop pickingImages: boolean = false;
  @Prop pickingFiles: boolean = false;
  @Prop contextBusy: boolean = false;
  /** 运行时能力与 provider 目录全部落定后再一次性展示工具栏，避免按钮分批插入跳动。 */
  @Prop toolbarReady: boolean = true;
  @Prop runtimeRouteLocked: boolean = false;
  @Prop hasPermissionOptions: boolean = false;
  @Prop hasAgentOptions: boolean = false;
  @Prop hasModelOptions: boolean = false;
  @Prop permissionMode: string = '';
  @Prop permissionLabel: string = '权限模式';
  @Prop planModeEnabled: boolean = false;
  @Prop agentLabel: string = '';
  @Prop agentKind: string = '';
  @Prop pluginEngine: boolean = false;
  @Prop pluginEngineIcon: string = '';
  @Prop stopEnabled: boolean = true;
  @Prop modelLabel: string = '';
  @Prop effortLabel: string = '';
  @Prop showAddButton: boolean = true;
  @Prop showStreamingStatus: boolean = true;
  /** 会话详情与新建任务共用华为官方浮动操作栏同款组件材质。 */
  @Prop @Watch('reportMinimumHeight') floatingGlass: boolean = false;
  /** 浮动背板距当前可用区域底边的间距，由分栏父页面与 HdsTabs 共用同一口径。 */
  @Prop @Watch('reportMinimumHeight') floatingBottomInset: number = 2;
  @Prop inputGeneration: number = 0;
  acceptsInput: (generation: number) => boolean = () => true;
  @Prop inputId: string = 'task-composer-input';
  /** 宽度上限；0 时沿用默认（悬浮样式 720，普通样式 760）。会话详情会传入更宽的值。 */
  @Prop maxContentWidth: number = 0;
  @Prop horizontalPadding: number = UI_SPACE_GROUP;
  @Prop placeholder: string = '输入远程消息';

  onInputChange: (value: string) => void = () => {};
  onComposingChange: (composing: boolean, preview?: string) => void = (_composing: boolean): void => {};
  onFocusChange: (focused: boolean) => void = () => {};
  onAdd: () => void = () => {};
  onMention?: () => void;
  @Prop mentionLabel: string = '';
  onPermission: () => void = () => {};
  onAgent: () => void = () => {};
  onModel: () => void = () => {};
  @Prop teamCount: number = -1;
  onTeam: () => void = () => {};
  onPlanToggle: () => void = () => {};
  onExpand: () => void = () => {};
  onOpenFullScreen?: () => void;
  @Prop fullScreen: boolean = false;
  @Prop keyboardInset: number = 0;
  onSend: () => void = () => {};
  onAbort: () => void = () => {};
  onAnnotateImage?: (draftId: string, path: string) => boolean;
  @State private marking: boolean = false;
  private markingTarget: string = '';
  private markingInk: string = '';
  private markingOriginal: string = '';
  private markedSources: Map<string, string> = new Map();
  private markedStrokes: Map<string, string> = new Map();
  private markingSource: imageKit.PixelMap | null = null;
  private markingExit: ComposerPreviewExit<imageKit.PixelMap> = new ComposerPreviewExit<imageKit.PixelMap>();
  private markingWidth: number = 0;
  private markingHeight: number = 0;
  private markingGeneration: number = 0;
  onPreviewImage: (image: ComposerImage) => void = () => {};
  onRemoveImage: (localId: string) => void = () => {};
  onRetryImage: (localId: string) => void = () => {};
  resolveDraftFile?: (file: ComposerFile) => Promise<DraftFileSource>;
  @State private draftFilePreviewOpen: boolean = false;
  @State private draftFile: ComposerFile | null = null;
  private draftFileExit: ComposerPreviewExit<ComposerFile> = new ComposerPreviewExit<ComposerFile>();
  onRemoveFile: (localId: string) => void = () => {};
  onRetryFile: (localId: string) => void = () => {};
  onRemoveAtom: (atom: ComposerAtomPresentation) => void = () => {};
  @State private editorDragHeight: number = 0;
  @Prop pickerWindowHeight: number = 0;
  @Prop editorViewportHeight: number = 0;
  onMinimumHeight: (height: number) => void = (): void => {};
  @Prop @Watch('resetEditorPull') sendCollapseRevision: number = 0;

  private uploadLabel(percent: number): string {
    const label = harmonyV12String(this.getUIContext().getHostContext(), 'v161_uploading');
    return percent > 0 ? label + ' ' + percent + '%' : label + '…';
  }
  private resetEditorPull(): void {
    this.editorDragHeight = 0;
    this.expandForVoice = false;
    this.resizing = false;
    this.collapsedSurfaceDragging = false;
  }

  @State private statusExtent: number = 0;
  @State private attachmentExtent: number = 0;
  private readonly grabberExtent: number = 14;
  private readonly editorGap: number = 6;
  private readonly editorInset: number = UI_SPACE_INLINE;
  private readonly editorBorder: number = 1;

  private hasEditorAttachments(): boolean {
    return this.images.length > 0 || this.files.length > 0 || this.atoms.length > 0;
  }

  private editorBottomInset(): number {
    return this.floatingGlass ? this.floatingBottomInset : 2 + UI_SPACE_TIGHT;
  }

  private editorChrome(): number {
    const status = this.statusExtent + this.editorGap;
    return this.grabberExtent + UI_TOUCH_TARGET_MIN + 2 * (this.editorInset + this.editorGap + this.editorBorder) + status;
  }

  private reportMinimumHeight(): void {
    const line = Number.parseFloat(UI_FONT_BODY) * COMPOSER_BODY_LINE_RATIO * getSystemFontSizeScale() + 2 * COMPOSER_BODY_PADDING;
    this.onMinimumHeight(this.editorBottomInset() + this.editorChrome() + composerBodyMinimum(Infinity, line));
  }

  private editorSpaceWithoutAttachments(): number {
    return composerEditingBodyLimit(this.editorViewportHeight, this.editorBottomInset(), this.editorChrome());
  }

  private attachmentLimit(): number {
    return Math.max(0, this.editorSpaceWithoutAttachments() - this.editorGap - composerBodyMinimum(
      this.editorSpaceWithoutAttachments(), this.editorDragHeight));
  }

  private editingBodyLimit(): number {
    return Math.max(1, this.editorSpaceWithoutAttachments() -
      (this.hasEditorAttachments() ? Math.min(this.attachmentExtent, this.attachmentLimit()) + this.editorGap : 0));
  }

  @State resizing: boolean = false;
  private resizeStartHeight: number = 0;
  private resizePreviousMinimum: number = 0;
  private measuredEditorHeight: number = 0;
  private collapsedSurfaceDragging: boolean = false;

  private beginEditorDrag(): void {
    this.resizePreviousMinimum = this.editorDragHeight;
    this.resizeStartHeight = this.expanded() ? this.measuredEditorHeight : 0;
    this.resizing = true;
  }

  private updateEditorDrag(delta: number): void {
    if (!this.resizing) return;
    const target = this.resizeStartHeight - delta;
    this.editorDragHeight = target > 24 ? composerBodyMinimum(this.editorSpaceWithoutAttachments(), target) : 0;
  }

  private endEditorDrag(cancelled: boolean): void {
    this.resizing = false;
    if (cancelled) this.editorDragHeight = this.resizePreviousMinimum;
    if (this.editorDragHeight <= 52) this.editorDragHeight = 0;
  }

  private hasModelChip(): boolean {
    return this.hasModelOptions || this.modelLabel.length > 0;
  }

  private hasAgentChip(): boolean {
    return this.hasAgentOptions || this.agentLabel.length > 0;
  }

  private expanded(): boolean {
    return this.fullScreen || composerEditorExpanded(this.editorViewportHeight,
      this.surfaceExpanded || this.focused || this.expandForVoice || this.voiceRecording() || this.voiceProcessing() || this.editorDragHeight > 0
      || this.images.length > 0 || this.files.length > 0 || this.atoms.length > 0);
  }

  /** 收起工具栏展开后等待 TextArea 出现，再请求光标与系统键盘。 */
  private focusInputAfterAppear(): void {
    if (!this.focused || !this.composerEnabled) return;
    setTimeout(() => focusControl.requestFocus(this.inputId), 0);
  }

  private trimMarkingSources(): void {
    this.markedSources.forEach((original: string, path: string) => {
      if (this.images.some((item: ComposerImage): boolean => item.uri === path)) return;
      this.markedSources.delete(path);
      this.markedStrokes.delete(path);
      if (original.startsWith(getContext(this).cacheDir + '/cindy-ink-')) discardComposerImage(original);
    });
  }

  private clearMarking(): void {
    if (this.markingSource) void this.markingSource.release();
    this.markingSource = null;
    this.markingTarget = '';
  }

  private async startMarking(item: ComposerImage): Promise<void> {
    const generation = ++this.markingGeneration;
    try {
      const target = imageDraftId(item);
      const original = this.markedSources.get(item.uri) ?? item.uri;
      const pixels = await annotationSource(original);
      const info = await pixels.getImageInfo();
      if (generation !== this.markingGeneration || !this.images.some((row: ComposerImage) => imageDraftId(row) === target)) {
        void pixels.release();
        return;
      }
      if (this.markingSource) void this.markingSource.release();
      this.markingSource = pixels;
      this.markingOriginal = original;
      this.markingInk = this.markedStrokes.get(item.uri) ?? '';
      this.markingWidth = info.size.width;
      this.markingHeight = info.size.height;
      this.markingTarget = target;
      this.markingExit = new ComposerPreviewExit<imageKit.PixelMap>();
      this.marking = true;
    } catch (_) {
      if (generation === this.markingGeneration) uiToast(this.getUIContext(), $r('app.string.v160_detail_ink_read'));
    }
  }

  private saveMarking(bytes: ArrayBuffer, ink: string): boolean {
    const path = saveComposerImage(getContext(this).cacheDir, bytes, 'jpg');
    const local = this.markingOriginal.startsWith(getContext(this).cacheDir + '/cindy-');
    const original = local ? path.replace('/cindy-composer-', '/cindy-ink-') : this.markingOriginal;
    if (local) {
      try { markingFiles.copyFileSync(this.markingOriginal, original); }
      catch (_) {
        discardComposerImage(original);
        discardComposerImage(path);
        return false;
      }
    }
    if (!this.onAnnotateImage?.(this.markingTarget, path)) {
      if (local) discardComposerImage(original);
      discardComposerImage(path);
      return false;
    }
    this.markedSources.set(path, original);
    this.markedStrokes.set(path, ink);
    this.closeMarking();
    return true;
  }

  private closeMarking(): void {
    this.markingExit.item = this.markingSource;
    this.marking = false;
  }

  private finishMarkingExit(exit: ComposerPreviewExit<imageKit.PixelMap>): void {
    if (exit.item !== null && this.markingSource === exit.item) this.clearMarking();
    exit.item = null;
  }

  private openDraftFilePreview(file: ComposerFile): void {
    this.draftFileExit = new ComposerPreviewExit<ComposerFile>();
    this.draftFile = file;
    this.draftFilePreviewOpen = true;
  }

  private closeDraftFilePreview(): void {
    this.draftFileExit.item = this.draftFile;
    this.draftFilePreviewOpen = false;
  }

  private finishDraftFileExit(exit: ComposerPreviewExit<ComposerFile>): void {
    if (exit === this.draftFileExit && this.draftFile === exit.item) this.draftFile = null;
    exit.item = null;
  }

  @Builder
  private markingOverlay(exit: ComposerPreviewExit<imageKit.PixelMap>) {
    UiWindowPaneSheet({ initiallyExpanded: true, ownHeader: true, independentContent: true, scrollBody: false,
      onRequestClose: (): void => this.closeMarking(), onExitFinished: (): void => this.finishMarkingExit(exit),
      nestedContent: (_scroll: PaneSheetScrollConnection): void => { this.markingEditor(); } })
  }

  @Builder
  private draftFileOverlay(exit: ComposerPreviewExit<ComposerFile>) {
    UiWindowPaneSheet({ heading: this.draftFile?.name ?? '', scrollBody: false,
      onRequestClose: (): void => this.closeDraftFilePreview(), onExitFinished: (): void => this.finishDraftFileExit(exit),
      nestedContent: (scroll: PaneSheetScrollConnection): void => { this.draftFilePreview(scroll); } })
  }

  @Builder
  markingEditor() {
    WorkdirAnnotation({
      source: this.markingSource, pixelWidth: this.markingWidth, pixelHeight: this.markingHeight,
      savedInk: this.markingInk, replacingImage: true, submitLabel: $r('app.string.v160_detail_ink_save'),
      attach: (bytes: ArrayBuffer, ink: string): boolean => this.saveMarking(bytes, ink),
      cancel: (): void => this.closeMarking(),
    })
  }

  @Builder
  composerImageItem(image: ComposerImage) {
    Column({ space: 3 }) {
      Row() {
        Image(composerImageSource(image.uri))
          .width(56)
          .height(56)
          .borderRadius(UI_RADIUS_CONTROL)
          .objectFit(ImageFit.Cover)
          .accessibilityText('预览图片 · ' + image.name)
          .onClick(() => {
            if (image.status === 'ready') this.onPreviewImage(image);
          })
        // Reserve the complete delete target beside the thumbnail. Expansion stays inside this slot.
        Stack({ alignContent: Alignment.TopStart }) {
          Button() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(12)
              .fontColor([$r('app.color.text_primary')]).accessibilityLevel('no')
          }
          .type(ButtonType.Circle).width(24).height(24).padding(0)
          .backgroundColor($r('app.color.bg_chip'))
          .responseRegion({ x: 0, y: 0, width: UI_TOUCH_TARGET_MIN, height: UI_TOUCH_TARGET_MIN })
          .accessibilityText('移除图片 · ' + image.name)
          .onClick(() => this.onRemoveImage(image.localId))
        }.width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN)
      }.alignItems(VerticalAlign.Top)
      if (image.status === 'uploading') {
        Text(this.uploadLabel(image.uploadPercent))
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_secondary'))
      } else if (image.status === 'failed') {
        Button('重试').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.danger')).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .padding(0).onClick(() => this.onRetryImage(image.localId))
      } else if (this.onAnnotateImage) {
        Button($r('app.string.v160_detail_ink_mark')).buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(UI_FONT_CAPTION)
          .width(56).padding(0).alignSelf(ItemAlign.Start).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .enabled(this.composerEnabled && !this.sending)
          .onClick(() => { void this.startMarking(image); })
      } else {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(11)
          .fontColor([$r('app.color.success')])
      }
    }
    .padding({ right: 8 })
  }

  private fileStatusLabel(file: ComposerFile): ResourceStr {
    if (file.status === 'uploading') {
      if (file.stalled) return $r('app.string.v171_stalledCancelable');
      if (file.hashPercent >= 0) return harmonyV12String(this.getUIContext().getHostContext(),
        'v171_verifyingPercent').replace('{{percent}}', String(file.hashPercent));
      return this.uploadLabel(file.uploadPercent);
    }
    if (file.status === 'failed') {
      if (file.errorText === COMPOSER_FILE_TOO_LARGE) return $r('app.string.composer_attachment_too_large');
      if (file.errorText === COMPOSER_FILE_EMPTY) return $r('app.string.composer_attachment_empty');
      if (file.errorText === COMPOSER_FILE_READ_FAILED) return $r('app.string.composer_attachment_read_failed');
      return $r('app.string.composer_attachment_upload_failed');
    }
    return file.size > 0 ? attachmentSizeLabel(file.size) : '已就绪';
  }

  @Builder
  draftFilePreview(scroll: PaneSheetScrollConnection) {
    if (this.draftFile !== null) {
      ComposerDraftFilePreview({ sheetScroll: scroll, file: this.draftFile, resolve: this.resolveDraftFile })
    }
  }

  private attachmentTextWidth(file: ComposerFile): number {
    const scale = getSystemFontSizeScale();
    const reserve = UI_TOUCH_TARGET_MIN + 46 + uiFontSize(18) + (file.status === 'failed' ? 64 * scale : 0);
    return Math.max(0, Math.min(file.status === 'uploading' ? (file.stalled ? 320 : 190) * scale : 112,
      this.composerContentWidth - reserve));
  }

  @Builder
  composerFileItem(file: ComposerFile) {
    Row({ space: 8 }) {
      Row({ space: UI_SPACE_INLINE }) {
        SymbolGlyph($r('sys.symbol.doc'))
          .fontSize(uiFontSize(18))
          .fontColor([$r('app.color.text_secondary')])
        Column({ space: 1 }) {
          Text(file.name)
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.fileStatusLabel(file))
            .fontSize(UI_FONT_CAPTION)
            .fontColor(file.status === 'failed' ? $r('app.color.danger') : $r('app.color.text_tertiary'))
            .maxLines(file.stalled ? 2 : 1)
        }
        .width(this.attachmentTextWidth(file))
        .alignItems(HorizontalAlign.Start)
      }
      .accessibilityText(file.name)
      .onClick((): void => {
        if (file.status === 'ready' || file.status === 'local') {
          this.getUIContext().getFocusController().clearFocus();
          this.openDraftFilePreview(file);
        }
      })
      if (file.status === 'failed') {
        Button('重试')
          .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.accent'))
          .padding({ left: 8, right: 8 })
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onRetryFile(file.localId))
      }
      UiIconButton({ glyph: $r('sys.symbol.xmark'), label: '移除附件', onAction: () => this.onRemoveFile(file.localId) })
    }
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: 10, right: 6 })
    .margin({ right: 8 })
    .backgroundColor($r('app.color.bg_chip'))
    .borderRadius(UI_RADIUS_CONTROL)
  }

  @Builder
  composerAtomItem(atom: ComposerAtomPresentation) {
    Row({ space: 7 }) {
      SymbolGlyph(atom.type === 'quote' ? $r('sys.symbol.doc')
        : atom.type === 'pasted-text' ? $r('sys.symbol.doc')
          : atom.type === 'slash-command' ? $r('sys.symbol.bolt')
            : $r('sys.symbol.link'))
        .fontSize(uiFontSize(14))
        .fontColor([$r('app.color.text_secondary')])
      Column({ space: 1 }) {
        Text(atom.label)
          .fontSize(UI_FONT_CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (atom.detail.length > 0) {
          Text(atom.detail)
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .constraintSize({ maxWidth: 160 })
      .alignItems(HorizontalAlign.Start)
      UiIconButton({ glyph: $r('sys.symbol.xmark'), label: '移除上下文', onAction: () => this.onRemoveAtom(atom) })
    }
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: 10, right: 4 })
    .margin({ right: 8 })
    .backgroundColor($r('app.color.bg_chip'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTROL)
  }

  /** 胶囊内的圆形 icon 按钮（加号 / 权限）。 */
  @Builder
  composerIconButton(
    symbol: Resource,
    enabled: boolean,
    accessibilityLabel: string,
    action: () => void,
  ) {
    UiIconButton({ glyph: symbol, label: accessibilityLabel, actionEnabled: enabled, onAction: action })
  }

  /** 权限图标保留档位读屏名，选项与确认仍由页面提供。 */
  @Builder
  composerPermissionButton() {
    UiIconButton({
      glyph: composerPermissionSymbol(this.permissionMode),
      label: `权限模式：${this.permissionLabel}`,
      iconRole: this.permissionMode === 'bypassPermissions' ? 'danger' : 'normal',
      actionEnabled: this.composerEnabled && this.remoteControlsEnabled && !this.sending && !this.contextBusy,
      onAction: () => this.onPermission(),
    })
  }

  @Builder
  composerEngineMark() {
    if (this.pluginEngine) {
      PluginEngineMark({ iconDataUrl: this.pluginEngineIcon, markSize: COMPOSER_MODEL_ICON_WIDTH, monochrome: true })
    } else if (builtinEngineMark(this.agentKind || this.agentLabel.toLowerCase()) !== '') {
      Image(builtinEngineMark(this.agentKind || this.agentLabel.toLowerCase()))
        .width(COMPOSER_MODEL_ICON_WIDTH).height(COMPOSER_MODEL_ICON_WIDTH)
        .objectFit(ImageFit.Contain).fillColor($r('app.color.text_primary'))
    } else {
      Image($r('app.media.plugin_engine_puzzle'))
        .width(COMPOSER_MODEL_ICON_WIDTH).height(COMPOSER_MODEL_ICON_WIDTH)
        .objectFit(ImageFit.Contain).fillColor($r('app.color.text_secondary'))
    }
  }

  /** 大字号时省略胶囊文案，保留引擎图标及完整读屏名称。 */
  @Builder
  composerModelButton(iconOnly: boolean = false, collapsed: boolean = false) {
    this.composerModelSingleButton(iconOnly || getSystemFontSizeScale() >= COMPOSER_MODEL_ICON_ONLY_FONT_SCALE, collapsed)
  }

  private collapsedAdjacentButtons(): number {
    let adjacent = Number(this.showAddButton) + Number(this.toolbarReady && this.hasPermissionOptions)
      + Number(this.hasVoice()) + Number(this.onOpenFullScreen !== undefined);
    if (this.sending || this.streaming || this.canSend) {
      if (this.streaming && !this.sending) adjacent++;
      if (this.sending || !this.streaming || this.hasContent || this.canSend) adjacent++;
    }
    return adjacent;
  }

  private readonly captionWidths: Map<string, number> = new Map();

  private captionWidth(text: string): number {
    if (!text) return 0;
    const key = getSystemFontSizeScale() + ':' + text;
    const known = this.captionWidths.get(key);
    if (known !== undefined) return known;
    const context = this.getUIContext();
    const width = Math.ceil(context.px2vp(context.getMeasureUtils().measureText({ textContent: text, fontSize: UI_FONT_CAPTION })));
    this.captionWidths.set(key, width);
    return width;
  }

  private teamLabel(): string {
    const context = this.getUIContext().getHostContext();
    if (this.teamCount <= 0) return harmonyV12String(context, 'v167_team_label');
    return harmonyV12String(context, this.teamCount === 1 ? 'v167_team_people_one' : 'v167_team_people_other', this.teamCount);
  }

  private teamCountText(): string {
    return this.teamCount > 0 ? String(this.teamCount) : '';
  }

  private collapsedLayout(): ComposerCollapsedLayout {
    const space = new ComposerCollapsedSpace();
    space.width = this.composerContentWidth;
    space.fontScale = getSystemFontSizeScale();
    space.team = this.teamCount >= 0 && this.toolbarReady;
    space.fullScreen = this.onOpenFullScreen !== undefined;
    space.buttons = this.collapsedAdjacentButtons() - Number(space.fullScreen) + Number(space.team && this.onMention !== undefined);
    space.model = this.toolbarReady && this.hasModelChip();
    space.modelMax = this.modelLabelLimit();
    if (space.team) {
      space.modelText = this.captionWidth(this.modelLabel);
      space.teamText = this.captionWidth(this.teamLabel());
      space.teamCount = this.captionWidth(this.teamCountText());
    }
    return collapsedComposerLayout(space);
  }

  private modelPillWidth(): number {
    return uiScaledMaxWidth(208, 300);
  }

  private modelLabelLimit(): number {
    return composerModelLabelLimit(this.modelPillWidth());
  }

  private expandedTeamMode(): ComposerTeamPill {
    const buttons = Number(this.showAddButton) + Number(this.hasPermissionOptions) + Number(this.planModeEnabled)
      + Number(this.hasVoice()) + Number(this.onOpenFullScreen !== undefined) + Number(this.onMention !== undefined) + 1
      + Number(this.streaming && !this.sending);
    const model = !this.hasModelChip() || getSystemFontSizeScale() >= COMPOSER_MODEL_ICON_ONLY_FONT_SCALE ? 0
      : Math.min(this.captionWidth(this.modelLabel), this.modelLabelLimit());
    return expandedTeamPill(this.composerContentWidth, buttons, model,
      this.captionWidth(this.teamLabel()), this.captionWidth(this.teamCountText()));
  }

  @Builder
  composerTeamButton(compact: boolean) {
    Button() {
      Row({ space: COMPOSER_MODEL_PILL_GAP }) {
        if (compact) {
          SymbolGlyph($r('sys.symbol.person_2')).fontSize(COMPOSER_TEAM_ICON_WIDTH)
            .fontColor([$r('app.color.text_secondary')])
        }
        if (!compact || this.teamCount > 0) {
          Text(compact ? this.teamCountText() : this.teamLabel())
            .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).maxLines(1)
        }
      }
      .alignItems(VerticalAlign.Center).justifyContent(FlexAlign.Center)
      .height(34)
      .constraintSize({ minWidth: UI_TOUCH_TARGET_MIN })
      .padding({ left: COMPOSER_TEAM_PILL_PADDING - COMPOSER_MODEL_BORDER, right: COMPOSER_TEAM_PILL_PADDING - COMPOSER_MODEL_BORDER })
      .borderRadius(UI_RADIUS_PILL)
      .border({ width: COMPOSER_MODEL_BORDER, color: $r('app.color.border') })
    }
    .type(ButtonType.Normal)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .height(UI_TOUCH_TARGET_MIN)
    .padding(0)
    .borderRadius(UI_RADIUS_PILL)
    .backgroundColor(Color.Transparent)
    .accessibilityText(this.teamLabel())
    .onClick(() => this.onTeam())
  }

  private modelControlsEnabled(): boolean {
    return this.hasModelOptions && !this.runtimeRouteLocked && this.composerEnabled && this.remoteControlsEnabled && !this.sending && !this.contextBusy;
  }

  @Builder
  composerModelSingleButton(iconOnly: boolean, collapsed: boolean = false) {
    Button() {
      Row({ space: COMPOSER_MODEL_PILL_GAP }) {
        Stack() { this.composerEngineMark() }.accessibilityLevel('no-hide-descendants')
        if (!iconOnly) {
          Text(this.modelLabel)
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: collapsed ? this.collapsedLayout().modelLabel : this.modelLabelLimit() })
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(COMPOSER_MODEL_CHEVRON_WIDTH)
            .fontColor([$r('app.color.text_tertiary')])
        }
      }
      .alignItems(VerticalAlign.Center)
      .height(34)
      .padding({
        left: iconOnly ? 0 : COMPOSER_MODEL_LEFT_PADDING - COMPOSER_MODEL_BORDER,
        right: iconOnly ? 0 : COMPOSER_MODEL_SINGLE_RIGHT_PADDING - COMPOSER_MODEL_BORDER,
      })
      .borderRadius(UI_RADIUS_PILL)
      .border({ width: iconOnly ? 0 : COMPOSER_MODEL_BORDER, color: $r('app.color.border') })
    }
    .type(ButtonType.Normal)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .height(UI_TOUCH_TARGET_MIN)
    .constraintSize({ minWidth: UI_TOUCH_TARGET_MIN, maxWidth: this.modelPillWidth() })
    .padding(iconOnly ? { left: COMPOSER_MODEL_LEFT_PADDING, right: COMPOSER_MODEL_SINGLE_RIGHT_PADDING } : 0)
    .borderRadius(UI_RADIUS_PILL)
    .backgroundColor(Color.Transparent)
    .enabled(this.modelControlsEnabled())
    .accessibilityText(this.modelAccessibilityLabel())
    .onClick(() => this.onModel())
  }

  private modelAccessibilityLabel(): string {
    return this.effortLabel.length > 0
      ? `模型：${this.agentLabel} ${this.modelLabel}，思考强度：${this.effortLabel}`
      : `模型：${this.agentLabel} ${this.modelLabel}`;
  }

  /** 工具栏里的独立 Agent 胶囊，位于模型胶囊之前。 */
  @Builder
  composerAgentButton() {
    Button() {
      Row({ space: 4 }) {
        Text(this.agentLabel)
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 72 })
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(11)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .alignItems(VerticalAlign.Center)
    }
    .type(ButtonType.Normal)
    .height(44)
    .constraintSize({ maxWidth: 104 })
    .padding({ left: 10, right: 8 })
    .borderRadius(UI_RADIUS_PILL)
    .backgroundColor(Color.Transparent)
    .clickEffect(UI_CLICK_EFFECT)
    .enabled(this.hasAgentOptions && !this.runtimeRouteLocked && this.composerEnabled && this.remoteControlsEnabled && !this.sending && !this.contextBusy)
    .opacity(!this.hasAgentOptions || this.runtimeRouteLocked ? 0.4 : 1)
    .accessibilityText(`Agent：${this.agentLabel}`)
    .onClick(() => this.onAgent())
  }

  /** The page owns its run, permission and selection-aware onInsert callback. */
  @Prop @Watch('onVoiceAvailabilityChanged') voiceAvailable: boolean = false;
  @Prop @Watch('onVoiceFeedbackPhase') voicePhase: VoicePhase = VoicePhase.Idle;
  @Prop @Watch('onVoiceFeedbackPhase') voiceElapsedMs: number = 0;
  @Prop canRetryVoice: boolean = false;
  @Prop canUndoVoice: boolean = false;
  onRetryVoice: () => void = () => {};
  onUndoVoice: () => void = () => {};
  @Prop voicePermissionDenied: boolean = false;
  onVoiceStart: () => void = () => {};
  onVoiceStop: (send?: boolean) => void = () => {};
  onInterruptVoice: (preserve?: boolean) => void = () => {};
  registerVoiceFlush: (flush: (() => void) | undefined) => void = () => {};
  @Prop @Watch('moveVoiceCaret') voicePreview?: VoiceDraftPreview;
  @State @Watch('moveVoiceCaret') private localVoicePreview: VoiceDraftPreview | undefined = undefined;
  @State private expandForVoice: boolean = false;
  @State private composerContentWidth: number = 0;
  private readonly voiceController = new TextAreaController();

  voiceFeedbackPort?: VoiceFeedbackPort;
  @Prop @Watch('onVoiceEndCuePreferenceChanged') voiceEndCueAllowed: boolean = true;
  private voiceFeedbackTiming: VoiceFeedbackTiming = new VoiceFeedbackTiming();
  private nativeVoiceFeedback?: NativeVoiceFeedback;

  @Prop @Watch('cancelLocalVoice') dictationScope: string = '';
  @Prop dictationSendAllowed: boolean = true;
  @Prop @Watch('onDictationVisibleChanged') dictationVisible: boolean = true;
  @StorageProp(VOICE_INPUT_ENABLED_KEY) @Watch('onVoiceAvailabilityChanged') private dictationEnabled: boolean = VOICE_SETTING_DEFAULT;
  @StorageProp(VOICE_END_CUE_KEY) @Watch('onVoiceEndCuePreferenceChanged') private dictationEndCue: boolean = VOICE_SETTING_DEFAULT;
  @State private localVoiceState: VoiceSnapshot | undefined = undefined;
  private readonly localVoice = new VoicePageRun();
  private releaseVoiceBackground?: () => void;
  private selectionStart: number = -1;
  private selectionEnd: number = -1;
  private selectedText: string = '';
  private selectionScope: string = '';

  private hasVoice(): boolean {
    return this.dictationScope ? this.dictationEnabled && AppServices.instance.auth.isLoggedIn : this.voiceAvailable;
  }

  private shownVoicePhase(): VoicePhase { return this.dictationScope ? this.localVoiceState?.phase ?? VoicePhase.Idle : this.voicePhase; }
  private shownVoiceElapsed(): number { return this.dictationScope ? this.localVoiceState?.elapsedMs ?? 0 : this.voiceElapsedMs; }
  private shownVoicePermissionDenied(): boolean {
    return this.dictationScope ? this.localVoiceState?.failure === VoiceFailure.Permission : this.voicePermissionDenied;
  }
  private endCueAllowed(): boolean { return this.dictationScope ? this.dictationEndCue : this.voiceEndCueAllowed; }

  private onDictationVisibleChanged(): void {
    if (!this.dictationVisible) this.cancelLocalVoice();
  }

  private shownVoicePreview(): VoiceDraftPreview | undefined {
    return this.dictationScope ? this.localVoicePreview : this.voicePreview;
  }

  private editorText(): string {
    return this.shownVoicePreview()?.text ?? this.input;
  }

  private moveVoiceCaret(): void {
    const preview = this.shownVoicePreview();
    if (preview) this.voiceTailLength = preview.text.length - preview.caret;
    if (this.voiceTailLength < 0) return;
    const generation = this.inputGeneration;
    followVoiceCaret(this.getUIContext(), this.inputController ?? this.voiceController, (): number => {
      if (this.voiceTailLength < 0 || this.shownVoicePreview() !== preview || !this.acceptsInput(generation)) return -1;
      const position = Math.max(0, this.editorText().length - this.voiceTailLength);
      if (!preview) this.voiceTailLength = -1;
      return position;
    });
  }

  private voiceTailLength: number = -1;

  private interruptVoiceForEdit(preserve: boolean): void {
    this.voiceTailLength = -1;
    if (!this.voiceRecording() && !this.voiceProcessing()) return;
    if (this.dictationScope) {
      this.localVoice.cancel(preserve);
      this.localVoiceState = undefined;
    } else {
      this.onInterruptVoice(preserve);
    }
  }

  private applyEditorChange(value: string): void {
    if (value === this.editorText()) return;
    this.interruptVoiceForEdit(false);
    this.onInputChange(value);
  }

  private cancelLocalVoice(): void {
    this.localVoice.cancel();
    this.localVoiceState = undefined;
  }

  private startVoice(): void {
    if (!this.dictationScope) { this.onVoiceStart(); return; }
    this.expandForVoice = true;
    const app = AppServices.instance;
    const scope = this.dictationScope, original = this.input, epoch = app.auth.sessionEpoch;
    const selected = this.selectionScope === scope && this.selectedText === original && this.selectionStart >= 0;
    const range = new VoiceDraftRange(original, selected ? this.selectionStart : original.length,
      selected ? this.selectionEnd : original.length);
    const owns = (): boolean => scope === this.dictationScope && app.auth.sessionEpoch === epoch;
    const current = (): boolean => owns() && this.hasVoice() && this.dictationVisible && app.appInForeground;
    this.releaseVoiceBackground ??= app.registerBackgroundRelease((): void => this.cancelLocalVoice());
    this.registerVoiceFlush((): void => this.cancelLocalVoice());
    const live = new VoiceLiveDraft(range, original, (): string => this.input, owns,
      (preview: VoiceDraftPreview | undefined): void => { this.localVoicePreview = preview; },
      (text: string): void => this.onInputChange(text));
    this.localVoice.start(getVoiceInputService(), i18n.System.getSystemLanguage(), range.context(),
      new VoiceMicrophonePermission(getContext(this) as common.UIAbilityContext), current, (state: VoiceSnapshot, send: boolean): void => {
        this.localVoiceState = state;
        this.onVoiceFeedbackPhase();
        if (state.phase === VoicePhase.Error && state.failure !== VoiceFailure.Permission) {
          this.getUIContext().getPromptAction().showToast({ message: state.failure === VoiceFailure.Empty ?
            $r('app.string.voice_empty_transcript') : $r('app.string.voice_recognition_failed') });
        }
        if (send && current()) this.onSend();
      }, (text: string): void => this.onInputChange(range.insert(text)), undefined, undefined, live);
  }

  private stopVoice(send: boolean = false): void {
    if (this.dictationScope) this.localVoice.stop(send);
    else this.onVoiceStop(send);
  }

  private submitInput(): void {
    if (this.voiceRecording() || this.voiceProcessing()) this.stopVoice(true);
    else this.onSend();
  }

  private onVoiceAvailabilityChanged(): void {
    if (this.hasVoice()) return;
    if (this.dictationScope) this.cancelLocalVoice();
    this.nativeVoiceFeedback?.invalidate();
    this.voiceFeedbackTiming = new VoiceFeedbackTiming();
  }

  private onVoiceEndCuePreferenceChanged(): void {
    if (!this.endCueAllowed()) this.nativeVoiceFeedback?.invalidate();
  }

  private onVoiceFeedbackPhase(): void {
    if (!this.hasVoice()) return;
    const port = this.voiceFeedback();
    if (port !== undefined) {
      this.voiceFeedbackTiming.update(this.shownVoicePhase(), this.shownVoiceElapsed(), this.endCueAllowed(), port);
    }
  }

  private voiceFeedback(): VoiceFeedbackPort | undefined {
    if (this.voiceFeedbackPort !== undefined) return this.voiceFeedbackPort;
    const context = this.getUIContext().getHostContext();
    if (context !== undefined) {
      if (this.nativeVoiceFeedback === undefined) this.nativeVoiceFeedback = new NativeVoiceFeedback(context);
    }
    return this.nativeVoiceFeedback;
  }

  aboutToDisappear(): void {
    if (this.dictationScope) this.cancelLocalVoice();
    else if (this.voiceRecording() || this.voiceProcessing()) this.onInterruptVoice(true);
    this.registerVoiceFlush(undefined);
    this.releaseVoiceBackground?.();
    this.releaseVoiceBackground = undefined;
    ++this.markingGeneration;
    this.clearMarking();
    this.markedSources.forEach((original: string) => {
      if (original.startsWith(getContext(this).cacheDir + '/cindy-ink-')) discardComposerImage(original);
    });
    this.markedSources.clear();
    this.markedStrokes.clear();
    this.nativeVoiceFeedback?.invalidate();
    this.nativeVoiceFeedback = undefined;
    this.voiceFeedbackTiming = new VoiceFeedbackTiming();
  }

  private voiceRecording(): boolean {
    return voiceIsRecording(this.shownVoicePhase());
  }

  private voiceProcessing(): boolean {
    return voiceIsProcessing(this.shownVoicePhase());
  }

  private collapsedLabel(): string {
    return this.input || this.placeholder;
  }

  private activateMicrophone(): void {
    if (this.composerEnabled && !this.sending) {
      toggleVoiceRecording(this.shownVoicePhase(), (): void => this.startVoice(), (): void => this.stopVoice());
    }
  }

  @Builder
  collapsedInputButton() {
    Button() {
      Text(this.collapsedLabel())
        .fontSize(UI_FONT_BODY)
        .fontColor(this.input.length > 0 ? $r('app.color.text_primary') : $r('app.color.text_placeholder'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Start).width('100%')
    }
    .type(ButtonType.Normal)
    .layoutWeight(1)
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
    .backgroundColor(Color.Transparent)
    .enabled(this.composerEnabled)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .stateEffect(false)
    .accessibilityText(this.collapsedLabel())
    .onClick(() => this.onExpand())
  }

  @Builder
  composerVoiceButton() {
    if (this.hasVoice()) {
      DictationMicrophone({ phase: this.shownVoicePhase(), actionEnabled: this.composerEnabled && !this.sending,
        onToggle: (): void => this.activateMicrophone() })
    }
  }

  @Builder
  composerPrimaryButton() {
    if (this.streaming && !this.sending) {
      UiIconButton({
        glyph: $r('sys.symbol.square_fill'),
        label: '停止',
        iconRole: 'danger',
        actionEnabled: this.composerEnabled && this.stopEnabled,
        onAction: () => this.onAbort(),
      })
    }
    if (this.sending || !this.streaming || this.hasContent || this.canSend || this.shownVoicePreview()) {
      UiIconButton({
        glyph: $r('sys.symbol.arrow_up'),
        label: '发送',
        loading: this.sending,
        loadingLabel: '发送中',
        actionEnabled: this.composerEnabled && (this.canSend ||
          (!!this.localVoicePreview && this.dictationSendAllowed)),
        onAction: () => this.submitInput(),
      })
    }
  }

  @Builder
  composerModelClosedToolbarItem() {
    ListItem() {
      Row() {
        this.composerModelButton()
      }
      .height(44)
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  composerAddButton() {
    // 可用态必须直接绑定状态：@Builder 按值传参只取首帧值，草稿恢复晚于首帧时按钮会永久置灰。
    UiIconButton({
      glyph: $r('sys.symbol.plus'),
      label: '添加附件或上下文',
      actionEnabled: this.composerEnabled && !this.sending && !this.pickingImages && !this.pickingFiles,
      onAction: () => this.onAdd(),
    })
  }

  /** 工具栏左侧控制保持固定顺序；末尾主操作固定到右侧。 */
  @Builder
  composerToolbarLeadingItems() {
    if (this.showAddButton) {
      ListItem() { this.composerAddButton() }
    }

    if (this.hasPermissionOptions) {
      ListItem() {
        Row() {
          this.composerPermissionButton()
        }
        .height(44)
        .alignItems(VerticalAlign.Center)
      }
    }

    if (this.planModeEnabled) {
      ListItem() {
        Row() {
          Button('计划')
            .height(44)
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.chat_cta_text'))
            .backgroundColor($r('app.color.chat_cta'))
            .borderRadius(UI_RADIUS_PILL)
            .padding({ left: 12, right: 12 })
            .clickEffect(UI_CLICK_EFFECT)
            .enabled(this.composerEnabled && this.remoteControlsEnabled && !this.contextBusy)
            .accessibilityText('关闭计划模式')
            .onClick(() => this.onPlanToggle())
        }
        .height(44)
        .alignItems(VerticalAlign.Center)
      }
    }

    if (this.hasModelChip()) {
      this.composerModelClosedToolbarItem()
    }

    if (this.teamCount >= 0) {
      ListItem() { this.composerTeamButton(this.expandedTeamMode() === ComposerTeamPill.Compact) }
    }
  }

  /** 固定高度的统一加载占位；不提前泄露任一按钮，能力落定后整排一次替换。 */
  @Builder
  composerToolbarLoading() {
    Row({ space: 8 }) {
      LoadingProgress()
        .width(16)
        .height(16)
        .color($r('app.color.text_tertiary'))
      Text('正在加载工具栏…')
        .fontSize(UI_FONT_CAPTION)
        .fontColor($r('app.color.text_tertiary'))
        .maxLines(1)
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  inputController?: TextAreaController;
  @Prop keyboardOnFocus: boolean = true;
  onSelectionChange: (start: number, end: number) => void = (_start: number, _end: number) => {};
  onInputReady: () => void = () => {};
  onInputTouch: () => void = () => {};

  @Builder
  fullScreenButton() {
    if (this.onOpenFullScreen && !this.fullScreen) {
      UiIconButton({
        glyph: $r('sys.symbol.arrow_up_left_and_arrow_down_right'),
        label: harmonyV12String(this.getUIContext().getHostContext(), 'v163_composer_fullscreen'),
        onAction: () => this.onOpenFullScreen?.(),
      })
    }
  }

  @Builder
  editorField() {
    Row({ space: 6 }) {
      Column() {
        ForEach([this.inputGeneration], (generation: number) => {
          TextArea({ placeholder: this.placeholder, text: this.editorText(), controller: this.inputController ?? this.voiceController })
            .id(this.inputId)
            .enableKeyboardOnFocus(this.keyboardOnFocus)
            .onTextSelectionChange((start: number, end: number) => {
              this.selectedText = this.editorText();
              this.selectionScope = this.dictationScope;
              this.selectionStart = start;
              this.selectionEnd = end;
              this.onSelectionChange(start, end);
            })
            .onAreaChange((_old: Area, area: Area) => {
              this.measuredEditorHeight = Number(area.height);
              if (this.measuredEditorHeight > 0) this.onInputReady();
            })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) this.onInputTouch();
            })
            .enabled(this.composerEnabled)
            .fontSize(UI_FONT_BODY)
            .placeholderFont({ size: UI_FONT_BODY })
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_placeholder'))
            .caretColor($r('app.color.chat_input_caret'))
            .backgroundColor(Color.Transparent)
            .maxLength(LONG_PASTE_MAX_CHARS)
            .align(Alignment.TopStart)
            .textAlign(TextAlign.Start)
            .padding({ left: 8, right: 8, top: COMPOSER_BODY_PADDING, bottom: COMPOSER_BODY_PADDING })
            .width('100%')
            .height(this.fullScreen ? '100%' : 'auto')
            .constraintSize(this.fullScreen ? {} : {
              minHeight: composerBodyMinimum(this.editingBodyLimit(), this.editorDragHeight),
              maxHeight: this.editingBodyLimit(),
            })
            .onAppear(() => { this.focusInputAfterAppear(); this.moveVoiceCaret(); })
            .onFocus(() => this.onFocusChange(true))
            .onBlur(() => {
              this.onComposingChange(false);
              this.onFocusChange(false);
            })
            .onChange((value: string, preview?: PreviewText) => {
              if (!this.acceptsInput(generation)) return;
              if (preview !== undefined && preview.value.length > 0) {
                this.interruptVoiceForEdit(true);
                this.onComposingChange(true, value.slice(0, preview.offset) + preview.value + value.slice(preview.offset));
                return;
              }
              this.onComposingChange(false);
              this.applyEditorChange(value);
            })
        }, (generation: number): string => String(generation))
      }
      .layoutWeight(1)
      .height(this.fullScreen ? '100%' : undefined)
      .backgroundColor(Color.Transparent)
      .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_MOVE })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .layoutWeight(this.fullScreen ? 1 : 0)
  }

  @Builder
  composerInputSurface() {
    Column({ space: this.editorGap }) {
      Column({ space: this.editorGap }) {
        if (this.showStreamingStatus && this.streaming && this.expanded()) {
          Row({ space: 6 }) {
            LoadingProgress()
              .width(12)
              .height(12)
              .color($r('app.color.chat_status_accent'))
            Text('思考中…')
              .fontSize(UI_FONT_CAPTION)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.chat_status_accent'))
            Row().layoutWeight(1)
            Text(this.streamingElapsedText)
              .fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .height(30)
          .padding({ left: 12, right: 12 })
          .attributeModifier(new StatusSurface('thinking', this.floatingGlass ? glassTint(FLOATING_GLASS_LEVEL, this.glassColorMode) : undefined))
          .clip(true)
          .transition(uiRevealTransition())
        }

        // 组件模糊与语义化半透明底色共用同一个输入面板背景。
        if (this.hasVoice() && this.canRetryVoice) {
          Button($r('app.string.voice_retry_recognition')).buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(UI_FONT_BODY).fontColor($r('app.color.accent')).constraintSize({ minHeight: 44 })
            .enabled(!this.voiceRecording() && !this.voiceProcessing())
            .onClick(() => this.onRetryVoice())
        } else if (this.hasVoice() && this.canUndoVoice) {
          Button($r('app.string.voice_restore_original')).buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(UI_FONT_BODY).fontColor($r('app.color.accent')).constraintSize({ minHeight: 44 })
            .enabled(!this.voiceRecording() && !this.voiceProcessing())
            .onClick(() => this.onUndoVoice())
        }
        if (this.hasVoice() && this.shownVoicePermissionDenied()) {
          Text($r('app.string.voice_ui_permission_help'))
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: 12, right: 12, bottom: 4 })
        }
      }
      .width('100%')
      .onAreaChange((_old: Area, area: Area) => {
        this.statusExtent = Number(area.height);
        this.reportMinimumHeight();
      })
      Column({ space: this.expanded() ? this.editorGap : 0 }) {
        if (this.expanded()) {
          if (!this.fullScreen) {
            Row() {
              Row().width(36).height(4).borderRadius(UI_RADIUS_PILL).backgroundColor($r('app.color.text_tertiary'))
            }.width('100%').height(this.grabberExtent).justifyContent(FlexAlign.Center)
              .gesture(PanGesture({ direction: PanDirection.Vertical })
                .onActionStart(() => this.beginEditorDrag())
                .onActionUpdate((event: GestureEvent) => this.updateEditorDrag(event.offsetY))
                .onActionEnd(() => this.endEditorDrag(false))
                .onActionCancel(() => this.endEditorDrag(true)))
          }
          if (this.hasEditorAttachments()) {
            Scroll() {
              Column({ space: 6 }) {
                if (this.images.length > 0) {
                  List({ space: 0 }) {
                    ForEach(this.images, (image: ComposerImage) => {
                      ListItem() {
                        this.composerImageItem(image)
                      }
                    }, (image: ComposerImage) => composerAttachmentRenderKey(
                      image.localId, image.status, image.uploadRevision) + ':' + image.uploadPercent)
                  }
                  .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
                  .listDirection(Axis.Horizontal)
                  .width('100%')
                  .height(this.onAnnotateImage || this.images.some((image: ComposerImage): boolean => image.status === 'failed')
                    ? 106 : Math.max(76, 62 + 16 * getSystemFontSizeScale()))
                  .transition(uiRevealTransition())
                }

                if (this.files.length > 0) {
                  List({ space: 0 }) {
                    ForEach(this.files, (file: ComposerFile) => {
                      ListItem() { this.composerFileItem(file) }
                    }, (file: ComposerFile) => composerAttachmentRenderKey(
                      file.localId, file.status, file.uploadRevision) + ':' + file.uploadPercent + ':' + file.hashPercent + ':' + file.stalled)
                  }
                  .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
                  .listDirection(Axis.Horizontal)
                  .width('100%')
                  .height(Math.max(56, (this.files.some((file: ComposerFile): boolean => file.stalled) ? 52 : 34) * getSystemFontSizeScale() + 8))
                  .transition(uiRevealTransition())
                }


                if (this.atoms.length > 0) {
                  List({ space: 0 }) {
                    ForEach(this.atoms, (atom: ComposerAtomPresentation) => {
                      ListItem() { this.composerAtomItem(atom) }
                    }, (atom: ComposerAtomPresentation) => `${atom.index}-${atom.type}`)
                  }
                  .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
                  .listDirection(Axis.Horizontal)
                  .width('100%')
                  .height(Math.max(48, 34 * getSystemFontSizeScale() + 8))
                  .transition(uiRevealTransition())
                }

              }.width('100%')
            }
            .width('100%')
            .constraintSize({ maxHeight: this.fullScreen ? '40%' : this.attachmentLimit() })
            .onAreaChange((_old: Area, area: Area) => { this.attachmentExtent = Number(area.height); })
            .scrollBar(BarState.Off)
          }
          this.editorField()

          Stack({ alignContent: Alignment.Center }) {
            // 目录加载只替换左侧工具，右侧发送或停止始终保留。
            Row({ space: 6 }) {
              if (this.toolbarReady) {
                List({ space: 6 }) {
                  this.composerToolbarLeadingItems()
                }
                .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
                .listDirection(Axis.Horizontal)
                .height(UI_TOUCH_TARGET_MIN)
                .layoutWeight(1)
                .scrollBar(BarState.Off)
              } else {
                Row() {
                  this.composerToolbarLoading()
                }.layoutWeight(1)
              }
              this.fullScreenButton()
              if (this.onMention) {
                UiIconButton({ glyph: $r('sys.symbol.at'), label: this.mentionLabel,
                  onAction: (): void => { this.onMention?.(); } })
              }
              if (this.shownVoicePhase() === VoicePhase.Refining) { this.voiceRefiningHint() }
              this.composerVoiceButton()
              this.composerPrimaryButton()
            }
            .width('100%')
            .height(UI_TOUCH_TARGET_MIN)
            .alignItems(VerticalAlign.Center)
          }.width('100%')
        } else {
          Row({ space: COMPOSER_COLLAPSED_ROW_GAP }) {
            if (this.showAddButton) {
              Row() { this.composerAddButton() }.width(UI_TOUCH_TARGET_MIN).flexShrink(0)
            }
            if (this.toolbarReady && this.hasPermissionOptions) {
              Row() { this.composerPermissionButton() }.width(UI_TOUCH_TARGET_MIN).flexShrink(0)
            }
            if (this.collapsedLayout().modelLabel > 0) {
              Row() { this.composerModelButton(false, true) }.flexShrink(1)
            } else if (this.toolbarReady && this.hasModelChip()) {
              Row() { this.composerModelButton(true) }.width(UI_TOUCH_TARGET_MIN).flexShrink(0)
            }
            if (this.collapsedLayout().team !== ComposerTeamPill.Hidden) {
              Row() { this.composerTeamButton(this.collapsedLayout().team === ComposerTeamPill.Compact) }.flexShrink(0)
            }
            this.collapsedInputButton()
            if (this.collapsedLayout().fullScreen) {
              this.fullScreenButton()
            }
            if (this.onMention) {
              UiIconButton({ glyph: $r('sys.symbol.at'), label: this.mentionLabel,
                onAction: (): void => { this.onMention?.(); } })
            }
            this.composerVoiceButton()
            if (this.sending || this.streaming || this.canSend) {
              this.composerPrimaryButton()
            }
          }
          .width('100%')
          .constraintSize({ minHeight: COMPOSER_COLLAPSED_HEIGHT })
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .height(this.fullScreen ? '100%' : undefined)
      .constraintSize({ minHeight: 36 })
      .padding({
        left: COMPOSER_COLLAPSED_ROW_INSET,
        right: COMPOSER_COLLAPSED_ROW_INSET,
        top: this.expanded() ? this.editorInset : 0,
        bottom: this.expanded() ? this.editorInset : 0,
      })
      .attributeModifier(new ComposerInputSurface(!this.fullScreen && this.floatingGlass))
      .borderRadius(COMPOSER_SURFACE_RADIUS)
      .clip(true)
      // 手势挂在常驻背板上，收起态拖出编辑区后仍能收到同一次手势的更新和结束。
      .gesture(PanGesture({ direction: PanDirection.Vertical })
        .tag('composer-collapsed-pull')
        .onActionStart(() => {
          this.collapsedSurfaceDragging = !this.expanded();
          if (this.collapsedSurfaceDragging) this.beginEditorDrag();
        })
        .onActionUpdate((event: GestureEvent) => {
          if (this.collapsedSurfaceDragging) this.updateEditorDrag(event.offsetY);
        })
        .onActionEnd(() => {
          if (!this.collapsedSurfaceDragging) return;
          this.collapsedSurfaceDragging = false;
          this.endEditorDrag(false);
        })
        .onActionCancel(() => {
          if (!this.collapsedSurfaceDragging) return;
          this.collapsedSurfaceDragging = false;
          this.endEditorDrag(true);
        }))
      .onGestureJudgeBegin((info: GestureInfo): GestureJudgeResult =>
        info.tag === 'composer-collapsed-pull' && this.expanded() ? GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE)
      .layoutWeight(this.fullScreen ? 1 : 0)
      .justifyContent(FlexAlign.End)
      .onAreaChange((_old: Area, area: Area): void => {
        this.composerContentWidth = Number(area.width);
      })
    }
    .width('100%')
    .height(this.fullScreen ? '100%' : undefined)
  }

  @Builder
  voiceRefiningHint() {
    Text($r('app.string.voice_ui_refining')).fontSize(UI_FONT_CAPTION)
      .fontColor($r('app.color.text_secondary')).maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.composerInputSurface()
      }
      .bindContentCover($$this.draftFilePreviewOpen, this.draftFileOverlay(this.draftFileExit),
        uiWindowPaneSheetOptions((): void => this.closeDraftFilePreview()))
      .width('100%')
      .height(this.fullScreen ? '100%' : undefined)
      .padding({
        left: this.horizontalPadding,
        right: this.horizontalPadding,
        top: this.floatingGlass ? 0 : 4,
        bottom: this.floatingGlass ? this.floatingBottomInset : 2,
      })
    }
    .bindContentCover($$this.marking, this.markingOverlay(this.markingExit),
      uiWindowPaneSheetOptions((): void => this.closeMarking()))
    .width('100%')
    .height(this.fullScreen ? '100%' : undefined)
    .padding({ bottom: this.fullScreen ? this.keyboardInset : 0 })
    .constraintSize({ maxWidth: this.fullScreen ? '100%' : this.maxContentWidth > 0 ? this.maxContentWidth : (this.floatingGlass ? 720 : 760) })
    .alignSelf(ItemAlign.Center)
  }
}
