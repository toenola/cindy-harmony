import { safeErrorMessage } from '../core/tasks/TaskModels';
import { UI_COLOR_MODE_STORAGE_KEY } from './UiKit';
import { fileUri } from '@kit.CoreFileKit';
import { AppServices } from '../core/AppServices';
import { Wall, WallpaperStore, scenes } from '../core/settings/WallpaperStore';
import { uiSheetOptions } from './common/UiOverlay';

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
  @State shown: boolean = false;
  @Builder
  panel() {
    WallEditor({ buddyKey: this.buddyKey, close: () => { this.shown = false; } })
  }
  build() {
    Button($r('app.string.vh_wall')).type(ButtonType.Normal).backgroundColor(Color.Transparent)
      .fontColor($r('app.color.text_primary')).height(48).width('100%').onClick(() => { this.shown = true; })
      .bindSheet($$this.shown, this.panel(), uiSheetOptions($r('app.string.vh_wall'), () => { this.shown = false; }, SheetSize.LARGE))
  }
}

@Component
struct WallEditor {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  buddyKey: string = '';
  close: () => void = () => {};
  private store: WallpaperStore = new WallpaperStore(getContext(this));
  @State draft: Wall = new Wall();
  @State busy: boolean = false;
  @State error: ResourceStr = '';
  private staged: string = '';
  private closed: boolean = false;
  aboutToAppear(): void { this.draft = this.store.read(this.buddyKey); }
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
  build() {
    Scroll() {
      Column({ space: 12 }) {
        Stack() {
          WallPreview({ choice: this.draft.selected === 'follow' ? this.store.read('') : this.draft })
        }.height(180).width('100%').borderRadius(16).clip(true)
        Scroll() {
          Row({ space: 8 }) {
            ForEach(scenes, (scene: string) => {
              Image($rawfile('wall/cindy-' + scene + '-tile.jpg')).width(72).height(94).borderRadius(12)
                .borderWidth(this.draft.selected === scene ? 2 : 0).borderColor($r('app.color.text_primary'))
                .onClick(() => { this.draft.selected = scene; })
            })
          }
        }.scrollable(ScrollDirection.Horizontal)
        Row({ space: 8 }) {
          if (this.buddyKey) { Button($r('app.string.vh_follow')).onClick(() => { this.draft.selected = 'follow'; }) }
          Button($r('app.string.vh_none')).onClick(() => { this.draft.selected = 'none'; })
          Button($r('app.string.vh_custom')).onClick(() => { void this.pick(); })
        }
        if (this.draft.custom) {
          Row({ space: 12 }) {
            Button($r('app.string.vh_custom_use')).onClick(() => { this.draft.selected = 'custom'; })
            Button($r('app.string.vh_remove')).onClick(() => {
              this.store.discard(this.staged);
              this.staged = '';
              this.draft.custom = '';
              if (this.draft.selected === 'custom') this.draft.selected = this.buddyKey ? 'follow' : 'none';
            })
          }
        }
        if (this.draft.selected !== 'none' && this.draft.selected !== 'follow') {
          if (this.draft.selected !== 'custom' || this.draft.video) {
            Row({ space: 16 }) {
              Text($r('app.string.vh_motion'))
              Toggle({ type: ToggleType.Switch, isOn: this.draft.motion }).onChange((v: boolean) => { this.draft.motion = v; })
            }
          }
          Text($r('app.string.vh_light'))
          Slider({ min: 0, max: 100, value: this.draft.light < 0 ? (this.colorMode === 0 ? 16 : 22) : this.draft.light }).onChange((v: number) => { this.draft.light = v; })
          Text($r('app.string.vh_blur'))
          Slider({ min: 0, max: 20, value: this.draft.blur }).onChange((v: number) => { this.draft.blur = v; })
        }
        if (this.error) { Text(this.error) }
        Button($r('app.string.vh_save')).width('100%').onClick(() => { void this.save(); })
      }.width('100%').padding(16).enabled(!this.busy)
    }
  }
}
