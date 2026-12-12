import { router } from '@kit.ArkUI';
import { AppServices } from '../../core/AppServices';
import { SavedAccount } from '../../core/auth/AccountVault';
import { AuthApiError } from '../../core/auth/AuthApi';
import { uiConfirm, uiConfirmCopy, uiSheetOptions, uiToast } from '../common/UiOverlay';

export async function enterAccount(epoch: number): Promise<void> {
  const auth = AppServices.instance.auth;
  if (!auth.isLoggedIn || auth.endingSession || auth.sessionEpoch !== epoch) return;
  await AppServices.instance.restoreTaskListSnapshot();
  if (!auth.isLoggedIn || auth.endingSession || auth.sessionEpoch !== epoch) return;
  AppServices.instance.client.start();
  router.clear();
  await router.replaceUrl({ url: 'pages/TaskListPage' });
}

function runningTasks(): boolean {
  const app = AppServices.instance;
  for (const device of app.tasks.deviceList) {
    for (const session of app.tasks.getSessions(device.deviceId)) {
      if (app.tasks.getLiveActivity(session.id, device.deviceId)?.phase === 'running'
        || app.messages.isSessionRunning(session.id, device.deviceId)) return true;
    }
  }
  return false;
}

@Component
export struct AccountControls {
  @State private visible: boolean = false;
  @Prop loggingOut: boolean = false;
  @State private busy: boolean = false;
  @State private rows: SavedAccount[] = [];
  @State private currentId: string = '';

  private async openAccounts(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    const auth = AppServices.instance.auth;
    try {
      await auth.prepareAdditionalLogin();
      this.currentId = auth.activeMembership;
      this.rows = auth.savedAccounts.slice();
      this.visible = true;
      await auth.refreshAccounts();
      this.rows = auth.savedAccounts.slice();
    } catch (_) {
      uiToast(this.getUIContext(), '账号列表刷新失败');
    } finally { this.busy = false; }
  }

  private async chooseAccount(id: string): Promise<void> {
    if (this.busy || (id && id === this.currentId)) return;
    this.busy = true;
    try {
      if (runningTasks() && !await uiConfirm(this.getUIContext(), uiConfirmCopy('仍有任务运行中',
        '切换后，需切回当前账号才能查看这些任务。', '继续', '取消'))) return;
      this.visible = false;
      if (id) {
        await AppServices.instance.auth.switchAccount(id);
        await enterAccount(AppServices.instance.auth.sessionEpoch);
      } else {
        await router.pushUrl({ url: 'pages/LoginPage' });
      }
    } catch (error) {
      const code = error instanceof AuthApiError ? error.code : (error as Error).message;
      uiToast(this.getUIContext(), code === 'MEMBERSHIP_DISABLED' ? '此成员已停用' :
        code === 'DEVICE_MISMATCH' ? '当前设备与登录设备不符' :
        code === 'SAVED_ACCOUNT_REAUTH_REQUIRED' ? '请通过添加账号重新登录' : '切换账号失败');
    } finally { this.busy = false; }
  }

  @Builder
  private accountSheet() {
    Scroll() {
      Column({ space: 10 }) {
        ForEach(this.rows, (row: SavedAccount) => {
          Button((row.name || row.email) + (row.org ? ' · ' + row.org : '') + (row.id === this.currentId ? '（当前）' : ''))
            .width('100%').enabled(!this.loggingOut && !this.busy && row.id !== this.currentId)
            .backgroundColor($r('app.color.bg_chip')).fontColor($r('app.color.text_primary'))
            .onClick(() => { void this.chooseAccount(row.id); })
        }, (row: SavedAccount): string => JSON.stringify(row))
        Button($r('app.string.acct_common_subscriptionAccounts_add')).width('100%').enabled(!this.loggingOut && !this.busy).onClick(() => { void this.chooseAccount(''); })
      }.padding(16).width('100%')
    }.constraintSize({ maxHeight: 420 })
  }

  build() {
    Button($r('app.string.acct_switch')).enabled(!this.loggingOut && !this.busy).width('100%')
      .backgroundColor($r('app.color.bg_card')).fontColor($r('app.color.text_primary'))
      .onClick(() => { void this.openAccounts(); })
      .bindSheet($$this.visible, this.accountSheet(), uiSheetOptions('切换账号', () => { this.visible = false; }))
  }
}
