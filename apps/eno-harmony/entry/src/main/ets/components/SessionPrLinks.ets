import { common } from '@kit.AbilityKit';
import { AppServices } from '../core/AppServices';
import { harmonyV12String } from '../core/HarmonyStrings';
import { links, PrLink } from '../core/tasks/prTasks';
import { sessionPrStore } from '../core/tasks/SessionPrStore';
import { UiActionButton } from './common/UiActions';
import { UiListGroup, UiListRow } from './common/UiList';
import { GlassListDivider } from './common/GlassListDivider';
import { UI_SPACE_PAGE } from './UiKit';
import { uiToast } from './common/UiOverlay';

export function openPrLink(context: UIContext, url: string): void {
  const host = context.getHostContext() as common.UIAbilityContext;
  if (!url) { uiToast(context, harmonyV12String(host, 'v160_pr_link_error')); return; }
  host.startAbility({ action: 'ohos.want.action.viewData', uri: url }).catch((): void => {
    uiToast(context, harmonyV12String(host, 'v160_pr_link_error'));
  });
}

@Component
export struct SessionPrLinks {
  @Prop @Watch('load') deviceId: string = '';
  @Prop @Watch('load') sessionId: string = '';
  @Prop readOnly: boolean = false;
  @State private rows: PrLink[] = [];
  @State private busy: boolean = false;
  @State private errorText: string = '';
  @State private url: string = '';
  private generation: number = 0;
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), 'v160_pr_' + key); }
  aboutToAppear(): void { this.load(); }
  aboutToDisappear(): void { this.generation++; }
  private load(): void {
    this.generation++; this.rows = []; this.busy = false; this.url = '';
    void this.run('list');
  }
  private group(kind: string): PrLink[] {
    return this.rows.filter((row: PrLink): boolean => row.group === kind);
  }
  private async run(action: string, link?: PrLink): Promise<void> {
    if (this.busy || (action !== 'list' && this.readOnly)) return;
    const epoch = this.generation, device = this.deviceId, id = this.sessionId;
    const request: Record<string, Object> = { 'sessionId': id, 'action': action };
    if (action === 'add') request['url'] = this.url.trim();
    if (link && action === 'reorder') {
      const ids = this.group(link.group).map((row: PrLink): string => row.id);
      const index = ids.indexOf(link.id);
      if (index <= 0) return;
      ids.splice(index - 1, 0, ids.splice(index, 1)[0]); request['ids'] = ids;
    } else if (link) request['id'] = link.id;
    this.busy = true; this.errorText = '';
    try {
      const result = await AppServices.instance.invokeOwnedModule(device, 'git-context:pr-refs:manage', [request]);
      if (action !== 'list') sessionPrStore.edited(device, id);
      if (epoch !== this.generation) return;
      this.rows = links(result);
      if (action === 'add') this.url = '';
    } catch { if (epoch === this.generation) this.errorText = this.copy('error'); }
    finally { if (epoch === this.generation) this.busy = false; }
  }
  @Builder
  private control(action: string, row: PrLink) {
    UiActionButton({ label: this.copy(action), actionEnabled: !this.busy, onAction: (): void => { void this.run(action, row); } })
  }
  build() {
    Column({ space: 10 }) {
      ForEach(['current', 'legacy', 'removed'], (kind: string) => {
        if (this.group(kind).length) {
          UiListGroup({ heading: this.copy(kind) }) {
            ForEach(this.group(kind), (row: PrLink, index: number) => {
              if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
              UiListRow({ label: row.label, showChevron: true,
                onRowClick: (): void => openPrLink(this.getUIContext(), row.url) })
              if (!this.readOnly) {
                Flex({ wrap: FlexWrap.Wrap }) {
                  if (kind === 'removed') { this.control('restore', row) }
                  else {
                    this.control(row.pinned ? 'unpin' : 'pin', row)
                    this.control('remove', row)
                    if (index > 0) { this.control('reorder', row) }
                  }
                }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
              }
            }, (row: PrLink, index: number) => JSON.stringify([index, row, this.readOnly]))
          }
        }
      }, (kind: string) => JSON.stringify([kind, this.group(kind), this.readOnly]))
      if (!this.readOnly) {
        Row() {
          TextInput({ text: this.url, placeholder: this.copy('url') }).layoutWeight(1)
            .enabled(!this.busy).onChange((text: string): void => { this.url = text; })
          UiActionButton({ label: this.copy('add'), actionEnabled: !this.busy && !!this.url.trim(),
            onAction: (): void => { void this.run('add'); } })
        }
      }
      if (this.busy) { LoadingProgress().width(22).height(22) }
      if (this.errorText) { Text(this.errorText).fontColor($r('app.color.danger')) }
      else if (!this.busy && !this.rows.length) { Text(this.copy('empty')).fontColor($r('app.color.text_secondary')) }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
