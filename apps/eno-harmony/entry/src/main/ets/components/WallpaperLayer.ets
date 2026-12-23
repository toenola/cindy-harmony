import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from './common/UiWindowPaneSheet';
import { surfaceSelectionFill } from './common/UiSurfaceModifiers';
import { SELECTION_OUTLINE_WIDTH, WALLPAPER_GRID_BREAKPOINT } from './common/UiSurfaceTokens';
import { safeErrorMessage } from '../core/tasks/TaskModels';
import { UiCard, UiListGroup, UiListRow } from './common/UiList';
import { GlassListDivider } from './common/GlassListDivider';
import { UiSheetPrimaryButton } from './common/UiActions';
import { UI_COLOR_MODE_STORAGE_KEY, UI_RADIUS_CONTENT, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_FONT_SECONDARY, UI_FONT_LIST_TITLE, UI_TOUCH_TARGET_MIN } from './UiKit';
import { fileUri } from '@kit.CoreFileKit';
import { AppServices } from '../core/AppServices';
import { Wall, WallpaperStore, scenes } from '../core/settings/WallpaperStore';

@Component
export struct WallpaperLayer {
  @Prop @Watch('reload') buddyKey: string = '';
  @Prop active: boolean = true;
  @StorageProp('wallRevision') @Watch('reload') revision: number = 0;
  @State choice: Wall = new Wall();
  private reload(): void {
    this.choice = new WallpaperStore(getContext(this)).effective(this.buddyKey);
  }
  aboutToAppear(): void { this.reload(); }
  build() {
    WallPreview({ choice: this.choice, active: this.active })
  }
}

@Component
struct WallPreview {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  @Prop choice: Wall = new Wall();
  @Prop active: boolean = true;
  @State visible: boolean = false;
  @State foreground: boolean = AppServices.instance.appInForeground;
  private off?: () => void;
  aboutToAppear(): void {
    this.off = AppServices.instance.onModulePush((_device: string, channel: string, value: Object | undefined): void => {
      if (channel === 'app-foreground') this.foreground = value === true;
    });
  }
  aboutToDisappear(): void { this.off?.(); }
  private src(video: boolean): ResourceStr {
    return this.choice.selected === 'custom' ? fileUri.getUriFromPath(getContext(this).filesDir + '/' + this.choice.custom + (this.choice.video && !video ? '.jpg' : ''))
      : $rawfile('wall/cindy-' + this.choice.selected + (video ? '.mp4' : '.jpg'));
  }
  build() {
    Stack() {
      if (this.choice.selected !== 'none' && this.choice.selected !== 'follow' && this.choice.light !== 0) {
        if (this.choice.motion && this.active && this.foreground && this.visible &&
          (this.choice.selected !== 'custom' || this.choice.video)) {
          Video({ src: this.src(true) }).autoPlay(true)
            .controls(false).muted(true).loop(true).objectFit(ImageFit.Cover).width('100%').height('100%')
        } else {
          Image(this.src(false)).objectFit(ImageFit.Cover).width('100%').height('100%')
        }
      }
    }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
    .onVisibleAreaChange([0], (_visible: boolean, ratio: number) => { this.visible = ratio > 0; })
    .blur(this.choice.blur).opacity(this.choice.light < 0 ? (this.colorMode === 0 ? 0.16 : 0.22) : this.choice.light / 100)
  }
}

@Component
export struct WallpaperControl {
  @Prop buddyKey: string = '';
  @Prop inlineChoices: boolean = false;
  @StorageProp('wallRevision') @Watch('reloadSelection') revision: number = 0;
  @State private current: Wall = new Wall();
  @State private shown: boolean = false;
  private initialScene: string = '';

  aboutToAppear(): void { this.reloadSelection(); }

  private reloadSelection(): void {
    if (this.inlineChoices) this.current = new WallpaperStore(getContext(this)).read(this.buddyKey);
  }

  private openEditor(scene: string): void {
    this.initialScene = scene;
    this.shown = true;
  }

