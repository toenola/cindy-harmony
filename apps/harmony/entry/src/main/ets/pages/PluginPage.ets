import { PluginSettingsSheet } from '../components/PluginSettingsSheet';
import { uiSheetOptions } from '../components/common/UiOverlay';
import { util } from '@kit.ArkTS';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { uiConfirm, uiConfirmCopy } from '../components/common/UiOverlay';
import { Directory, ManagedDevice } from '../core/management/Directory';
import { computer, pluginSession, PluginSession, PluginState, MarketItem, PluginRow } from '../core/management/portable';

const SCOPES: string[] = ['all', 'official', 'community', 'organization', 'custom'];
const TITLES: string[] = ['全部', '官方', '社区', '组织', '自定义'];
const PHASE: Record<string, string> = { 'unknown': '结果未知，请查询原操作', 'running': '正在执行',
  'confirmation': '需要确认', 'failed': '操作失败', 'succeeded': '操作成功', 'cancelled': '操作已取消' };

@Entry
@Component
struct PluginPage {
  @State private devices: ManagedDevice[] = [];
  @State private host: string = '';
  @State private busy: boolean = false;
  @State private error: string = '';
  @State private snapshot: PluginState | null = null;
  @State private market: boolean = false;
  @State private items: MarketItem[] = [];
  @State private cursor: string = '';
  @State private query: string = '';
  @State private filter: number = 0;
  @State private detail: string = '';
  @State private installLabel: string = '';
  @State private settingsOpen: boolean = false;
  @State private settingsRow: PluginRow | undefined = undefined;
  private directory: Directory = new Directory();
  private session?: PluginSession;
  private active: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    void this.loadDirectory();
  }

  aboutToDisappear(): void {
    this.active = false;
    this.session?.leave();
  }

  private async loadDirectory(): Promise<void> {
    this.busy = true;
    this.error = '';
    try {
      this.devices = (await this.directory.list()).filter((row: ManagedDevice): boolean => computer(row));
      const id = (router.getParams() as Record<string, string>)?.['deviceId'];
      const row = this.devices.find((item: ManagedDevice): boolean => item.deviceId === id);
      if (row && this.active) await this.chooseHost(row);
    } catch (_) { this.error = '无法读取电脑目录'; }
    finally { this.busy = false; }
  }

  private async chooseHost(row: ManagedDevice): Promise<void> {
    if (!row.online || !row.remoteControlEnabled) {
      this.error = row.online ? '电脑未授权远程控制' : '电脑已离线';
      return;
    }
    this.session?.leave();
    this.host = row.deviceId;
    this.market = false;
    this.items = [];
    this.detail = '';
    this.snapshot = null;
    this.session = pluginSession(row.deviceId, this.directory.invoke,
      () => this.active && this.directory.current() && this.host === row.deviceId,
      () => util.generateRandomUUID(), () => this.changed());
    this.changed();
    if (!this.session.state().open) await this.run('refresh');
  }

  private changed(): void {
    if (!this.active || !this.session || !this.directory.current()) return;
    const prior = this.snapshot?.outcome;
    this.snapshot = this.session.state();
    if (this.snapshot.outcome === 'succeeded' && prior !== 'succeeded') {
      AppServices.instance.pluginEngines.invalidate(this.host);
      this.detail = '';
      this.market = false;
    }
  }

  private async run(kind: string, id: string = '', row?: MarketItem): Promise<void> {
    const session = this.session;
    if (!session || !this.active) return;
    this.busy = true;
    this.error = '';
    try {
      if (kind === 'refresh') await session.refresh();
      else if (kind === 'search' || kind === 'more') {
        this.detail = '';
        this.market = true;
        if (kind === 'search') { this.cursor = ''; this.items = []; }
        const page = await session.catalog(SCOPES[this.filter], this.query, this.cursor);
        this.cursor = page.cursor;
        this.items = this.items.concat(page.items);
        if (page.error) this.error = '部分来源暂不可用';
      } else if (row) {
        this.detail = await session.select(row);
        this.installLabel = row.installState === 'update-available' ? '更新' : row.installState === 'not-installed' ? '安装' : '';
      } else if (kind === 'install') await session.install();
      else {
        if (kind === 'remove' && !await uiConfirm(this.getUIContext(), uiConfirmCopy('卸载插件',
          '确认从这台电脑卸载 ' + id + '？', '卸载', '取消'))) return;
        if (kind === 'yes' && id.includes('"runningEngineTurnCount"') &&
          !await uiConfirm(this.getUIContext(), uiConfirmCopy('中断运行中的任务',
            '此操作将中断正在使用插件引擎的任务。', '中断并继续', '取消'))) return;
        await session.act(kind, id);
      }
    } catch (e) {
      this.error = (e as Error).message.includes('CHANGED') ? '插件或来源已变化，请刷新' : '请求失败，请检查电脑和插件来源';
    } finally {
      this.busy = false;
      this.changed();
    }
  }

  @Builder
  private installedList() {
    if (!this.snapshot!.rows.length) { Text($r('app.string.acct_session_common_pluginsEmpty')) }
    ForEach(this.snapshot!.rows, (row: PluginRow) => {
      Column({ space: 10 }) {
        Text(row.name + ' · ' + row.version).fontWeight(FontWeight.Medium)
        Row({ space: 8 }) {
          Button(row.enabled ? '停用' : '启用').onClick(() => { void this.run(row.enabled ? 'disable' : 'enable', row.id); })
          if (!row.builtin) { Button($r('app.string.acct_plugins_management_uninstall')).onClick(() => { void this.run('remove', row.id); }) }
        }
        if (row.enabled && !this.snapshot?.open) {
          Button($r('app.string.v160_task_plugin')).enabled(!this.busy && !this.snapshot?.busy)
            .onClick(() => { this.settingsRow = row; this.settingsOpen = true; })
        }
        if (row.ui) {
          Row({ space: 8 }) {
            Button($r('app.string.acct_permit')).onClick(() => { void this.run('approve', row.id); })
            Button($r('app.string.acct_later')).onClick(() => { void this.run('defer', row.id); })
          }
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor($r('app.color.bg_card')).borderRadius(16)
    }, (row: PluginRow): string => JSON.stringify(row))
  }

  @Builder
  private catalog() {
    if (this.detail) {
      Text(this.detail).lineHeight(24)
      if (this.installLabel) { Button(this.installLabel).onClick(() => { void this.run('install'); }) }
      Button($r('app.string.acct_common_skillhub_detail_back_market')).onClick(() => { this.detail = ''; })
    } else {
      Row({ space: 8 }) {
        Select(TITLES.map((v: string): SelectOption => ({ value: v }))).value(TITLES[this.filter])
          .onSelect((i: number) => { this.filter = i; void this.run('search'); })
        TextInput({ text: this.query, placeholder: $r('app.string.acct_plugins_search') }).layoutWeight(1).maxLength(100)
          .onChange((v: string) => { this.query = v; this.cursor = ''; })
          .onSubmit(() => { void this.run('search'); })
        Button($r('app.string.acct_devices_list_menu_search')).onClick(() => { void this.run('search'); })
      }
      ForEach(this.items, (item: MarketItem) => {
        Column({ space: 6 }) {
          Text(item.name + ' · ' + item.version).fontWeight(FontWeight.Medium)
          Text(item.installState === 'conflict' ? '同名冲突' : item.sourceType !== 'server' && !item.sourceIdentity ?
            '无法验证来源' : item.installState === 'update-available' ? '可更新' : item.installState === 'installed' ? '已安装' : '查看详情')
        }.padding(16).width('100%').alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.bg_card')).borderRadius(16)
          .onClick(() => { void this.run('select', '', item); })
      }, (item: MarketItem): string => JSON.stringify(item))
      if (this.cursor) { Button($r('app.string.acct_plugins_market_loadMore')).onClick(() => { void this.run('more'); }) }
      else if (!this.items.length && !this.busy) { Text($r('app.string.acct_no_plugins')) }
    }
  }

  @Builder
  settingsBody() {
    if (this.settingsRow) {
      PluginSettingsSheet({ device: this.host, plugin: this.settingsRow.id, approval: this.settingsRow.approval,
        approved: this.settingsRow.approved, settingsPage: this.settingsRow.settingsPage,
        valid: () => this.active && this.directory.current() && this.settingsOpen && !this.snapshot?.open
          && !!this.snapshot?.rows.some((row: PluginRow) => row.id === this.settingsRow?.id && row.enabled
            && row.approval === this.settingsRow?.approval) })
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column({ space: 14 }) {
          Select(this.devices.map((row: ManagedDevice): SelectOption => ({ value: row.name + (row.online ? '' : '（离线）') })))
            .value(this.devices.find((row: ManagedDevice): boolean => row.deviceId === this.host)?.name || '选择电脑')
            .enabled(!this.busy && !this.snapshot?.open).onSelect((i: number) => { void this.chooseHost(this.devices[i]); })
          if (this.busy || this.snapshot?.busy) { LoadingProgress().width(32).height(32) }
          if (this.error) { Text(this.error).fontColor($r('app.color.danger')) }
          if (!this.devices.length && !this.busy) {
            Text($r('app.string.acct_no_host'))
            Button($r('app.string.acct_mcpApps_retry')).onClick(() => { void this.loadDirectory(); })
          }
          if (this.snapshot) {
            if (this.snapshot.error) { Text('电脑返回错误  ' + this.snapshot.error) }
            if (this.snapshot.outcome !== 'idle') { Text(PHASE[this.snapshot.outcome]) }
            if (this.snapshot.open) {
              if (this.snapshot.consent) {
                Text(this.snapshot.message).lineHeight(24)
                Row({ space: 10 }) {
                  Button($r('app.string.acct_interaction_permission_deny')).onClick(() => { void this.run('no', this.snapshot!.consent); })
                  Button($r('app.string.acct_common_providerShare_manage_reshare_approve')).onClick(() => { void this.run('yes', this.snapshot!.consent); })
                }
              }
              Button($r('app.string.acct_status')).onClick(() => { void this.run('query'); })
              if (this.snapshot.cancel) { Button($r('app.string.acct_common_settings_providers_llamacpp_cancel')).onClick(() => { void this.run('cancel'); }) }
            } else if (this.snapshot.capability === 'supported') {
              Row({ space: 8 }) {
                Button($r('app.string.acct_plugins_installed')).onClick(() => { this.market = false; void this.run('refresh'); })
                Button($r('app.string.acct_common_skillhub_unifiedDetail_market')).onClick(() => { void this.run('search'); })
              }
              if (this.market) { this.catalog() } else { this.installedList() }
            } else {
              Text(this.snapshot.capability === 'unsupported' ? '请更新电脑端以使用插件管理' : '未能读取插件')
              Button($r('app.string.acct_devices_management_liveStatus_refreshShort')).onClick(() => { void this.run('refresh'); })
            }
          }
        }.enabled(!this.busy && !this.snapshot?.busy).padding(16).width('100%').alignItems(HorizontalAlign.Start)
      }.height('100%').width('100%')
    }.bindSheet($$this.settingsOpen, this.settingsBody(), uiSheetOptions($r('app.string.v160_task_plugin'),
      () => { this.settingsOpen = false; this.settingsRow = undefined; }, SheetSize.LARGE))
    .title($r('app.string.acct_plugins')).titleMode(NavigationTitleMode.Mini).mode(NavigationMode.Stack)
  }
}
