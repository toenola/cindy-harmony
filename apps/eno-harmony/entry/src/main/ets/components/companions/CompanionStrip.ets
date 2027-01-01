import { HomeOpening } from '../../pages/HomeOpening';
import { HOME_OPEN_CONTENT_OPACITY } from '../common/UiSurfaceTokens';
import { READING_SIZE_KEY, DEFAULT_READING_SIZE, readingFont } from '../../core/settings/ReadingAppearance';
import { surfaceSelectionFill } from '../common/UiSurfaceModifiers';
import { conversationPins, PIN_REVISION } from '../../core/chat/ConversationPins';
import { uiToast } from '../common/UiOverlay';
import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { BotGroupDuoAvatar } from './BotGroupDuoAvatar';
import { HomeGroupBadge, CompanionUnreadBadge } from './HomeGroupBadge';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { TeammateAvatar } from '../TeammateAvatar';
import { UI_FONT_CAPTION, UI_RADIUS_CONTROL, UI_LIST_CLICK_EFFECT } from '../UiKit';

let modeWrites: Promise<void> = Promise.resolve();

function ownerPreferenceKey(owner: string): string {
  const sha = cryptoFramework.createMd('SHA256');
  sha.updateSync({ data: util.TextEncoder.create('utf-8').encodeInto(owner) });
  return new util.Base64Helper().encodeToStringSync(sha.digestSync().data);
}

export async function readCompanionCompact(context: common.Context, owner: string): Promise<boolean> {
  await modeWrites;
  const store = await preferences.getPreferences(context, { name: 'cindy_home_companion_view' });
  return await store.get(ownerPreferenceKey(owner), false) === true;
}

export function writeCompanionCompact(context: common.Context, owner: string, value: boolean): void {
  modeWrites = modeWrites.then(async (): Promise<void> => {
    const store = await preferences.getPreferences(context, { name: 'cindy_home_companion_view' });
    await store.put(ownerPreferenceKey(owner), value);
    await store.flush();
  }).catch((): void => {});
}

const COMPANION_AVATAR_SIZE = 50;
const COMPANION_NAME_SINGLE_LINE_CHARS = 5;
const COMPANION_NAME_LAYOUT_SLACK_VP = 2;

interface CompanionCellBinding {
  row: TeammateRosterEntry;
}

interface CompanionGroupBinding { row: HomeGroupRow }

@Component
export struct CompanionStrip {
  @Require opening: HomeOpening;
  @Prop openingKey: string = '';
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp(PIN_REVISION) private groupPinRevision: number = 0;
  @Prop keys: string[] = [];
  @Prop selectedGroupKey: string = '';
  @Prop groupOnlineDevices: string[] = [];
  @Prop groups: Map<string, HomeGroupRow> = new Map();
  @Prop identities: TeammateRosterEntry[] = [];
  openGroup: (group: HomeGroupRow) => void = (_group: HomeGroupRow): void => {};
  @Prop byKey: Map<string, TeammateRosterEntry> = new Map();
  private buildEvaluations: number = 0;
  private buildInputMs: number = 0;

  private renderKeys(): string[] {
    const started = Date.now();
    const keys = this.keys;
    this.buildInputMs += Date.now() - started;
    if (++this.buildEvaluations % 32 === 1) {
      hilog.debug(0, 'CindyCompanionPerf', 'strip_build_evaluations count=%{public}d input_ms=%{public}d rows=%{public}d',
        this.buildEvaluations, this.buildInputMs, keys.length);
    }
    return keys;
  }
  @Prop offlineDeviceIds: string[] = [];
  @Prop onlineDeviceIds: string[] = [];

  private online(row: TeammateRosterEntry): boolean { return this.onlineDeviceIds.includes(row.deviceId); }
  @Prop completedKeys: string[] = [];
  @Prop pinnedKeys: string[] = [];
  togglePin: (row: TeammateRosterEntry) => void = (_row: TeammateRosterEntry): void => {};

  @Builder
  pinMenu(row: TeammateRosterEntry, key: string) {
    Menu() {
      MenuItem({ content: this.pinnedKeys.includes(key) ? $r('app.string.link162_unpin') : $r('app.string.link162_pin') })
        .enabled(!row.hostPin || this.online(row)).onClick(() => this.togglePin(row))
    }
  }

  @Prop alerts: string[] = [];
  statusLabel: (row: TeammateRosterEntry) => string = (_row: TeammateRosterEntry): string => '';
  open: (row: TeammateRosterEntry) => void = (_row: TeammateRosterEntry): void => {};

  private tileWidthVp(): number {
    const context = this.getUIContext();
    const fontVp = context.px2vp(context.fp2px(parseFloat(readingFont(UI_FONT_CAPTION, this.readingSize))));
    // Each full-width Han glyph uses one em. Keep a little room for pixel rounding.
    return Math.max(COMPANION_AVATAR_SIZE,
      Math.ceil(COMPANION_NAME_SINGLE_LINE_CHARS * fontVp) + COMPANION_NAME_LAYOUT_SLACK_VP);
  }

