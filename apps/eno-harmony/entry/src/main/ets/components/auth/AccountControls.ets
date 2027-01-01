import { UiCard, UiListRow } from '../common/UiList';
import { GlassListDivider } from '../common/GlassListDivider';
import { UI_SPACE_PAGE } from '../UiKit';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { router } from '@kit.ArkUI';
import { AppServices } from '../../core/AppServices';
import { SavedAccount } from '../../core/auth/AccountVault';
import { AuthApiError } from '../../core/auth/AuthApi';
import { uiConfirm, uiConfirmCopy, uiToast } from '../common/UiOverlay';

export async function enterAccount(epoch: number): Promise<void> {
  const auth = AppServices.instance.auth;
  if (!auth.isLoggedIn || auth.endingSession || auth.sessionEpoch !== epoch) return;
  await AppServices.instance.restoreTaskListSnapshot();
  const landing = await AppServices.instance.landingPage();
  if (!auth.isLoggedIn || auth.endingSession || auth.sessionEpoch !== epoch) return;
  AppServices.instance.client.start();
  router.clear();
  await router.replaceUrl({ url: landing });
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
  @Prop loggingOut: boolean = false;
  @State private busy: boolean = false;
  @State private rows: SavedAccount[] = [];
  @State private currentId: string = '';

  aboutToAppear(): void {
    void this.openAccounts();
  }

  private async openAccounts(): Promise<void> {
    this.busy = true;
    const auth = AppServices.instance.auth;
    try {
      await auth.prepareAdditionalLogin();
      this.currentId = auth.activeMembership;
      this.rows = auth.savedAccounts.slice();
      await auth.refreshAccounts();
      this.rows = auth.savedAccounts.slice();
    } catch (_) {
      uiToast(this.getUIContext(), $r('app.string.v160_accounts_load'));
    } finally { this.busy = false; }
  }

  private async chooseAccount(id: string): Promise<void> {
    if (this.loggingOut || this.busy || (id && id === this.currentId)) return;
    this.busy = true;
    try {
      if (runningTasks() && !await uiConfirm(this.getUIContext(), uiConfirmCopy($r('app.string.v160_accounts_running'),
        $r('app.string.v160_accounts_return'), $r('app.string.v160_accounts_continue'), $r('app.string.v160_login_cancel')))) return;
      if (id) {
        await AppServices.instance.auth.switchAccount(id);
        await enterAccount(AppServices.instance.auth.sessionEpoch);
      } else {
        await router.pushUrl({ url: 'pages/LoginPage', params: { addingAccount: true } });
      }
    } catch (error) {
      const code = error instanceof AuthApiError ? error.code : (error as Error).message;
      uiToast(this.getUIContext(), code === 'MEMBERSHIP_DISABLED' ? $r('app.string.v160_accounts_disabled') :
        code === 'DEVICE_MISMATCH' ? $r('app.string.v160_accounts_mismatch') :
        code === 'SAVED_ACCOUNT_REAUTH_REQUIRED' ? $r('app.string.v160_accounts_login') : $r('app.string.v160_accounts_failed'));
    } finally { this.busy = false; }
  }

  build() {
    UiCard({ inset: 0, outlined: true }) {
      ForEach(this.rows, (row: SavedAccount, index: number) => {
        if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
        UiListRow({ label: row.name || row.email, detail: row.org ? row.org : undefined, checkedRow: row.id === this.currentId,
          status: row.id === this.currentId ? harmonyV12String(getContext(this), 'v160_accounts_current') : undefined,
          rowEnabled: !this.loggingOut && !this.busy,
          onRowClick: () => { void this.chooseAccount(row.id); } })
      }, (row: SavedAccount, index: number): string => index + ':' + JSON.stringify(row))
      if (this.rows.length > 0) GlassListDivider({ start: UI_SPACE_PAGE })
      UiListRow({ label: $r('app.string.acct_common_subscriptionAccounts_add'), showChevron: true,
        rowEnabled: !this.loggingOut && !this.busy, onRowClick: () => { void this.chooseAccount(''); } })
    }
  }
}
