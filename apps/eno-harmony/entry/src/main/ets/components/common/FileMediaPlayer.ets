import { common } from '@kit.AbilityKit';
import { fileUri } from '@kit.CoreFileKit';
import { WorkdirDownload } from '../../core/files/WorkdirDownload';
import { UI_FONT_BODY, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../UiKit';
import { UiActionButton } from './UiActions';

@Component
export struct FileMediaPlayer {
  @Prop @Watch('prepare') source: string = '';
  @State private playable: string = '';
  @State private failed: boolean = false;
  private file: WorkdirDownload | undefined = undefined;

  aboutToAppear(): void { this.prepare(); }

  aboutToDisappear(): void { this.release(); }

  private release(): void {
    const file = this.file;
    this.file = undefined;
    file?.state.finish();
  }

  private prepare(): void {
    this.release();
    this.failed = false;
    if (!this.source.startsWith('data:')) {
      this.playable = this.source;
      return;
    }
    this.playable = '';
    const file = new WorkdirDownload(this.getUIContext().getHostContext() as common.UIAbilityContext);
    this.file = file;
    const current = (): boolean => this.file === file;
    void file.receive(this.source, current, (): void => {}).then((): void => {
      if (current()) this.playable = fileUri.getUriFromPath(file.path);
    }).catch((): void => {
      if (!current()) return;
      this.release();
      this.failed = true;
    });
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.failed) {
        Text($r('app.string.v170_media_playback_failed')).fontSize(UI_FONT_BODY)
          .fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
        UiActionButton({ label: $r('app.string.workdir_download_retry'), onAction: (): void => this.prepare() })
      } else if (this.playable) {
        Video({ src: this.playable }).controls(true).autoPlay(false).width('100%').height('100%')
          .onError((): void => { this.failed = true; })
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
  }
}