  private nameMaxLines(name: string): number {
    let characters = 0;
    for (const character of name) {
      if (character.length > 0 && ++characters > COMPANION_NAME_SINGLE_LINE_CHARS) return 2;
    }
    return 1;
  }

  @Builder
  nameLabel(name: string, pinned: boolean, lines: number) {
    Text(name).fontSize(readingFont(UI_FONT_CAPTION, this.readingSize)).fontColor(pinned ? $r('app.color.accent') : $r('app.color.text_primary'))
      .maxLines(lines).wordBreak(WordBreak.BREAK_ALL).textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%').textAlign(TextAlign.Center)
  }

  @Builder
  cell($$: CompanionCellBinding, key: string) {
    Column({ space: 5 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          TeammateAvatar({ teammate: $$.row, online: this.online($$.row), diameter: COMPANION_AVATAR_SIZE })
          .opacity(this.offlineDeviceIds.includes($$.row.deviceId) ? 0.55 : 1)
          CompanionUnreadBadge({ frosted: true, unread: $$.row.unreadCount() })
        }
        if (this.alerts.includes(key) || this.completedKeys.includes(key)) {
          Circle().width(10).height(10).fill(this.alerts.includes(key) ? $r('app.color.project_icon_yellow') : $r('app.color.success'))
            .stroke($r('app.color.bg_page')).strokeWidth(1.5)
        }
      }.width(COMPANION_AVATAR_SIZE).height(COMPANION_AVATAR_SIZE)
      this.nameLabel($$.row.name, this.pinnedKeys.includes(key), this.nameMaxLines($$.row.name))
    }
    .width(this.tileWidthVp()).flexShrink(0).padding({ top: 4, bottom: 4 })
    .borderRadius(UI_RADIUS_CONTROL).clickEffect(UI_LIST_CLICK_EFFECT)
    .focusable(true)
    .accessibilityText($$.row.name + this.statusLabel($$.row))
    .bindContextMenu(this.pinMenu($$.row, key), ResponseType.LongPress)
    .opacity(this.openingKey === key ? HOME_OPEN_CONTENT_OPACITY : 1)
    .onTouch((event: TouchEvent) => this.opening.touch(key, event.type))
    .onClick(() => this.opening.open(this.getUIContext(), key, (): void => this.open($$.row)))
  }

  @Builder
  groupPinMenu(group: HomeGroupRow) {
    Menu() {
      MenuItem({ content: this.groupPinRevision >= 0 && conversationPins.time(group.id, group.deviceId)
        ? $r('app.string.link162_unpin') : $r('app.string.link162_pin') }).onClick(() => {
        void conversationPins.toggle(group.id, group.deviceId).catch((): void => {
          uiToast(this.getUIContext(), $r('app.string.link162_pinFailed'));
        });
      })
    }
  }

  @Builder
  groupCell($$: CompanionGroupBinding) {
    Column({ space: 5 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        BotGroupDuoAvatar({ group: $$.row, diameter: COMPANION_AVATAR_SIZE, identities: this.identities,
          online: !$$.row.deviceId || this.groupOnlineDevices.includes($$.row.deviceId) })
        HomeGroupBadge({ frosted: true, group: $$.row })
      }.width(COMPANION_AVATAR_SIZE).height(COMPANION_AVATAR_SIZE)
      this.nameLabel($$.row.title, this.groupPinRevision >= 0 && conversationPins.time($$.row.id, $$.row.deviceId) > 0, 1)
    }.width(this.tileWidthVp()).flexShrink(0).padding({ top: 4, bottom: 4 })
      .borderRadius(UI_RADIUS_CONTROL).clickEffect(UI_LIST_CLICK_EFFECT).focusable(true)
      .backgroundColor(surfaceSelectionFill(this.selectedGroupKey === $$.row.key()))
      .accessibilitySelected(this.selectedGroupKey === $$.row.key())
      .bindContextMenu(this.groupPinMenu($$.row), ResponseType.LongPress)
      .opacity(this.openingKey === $$.row.key() ? HOME_OPEN_CONTENT_OPACITY : 1)
    .onTouch((event: TouchEvent) => this.opening.touch($$.row.key(), event.type))
    .onClick(() => this.opening.open(this.getUIContext(), $$.row.key(), (): void => this.openGroup($$.row)))
  }

  build() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.renderKeys(), (key: string) => {
          if (this.byKey.has(key)) this.cell({ row: this.byKey.get(key) as TeammateRosterEntry }, key)
          else if (this.groups.has(key)) this.groupCell({ row: this.groups.get(key) as HomeGroupRow })
        }, (key: string): string => key)
      }.justifyContent(FlexAlign.Start).alignItems(VerticalAlign.Top).padding({ left: 16, right: 16 })
    }.width('100%').align(Alignment.Start).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
  }
}
