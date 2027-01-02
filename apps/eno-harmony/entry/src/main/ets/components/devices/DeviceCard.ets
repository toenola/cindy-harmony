import { SymbolGlyphModifier } from '@kit.ArkUI';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { ManagedDevice } from '../../core/management/Directory';
import { DeviceLink, DeviceRoute } from '../../core/management/DevicePresentation';
import { UI_FONT_ACTION, UI_FONT_HINT, UI_ICON_SIZE_COMPACT, UI_RADIUS_PILL, UI_SPACE_GROUP,
  UI_SPACE_INLINE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { UiIconButton } from '../common/UiActions';
import { uiAccessibleString } from '../common/UiAccessibility';
import { uiMenuOptions } from '../common/UiOverlay';
import { UI_RADIUS_CARD } from '../common/UiSurfaceTokens';
import { DeviceGlyph } from './DeviceGlyph';

export class DeviceFace {
  name: string = '';
  isSelf: boolean = false;
  online: boolean = false;
  iconId: string = 'desktop';
  updateReady: boolean = false;
  link: DeviceLink = new DeviceLink();
  route: string = '';
  system: string = '';
  state: string = '';
  stateWarn: boolean = false;
  version: string = '';
  spoken: string = '';
}

@Observed
export class DeviceEntry {
  row: ManagedDevice;
  face: DeviceFace;

  constructor(row: ManagedDevice, face: DeviceFace) {
    this.row = row;
    this.face = face;
  }

  show(face: DeviceFace): void {
    if (JSON.stringify(face) !== JSON.stringify(this.face)) this.face = face;
  }
}

const METER_HEIGHTS: number[] = [4, 6, 8, 11];

@Component
export struct DeviceSignal {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop bars: number = 0;
  @Prop latency: string = '';

  private barColor(index: number): Resource {
    if (index >= this.bars) return $r('app.color.border');
    if (this.bars >= 3) return $r('app.color.success');
    return this.bars === 2 ? $r('app.color.warn') : $r('app.color.danger');
  }

  build() {
    Row({ space: UI_SPACE_TIGHT }) {
      Row({ space: 1 }) {
        ForEach(METER_HEIGHTS, (extent: number, index: number) => {
          Row().width(3).height(extent).borderRadius(1).backgroundColor(this.barColor(index))
        }, (extent: number): string => String(extent))
      }.alignItems(VerticalAlign.Bottom).height(11)
      Text(this.latency).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_secondary')).maxLines(1)
    }.flexShrink(0)
  }
}

@Component
export struct DeviceMenuButton {
  @Prop removable: boolean = false;
  @Prop menuEnabled: boolean = true;
  onRename: () => void = () => {};
  onIcon: () => void = () => {};
  onRemove: () => void = () => {};
  @State private opened: boolean = false;

  @Builder
  private actions() {
    Menu() {
      MenuItemGroup() {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil')),
          content: $r('app.string.v12_interaction_rename_label') }).onClick(() => this.onRename())
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.computer')),
          content: $r('app.string.v167_dev_icon_change') }).onClick(() => this.onIcon())
      }
      if (this.removable) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')), content: $r('app.string.acct_remove') })
            .contentFontColor($r('app.color.danger')).onClick(() => this.onRemove())
        }
      }
    }
  }

  build() {
    Column() {
      UiIconButton({ glyph: $r('sys.symbol.ellipsis_circle'),
        label: uiAccessibleString(this.getUIContext(), $r('app.string.home_list_more')),
        actionEnabled: this.menuEnabled, onAction: () => { this.opened = true; } })
    }
    .bindMenu(this.opened, this.actions(), uiMenuOptions(() => { this.opened = false; }, Placement.BottomRight))
  }
}

@Component
export struct DeviceCard {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @ObjectLink entry: DeviceEntry;
  @Prop menuEnabled: boolean = true;
  onOpen: () => void = () => {};
  onRename: () => void = () => {};
  onIcon: () => void = () => {};
  onRemove: () => void = () => {};

