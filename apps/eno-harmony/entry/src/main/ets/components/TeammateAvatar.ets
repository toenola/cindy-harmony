import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppServices } from '../core/AppServices';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';

@Component
export struct TeammateAvatar {
  @Prop @Watch('avatarChanged') teammate: TeammateRosterEntry = new TeammateRosterEntry();
  @Prop @Watch('loadIfOnline') online: boolean = false;
  @Prop diameter: number = 28;
  @State private accountCurrent: boolean = true;
  @State private source: string = '';
  private identity: string = '';
  private visible: boolean = false;
  private ownerEpoch: number = -1;
  private unsubscribeAvatar?: () => void;
  private unsubscribeAuth?: () => void;

  aboutToAppear(): void {
    this.ownerEpoch = AppServices.instance.auth.sessionEpoch;
    this.unsubscribeAuth = AppServices.instance.auth.onChanged(() => this.avatarChanged());
    this.avatarChanged();
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.identity = '';
    this.unsubscribeAvatar?.();
    this.unsubscribeAuth?.();
  }

  private avatarChanged(): void {
    const services = AppServices.instance;
    const cache = services.teammateDisplay();
    this.accountCurrent = services.auth.sessionEpoch === this.ownerEpoch;
    const row = this.teammate;
    const identity = this.accountCurrent && this.visible && cache && row.avatarKind === 'media'
      ? JSON.stringify([cache.revision, row.deviceId, row.avatarValue]) : '';
    if (this.identity === identity) return;
    this.unsubscribeAvatar?.();
    this.identity = identity;
    this.source = '';
    if (identity && cache) {
      this.unsubscribeAvatar = cache.watchAvatar(row.deviceId, row.avatarValue, (source: string): void => {
        this.source = source;
      });
      this.loadIfOnline();
    }
  }

  private loadIfOnline(): void {
    const services = AppServices.instance;
    const row = this.teammate;
    if (this.identity && (this.online || services.hasDeviceLink(row.deviceId))) {
      void services.teammateDisplay()?.loadAvatar(row.deviceId, row.avatarValue);
    }
  }

  private avatarImageFailed(): void {
    if (!this.source || !this.accountCurrent) return;
    hilog.debug(0, 'CindyCompanionPerf', 'avatar_failure reason=image_decode_or_download');
    const cache = AppServices.instance.teammateDisplay();
    const row = this.teammate;
    void cache?.avatarDecodeFailed(row.deviceId, row.avatarValue,
      this.online || AppServices.instance.hasDeviceLink(row.deviceId));
  }

  private preset(): Resource | undefined {
    if (this.teammate.avatarKind !== 'asset') return undefined;
    switch (this.teammate.avatarValue) {
      case 'cindy://avatar/preset/cindy': return $r('app.media.teammate_preset_cindy');
      case 'cindy://avatar/preset/dash': return $r('app.media.teammate_preset_dash');
      case 'cindy://avatar/preset/lizi': return $r('app.media.teammate_preset_lizi');
      default: return undefined;
    }
  }

  private imageSource(): ResourceStr {
    const avatar = this.teammate.avatarValue;
    if (this.teammate.avatarKind === 'image' && /^https:\/\/[^/@\s]+\/[^\s]*$/i.test(avatar)) return avatar;
    return this.source || this.preset() || '';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.accountCurrent && this.imageSource()) {
        Image(this.imageSource())
          .width('100%').height('100%').objectFit(ImageFit.Cover)
          .onError((): void => this.avatarImageFailed())
      } else if (this.accountCurrent) {
        Text(this.teammate.avatarKind === 'emoji' && this.teammate.avatarValue
          ? this.teammate.avatarValue : this.teammate.avatarFallback)
          .fontSize(`${Math.round(this.diameter / 2)}fp`).maxFontScale(1).maxLines(1).fontColor($r('app.color.text_primary'))
      }
    }
    .width(this.diameter).height(this.diameter).borderRadius(this.diameter / 2).clip(true)
    .onVisibleAreaChange([0, 0.01], (visible: boolean, ratio: number) => {
      const next = visible && ratio > 0;
      if (this.visible === next) return;
      this.visible = next;
      this.avatarChanged();
    })
    .backgroundColor($r('app.color.bg_chip')).accessibilityLevel('no')
  }
}
