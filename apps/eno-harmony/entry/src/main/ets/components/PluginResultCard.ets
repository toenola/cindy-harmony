import { ImageGroup, pluginImageGroups } from '../core/messages/portable/taskPresentation';
import { TaskArchiveCardHint } from './TaskArchiveUndoNotice';
import { readObj, readStr, recordOrEmpty } from '../core/tasks/TaskModels';
import { AppServices } from '../core/AppServices';
import { PluginLink, pluginTaskTarget } from '../core/plugin-view/PluginLink';
import { PluginActions, PluginAction } from '../core/plugin-view/view';
import { TaskSourceTarget } from '../core/messages/MessageSourcePresentation';

@Component
export struct PluginResultCard {
  @BuilderParam gallery: (urls: string[], columns: number) => void;
  excluded: string[] = [];
  @Prop @Watch('showImages') anchored: string[] = [];
  private galleryOwner: string = '';
  private cardImages: ImageGroup[] = [];
  @State private galleries: ImageGroup[] = [];
  device: string = '';
  session: string = '';
  callId: string = '';
  @Prop @Watch('reload') active: boolean = false;
  navigate: (target: TaskSourceTarget) => void = () => {};
  external: (url: string) => void = () => {};
  @State private rows: PluginAction[] = [];
  @State private content: string = '';
  @State private notice: string = '';
  @State private sending: boolean = false;
  @State private liveCard: boolean = false;
  @State private armed: boolean = false;
  @State private observedMerge: boolean = false;
  private openPulls: Set<string> = new Set();

  private observeCard(value: Object | undefined): void {
    const resource = recordOrEmpty(value);
    const ref = readObj(resource, 'ref');
    if (ref['id'] !== JSON.stringify([this.session, this.callId]) || ref['kind'] !== 'card'
      || ref['collectionId'] !== 'plugin-results' || !Array.isArray(resource['blocks'])) return;
    const blocks = resource['blocks'] as Record<string, Object>[];
    this.cardImages = pluginImageGroups(blocks, this.excluded);
    const block = blocks.find((row: Record<string, Object>) => row['primitive'] === 'plugin-card-actions');
    if (!block) { this.armed = false; return; }
    const data = readObj(block, 'data');
    const history = !!data['supersededBy'] || !!readObj(data, 'mail')['supersededBy'];
    const armed = !history && readObj(data, 'taskArchive')['auto'] === true;
    let merged = false;
    if (Array.isArray(data['prStatus'])) {
      for (const slot of (data['prStatus'] as Record<string, Object>[]).slice(0, 4)) {
        const key = readStr(slot, 'key');
        if (!key || !Array.isArray(slot['fallback'])) continue;
        const status = readStr(readObj(slot, 'status'), 'status');
        if (status === 'open' || status === 'draft') this.openPulls.add(key);
        else if (status === 'closed') this.openPulls.delete(key);
        else if (status === 'merged' && this.openPulls.has(key)) merged = true;
      }
    }
    if (!this.liveCard || armed !== this.armed) {
      this.observedMerge = armed && merged;
      if (armed) this.openPulls.clear();
      this.armed = armed;
    }
    if (!history) this.liveCard = true;
  }

  private actions?: PluginActions;
  private link?: PluginLink;

  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.onModulePush((_peer: string, channel: string, payload: Object | undefined): void => {
      if (_peer === this.device && channel === 'maker:remote-resources:changed'
        && recordOrEmpty(payload)['collectionId'] === 'plugin-results' && this.active) this.reload();
      if (channel !== 'app-foreground') return;
      if (payload === true) this.reload();
      else this.stop();
    });
    this.reload();
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.stop();
  }

  private showImages(): void {
    const urls = this.anchored.filter((url: string): boolean => !this.excluded.includes(url)
      && !this.cardImages.some((group: ImageGroup): boolean => group.urls.includes(url)));
    const groups = this.cardImages.slice();
    if (urls.length) groups.push({ urls, columns: urls.length === 1 ? 1 : urls.length === 2 || urls.length === 4 ? 2 : 3 });
    this.galleries = groups;
  }

  private lost(): void {
    this.stop();
    if (AppServices.instance.appInForeground && this.galleryOwner === AppServices.instance.catalogOwnerScope) {
      this.cardImages = [];
      this.showImages();
    }
  }

  private stop(): void {
    this.actions?.close();
    this.actions = undefined;
    this.link?.close();
    this.link = undefined;
    if (this.galleryOwner !== AppServices.instance.catalogOwnerScope) {
      this.galleries = [];
      this.cardImages = [];
    }
    this.rows = [];
    this.content = '';
    this.notice = '';
    this.sending = false;
  }

  private reload(): void {
    this.stop();
    if (!this.active || !AppServices.instance.appInForeground) return;
    this.galleryOwner = AppServices.instance.catalogOwnerScope;
    const link = new PluginLink();
    this.link = link;
    void this.load(link);
  }

  private async load(link: PluginLink): Promise<void> {
    try {
      await link.start(this.device, false, (): void => { if (this.link === link) this.lost(); });
      if (this.link !== link) return;
      this.actions = new PluginActions(this.session, this.callId,
        async (channel: string, input: Object): Promise<Object | undefined> => {
          const value = await link.invoke(channel, [input]);
          if (channel === 'maker:remote-resources:get' && this.link === link && link.current()) this.observeCard(value);
          return value;
        },
        (message: string): void => { if (this.link === link && link.current()) this.notice = message; });
      const card = await this.actions.load();
      if (this.link !== link) return;
      if (!card) this.cardImages = [];
      this.showImages();
      if (!card) return;
      this.rows = card.items;
      this.content = card.text;
    } catch (_) {
      if (this.link === link) {
        this.cardImages = [];
        this.showImages();
        this.notice = '插件卡片暂时不可用';
      }
    }
  }

  private async select(row: PluginAction): Promise<void> {
    const link = this.link;
    if (!link?.current() || this.sending || row.disabled) return;
    if (row.url) {
      const target = pluginTaskTarget(row.url, this.device);
      if (target) this.navigate(target);
      else if (/^https?:\/\//i.test(row.url)) this.external(row.url);
      return;
    }
    this.sending = true;
    try {
      await this.actions?.select(row.id);
    } catch (_) {
      if (this.link === link) this.notice = '无法确认插件操作结果';
    } finally {
      if (this.link === link) this.sending = false;
    }
  }

  build() {
    Column({ space: 8 }) {
      if (this.liveCard) {
        TaskArchiveCardHint({ deviceId: this.device, sessionId: this.session, callId: this.callId,
          armed: this.armed, observedMerge: this.observedMerge })
      }
      if (this.content) { Text(this.content).fontColor($r('app.color.text_primary')) }
      ForEach(this.galleries, (group: ImageGroup) => {
        this.gallery(group.urls, group.columns)
      })
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.rows, (row: PluginAction) => {
          Button(row.label).buttonStyle(ButtonStyleMode.TEXTUAL)
            .enabled(!row.disabled && !this.sending).onClick(() => { void this.select(row); })
        }, (row: PluginAction): string => JSON.stringify(row))
      }
      if (this.notice) { Text(this.notice).fontColor($r('app.color.text_secondary')) }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