  private routeGlyph(): Resource {
    if (this.entry.face.link.route === DeviceRoute.Direct) return $r('sys.symbol.bolt');
    if (this.entry.face.link.route === DeviceRoute.Offline) return $r('sys.symbol.xmark');
    return $r('sys.symbol.link');
  }

  private routeTint(): Resource {
    if (this.entry.face.link.route === DeviceRoute.Direct) return $r('app.color.success');
    return this.entry.face.link.route === DeviceRoute.Relay ? $r('app.color.warn') : $r('app.color.text_secondary');
  }

  @Builder
  private symbol(glyph: () => Resource, tint: () => Resource) {
    SymbolGlyph(glyph()).fontSize(UI_FONT_HINT).fontColor([tint()]).flexShrink(0)
  }

  @Builder
  private content() {
    Column({ space: UI_SPACE_INLINE }) {
      Row({ space: UI_SPACE_TIGHT }) {
        if (this.entry.face.link.encrypted) { this.symbol(() => $r('sys.symbol.checkmark_shield'), () => $r('app.color.success')) }
        if (this.entry.face.route) {
          this.symbol(() => this.routeGlyph(), () => this.routeTint())
          Text(this.entry.face.route).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor(this.routeTint()).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        } else {
          Text(this.entry.face.system).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_secondary')).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        }
        if (this.entry.face.updateReady) {
          Row().width(UI_SPACE_INLINE).height(UI_SPACE_INLINE).borderRadius(UI_RADIUS_PILL)
            .backgroundColor($r('app.color.warn')).flexShrink(0)
        }
      }
      .width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN - UI_SPACE_GROUP })
      .padding({ right: UI_TOUCH_TARGET_MIN - UI_SPACE_INLINE })

      Row({ space: UI_SPACE_INLINE }) {
        DeviceGlyph({ iconId: this.entry.face.iconId, extent: UI_ICON_SIZE_COMPACT })
        Text(this.entry.face.name).fontSize(readingFont(UI_FONT_ACTION, this.readingSize)).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        if (this.entry.face.isSelf) {
          Text($r('app.string.v167_dev_self')).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_secondary'))
            .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_PILL).maxLines(1).flexShrink(0)
            .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: 2, bottom: 2 })
        }
      }.width('100%')

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
        Row({ space: UI_SPACE_TIGHT }) {
          if (this.entry.face.online) {
            Row().width(6).height(6).borderRadius(UI_RADIUS_PILL)
              .backgroundColor(this.entry.face.stateWarn ? $r('app.color.warn') : $r('app.color.success'))
          }
          Text(this.entry.face.state).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_secondary'))
        }.margin({ right: UI_SPACE_INLINE })
        if (this.entry.face.link.latency) {
          DeviceSignal({ bars: this.entry.face.link.bars, latency: this.entry.face.link.latency })
        } else if (!this.entry.face.online && this.entry.face.version) {
          Text(this.entry.face.version).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_tertiary'))
        }
      }.width('100%').constraintSize({ minHeight: UI_SPACE_GROUP })
    }
    .width('100%').alignItems(HorizontalAlign.Start)
    .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, top: UI_SPACE_TIGHT, bottom: UI_SPACE_GROUP })
    .focusable(false).accessibilityLevel('no-hide-descendants')
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Button() { this.content() }
        .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL)
        .width('100%').padding(0)
        .backgroundColor($r('app.color.bg_card'))
        .borderRadius(UI_RADIUS_CARD)
        .opacity(this.entry.face.online ? 1 : 0.75)
        .accessibilityLevel('yes').accessibilityText(this.entry.face.spoken)
        .onClick(() => this.onOpen())
      DeviceMenuButton({ removable: !this.entry.face.isSelf, menuEnabled: this.menuEnabled,
        onRename: () => this.onRename(), onIcon: () => this.onIcon(), onRemove: () => this.onRemove() })
    }.width('100%')
  }
}