  @Builder
  private panelOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.vh_wall'), onRequestClose: (): void => { this.shown = false; },
      content: (): void => { this.panel(); } })
  }

  @Builder
  panel() {
    WallEditor({ buddyKey: this.buddyKey, initialScene: this.initialScene, close: () => { this.shown = false; } })
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
  }

  @Builder
  selectionTint(scene: string) {
    Row().width('100%').height('100%').borderRadius(UI_RADIUS_CONTENT)
      .backgroundColor(surfaceSelectionFill(this.current.selected === scene)).hitTestBehavior(HitTestMode.None)
  }

  @Builder
  thumbnail(scene: string) {
    Stack() {
      if (scene === 'none') {
        Text($r('app.string.sys_default')).fontColor($r('app.color.text_secondary')).fontSize(UI_FONT_SECONDARY)
      } else if (scene === 'custom') {
        Image(fileUri.getUriFromPath(getContext(this).filesDir + '/' + this.current.custom + (this.current.video ? '.jpg' : '')))
          .objectFit(ImageFit.Cover).width('100%').height('100%')
      } else {
        Image($rawfile('wall/cindy-' + scene + '-tile.jpg')).objectFit(ImageFit.Cover).width('100%').height('100%')
      }
    }.width('100%').aspectRatio(1).backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTENT).clip(true)
      .overlay(this.selectionTint(scene))
      .outline({ width: this.current.selected === scene ? SELECTION_OUTLINE_WIDTH : 0,
        color: $r('app.color.accent'), radius: UI_RADIUS_CONTENT })
      .accessibilitySelected(this.current.selected === scene).onClick(() => this.openEditor(scene))
  }

  build() {
    Column() {
      if (this.inlineChoices) {
        UiListGroup({ heading: $r('app.string.vh_wall'), outlined: true }) {
          GridRow({ columns: { xs: 3, sm: 6, md: 6, lg: 6 }, gutter: UI_SPACE_INLINE,
            breakpoints: { value: [WALLPAPER_GRID_BREAKPOINT], reference: BreakpointsReference.ComponentSize } }) {
            ForEach(['none'].concat(scenes, this.current.custom ? ['custom'] : []), (scene: string) => {
              GridCol() { this.thumbnail(scene) }
            }, (scene: string) => JSON.stringify([scene, this.current.selected, this.current.custom]))
          }.padding(UI_SPACE_PAGE)
          UiListRow({ label: $r('app.string.vh_custom'), showChevron: true, onRowClick: () => this.openEditor('album') })
        }
      } else {
        UiListRow({ label: $r('app.string.vh_wall'), showChevron: true, onRowClick: () => this.openEditor('') })
      }
    }.width('100%')
      .bindContentCover($$this.shown, this.panelOverlay(), uiWindowPaneSheetOptions((): void => { this.shown = false; }))
  }
}

