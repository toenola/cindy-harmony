import { PaneSheetScrollConnection, paneSheetList, paneSheetScroll } from '../../components/common/PaneSheetScroll';
import { FileMediaPlayer } from '../../components/common/FileMediaPlayer';
import { DrawerGesture } from '../../components/common/TaskDrawer';
import { FLOATING_GLASS_LEVEL, PREVIEW_CAPSULE_GLASS_LEVEL, SHEET_GLASS_LEVEL, SURFACE_GRID_GAP, SURFACE_LIST_DIVIDER_END } from '../../components/common/UiSurfaceTokens';
import { GlassCard } from '../../components/common/GlassCard';
import { glassTint, FloatingGlass } from '../../components/common/UiSurfaceModifiers';
import { statusBarForeground } from '../../core/SystemBarAppearance';
import { UI_COLOR_MODE_STORAGE_KEY } from '../../components/UiKit';
import { BlurStrategy, HdsNavigation, HdsNavigationTitleMode, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { KeyCode } from '@kit.InputKit';
import { UiActionButton, UiIconButton, UiProgressMark } from '../../components/common/UiActions';
import { UiCard } from '../../components/common/UiList';
import { image } from '@kit.ImageKit';
import { SymbolGlyphModifier, LengthMetrics, window } from '@kit.ArkUI';
import { WorkdirAnnotation } from './WorkdirAnnotation';
import { WorkdirModelLease, stageWorkdirModel } from '../../core/files/WorkdirModel';
import { WorkdirModelView } from './WorkdirModelView';
import { workdirPreferences } from '../../core/files/WorkdirPreferences';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { WorkdirHtmlSnapshot, buildWorkdirHtmlSnapshot } from '../../core/files/WorkdirHtmlSnapshot';
import { WorkdirHtmlReader } from './WorkdirHtmlReader';
import { WorkdirDrawio } from './WorkdirDrawio';
import { presignGet, deleteUpload } from '../../core/attachments/AttachmentUpload';
import { WorkdirPdf } from './WorkdirPdf';
import { common } from '@kit.AbilityKit';
import { WorkdirPreviewMedia, workdirPreviewKind } from '../../core/files/WorkdirPreview';
import { RelayRoute } from '../../core/device-link/RelayRoute';
import { WorkdirSystemDownload, DownloadReceipt } from '../../core/files/WorkdirSystemDownload';
import { decodeInlineFile, exceedsAgentNetFileLimit } from '../../core/files/InlineFile';
import { WorkdirDownload, WORKDIR_DOWNLOAD_MAX_BYTES } from '../../core/files/WorkdirDownload';
import { FileDownloadSlot, workdirDownloadPercent } from '../../core/files/WorkdirDownloadState';
import { MermaidDiagramView } from '../../components/MermaidDiagramView';
import { MarkdownBlockList } from '../../components/common/MarkdownBlockList';
import { PagedTextDocument } from '../../components/common/PagedTextDocument';
import { downloadTextPreviewFile, TEXT_PREVIEW_BINARY } from '../../core/files/TextPreviewFile';
import { TextPreviewPages } from '../../core/files/TextPreviewPages';
import { PreviewSwipe } from '../../core/files/PreviewSwipe';
import { MdBlock, parseMarkdown } from '../../core/messages/MarkdownParser';
import { pasteboard } from '@kit.BasicServicesKit';
import { uiMenuOptions, uiOverlayBuildId, uiOverlayTrace, uiToast } from '../../components/common/UiOverlay';
import { UI_FONT_CHART_LABEL, UI_FONT_LIST_TITLE, UI_FONT_TITLE_S, UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_CAPTION, UI_SPACE_TIGHT, UI_SPACE_INLINE, UI_SPACE_GROUP, UI_ICON_SIZE_STANDARD, UI_TOUCH_TARGET_MIN, UI_RADIUS_CONTENT, UI_ICON_CLICK_EFFECT, UI_LIST_CLICK_EFFECT, UI_RADIUS_CONTROL, UI_RADIUS_PILL } from '../../components/UiKit';
import { localDateLabel, harmonyV12String } from '../../core/HarmonyStrings';
import { AppServices } from '../../core/AppServices';
import { AppConfig } from '../../AppConfig';
import { readStr, recordOrEmpty } from '../../core/tasks/TaskModels';
import { WorkdirEntry, WorkdirFileIndex, WorkdirReadFence, WorkdirRequest, WorkdirWatchDebounce, workdirEntries, workdirListRequest, workdirName, workdirParent } from '../../core/files/WorkdirFiles';

const THUMB_WIDTH = 76;
const THUMB_HEIGHT = 96;

/** 文件大小：与 iOS 一致，1 位小数（≥100 取整），如 2.1 KB、7.0 KB、128 KB。 */
function workdirSizeLabel(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes < 0) return '';
  if (bytes < 1024) return `${bytes} B`;
  const units = ['KB', 'MB', 'GB', 'TB'];
  let value = bytes / 1024;
  let unit = 0;
  while (value >= 1024 && unit < units.length - 1) { value /= 1024; unit++; }
  return `${value >= 100 ? Math.round(value) : value.toFixed(1)} ${units[unit]}`;
}

@Builder
function emptyWorkdirAction() {
}

function workdirThumbHeight(row: WorkdirEntry): number {
  return row.folder ? UI_TOUCH_TARGET_MIN : THUMB_HEIGHT;
}

@Component
struct WorkdirTitle {
  @Prop fullTitle: string = '';
  @Prop name: string = '';
  @Prop panelEmbedded: boolean = false;

  onMeasureSize(_self: GeometryInfo, children: Measurable[], constraint: ConstraintSizeOptions): SizeResult {
    const context = this.getUIContext();
    const text = context.getMeasureUtils().measureTextSize({
      textContent: this.fullTitle, fontSize: this.panelEmbedded ? UI_FONT_TITLE_S : UI_FONT_LIST_TITLE,
      fontWeight: this.panelEmbedded ? FontWeight.Bold : FontWeight.Medium,
    });
    const arrow = context.fp2px(parseFloat(UI_FONT_SECONDARY));
    if (context.px2vp(Number(text.width) + arrow) + UI_SPACE_TIGHT <= Number(constraint.maxWidth)) {
      children[1].measure({ maxWidth: 0, maxHeight: 0 });
      return children[0].measure(constraint);
    }
    children[0].measure({ maxWidth: 0, maxHeight: 0 });
    return children[1].measure(constraint);
  }

  onPlaceChildren(_self: GeometryInfo, children: Layoutable[], _constraint: ConstraintSizeOptions): void {
    children.forEach((child: Layoutable): void => child.layout({ x: 0, y: 0 }));
  }

  @Builder
  titleRow(full: boolean) {
    Row({ space: UI_SPACE_TIGHT }) {
      Text(full ? this.fullTitle : this.name)
        .fontSize(this.panelEmbedded ? UI_FONT_TITLE_S : UI_FONT_LIST_TITLE)
        .fontWeight(this.panelEmbedded ? FontWeight.Bold : FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_ALL)
        .constraintSize({ maxWidth: "calc(100% - " + UI_FONT_SECONDARY + " - " + UI_SPACE_TIGHT + "vp)" })
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(UI_FONT_SECONDARY).flexShrink(0)
        .fontColor([$r('app.color.text_secondary')])
    }.clip(true).accessibilityLevel('no-hide-descendants')
  }

  build() {
    ForEach([true, false], (full: boolean) => {
      this.titleRow(full)
    }, (full: boolean): string => full.toString())
  }
}

@Component
export struct WorkdirBrowser {
  sheetScroll?: PaneSheetScrollConnection;
  private readonly sheetList: Scroller = new Scroller();
  private readonly sheetGrid: Scroller = new Scroller();
  private readonly sheetPreviewList: Scroller = new Scroller();
  private readonly sheetPreviewScroll: Scroller = new Scroller();
  @Prop paneGlass: boolean = false;
  @Prop onSheet: boolean = false;
  @Prop panelEmbedded: boolean = false;
  @Prop device: string = '';
  @Prop workdir: string = '';
  registerBack?: (handler: () => void) => void;
  @Prop bottomInset: number = 0;
  @Prop showPanelBack: boolean = false;
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private systemBarColorMode: number = -1;
  @BuilderParam panelMark: () => void = emptyWorkdirAction;
  @BuilderParam panelSwitch: () => void = emptyWorkdirAction;
  leavePanel: () => void = (): void => {};
  @State private statsHeight: number = 0;
  @Prop initialFile: string = '';
  private initialFilePending: boolean = true;
  @Prop initialPath: string = '';
  close: () => void = (): void => {};
  annotate: ((bytes: ArrayBuffer) => boolean) | undefined = undefined;
  reference: ((path: string, folder: boolean) => void) | undefined = undefined;

