import { CompanionUnreadBadge } from './HomeGroupBadge';
import { HomeOpening } from '../../pages/HomeOpening';
import { HOME_OPEN_CONTENT_OPACITY } from '../common/UiSurfaceTokens';
import { READING_SIZE_KEY, DEFAULT_READING_SIZE, readingFont } from '../../core/settings/ReadingAppearance';
import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { TeammateAvatar } from '../TeammateAvatar';
import { BotGroupDuoAvatar } from './BotGroupDuoAvatar';
import { UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT, UI_LIST_CLICK_EFFECT, UI_RADIUS_CONTAINER, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';
import { DRAWER_COMPANION_AVATAR, DRAWER_COMPANION_GAP, DRAWER_COMPANION_MIN_HEIGHT, DRAWER_COMPANION_PADDING_X,
  DRAWER_COMPANION_PADDING_Y, DRAWER_COMPANION_ROW_GAP } from '../common/UiSurfaceTokens';
import { surfaceSelectionFill } from '../common/UiSurfaceModifiers';

interface DrawerCompanionDetail {
  label: ResourceStr;
}

@Component
export struct DrawerCompanionRow {
  @Prop rowKey: string = '';
  @Require opening: HomeOpening;
  @Prop openingKey: string = '';
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop title: string = '';
  @Prop deviceLabel: string = '';
  @Prop preview: ResourceStr = '';
  @Prop pinned: boolean = false;
  @Prop selected: boolean = false;
  @Prop group?: HomeGroupRow;
  @Prop teammate?: TeammateRosterEntry;
  @Prop identities: TeammateRosterEntry[] = [];
  @Prop avatarOnline: boolean = false;
  @Prop avatarDimmed: boolean = false;
  @Prop avatarStatusColor?: ResourceColor;
  @Prop avatarStatusLabel: string = '';
  @Prop expandable: boolean = false;
  @Prop expanded: boolean = false;
  @BuilderParam badge: () => void = this.emptyBadge;
  onOpen: () => void = (): void => {};
  onToggle: () => void = (): void => {};

  @Builder
  private emptyBadge() {}

  @Builder
  private detail($$: DrawerCompanionDetail) {
    Text($$.label || ' ').fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .accessibilityLevel($$.label ? 'auto' : 'no')
  }

  build() {
    Row({ space: DRAWER_COMPANION_GAP }) {
      if (this.group) {
        BotGroupDuoAvatar({ group: this.group, diameter: DRAWER_COMPANION_AVATAR, identities: this.identities,
          online: this.avatarOnline })
      } else if (this.teammate) {
        Stack({ alignContent: Alignment.TopEnd }) {
          TeammateAvatar({ teammate: this.teammate, online: this.avatarOnline, diameter: DRAWER_COMPANION_AVATAR })
            .opacity(this.avatarDimmed ? 0.55 : 1)
          if (this.avatarStatusColor !== undefined) {
            Circle().width(10).height(10).fill(this.avatarStatusColor)
              .stroke($r('app.color.bg_page')).strokeWidth(1.5).accessibilityText(this.avatarStatusLabel)
          }
        }
      }
      Column({ space: UI_SPACE_TIGHT }) {
        if (this.pinned) {
          Text($r('app.string.link162_pinned')).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.accent'))
        }
        Text(this.title).fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        this.detail({ label: this.deviceLabel || this.preview })
        this.detail({ label: this.deviceLabel ? this.preview : '' })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start).opacity(this.openingKey === this.rowKey ? HOME_OPEN_CONTENT_OPACITY : 1)
      if (this.teammate) {
        CompanionUnreadBadge({ unread: this.teammate.unreadCount() })
      }
      this.badge()
      if (this.expandable) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')])
        }.buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent)
        .width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).padding(0)
        .accessibilityText(this.expanded ? $r('app.string.g2_show_less') : $r('app.string.g2_show_more'))
        .accessibilityDescription(this.title)
        .onClick((): void => this.onToggle())
      } else {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor([$r('app.color.text_tertiary')])
      }
    }
    .constraintSize({ minHeight: DRAWER_COMPANION_MIN_HEIGHT })
    .padding({ left: DRAWER_COMPANION_PADDING_X, right: DRAWER_COMPANION_PADDING_X,
      top: DRAWER_COMPANION_PADDING_Y, bottom: DRAWER_COMPANION_PADDING_Y })
    .margin({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: DRAWER_COMPANION_ROW_GAP })
    .backgroundColor(this.selected ? surfaceSelectionFill(true) : Color.Transparent)
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .focusable(true)
    .onTouch((event: TouchEvent) => this.opening.touch(this.rowKey, event.type))
    .onClick(() => this.opening.open(this.getUIContext(), this.rowKey, this.onOpen))
  }
}