@Component
export struct WallEditor {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  buddyKey: string = '';
  close: () => void = () => {};
  private store: WallpaperStore = new WallpaperStore(getContext(this));
  @State draft: Wall = new Wall();
  @State busy: boolean = false;
  @State error: ResourceStr = '';
  private staged: string = '';
  private closed: boolean = false;
  initialScene: string = '';
  aboutToAppear(): void {
    this.draft = this.store.read(this.buddyKey);
    if (this.initialScene === 'album') void this.pick();
    else if (this.initialScene) this.draft.selected = this.initialScene;
  }
  aboutToDisappear(): void { this.closed = true; if (!this.busy) this.store.discard(this.staged); }
  private async pick(): Promise<void> {
    this.busy = true;
    this.error = '';
    try {
      const file = await this.store.pick();
      if (file && this.closed) { this.store.discard(file.custom); return; }
      if (file) {
        this.store.discard(this.staged);
        this.staged = file.custom;
        file.light = this.draft.light;
        file.blur = this.draft.blur;
        this.draft = file;
      }
    } catch (e) { this.error = safeErrorMessage(e) === 'large' ? $r('app.string.vh_large') : $r('app.string.vh_media'); }
    finally { this.busy = false; if (this.closed) this.store.discard(this.staged); }
  }
  private async save(): Promise<void> {
    this.busy = true;
    try {
      await this.store.save(this.buddyKey, this.draft);
      this.staged = '';
      this.close();
    } catch (e) { this.error = safeErrorMessage(e) === 'limit' ? $r('app.string.vh_limit') : $r('app.string.vh_failed'); }
    finally { this.busy = false; if (this.closed) this.store.discard(this.staged); }
  }
  @Builder
  sliderRow(label: ResourceStr, max: number, value: number, change: (v: number) => void) {
    Row({ space: UI_SPACE_INLINE }) {
      Text(label).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      Slider({ min: 0, max: max, value: value }).layoutWeight(1).onChange((v: number) => change(v))
    }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_INLINE })
  }

  @Builder
  editorTint(scene: string) {
    Row().width('100%').height('100%').borderRadius(UI_RADIUS_CONTENT)
      .backgroundColor(surfaceSelectionFill(this.draft.selected === scene)).hitTestBehavior(HitTestMode.None)
  }

  private previewed(): Wall { return this.draft.selected === 'follow' ? this.store.read('') : this.draft; }

  build() {
    Column({ space: 12 }) {
      if (this.previewed().selected !== 'none') {
        Stack() {
          WallPreview({ choice: this.previewed() })
        }.height(180).width('100%').backgroundColor($r('app.color.bg_page')).borderRadius(UI_RADIUS_CONTENT).clip(true)
      }
      Scroll() {
        Row({ space: 8 }) {
          ForEach(scenes, (scene: string) => {
            Image($rawfile('wall/cindy-' + scene + '-tile.jpg')).width(72).height(94).borderRadius(UI_RADIUS_CONTENT)
              .overlay(this.editorTint(scene))
              .outline({ width: this.draft.selected === scene ? SELECTION_OUTLINE_WIDTH : 0,
                color: $r('app.color.accent'), radius: UI_RADIUS_CONTENT })
              .onClick(() => { this.draft.selected = scene; })
          })
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start)
      UiCard({ inset: 0, outlined: true }) {
        if (this.buddyKey) {
          UiListRow({ label: $r('app.string.vh_follow'), checkedRow: this.draft.selected === 'follow',
            onRowClick: () => { this.draft.selected = 'follow'; } })
          GlassListDivider({ start: UI_SPACE_PAGE })
        }
        UiListRow({ label: $r('app.string.vh_none'), checkedRow: this.draft.selected === 'none',
          onRowClick: () => { this.draft.selected = 'none'; } })
        if (this.draft.custom) {
          GlassListDivider({ start: UI_SPACE_PAGE })
          UiListRow({ label: $r('app.string.vh_custom_use'), checkedRow: this.draft.selected === 'custom',
            onRowClick: () => { this.draft.selected = 'custom'; } })
        }
        GlassListDivider({ start: UI_SPACE_PAGE })
        UiListRow({ label: $r('app.string.vh_custom'), showChevron: true, onRowClick: () => { void this.pick(); } })
        if (this.draft.custom) {
          GlassListDivider({ start: UI_SPACE_PAGE })
          UiListRow({ label: $r('app.string.vh_remove'), destructive: true, onRowClick: () => {
            this.store.discard(this.staged);
            this.staged = '';
            this.draft.custom = '';
            if (this.draft.selected === 'custom') this.draft.selected = this.buddyKey ? 'follow' : 'none';
          } })
        }
      }
      if (this.draft.selected !== 'none' && this.draft.selected !== 'follow') {
        UiCard({ inset: 0, outlined: true }) {
          if (this.draft.selected !== 'custom' || this.draft.video) {
            UiListRow({ label: $r('app.string.vh_motion'), switchValue: this.draft.motion,
              onRowClick: () => { this.draft.motion = !this.draft.motion; } })
            GlassListDivider({ start: UI_SPACE_PAGE })
          }
          this.sliderRow($r('app.string.vh_light'), 100,
            this.draft.light < 0 ? (this.colorMode === 0 ? 16 : 22) : this.draft.light, (v: number) => { this.draft.light = v; })
          GlassListDivider({ start: UI_SPACE_PAGE })
          this.sliderRow($r('app.string.vh_blur'), 20, this.draft.blur, (v: number) => { this.draft.blur = v; })
        }
      }
      if (this.error) {
        Text(this.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger')).width('100%')
      }
      UiSheetPrimaryButton({ label: $r('app.string.vh_save'), onAction: () => { void this.save(); } })
    }.width('100%').enabled(!this.busy)
  }
}