  private copy(path: string): void {
    if (!this.current()) return;
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, path);
    void pasteboard.getSystemPasteboard().setData(data).then((): void => {
      if (this.current()) uiToast(this.getUIContext(), '已复制路径');
    }).catch((): void => {
      if (this.current()) uiToast(this.getUIContext(), '复制失败');
    });
  }
  @State private thumbs: Map<string, string> = new Map();
  private thumbVisible: Map<string, WorkdirEntry> = new Map();
  private thumbPending: Set<string> = new Set();
  private thumbActive: number = 0;
  @State private headerMenu: string = '';
  @State private itemMenuKey: string = '';
  @State private path: string = '';
  @State private entries: WorkdirEntry[] = [];
  @State private searchSummary: string = '';
  @State private searchPending: boolean = false;
  @State private sourceLines: string[] = [];
  @State private matches: WorkdirEntry[] = [];
  @State private loading: boolean = false;
  @State private error: string = '';
  @State private listMode: boolean = false;
  @State private sort: string = 'name';
  @State private searching: boolean = false;
  @State private contents: boolean = false;
  @State private query: string = '';
  @State @Watch('syncSheetPreview') private preview: WorkdirEntry | null = null;
  @State private body: string = '';
  @State private textPreviewPending: boolean = false;
  @State private textPages: TextPreviewPages | null = null;
  @State private modelLease: WorkdirModelLease | null = null;
  @State private htmlSnapshot: WorkdirHtmlSnapshot | null = null;
  @State @Watch('syncSheetPreview') private drawing: boolean = false;
  @State private drawingBusy: boolean = false;
  @State private drawingImage: image.PixelMap | null = null;
  @State private drawingWidth: number = 0;
  @State private drawingHeight: number = 0;
  @State private diagramReady: boolean = false;
  @State @Watch('syncSheetPreview') private previewKind: string = '';
  @State private previewUrl: string = '';
  @State private blocks: MdBlock[] = [];
  @State private completedDownloads: Map<string, number> = new Map();
  @State private waitingDownloads: WorkdirEntry[] = [];
  @State private downloadPath: string = '';
  @State private failedDownloads: string[] = [];
  @State private downloadsPaused: boolean = false;
  @State private downloadPhase: string = '';
  @State private downloadReceived: number = 0;
  @State private downloadTotal: number = 0;
  private pausedPreparation: boolean = false;
  private downloadCancelled: boolean = false;
  private heldNotice: ResourceStr = '';
  private systemDownload: WorkdirSystemDownload | undefined = undefined;
  private receipt: DownloadReceipt | undefined = undefined;
  private download: WorkdirDownload | undefined = undefined;
  private media: WorkdirPreviewMedia | null = null;
  @State private siblings: WorkdirEntry[] = [];
  private mediaEpoch: number = 0;
  private mediaScope: string = '';
  @State private columns: number = 3;
  private active: boolean = false;
  private preferenceRevision: number = 0;
  private foreground: boolean = true;
  private epoch: number = 0;
  private readFence: WorkdirReadFence = new WorkdirReadFence();
  private watchDebounce: WorkdirWatchDebounce = new WorkdirWatchDebounce();
  private searchSeq: number = 0;
  private previewSeq: number = 0;
  private owner: string = '';
  private ownerDevice: string = '';
  private ownerWorkdir: string = '';
  private watchScope: string = '';
  private watchRun: Promise<void> = Promise.resolve();
  private watchTimer: number = -1;
  private watchDirty: boolean = false;
  @State private showIgnoredDirs: boolean = false;
  @State private showIgnoredSupported: boolean | undefined = undefined;
  @State private ignoredReady: boolean = false;
  private lastListedIgnored: boolean = false;
  private ignoredScope: string = '';
  private searchTimer: number = -1;
  @State private partialIndexSize: number = 0;
  private index: WorkdirFileIndex | null = null;
  private readonly textSwipe: PreviewSwipe = new PreviewSwipe();
  private indexRun: Promise<WorkdirFileIndex> | null = null;
  private indexSeq: number = 0;
  private indexStale: boolean = false;
  private cache: Map<string, WorkdirEntry[]> = new Map();
  private offWatch?: () => void;
  private offStatus?: () => void;
  private offLifecycle?: () => void;
  private offDownloadAuth?: () => void;

  aboutToAppear(): void {
    this.registerBack?.((): void => this.back());
    const services = AppServices.instance;
    this.active = true;
    this.owner = services.usageCardOwner;
    this.ownerDevice = this.device;
    this.ownerWorkdir = this.workdir;
    this.path = this.initialPath;
    this.systemDownload = new WorkdirSystemDownload(getContext(this) as common.UIAbilityContext);
    this.downloadsPaused = services.client.getStatus(this.device) !== 'online' || services.tasks.confirmedComputerOffline(this.device);
    this.restoreDownload();
    const revision = this.preferenceRevision;
    void workdirPreferences.restore(getContext(this) as common.Context, this.owner, this.device, this.workdir)
      .then((value: string): void => {
        if (!this.current() || revision !== this.preferenceRevision) return;
        const fields = value.split(':');
        if (fields.length !== 2 || ['name', 'date', 'size'].indexOf(fields[1]) < 0) return;
        this.listMode = fields[0] === 'list';
        this.sort = fields[1];
      }).catch((): void => {});
    this.offDownloadAuth = services.auth.onChanged((): void => {
      if (!this.current()) this.stopDownload(true);
    });
    this.offWatch = services.onWorkdirChanged(this.device, this.workdir, () => this.current(), () => this.changed());
    this.offStatus = services.onStatus((status: string): void => {
      if (!this.current()) { this.stopDownload(true); this.close(); return; }
      this.downloadsPaused = status !== 'online' || services.tasks.confirmedComputerOffline(this.device);
      if (this.downloadsPaused && this.downloadPhase === 'preparing') this.stopDownload(true);
      this.resetWatch(status === 'online' && this.foreground);
      if (status === 'online' && this.foreground) {
        this.restoreDownload();
        if (this.showIgnoredDirs) void this.resolveIgnoredCapability().then((): void => { void this.reload(); });
        else this.reload();
      }
    });
    this.offLifecycle = services.onModulePush((device: string, channel: string, payload: Object | undefined): void => {
      if (channel === 'app-foreground') {
        this.setForeground(payload === true);
      } else if (channel === 'link-opened' && device === this.device) {
        this.downloadsPaused = false;
        this.restoreDownload();
        return;
      } else if (channel !== 'link-closed' || device !== this.device) return;
      if (channel === 'link-closed') {
        this.downloadsPaused = true;
        if (this.downloadPhase === 'preparing') this.stopDownload(true);
      }
      this.resetWatch(channel === 'app-foreground' && this.foreground);
      if (channel === 'app-foreground' && this.foreground) this.reload();
      if (channel === 'link-closed' && (payload === 'revoked' || payload === 'ACCESS_REVOKED')) {
        this.stopDownload(true);
        this.cache.clear();
        this.entries = [];
        this.close();
      }
    });
    this.resetWatch(true);
    void this.restoreIgnoredPreference();
  }

  aboutToDisappear(): void {
    this.active = false;
    this.releaseTextPages();
    this.closeDrawing();
    this.resetWatch(false);
    this.offWatch?.();
    this.offStatus?.();
    this.offLifecycle?.();
    this.offDownloadAuth?.();
    clearTimeout(this.searchTimer);
    this.cache.clear();
    this.thumbVisible.clear();
    this.thumbs = new Map();
    this.modelLease?.dispose();
    this.modelLease = null;
    this.media?.dispose();
    this.media = null;
    this.stopDownload(true);
  }

  private current(): boolean {
    const services = AppServices.instance;
    return this.active && this.owner.length > 0 && this.owner === services.usageCardOwner &&
      this.device === this.ownerDevice && this.workdir === this.ownerWorkdir &&
      services.canReadWorkdir(this.device, this.workdir);
  }

  private resetWatch(want: boolean): void {
    const epoch = ++this.epoch;
    this.watchDirty = false;
    this.watchDebounce.cancel();
    clearTimeout(this.watchTimer);
    const device = this.ownerDevice;
    const root = this.ownerWorkdir;
    const services = AppServices.instance;
    this.watchRun = this.watchRun.then(async (): Promise<void> => {
      if (this.watchScope) {
        const previous = this.watchScope;
        this.watchScope = '';
        await services.releaseWorkdir(device, root, previous).catch((): void => {});
      }
      if (!want || epoch !== this.epoch || !this.current()) return;
      this.watchScope = services.moduleScope;
      await services.subscribeWorkdir(device, root, () => epoch === this.epoch && this.current());
    }).catch((): void => {});
  }

  // An event only dirties this visible directory. One read in flight, at most one
  // trailing reload, no polling or recovery action against the shared connection.
  private changed(): void {
    if (!this.foreground || !this.current()) return;
    clearTimeout(this.watchTimer);
    this.watchTimer = setTimeout(this.watchDebounce.next((): boolean => this.foreground && this.current(),
      (): void => {
        if (this.loading) this.watchDirty = true;
        else this.reload();
      }), 600);
  }

  private call(request: WorkdirRequest, current: () => boolean): Promise<Object | undefined> {
    return AppServices.instance.invokeOwnedWorkdir(this.device, request, () => this.current() && current());
  }

  private async restoreIgnoredPreference(): Promise<void> {
    try {
      const enabled = await workdirPreferences.restoreShowIgnored(getContext(this) as common.Context);
      if (!this.current()) return;
      this.showIgnoredDirs = enabled;
      if (enabled) await this.resolveIgnoredCapability();
    } catch (_error) {
      // Use the normal hidden listing when preferences or capability lookup fail.
    } finally {
      if (this.active) { this.ignoredReady = true; this.reload(); }
    }
  }

  private async resolveIgnoredCapability(): Promise<void> {
    const scope = AppServices.instance.moduleScope;
    if (!this.current() || (scope === this.ignoredScope && this.showIgnoredSupported !== undefined)) return;
    this.ignoredScope = scope;
    this.showIgnoredSupported = undefined;
    const current = (): boolean => this.current() && scope === AppServices.instance.moduleScope;
    try {
      const caps = await this.previewMedia().capabilities(current);
      if (current()) this.showIgnoredSupported = caps['showIgnoredDirs'] === true;
    } catch (_error) {
      // A transient failure is not an old host. The next explicit menu open may retry.
    }
  }

  private toggleIgnoredDirectories(): void {
    if (!this.current() || !this.ignoredReady || this.showIgnoredSupported !== true ||
      this.ignoredScope !== AppServices.instance.moduleScope) return;
    this.showIgnoredDirs = !this.showIgnoredDirs;
    workdirPreferences.saveShowIgnored(getContext(this) as common.Context, this.showIgnoredDirs);
    this.cache.clear();
    this.reload();
  }

  @State private pullRefreshing: boolean = false;

  private async pullRefresh(): Promise<void> {
    if (!this.current() || !this.foreground || this.loading || this.pullRefreshing) return;
    this.pullRefreshing = true;
    try {
      await this.reload();
      if (this.current() && this.error) uiToast(this.getUIContext(), this.error);
    } finally {
      this.pullRefreshing = false;
    }
  }

  private async reload(): Promise<void> {
    if (!this.current() || !this.foreground || !this.ignoredReady) return;
    if (this.loading) { this.watchDirty = true; return; }
    const path = this.path;
    const request = workdirListRequest(this.workdir, path, this.showIgnoredDirs,
      this.ignoredScope === AppServices.instance.moduleScope ? this.showIgnoredSupported : undefined);
    const showIgnored = request.showIgnoredDirs === true;
    const preference = this.showIgnoredDirs;
    const current = this.readFence.capture(path, (): string => this.path,
      (): boolean => this.current() && this.showIgnoredDirs === preference);
    this.loading = true;
    this.error = '';
    await this.call(request, current)
      .then((value: Object | undefined): void => {
        if (!current() || !this.current()) return;
        this.entries = workdirEntries(value);
        if (this.initialFilePending && this.initialFile) {
          this.initialFilePending = false;
          const target = this.entries.find((entry: WorkdirEntry): boolean =>
            entry.path === this.initialFile && !entry.folder);
          if (target !== undefined) this.open(target);
        }
        this.cache.set(path, this.entries);
        if (this.cache.size > 24) this.cache.delete(this.cache.keys().next().value as string);
        // Desktop's filename index is independent of directory visibility.
        if (this.lastListedIgnored === showIgnored) {
          if (!this.searching || this.contents) this.index = null;
          else if (this.preview !== null) this.indexStale = true;
          else void this.refreshIndex();
        }
        this.lastListedIgnored = showIgnored;
      })
      .catch((error: Error): void => {
        if (current() && this.current()) this.error = this.failure(error);
      })
      .finally((): void => {
        this.loading = false;
        if (this.current() && (this.watchDirty || path !== this.path)) { this.watchDirty = false; void this.reload(); }
      });
  }

  private go(path: string): void {
    if (!this.current()) return;
    this.preview = null;
    ++this.previewSeq;
    this.searching = false;
    ++this.searchSeq;
    this.thumbVisible.clear();
    this.path = path;
    this.entries = this.cache.get(path) ?? [];
    this.reload();
  }

  private search(): void {
    clearTimeout(this.searchTimer);
    const seq = ++this.searchSeq;
    const current = (): boolean => this.searching && seq === this.searchSeq;
    const query = this.query.trim();
    this.searchPending = false;
    this.matches = [];
    this.searchSummary = '';
    if (!this.searching || !this.current()) return;
    if (!this.contents) {
      if (this.indexStale) { this.indexStale = false; this.index = null; }
      if (this.index) { this.applyIndex(this.index, query); return; }
      this.searchPending = true;
      void this.readIndex().then((index: WorkdirFileIndex): void => {
        if (!this.current()) return;
        this.index = index;
        if (current()) this.applyIndex(index, query);
      }).catch((error: Error): void => {
        if (this.current() && current()) this.error = this.failure(error);
      }).finally((): void => {
        if (current()) this.searchPending = false;
      });
      return;
    }
    if (query.length < 2) return;
    this.searchPending = true;
    this.searchTimer = setTimeout((): void => {
      const request = new WorkdirRequest('searchCollect', this.workdir);
      request.query = query;
      request.maxMatches = 200;
      void this.call(request, current).then((value: Object | undefined): void => {
        if (!current() || !this.current()) return;
        const result = recordOrEmpty(value);
        const matches = result['matches'];
        if (!Array.isArray(matches)) return;
        this.searchSummary = (Number(result['totalMatches']) || 0) + ' 处匹配，' +
          (Number(result['totalFiles']) || 0) + ' 个文件' + (result['truncated'] === true ? '（结果已截断）' : '');
        this.matches = (matches as Object[]).map((match: Object): WorkdirEntry => {
          const row = recordOrEmpty(match);
          const path = readStr(row, 'relPath');
          const entry = new WorkdirEntry(workdirName(path), path, false, 0, 0, Number(row['lineNumber']) || 0);
          const text = readStr(row, 'lineText').trim();
          const matchAt = Math.max(0, text.toLowerCase().indexOf(query.toLowerCase()));
          const left = Math.max(0, matchAt - 40);
          entry.excerpt = (left > 0 ? '…' : '') + text.slice(left, left + 220);
          return entry;
        });
      }).catch((error: Error): void => {
        if (current() && this.current()) this.error = this.failure(error);
      }).finally((): void => {
        if (current()) this.searchPending = false;
      });
    }, 450);
  }

  private readIndex(): Promise<WorkdirFileIndex> {
    if (this.indexRun) return this.indexRun;
    const request = new WorkdirRequest('listAllFiles', this.workdir);
    request.cap = 20000;
    const run: Promise<WorkdirFileIndex> = this.call(request, () => this.searching && !this.contents).then((value: Object | undefined): WorkdirFileIndex => {
      const result = recordOrEmpty(value);
      const failure = readStr(result, 'error');
      if (failure) throw new Error(failure);
      const files = result['files'];
      return new WorkdirFileIndex(Array.isArray(files) ? (files as string[]) : [], result['truncated'] === true);
    }).finally((): void => {
      if (this.indexRun === run) this.indexRun = null;
    });
    this.indexRun = run;
    return run;
  }

  private async refreshIndex(): Promise<void> {
    const seq = ++this.indexSeq;
    this.indexStale = false;
    try {
      if (this.indexRun) await this.indexRun.catch((): void => {});
      if (seq !== this.indexSeq) return;
      if (!this.index && this.searching && !this.contents) this.searchPending = true;
      const index = await this.readIndex();
      if (seq !== this.indexSeq || !this.current()) return;
      this.index = index;
      if (this.searching && !this.contents) this.applyIndex(index, this.query.trim());
    } catch (error) {
      if (seq !== this.indexSeq || !this.current()) return;
      if (!this.searching || this.contents) this.index = null;
      else if (!this.index) this.error = this.failure(error as Error);
    } finally {
      if (seq === this.indexSeq && this.searching && !this.contents) this.searchPending = false;
    }
  }

  private nameSearchHint(): ResourceStr {
    if (!this.query.trim()) return $r('app.string.v170_file_search_prompt');
    if (this.searchPending) return $r('app.string.v170_file_search_indexing');
    const found = this.matches.length > 0;
    if (this.index === null) return '';
    if (this.partialIndexSize > 0) {
      const size = this.partialIndexSize.toLocaleString(AppConfig.locale);
      return found ? $r('app.string.v170_file_search_partial', size) : $r('app.string.v170_file_search_partial_none', size);
    }
    return found ? '' : $r('app.string.v170_file_search_none');
  }

  private failure(error: Error): string {
    const message = String(error);
    if (message.includes('CHANNEL_NOT_ALLOWED')) return '电脑版本不支持文件浏览，请更新电脑端';
    if (message.includes('PERMISSION') || message.includes('REMOTE_DISABLED')) return '没有访问此工作目录的权限';
    if (exceedsAgentNetFileLimit(message)) return harmonyV12String(getContext(this), 'v170_agent_net_file_limit');
    return '未能读取远程文件，请重新同步';
  }

  private applyIndex(index: WorkdirFileIndex, query: string): void {
    this.partialIndexSize = index.truncated ? index.files.length : 0;
    if (!query) return;
    const key = query.toLowerCase();
    this.matches = index.files.filter((path: string): boolean => path.toLowerCase().includes(key)).slice(0, 200)
      .map((path: string): WorkdirEntry => new WorkdirEntry(workdirName(path), path, false, 0, 0));
  }

  private previewMedia(): WorkdirPreviewMedia {
    const services = AppServices.instance;
    if (this.media === null || this.mediaScope !== services.moduleScope) {
      this.media?.dispose();
      this.mediaScope = services.moduleScope;
      this.mediaEpoch++;
      this.media = new WorkdirPreviewMedia(services.createOwnedHostMedia(), this.device, this.workdir,
        (request: WorkdirRequest, current: () => boolean): Promise<Object | undefined> => this.call(request, current));
    }
    return this.media as WorkdirPreviewMedia;
  }

  private open(row: WorkdirEntry): void {
    if (row.folder) { this.go(row.path); return; }
    this.siblings = this.searching ? [row] : this.rows().filter((entry: WorkdirEntry): boolean => !entry.folder);
    this.readPreview(row);
    if (this.searching) void this.loadSiblings(row);
  }

  private async loadSiblings(row: WorkdirEntry): Promise<void> {
    const seq = this.previewSeq;
    const current = (): boolean => this.preview !== null && seq === this.previewSeq;
    try {
      const value = await this.call(workdirListRequest(this.workdir, workdirParent(row.path), false, undefined), current);
      if (!current() || !this.current()) return;
      const files = this.sorted(workdirEntries(value)).filter((entry: WorkdirEntry): boolean => !entry.folder);
      const index = files.findIndex((entry: WorkdirEntry): boolean => entry.path === row.path);
      if (index < 0) return;
      files[index] = row;
      this.siblings = files;
    } catch (_error) {
      return;
    }
  }

  private canPage(offset: number): boolean {
    const index = this.siblings.findIndex((row: WorkdirEntry): boolean => row.path === this.preview?.path);
    return index >= 0 && this.siblings[index + offset] !== undefined;
  }

  private pagePreview(offset: number): void {
    const current = this.preview;
    if (current === null) return;
    const index = this.siblings.findIndex((row: WorkdirEntry): boolean => row.path === current.path);
    const next = this.siblings[index + offset];
    if (next !== undefined && index >= 0) this.readPreview(next);
  }

  private showsText(): boolean {
    return this.previewKind === 'text' || this.previewKind === 'markdown';
  }

  private swipeText(event: TouchEvent): void {
    const offset = this.textSwipe.track(event);
    if (offset !== 0 && this.showsText()) this.pagePreview(offset);
  }

  private readPreview(row: WorkdirEntry): void {
    this.preview = row;
    this.previewKind = workdirPreviewKind(row.path);
    this.previewUrl = '';
    this.body = '正在读取…';
    this.textPreviewPending = false;
    this.releaseTextPages();
    this.diagramReady = false;
    this.htmlSnapshot?.close();
    this.htmlSnapshot = null;
    this.modelLease?.dispose();
    this.modelLease = null;
    this.blocks = [];
    this.sourceLines = [];
    const seq = ++this.previewSeq;
    const current = (): boolean => seq === this.previewSeq && this.preview !== null && this.current();
    if (row.line > 0) this.previewKind = 'text';
    if (this.previewKind === 'html') {
      void buildWorkdirHtmlSnapshot(this.workdir, row.path,
        (request: WorkdirRequest): Promise<Object | undefined> => this.call(request, current),
        async (path: string): Promise<ArrayBuffer> => {
          const url = await this.previewMedia().url(path, 0, current, 1024 * 1024);
          if (!current()) throw new Error('OWNER_CHANGED');
          return decodeInlineFile(url) ?? await new HarmonyHttp().downloadBytes(url);
        }, current).then((snapshot: WorkdirHtmlSnapshot): void => {
          if (current()) this.htmlSnapshot = snapshot;
        }).catch((error: Error): void => { if (current()) this.body = this.failure(error); });
      return;
    }
    if (this.previewKind === 'model') {
      void stageWorkdirModel(getContext(this) as common.Context, row.path,
        async (path: string, budget: number): Promise<ArrayBuffer> => {
          const url = await this.previewMedia().url(path, 0, current, budget);
          if (!current()) throw new Error('OWNER_CHANGED');
          return decodeInlineFile(url) ?? await new HarmonyHttp().downloadBytes(url);
        }, current).then((lease: WorkdirModelLease): void => {
          if (current()) this.modelLease = lease;
          else lease.dispose();
        }).catch((error: Error): void => { if (current()) this.body = this.failure(error); });
      return;
    }
    if (this.previewKind === 'unsupported') {
      this.body = this.getUIContext().getHostContext()?.resourceManager.getStringSync($r('app.string.workdir_download_no_preview').id) ?? '';
      return;
    }
    if (['image', 'audio', 'video', 'pdf'].indexOf(this.previewKind) >= 0) {
      const media = this.previewMedia();
      const epoch = this.mediaEpoch;
      void media.url(row.path, row.modified, current)
        .then((url: string): void => { if (current() && epoch === this.mediaEpoch) this.previewUrl = url; })
        .catch((error: Error): void => { if (current()) this.body = this.failure(error); });
      return;
    }
    this.textPreviewPending = true;
    void this.readTextPreview(row, current)
      .catch((error: Error): void => {
        if (current()) this.body = this.failure(error);
      }).finally((): void => {
        if (current()) this.textPreviewPending = false;
      });
  }

  private releaseTextPages(): void {
    this.textPages?.release();
    this.textPages = null;
  }

  private async openTextPages(row: WorkdirEntry, current: () => boolean): Promise<TextPreviewPages | null> {
    const media = this.previewMedia();
    const caps = await media.capabilities(current);
    if (caps['fileRead'] !== true) return null;
    const url = await media.url(row.path, row.modified, current);
    const pages = await downloadTextPreviewFile(getContext(this) as common.UIAbilityContext, url, current);
    if (current()) return pages;
    pages.release();
    return null;
  }

  private async readTextPreview(row: WorkdirEntry, current: () => boolean): Promise<void> {
    const envelope = recordOrEmpty(await this.call(new WorkdirRequest('readFile', this.workdir, row.path), current));
    if (!current()) return;
    const result = recordOrEmpty(envelope['data']);
    const readable = typeof result['content'] === 'string';
    const size = Number((readable ? result : recordOrEmpty(envelope['stat']))['size']) || row.size;
    if (size <= WORKDIR_DOWNLOAD_MAX_BYTES
      && (readable ? result['truncated'] === true : readStr(envelope, 'code') === 'OVERSIZE')) {
      let pages: TextPreviewPages | null = null;
      try {
        pages = await this.openTextPages(row, current);
      } catch (error) {
        if (!current()) return;
        if (!readable && !(error instanceof Error && (error.message === TEXT_PREVIEW_BINARY || error.message === 'DOWNLOAD_LIMIT'))) {
          throw error as Error;
        }
      }
      if (!current()) return;
      if (pages !== null) {
        this.textPages = pages;
        if (this.previewKind !== 'markdown') this.previewKind = 'text';
        return;
      }
    }
    if (!readable) {
      this.body = this.getUIContext().getHostContext()?.resourceManager.getStringSync($r('app.string.workdir_download_no_preview').id) ?? '';
      return;
    }
    this.body = readStr(result, 'content');
    if (row.line > 0) {
      const lines = this.body.split(/\r?\n/);
      if (row.line <= lines.length) this.sourceLines = lines;
      else this.body = '文件已变化或预览已截断，无法定位该行。\n\n' + this.body;
    }
    this.diagramReady = this.previewKind === 'mermaid' || this.previewKind === 'drawio';
    if (this.previewKind === 'markdown') this.blocks = parseMarkdown(this.body);
  }

  private closeDrawing(): void {
    this.drawing = false;
    if (this.drawingImage) void this.drawingImage.release();
    this.drawingImage = null;
  }

  private async openDrawing(): Promise<void> {
    const row = this.preview;
    if (!row || !this.previewUrl || this.drawingBusy || !this.annotate) return;
    this.drawingBusy = true;
    const seq = this.previewSeq;
    const current = (): boolean => seq === this.previewSeq && this.current();
    try {
      const url = await this.previewMedia().url(row.path, row.modified, current, 16 * 1024 * 1024);
      const bytes = decodeInlineFile(url) ?? await new HarmonyHttp().downloadBytes(url);
      if (!current() || bytes.byteLength > 16 * 1024 * 1024) throw new Error('IMAGE_LIMIT');
      const source = image.createImageSource(bytes);
      try {
        const info = await source.getImageInfo();
        const width = info.size.width;
        const height = info.size.height;
        if (width <= 0 || height <= 0 || width * height > 16000000) throw new Error('IMAGE_LIMIT');
        if (!current()) return;
        const decodedImage = await source.createPixelMap();
        if (!current()) { void decodedImage.release(); return; }
        this.drawingWidth = width;
        this.drawingHeight = height;
        this.drawingImage = decodedImage;
        this.drawing = true;
      } finally {
        void source.release();
      }
    } catch (_error) {
      if (current()) uiToast(this.getUIContext(), '无法标注此图片');
    } finally {
      this.drawingBusy = false;
    }
  }

  private setForeground(value: boolean): void {
    this.foreground = value;
    if (!value) {
      if (this.downloadPhase !== 'saving') this.stopDownload(true);
      return;
    }
    if (this.heldNotice) uiToast(this.getUIContext(), this.heldNotice);
    this.heldNotice = '';
    this.restoreDownload();
  }

  private downloadNotice(text: ResourceStr): void {
    if (this.foreground) uiToast(this.getUIContext(), text);
    else this.heldNotice = text;
  }

  private restoreDownload(): void {
    if (this.download || this.downloadPhase || !this.current() || !this.foreground || this.downloadsPaused) return;
    const owner = RelayRoute.instance.cacheScope(this.owner);
    const records = this.systemDownload?.records() ?? [];
    for (const row of records) {
      if (row.owner === owner && row.device === this.device && row.root === this.workdir && row.task && !row.ready) {
        void this.downloadFile(new WorkdirEntry(row.name, row.path, false, row.size, row.modified), true);
      }
    }
    this.nextDownload();
  }

  private sizeRead: number = 0;

  private async sizedEntry(row: WorkdirEntry, current: () => boolean): Promise<WorkdirEntry> {
    const stat = recordOrEmpty(await this.call(new WorkdirRequest('stat', this.workdir, row.path), current));
    if (readStr(stat, 'type') !== 'file') throw new Error('FILE_STAT_UNAVAILABLE');
    return new WorkdirEntry(row.name, row.path, false, Number(stat['size']) || 0, Number(stat['mtimeMs']) || 0);
  }

  private stopDownload(interrupted: boolean): void {
    if (this.downloadPhase === 'preparing' && interrupted && this.downloadsPaused) this.pausedPreparation = true;
    if (this.download === undefined && this.downloadPhase === 'preparing') {
      ++this.sizeRead;
      this.downloadPhase = '';
      this.downloadCancelled = !interrupted;
      if (interrupted && !this.downloadsPaused) this.downloadNotice($r('app.string.workdir_download_interrupted'));
      return;
    }
    if (!this.download?.state.current) return;
    this.downloadCancelled = !interrupted;
    if (this.receipt && (this.receipt.task || this.receipt.ready)) {
      if (!interrupted) this.systemDownload?.remove(this.receipt);
      this.download.keep();
    } else if (interrupted && !this.receipt?.object && !this.downloadsPaused) {
      this.downloadNotice($r('app.string.workdir_download_interrupted'));
    }
    this.download.state.cancel();
    this.downloadPhase = 'stopping';
  }

  private nextDownload(): void {
    if (this.downloadPath || !this.foreground || this.downloadsPaused || !this.current() || !this.waitingDownloads.length) return;
    const next = this.waitingDownloads[0];
    this.waitingDownloads = this.waitingDownloads.slice(1);
    void this.downloadFile(next, true);
  }

  private waitingForDownload(path: string): boolean {
    return this.waitingDownloads.some((row: WorkdirEntry): boolean => row.path === path);
  }

  private pauseOnDisconnect(error: Object): boolean {
    const code = (error as Record<string, Object>)['code'];
    if (!this.downloadsPaused && !AppServices.instance.tasks.confirmedComputerOffline(this.device) &&
      code !== 'NOT_CONNECTED' && code !== 'DEVICE_OFFLINE' && code !== 'PEER_UNREACHABLE'
      && code !== 'LINK_NOT_OPEN' && code !== 'NETWORK_UNAVAILABLE') return false;
    this.downloadsPaused = true;
    this.pausedPreparation = true;
    return true;
  }

  private releaseDownloadObject(owner: string, key: string): void {
    const services = AppServices.instance;
    const owned = (): boolean => owner === RelayRoute.instance.cacheScope(services.usageCardOwner);
    if (!owned()) return;
    void services.auth.getAccessToken().then((token: string | null): void => {
      if (token && owned()) void deleteUpload(key, token).catch((): void => {});
    }).catch((): void => {});
  }

  private cancelDownloadPath(path: string): void {
    if (this.downloadPath === path) {
      this.stopDownload(false);
      return;
    }
    this.waitingDownloads = this.waitingDownloads.filter((row: WorkdirEntry): boolean => row.path !== path);
    const owner = RelayRoute.instance.cacheScope(this.owner);
    for (const row of this.systemDownload?.records() ?? []) {
      if (row.owner === owner && row.device === this.device && row.root === this.workdir && row.path === path) {
        this.systemDownload?.remove(row);
        if (row.object) this.releaseDownloadObject(owner, row.object);
      }
    }
  }

  private async downloadFile(source: WorkdirEntry, restoring: boolean = false): Promise<void> {
    if (source.folder || source.path === this.downloadPath || this.waitingForDownload(source.path)) return;
    if (this.downloadPath || this.downloadsPaused) {
      this.waitingDownloads = this.waitingDownloads.concat(source);
      if (!restoring) this.downloadNotice(this.downloadsPaused ? $r('app.string.v171_downloadPaused') : $r('app.string.v171_downloadWaiting'));
      return;
    }
    this.failedDownloads = this.failedDownloads.filter((path: string): boolean => path !== source.path);
    this.pausedPreparation = false;
    this.downloadPath = source.path;
    this.downloadCancelled = false;
    try {
      await this.transferFile(source, restoring);
    } finally {
      this.downloadPath = '';
      if (this.pausedPreparation && !this.downloadCancelled && !this.waitingForDownload(source.path) && this.current()) {
        this.waitingDownloads = [source].concat(this.waitingDownloads);
      }
      this.nextDownload();
    }
  }

  private async transferFile(source: WorkdirEntry, restoring: boolean, wholeFile: boolean = false): Promise<void> {
    if (!this.current() || !this.foreground) {
      uiToast(this.getUIContext(), $r('app.string.workdir_download_interrupted'));
      return;
    }
    this.downloadReceived = 0;
    this.downloadTotal = 0;
    let row = source;
    if (restoring || source.modified === 0) {
      const read = ++this.sizeRead;
      this.downloadPhase = 'preparing';
      try {
        row = await this.sizedEntry(source, (): boolean => read === this.sizeRead);
      } catch (_error) {
        if (read !== this.sizeRead) return;
        this.downloadPhase = '';
        if (this.pauseOnDisconnect(_error as Object)) return;
        this.failedDownloads = this.failedDownloads.concat(row.path);
        this.downloadNotice($r('app.string.workdir_download_failed'));
        return;
      }
      this.downloadPhase = '';
    }
    if (row.size > WORKDIR_DOWNLOAD_MAX_BYTES) {
      this.failedDownloads = this.failedDownloads.concat(row.path);
      this.downloadNotice($r('app.string.workdir_download_limit'));
      return;
    }
    const context = getContext(this) as common.UIAbilityContext;
    const system = this.systemDownload;
    if (!system) return;
    const owner = RelayRoute.instance.cacheScope(this.owner);
    const records = system.records();
    for (const old of records) {
      if (old.owner === owner && old.device === this.device && old.root === this.workdir && old.path === row.path &&
        (old.modified !== row.modified || old.size !== row.size)) system.remove(old);
    }
    let receipt = records.find((item: DownloadReceipt): boolean =>
      item.owner === owner && item.device === this.device && item.root === this.workdir && item.path === row.path &&
        item.modified === row.modified && item.size === row.size && !!(item.ready || (item.task && item.object)));
    if (!receipt) {
      receipt = new DownloadReceipt();
      receipt.owner = owner; receipt.device = this.device; receipt.root = this.workdir; receipt.path = row.path;
      receipt.name = row.name; receipt.size = row.size; receipt.modified = row.modified;
      system.create(receipt);
    }
    this.receipt = receipt;
    const run = new WorkdirDownload(context, system.file(receipt));
    this.download = run;
    this.downloadCancelled = false;
    this.downloadPhase = 'preparing';
    const services = AppServices.instance;
    const scope = services.moduleScope;
    const current = (): boolean => run.state.current && scope === services.moduleScope && this.current();
    const kept = (): boolean => run.state.current && this.current();
    let valid = current;
    let changed: WorkdirEntry | undefined;
    let retryWhole = false;
    let releaseSlot: (() => void) | undefined;
    let stagingKey = '';
    const release = (key: string): void => this.releaseDownloadObject(owner, key);
    const progress = (received: number, total: number): void => {
      if (valid()) { this.downloadReceived = received; this.downloadTotal = total; }
    };
    try {
      if (!receipt.ready && !receipt.task) {
        releaseSlot = await FileDownloadSlot.take();
        if (!current()) return;
        let managedKey = '';
        const url = await this.previewMedia().exportUrl(row.path, row.modified, current,
          async (key: string): Promise<string> => {
            stagingKey = key;
            const token = await services.auth.getAccessToken();
            if (!token || !current()) throw new Error('DOWNLOAD_INTERRUPTED');
            return await presignGet(key, token);
          }, release, (key: string): void => { managedKey = key; stagingKey = key; });
        if (!current()) throw new Error('DOWNLOAD_INTERRUPTED');
        this.downloadPhase = 'downloading';
        if (!wholeFile && (managedKey || stagingKey) && !RelayRoute.instance.agentNet && /^https?:\/\//i.test(url)) {
          receipt.object = managedKey || stagingKey;
          await system.start(receipt, url);
          stagingKey = '';
        } else {
          await run.receive(url, current, progress);
          receipt.ready = true;
          system.write(receipt);
        }
      }
      this.downloadPhase = 'downloading';
      valid = kept;
      if (!await system.follow(receipt, valid, progress, async (): Promise<boolean> => {
        const version = await this.sizedEntry(row, valid);
        if (version.modified === row.modified && version.size === row.size) return true;
        changed = version;
        return false;
      }) || !valid()) return;
      releaseSlot?.();
      releaseSlot = undefined;
      run.keep();
      if (receipt.object) { release(receipt.object); receipt.object = ''; system.write(receipt); }
      this.completedDownloads = new Map(this.completedDownloads).set(row.path, row.modified);
      this.downloadPhase = 'saving';
      const saved = await run.save(context, row.name, valid);
      if (saved) {
        system.remove(receipt);
        if (valid()) this.downloadNotice($r('app.string.workdir_download_saved'));
      }
    } catch (error) {
      if (run.state.current && !receipt.ready && this.pauseOnDisconnect(error as Object)) return;
      retryWhole = !changed && !restoring && !wholeFile && !receipt.ready && !!receipt.task && valid() && this.foreground &&
        !(error instanceof Error && error.message === 'DOWNLOAD_LIMIT');
      if (run.state.current && !receipt.ready) {
        system.remove(receipt);
        if (receipt.object) release(receipt.object);
      }
      if (run.state.current && this.active && !retryWhole && !changed) {
        this.failedDownloads = this.failedDownloads.concat(row.path);
        if (!valid()) this.downloadNotice($r('app.string.workdir_download_interrupted'));
        else if (error instanceof Error && error.message === 'DOWNLOAD_LIMIT') {
          this.downloadNotice($r('app.string.workdir_download_limit'));
        } else if (error instanceof Error && exceedsAgentNetFileLimit(error.message)) {
          this.downloadNotice($r('app.string.v170_agent_net_file_limit'));
        } else {
          this.downloadNotice(this.downloadPhase === 'saving'
            ? $r('app.string.workdir_download_save_failed') : $r('app.string.workdir_download_failed'));
        }
      } else if (!run.state.current && !this.downloadCancelled && this.active && receipt.object && !receipt.task) {
        this.downloadNotice($r('app.string.workdir_download_interrupted'));
      }
    } finally {
      releaseSlot?.();
      if (receipt.ready || receipt.task) run.keep();
      if (this.downloadCancelled || (!receipt.ready && !receipt.task)) system.remove(receipt);
      if (this.downloadCancelled && receipt.object && receipt.object !== stagingKey) release(receipt.object);
      const stopped = !run.state.current;
      run.state.finish();
      this.receipt = undefined;
      if (stagingKey) release(stagingKey);
      this.download = undefined;
      this.downloadPhase = '';
      if (stopped && !this.downloadCancelled && receipt.task && !receipt.ready && this.current()) {
        this.waitingDownloads = [row].concat(this.waitingDownloads);
      }
    }
    if (changed && this.current() && this.foreground) await this.transferFile(changed, false);
    else if (retryWhole && this.current() && this.foreground) await this.transferFile(row, false, true);
  }

  private transferring(): boolean {
    return (!this.downloadPath || !this.preview || this.preview.path === this.downloadPath) &&
      (this.downloadPhase === 'preparing' || this.downloadPhase === 'downloading');
  }

  private transferPercent(): number {
    return this.downloadTotal > 0 ? workdirDownloadPercent(this.downloadReceived, this.downloadTotal) : -1;
  }

  private cancelLabel(): string {
    const label = harmonyV12String(getContext(this), 'workdir_download_cancel');
    return this.transferPercent() < 0 ? label : label + ' · ' + this.transferPercent() + '%';
  }

  @Builder
  transferCapsule() {
    Row() {
      Row() { UiProgressMark({ percent: this.transferPercent() }) }
        .width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).justifyContent(FlexAlign.Center)
      UiIconButton({ label: this.cancelLabel(), glyph: $r('sys.symbol.xmark'),
        onAction: (): void => this.stopDownload(false) })
    }
    .height(UI_TOUCH_TARGET_MIN)
    .padding({ left: UI_SPACE_TIGHT, right: UI_SPACE_TIGHT })
    .attributeModifier(new FloatingGlass(undefined, PREVIEW_CAPSULE_GLASS_LEVEL))
    .onTouch((event: TouchEvent): void => DrawerGesture.reserve(event))
  }

  private syncSheetPreview(): void {
    const independent = this.drawing || (this.preview !== null
      && ['model', 'html', 'pdf', 'image', 'video', 'audio', 'drawio', 'mermaid'].includes(this.previewKind));
    this.sheetScroll?.setIndependentPreview(independent);
    if (this.preview === null) this.releaseTextPages();
  }

  @Builder
  previewContent() {
    if (this.previewKind === 'model' && this.modelLease !== null) {
      WorkdirModelView({ lease: this.modelLease })
    } else if (this.previewKind === 'html' && this.htmlSnapshot !== null) {
      ForEach([this.htmlSnapshot], (item: WorkdirHtmlSnapshot) => {
        WorkdirHtmlReader({ snapshot: item, reload: () => { if (this.preview) this.readPreview(this.preview); } })
      }, (item: WorkdirHtmlSnapshot): string => item.entry)
    } else if (this.previewUrl && this.previewKind === 'pdf') {
      WorkdirPdf({ url: this.previewUrl })
    } else if (this.previewUrl && this.previewKind === 'image') {
      Image(this.previewUrl).width('100%').height('100%').objectFit(ImageFit.Contain)
    } else if (this.previewUrl && (this.previewKind === 'video' || this.previewKind === 'audio')) {
      FileMediaPlayer({ source: this.previewUrl })
    } else if (this.previewKind === 'drawio' && this.diagramReady) {
      WorkdirDrawio({ source: this.body })
    } else if (this.previewKind === 'mermaid' && this.diagramReady) {
      MermaidDiagramView({ source: this.body, zoomable: true, deferSource: true })
    } else if (this.textPreviewPending) {
      Text(this.body).width('100%').fontColor($r('app.color.text_primary'))
        .fontFamily(this.previewKind === 'text' ? 'monospace' : 'sans-serif')
    } else if (this.textPages !== null) {
      PagedTextDocument({ pages: this.textPages, sheetScroll: this.sheetScroll, swipe: this.textSwipe,
        floatingInset: this.previewInset(), initialLine: this.preview?.line ?? 0,
        markdown: this.previewKind === 'markdown', onFailure: (): void => {
          this.releaseTextPages();
          this.body = this.failure(new Error('PREVIEW_CHANGED'));
        } })
    } else if (this.sourceLines.length > 0) {
      List({ scroller: this.sheetPreviewList, initialIndex: Math.max(0, (this.preview?.line ?? 1) - 1) }) {
        ForEach(this.sourceLines, (line: string, index: number) => {
          ListItem() {
            Text((index + 1).toString() + '  ' + line).width('100%')
              .fontFamily('monospace').fontSize(UI_FONT_SECONDARY).copyOption(CopyOptions.LocalDevice)
              .onTextSelectionChange((): void => this.textSwipe.cancel())
              .fontColor(index + 1 === this.preview?.line ? $r('app.color.accent') : $r('app.color.text_primary'))
          }
        }, (_line: string, index: number): string => String(index))
      }.width('100%').height('100%').contentEndOffset(this.previewInset())
        .attributeModifier(paneSheetList<ListAttribute>(this.sheetScroll, this.sheetPreviewList))
        .onScrollIndex(() => this.sheetScroll?.measure())
    } else {
      Scroll(this.sheetPreviewScroll) {
        if (this.blocks.length > 0) {
          MarkdownBlockList({ blocks: this.blocks, onLayout: (): void => { this.sheetScroll?.measure(); },
            onSelect: (): void => this.textSwipe.cancel() }).padding({ bottom: this.previewInset() })
        } else {
          Text(this.body).width('100%').padding({ bottom: this.previewInset() }).fontColor($r('app.color.text_primary'))
            .fontFamily(this.previewKind === 'text' ? 'monospace' : 'sans-serif').copyOption(CopyOptions.LocalDevice)
            .onTextSelectionChange((): void => this.textSwipe.cancel())
            .onSizeChange(() => this.sheetScroll?.measure())
        }
      }.width('100%').height('100%')
        .attributeModifier(paneSheetScroll(this.sheetScroll, this.sheetPreviewScroll))
    }
  }

  private rows(): WorkdirEntry[] {
    if (this.searching) return this.matches;
    return this.sorted(this.entries);
  }

  private sorted(entries: WorkdirEntry[]): WorkdirEntry[] {
    return entries.slice().sort((a: WorkdirEntry, b: WorkdirEntry): number => {
      if (a.folder !== b.folder) return a.folder ? -1 : 1;
      const order = this.sort === 'date' ? b.modified - a.modified :
        (this.sort === 'size' ? b.size - a.size : 0);
      return order || a.name.localeCompare(b.name);
    });
  }

  private levels(): string[] {
    const levels: string[] = [''];
    this.path.split('/').filter((part: string): boolean => !!part).forEach((part: string): void => {
      const parent = levels[levels.length - 1];
      levels.push(parent ? parent + '/' + part : part);
    });
    return levels;
  }

  private absolute(path: string): string {
    const sep = this.workdir.includes('\\') ? '\\' : '/';
    return path ? this.workdir.replace(/[\\/]+$/, '') + sep + path.split('/').join(sep) : this.workdir;
  }

  private savePreferences(list: boolean, sort: string): void {
    this.listMode = list;
    this.sort = sort;
    const revision = ++this.preferenceRevision;
    workdirPreferences.save(getContext(this) as common.Context, this.owner, this.device, this.workdir,
      (list ? 'list' : 'grid') + ':' + sort, (): boolean => revision === this.preferenceRevision &&
        this.owner === AppServices.instance.usageCardOwner);
  }

  /** 标题 ⌄：祖先路径（根在上），当前层打勾。 */
  @Builder
  pathMenu() {
    Menu() {
      ForEach(this.levels(), (path: string) => {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.folder')),
          content: workdirName(path || this.workdir),
        })
          .selected(path === this.path)
          .selectIcon(true)
          .onClick((): void => this.go(path))
      }, (path: string): string => path + ':' + (path === this.path))
    }
    .id(uiOverlayBuildId('workdir-path'))
  }

  /** 「…」：显示方式与排序、路径操作、同步，分组展示。 */
  @Builder
  moreMenu() {
    Menu() {
      MenuItemGroup() {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(this.listMode ? $r('sys.symbol.square_grid_2x2') : $r('sys.symbol.list_bullet')),
          content: this.listMode ? '切换网格' : '切换列表',
        }).onClick((): void => this.savePreferences(!this.listMode, this.sort))
      }
      MenuItemGroup() {
        MenuItem({ content: '按名称排序' }).selected(this.sort === 'name').selectIcon(true)
          .onClick((): void => this.savePreferences(this.listMode, 'name'))
        MenuItem({ content: '按修改时间排序' }).selected(this.sort === 'date').selectIcon(true)
          .onClick((): void => this.savePreferences(this.listMode, 'date'))
        MenuItem({ content: '按大小排序' }).selected(this.sort === 'size').selectIcon(true)
          .onClick((): void => this.savePreferences(this.listMode, 'size'))
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.workdir_show_ignored_dirs'),
          labelInfo: this.showIgnoredSupported === false ?
            $r('app.string.workdir_show_ignored_dirs_unsupported') : '' })
          .enabled(this.ignoredReady && this.showIgnoredSupported === true)
          .selected(this.showIgnoredDirs && this.showIgnoredSupported === true).selectIcon(true)
          .onClick((): void => this.toggleIgnoredDirectories())
      }
      MenuItemGroup() {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.text_clipboard')), content: '复制路径' })
          .onClick((): void => this.copy(this.absolute(this.path)))
        if (this.reference !== undefined) {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.link')), content: '引用到任务' })
            .onClick((): void => { if (this.current()) this.reference?.(this.path, true); })
        }
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_clockwise')), content: '重新同步' })
          .onClick((): void => { void this.reload(); })
      }
    }
    .id(uiOverlayBuildId('workdir-more'))
  }

  @Builder
  itemMenu(row: WorkdirEntry) {
    Menu() {
      MenuItem({ content: '复制路径' }).onClick((): void => this.copy(this.absolute(row.path)))
      if (!row.folder) {
        if (this.waitingForDownload(row.path) || this.downloadPath === row.path) {
          MenuItem({ content: $r('app.string.v171_cancelDownload') }).enabled(this.downloadPhase !== 'saving' || this.downloadPath !== row.path)
            .onClick((): void => this.cancelDownloadPath(row.path))
        } else {
          MenuItem({ content: $r('app.string.workdir_download') }).onClick((): void => { void this.downloadFile(row); })
        }
      }
      if (this.reference !== undefined) {
        MenuItem({ content: '引用到任务' }).onClick((): void => { if (this.current()) this.reference?.(row.path, row.folder); })
      }
    }
  }

  private rowMenuKey(row: WorkdirEntry): string {
    return row.path + ':' + row.line + ':' + row.modified;
  }

  private thumbnailKey(row: WorkdirEntry): string {
    return JSON.stringify([row.path, row.modified, row.size]);
  }

  private thumbnailVisible(row: WorkdirEntry, visible: boolean): void {
    const key = this.thumbnailKey(row);
    if (visible) this.thumbVisible.set(key, row);
    else this.thumbVisible.delete(key);
    this.pumpThumbnails();
  }

  private pumpThumbnails(): void {
    if (!this.current() || !this.foreground || this.searching || this.preview !== null) return;
    for (const pair of this.thumbVisible) {
      if (this.thumbActive >= 2) return;
      const key = pair[0];
      const row = pair[1];
      if (row.folder || this.thumbs.has(key) || this.thumbPending.has(key)) continue;
      const imageThumb = workdirPreviewKind(row.path) === 'image';
      if (!imageThumb && (row.size <= 0 || row.size > 24 * 1024 ||
        !/\.(txt|md|mdx|json|xml|ya?ml|csv|toml|tsx?|jsx?|ets|py|go|rs|java|css|html?)$/i.test(row.path))) continue;
      ++this.thumbActive;
      this.thumbPending.add(key);
      const path = this.path;
      const current = (): boolean => this.current() && this.foreground && this.path === path;
      void this.call(new WorkdirRequest(imageThumb ? 'thumbnail' : 'readFile', this.workdir, row.path),
        (): boolean => current() && this.thumbVisible.has(key)).then((value: Object | undefined): void => {
        if (!current()) return;
        const result = recordOrEmpty(value);
        let thumb = '';
        if (imageThumb) {
          const base64 = readStr(result, 'dataBase64');
          if (result['ok'] === true && base64.length <= 256 * 1024 && /^[A-Za-z0-9+/=]+$/.test(base64)) {
            thumb = 'data:image/webp;base64,' + base64;
          }
        } else if (result['ok'] === true) {
          thumb = readStr(recordOrEmpty(result['data']), 'content').slice(0, 500);
        }
        this.storeThumbnail(key, thumb);
      }).catch((): void => {
        if (current() && this.thumbVisible.has(key)) this.storeThumbnail(key, '');
      }).finally((): void => {
        --this.thumbActive;
        this.thumbPending.delete(key);
        this.pumpThumbnails();
      });
    }
  }

  private storeThumbnail(key: string, value: string): void {
    const next = new Map(this.thumbs);
    next.set(key, value);
    if (next.size > 96) {
      const first = Array.from(next.keys()).find((entry: string): boolean => !this.thumbVisible.has(entry));
      if (first !== undefined) next.delete(first);
    }
    this.thumbs = next;
  }

  private thumbnail(row: WorkdirEntry): string {
    return this.thumbs.get(this.thumbnailKey(row)) ?? '';
  }

  /** 元信息与 iOS 一致：文件「大小 · 日期」，文件夹只显示日期；搜索命中显示「路径:行号」。 */
  private meta(row: WorkdirEntry): string {
    if (this.waitingForDownload(row.path)) return harmonyV12String(getContext(this),
      this.downloadsPaused ? 'v171_downloadPaused' : 'v171_downloadWaiting');
    if (row.path === this.downloadPath && this.transferring()) {
      if (this.downloadsPaused && !this.receipt?.task) return harmonyV12String(getContext(this), 'v171_downloadPaused');
      return this.transferPercent() >= 0 ? this.transferPercent() + '%' : harmonyV12String(getContext(this), 'v160_device_downloading');
    }
    if (this.failedDownloads.includes(row.path)) return harmonyV12String(getContext(this), 'v171_downloadFailed');
    if (this.completedDownloads.has(row.path) && (!row.modified || this.completedDownloads.get(row.path) === row.modified)) {
      return harmonyV12String(getContext(this), 'v171_downloadReady');
    }
    if (row.line > 0) return row.path + ':' + row.line;
    const date = localDateLabel(row.modified);
    if (row.folder) return date;
    const size = row.size > 0 ? workdirSizeLabel(row.size) : '';
    if (size && date) return size + ' · ' + date;
    return size || date || row.path;
  }

  @Builder
  thumbFrame(row: WorkdirEntry) {
    if (!row.folder && this.thumbnail(row).startsWith('data:image/')) {
      Image(this.thumbnail(row))
        .width(THUMB_WIDTH)
        .height(workdirThumbHeight(row))
        .objectFit(ImageFit.Cover)
        .borderRadius(UI_RADIUS_CONTROL)
        .border({ width: 1, color: $r('app.color.border') })
        .clip(true)
    } else if (!row.folder && this.thumbnail(row)) {
      Text(this.thumbnail(row))
        .fontSize(UI_FONT_CHART_LABEL)
        .fontFamily('monospace')
        .fontColor($r('app.color.text_secondary'))
        .maxLines(9)
        .textOverflow({ overflow: TextOverflow.Clip })
        .textAlign(TextAlign.Start)
        .align(Alignment.TopStart)
        .width(THUMB_WIDTH)
        .height(workdirThumbHeight(row))
        .padding(UI_SPACE_TIGHT)
        .backgroundColor($r('app.color.bg_card'))
        .border({ width: 1, color: $r('app.color.border') })
        .borderRadius(UI_RADIUS_CONTROL)
        .clip(true)
    } else {
      Stack() {
        SymbolGlyph(row.folder ? $r('sys.symbol.folder') : $r('sys.symbol.doc'))
          .fontSize(UI_ICON_SIZE_STANDARD)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width(THUMB_WIDTH)
      .height(workdirThumbHeight(row))
    }
  }

  @Builder
  gridCell(row: WorkdirEntry) {
    Column() {
      this.thumbFrame(row)
      Text(row.name)
        .fontSize(UI_FONT_SECONDARY)
        .fontColor($r('app.color.text_primary'))
        .wordBreak(WordBreak.BREAK_ALL)
        .textAlign(TextAlign.Center)
        .width('100%')
        .margin({ top: UI_SPACE_INLINE })
      Text(this.meta(row))
        .fontSize(UI_FONT_CAPTION)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .width('100%')
        .margin({ top: UI_SPACE_TIGHT })
    }
    .width('100%')
    .padding({ left: UI_SPACE_TIGHT, right: UI_SPACE_TIGHT, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }

  @Builder
  listRow(row: WorkdirEntry) {
    Row({ space: UI_SPACE_GROUP }) {
      Stack() {
        if (!row.folder && this.thumbnail(row).startsWith('data:image/')) {
          Image(this.thumbnail(row))
            .width(UI_TOUCH_TARGET_MIN)
            .height(UI_TOUCH_TARGET_MIN)
            .objectFit(ImageFit.Cover)
            .borderRadius(UI_RADIUS_CONTROL)
            .border({ width: 1, color: $r('app.color.border') })
            .clip(true)
        } else {
          SymbolGlyph(row.folder ? $r('sys.symbol.folder') : $r('sys.symbol.doc'))
            .fontSize(UI_ICON_SIZE_STANDARD)
            .fontColor([$r('app.color.text_secondary')])
        }
      }
      .width(UI_TOUCH_TARGET_MIN)
      .height(UI_TOUCH_TARGET_MIN)
      Column({ space: UI_SPACE_TIGHT }) {
        Text(row.name).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          .width('100%').wordBreak(WordBreak.BREAK_ALL)
        Text(this.meta(row)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (row.excerpt) {
          Text(row.excerpt)
            .fontSize(UI_FONT_CAPTION)
            .fontFamily('monospace')
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
            .margin({ top: UI_SPACE_TIGHT })
            .backgroundColor($r('app.color.bg_chip'))
            .borderRadius(UI_RADIUS_CONTROL)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (row.folder) {
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(UI_ICON_SIZE_STANDARD)
          .fontColor([$r('app.color.text_tertiary')]).accessibilityLevel('no').focusable(false)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT, right: UI_SPACE_GROUP })
  }

  @Builder
  item(row: WorkdirEntry, compact: boolean) {
    Button({ type: ButtonType.Normal }) {
      Column() {
        if (compact) {
          this.listRow(row)
        } else if (this.paneGlass) {
          GlassCard() { this.gridCell(row) }
        } else {
          UiCard({ inset: UI_SPACE_TIGHT }) { this.gridCell(row) }
        }
      }.width('100%').accessibilityLevel('no-hide-descendants')
    }
    .buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent).padding(0)
    .borderRadius(UI_RADIUS_CONTENT).focusable(true)
    .accessibilityLevel('yes').accessibilityText(row.name + '，' + this.meta(row))
    .width('100%')
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick((): void => this.open(row))
    .onKeyEvent((event: KeyEvent): void => {
      if (event.type === KeyType.Down && event.keyCode === KeyCode.KEYCODE_MENU) {
        this.itemMenuKey = this.rowMenuKey(row);
        event.stopPropagation();
      }
    })
    .gesture(LongPressGesture().onAction((): void => { this.itemMenuKey = this.rowMenuKey(row); }))
    .bindMenu(this.itemMenuKey === this.rowMenuKey(row), this.itemMenu(row),
      uiMenuOptions((): void => {
        if (this.itemMenuKey === this.rowMenuKey(row)) this.itemMenuKey = '';
      }))
  }

  private atRoot(): boolean {
    return !this.drawing && this.preview === null && !this.searching && !this.path;
  }

  /** 左上角按钮：依次退出圈点、预览、搜索、子目录；根目录时关闭浏览（与原「返回」语义一致）。 */
  private back(): void {
    if (this.headerMenu) this.headerMenu = '';
    else if (this.itemMenuKey) this.itemMenuKey = '';
    else if (this.drawing) { this.closeDrawing(); }
    else if (this.preview !== null) {
      this.preview = null; ++this.previewSeq;
      this.modelLease?.dispose(); this.modelLease = null;
      if (this.indexStale) void this.refreshIndex();
    }
    else if (this.searching) { this.searching = false; ++this.searchSeq; }
    else if (this.path) this.go(workdirParent(this.path));
    else if (this.panelEmbedded) this.leavePanel();
    else this.close();
  }

  private headerTitle(): string {
    if (this.preview !== null) return this.preview.name;
    const name = workdirName(this.path || this.workdir);
    return harmonyV12String(getContext(this), 'task_detail_folder') + ' · ' + name;
  }

  /** 左侧返回 / 关闭和路径标题，右侧保留搜索与更多。 */
  @Builder
  header() {
    Row() {
      if (!this.panelEmbedded || this.showPanelBack || !this.atRoot()) {
        UiIconButton({ label: !this.panelEmbedded && this.atRoot() ? '关闭' : '返回', floating: this.panelEmbedded, glassUnderlay: this.onSheet ? SHEET_GLASS_LEVEL : FLOATING_GLASS_LEVEL,
          glyph: !this.panelEmbedded && this.atRoot() ? $r('sys.symbol.xmark') : $r('sys.symbol.chevron_left'),
          onAction: () => this.back() })
          .margin({ right: this.panelEmbedded ? UI_SPACE_INLINE : 0 })
      }
      this.panelMark()
      Column({ space: 2 }) {
        if (this.preview !== null) {
          Text(this.headerTitle())
            .fontSize(this.panelEmbedded ? UI_FONT_TITLE_S : UI_FONT_LIST_TITLE)
            .fontWeight(this.panelEmbedded ? FontWeight.Bold : FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Button({ type: ButtonType.Normal }) {
            WorkdirTitle({ fullTitle: this.headerTitle(), name: workdirName(this.path || this.workdir),
              panelEmbedded: this.panelEmbedded })
          }
          .buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent).padding(0)
          .focusable(true)
          .constraintSize({ minHeight: 44 })
          .padding({ right: UI_SPACE_TIGHT })
          .borderRadius(UI_RADIUS_PILL)
          .clickEffect(UI_ICON_CLICK_EFFECT)
          .accessibilityText(this.headerTitle())
          .onClick((): void => {
            uiOverlayTrace('workdir-path', 'open');
            this.headerMenu = 'path';
          })
          .bindMenu(this.headerMenu === 'path', this.pathMenu(),
            uiMenuOptions((): void => { if (this.headerMenu === 'path') this.headerMenu = ''; }, Placement.Bottom,
              'workdir-path'))
        }
      }
      .layoutWeight(1)
      .margin({ left: this.panelEmbedded ? UI_SPACE_INLINE : 0 })
      .alignItems(HorizontalAlign.Start)

      Row() {
        if (this.preview === null && !this.drawing) {
          Row() {
            UiIconButton({ label: '搜索', floating: this.panelEmbedded, glassUnderlay: this.onSheet ? SHEET_GLASS_LEVEL : FLOATING_GLASS_LEVEL, glyph: $r('sys.symbol.magnifyingglass'),
              onAction: (): void => { this.searching = !this.searching; this.search(); } })
            UiIconButton({ label: '更多', floating: this.panelEmbedded, glassUnderlay: this.onSheet ? SHEET_GLASS_LEVEL : FLOATING_GLASS_LEVEL, glyph: $r('sys.symbol.more'),
              onAction: (): void => {
                uiOverlayTrace('workdir-more', 'open');
                this.headerMenu = 'more';
                const wasSupported = this.showIgnoredSupported === true &&
                  this.ignoredScope === AppServices.instance.moduleScope;
                void this.resolveIgnoredCapability().then((): void => {
                  if (!wasSupported && this.showIgnoredDirs && this.showIgnoredSupported === true) this.reload();
                });
              } })
            .bindMenu(this.headerMenu === 'more', this.moreMenu(),
              uiMenuOptions((): void => { if (this.headerMenu === 'more') this.headerMenu = ''; }, Placement.BottomRight,
                'workdir-more'))
          }
        }
      }
      .justifyContent(FlexAlign.End).flexShrink(0)
      this.panelSwitch()
    }
    .width('100%')
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
  }

  private showStats(): boolean {
    return !this.searching && this.preview === null && !this.drawing && this.entries.length > 0;
  }

  private statsInset(): number {
    return this.bottomInset + (this.showStats() || this.transferring() ? this.statsHeight + UI_SPACE_INLINE * 2 : 0);
  }

  private showFolderEmpty(): boolean {
    return this.ignoredReady && this.cache.has(this.path) && !this.loading && !this.searching && !this.error && this.entries.length === 0;
  }

  @Builder
  directoryListing() {
    Refresh({ refreshing: this.pullRefreshing }) {
    if (this.searching && this.searchPending) {
      Column().width('100%').height('100%')
    } else if ((this.loading || !this.ignoredReady || !this.cache.has(this.path)) && this.entries.length === 0 && !this.searching && !this.error) {
      Column() {
        LoadingProgress().width(28).height(28)
        Blank()
      }.width('100%').height('100%')
    } else if (this.showFolderEmpty()) {
      Column() {
        Text($r('app.string.v171_folderEmpty')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .padding(UI_SPACE_GROUP)
      }.width('100%').height('100%')
    } else if (this.listMode || this.searching) {
      List({ scroller: this.sheetList }) {
        ForEach(this.rows(), (row: WorkdirEntry) => {
          ListItem() { this.item(row, true) }
            .onSizeChange(() => this.sheetScroll?.measure())
        }, (row: WorkdirEntry): string => row.path + ':' + row.line + ':' + row.modified)
      }.width('100%').layoutWeight(1).cachedCount(5)
        .contentEndOffset(this.statsInset())
        .attributeModifier(paneSheetList<ListAttribute>(this.sheetScroll, this.sheetList))
        .onScrollIndex(() => this.sheetScroll?.measure())
        .divider({ strokeWidth: 0.5, color: $r('app.color.border'),
          startMargin: UI_TOUCH_TARGET_MIN + UI_SPACE_GROUP, endMargin: SURFACE_LIST_DIVIDER_END })
    } else {
      Grid(this.sheetGrid) {
        ForEach(this.rows(), (row: WorkdirEntry) => {
          GridItem() { this.item(row, false) }
              .onSizeChange(() => this.sheetScroll?.measure())
              .onVisibleAreaChange([0, 0.25], (visible: boolean, ratio: number): void => {
                this.thumbnailVisible(row, visible && ratio >= 0.25);
              })
        }, (row: WorkdirEntry): string => row.path + ':' + row.modified)
        if (this.statsInset() > 0) {
          GridItem() { Row() {} }
            .columnStart(0).columnEnd(this.columns - 1).height(this.statsInset())
        }
      }.columnsTemplate('1fr '.repeat(this.columns).trim())
        .attributeModifier(paneSheetList<GridAttribute>(this.sheetScroll, this.sheetGrid))
        .onScrollIndex(() => this.sheetScroll?.measure())
        .rowsGap(this.paneGlass ? SURFACE_GRID_GAP : 8)
        .columnsGap(this.paneGlass ? SURFACE_GRID_GAP : 0)
        .padding(this.paneGlass ? SURFACE_GRID_GAP : 0)
        .clip(!this.paneGlass).width('100%').layoutWeight(1).cachedCount(5)
    }
    }.height('100%').width('100%')
      .pullToRefresh(this.sheetScroll === undefined)
      .onRefreshing((): void => { void this.pullRefresh(); })
  }

  private previewStandsAlone(): boolean {
    if (this.previewKind === 'model') return this.modelLease !== null;
    if (this.previewKind === 'html') return this.htmlSnapshot !== null;
    if (this.previewKind === 'drawio' || this.previewKind === 'mermaid') return this.diagramReady;
    return !!this.previewUrl && ['pdf', 'image', 'video', 'audio'].includes(this.previewKind);
  }

  private previewInset(): number {
    return this.bottomInset + UI_TOUCH_TARGET_MIN + UI_SPACE_INLINE * 2;
  }

  @Builder
  previewActions() {
    Row() {
      if (this.siblings.length > 1) {
        UiIconButton({ label: '上一项', glyph: $r('sys.symbol.chevron_left'), actionEnabled: this.canPage(-1),
          onAction: (): void => this.pagePreview(-1) })
      }
      UiIconButton({ label: this.transferring() ? this.cancelLabel() : harmonyV12String(getContext(this),
          this.preview && this.waitingForDownload(this.preview.path) ? 'v171_cancelDownload' : 'workdir_download'),
        glyph: this.preview && this.waitingForDownload(this.preview.path) ? $r('sys.symbol.xmark') : $r('sys.symbol.arrow_down_to_line'), working: this.transferring(), percent: this.transferPercent(),
        actionEnabled: !this.downloadPhase || this.transferring() || (!!this.downloadPath && this.preview?.path !== this.downloadPath),
        onAction: (): void => {
          if (this.transferring()) this.stopDownload(false);
          else if (this.preview && this.waitingForDownload(this.preview.path)) this.cancelDownloadPath(this.preview.path);
          else if (this.preview !== null) void this.downloadFile(this.preview);
        } })
      if (this.previewKind === 'image' && this.annotate !== undefined) {
        UiIconButton({ label: '圈点', glyph: $r('sys.symbol.hand_draw'), loading: this.drawingBusy, loadingLabel: '准备中…',
          actionEnabled: !!this.previewUrl, onAction: (): void => { void this.openDrawing(); } })
      }
      if (this.siblings.length > 1) {
        UiIconButton({ label: '下一项', glyph: $r('sys.symbol.chevron_right'), actionEnabled: this.canPage(1),
          onAction: (): void => this.pagePreview(1) })
      }
    }
    .height(UI_TOUCH_TARGET_MIN)
    .padding({ left: UI_SPACE_TIGHT, right: UI_SPACE_TIGHT })
    .attributeModifier(new FloatingGlass(undefined, PREVIEW_CAPSULE_GLASS_LEVEL))
    .margin({ bottom: UI_SPACE_INLINE + this.bottomInset })
    .onTouch((event: TouchEvent): void => DrawerGesture.reserve(event))
  }

  @Builder
  browserBody() {
    Column({ space: 8 }) {
      if (!this.panelEmbedded) this.header()
      if (this.drawing) {
        WorkdirAnnotation({ source: this.drawingImage, pixelWidth: this.drawingWidth, pixelHeight: this.drawingHeight,
          cancel: (): void => this.closeDrawing(),
          attach: (bytes: ArrayBuffer): boolean => this.current() && (this.annotate?.(bytes) ?? false)
        }).layoutWeight(1)
      } else if (this.preview !== null) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column() { this.previewContent() }.width('100%').height('100%')
            .padding({ bottom: this.previewStandsAlone() ? this.previewInset() : 0 })
            .onTouch((event: TouchEvent): void => {
              DrawerGesture.reserve(event);
              this.swipeText(event);
            })
            .gesture(SwipeGesture({ direction: SwipeDirection.Horizontal })
              .onAction((event: GestureEvent): void => {
                if (this.previewKind !== 'model' && !this.showsText()) this.pagePreview(Math.abs(event.angle) < 90 ? -1 : 1);
              }))
          this.previewActions()
        }.width('100%').layoutWeight(1)
      } else {
        if (this.searching) {
          Row({ space: UI_SPACE_INLINE }) {
            Search({ value: this.query, placeholder: '搜索工作目录' })
              .layoutWeight(1)
              .caretStyle({ color: $r('app.color.accent') })
              .onChange((value: string): void => { this.query = value; this.search(); })
            UiActionButton({ label: this.contents ? '搜文件名' : '搜内容',
              onAction: (): void => { this.contents = !this.contents; this.search(); } })
          }.width('100%')
        }
        if (this.searching && this.contents && this.searchSummary) {
          Text(this.searchSummary).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        }
        if (this.searching && !this.contents && this.nameSearchHint() !== '') {
          Text(this.nameSearchHint()).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
        }
        if (this.error) {
          Text(this.error).fontColor($r('app.color.text_secondary')).onClick((): void => { void this.reload(); })
        }
        Stack({ alignContent: Alignment.Bottom }) {
          if (this.paneGlass && (this.listMode || this.searching)) {
            GlassCard({ fillHeight: true }) { this.directoryListing() }
          } else {
            this.directoryListing()
          }
          if (this.showStats() || this.transferring()) {
            Column({ space: UI_SPACE_INLINE }) {
              if (this.showStats()) {
                Text(this.entries.filter((row: WorkdirEntry): boolean => row.folder).length + ' 个文件夹、' +
                  this.entries.filter((row: WorkdirEntry): boolean => !row.folder).length + ' 个文件')
                  .fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                  .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
                  .attributeModifier(new FloatingGlass(this.onSheet ? glassTint(SHEET_GLASS_LEVEL, this.systemBarColorMode) : undefined))
                  .hitTestBehavior(HitTestMode.None)
              }
              if (this.transferring()) this.transferCapsule()
            }
            .margin({ bottom: UI_SPACE_INLINE + this.bottomInset })
            .hitTestBehavior(HitTestMode.Transparent)
            .onAreaChange((_old: Area, next: Area): void => { this.statsHeight = Number(next.height); })
          }
        }.width('100%').layoutWeight(1)
      }
    }.width('100%')
      .height(this.panelEmbedded && !this.drawing
        ? 'calc(100% + ' + this.bottomInset + 'vp)' : '100%')
      .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
      .onAreaChange((_old: Area, next: Area): void => {
        this.columns = Math.min(6, Math.max(3, Math.floor(Number(next.width) / 130)));
      })
  }

  private barStyle(): window.SystemBarStyle {
    return { statusBarContentColor: statusBarForeground(this.systemBarColorMode) };
  }

  build() {
    if (this.panelEmbedded) {
      HdsNavigation() {
        Stack({ alignContent: Alignment.Top }) {
          this.browserBody()
        }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
      }
      .titleBar({
        enableComponentSafeArea: true,
        style: {
          scrollEffectOpts: {
            enableScrollEffect: false,
            scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
            blurEffectiveStartOffset: LengthMetrics.vp(0),
            blurEffectiveEndOffset: LengthMetrics.vp(20),
          },
          blurStrategy: BlurStrategy.ADAPTIVE,
          thermoCtrl: true,
          systemMaterialEffect: {
            materialType: hdsMaterial.MaterialType.IMMERSIVE,
            materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE,
          },
        },
        content: {
          title: { mainTitle: '' },
          stackBuilder: (): void => this.header(),
        },
      })
      .hideBackButton(true)
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
      .titleMode(HdsNavigationTitleMode.MINI)
      .systemBarStyle(this.barStyle(), this.barStyle())
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
    } else {
      this.browserBody()
    }
  }
}
