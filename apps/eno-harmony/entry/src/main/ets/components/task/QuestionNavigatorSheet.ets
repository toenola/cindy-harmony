import { PaneSheetScrollConnection, paneSheetList } from '../common/PaneSheetScroll';
import { QuestionNavigatorDataSource, QuestionNavigatorRow } from './QuestionNavigatorDataSource';
import { SHEET_GLASS_LEVEL } from '../common/UiSurfaceTokens';
import { glassListDividerColor } from '../common/GlassListDivider';
import { SURFACE_LIST_DIVIDER_END, SURFACE_LIST_DIVIDER_START, SURFACE_LIST_DIVIDER_WIDTH } from '../common/UiSurfaceTokens';
import { GlassCard } from '../common/GlassCard';
import { glassTint, LocalControl, surfaceSelectionFill } from '../common/UiSurfaceModifiers';
import { ModelProviderGroupHeading } from '../model-picker/ModelProviderGroupHeading';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { QuestionEntry } from '../../core/messages/QuestionNavigation';
import { UiSegmented } from '../common/UiSegmented';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_ACTION_SMALL, UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT, UI_LIST_CLICK_EFFECT,
  UI_RADIUS_CONTAINER, UI_RADIUS_PILL, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN,
  uiFontSize } from '../UiKit';

const QUESTION_MARKER_WIDTH = 2;
const QUESTION_SOURCE_ICON = 14;

@Component
export struct QuestionNavigatorSheet {
  sheetScroll?: PaneSheetScrollConnection;
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop @Watch('syncRows') questions: QuestionEntry[] = [];
  @Prop currentClientId: string = '';
  @Prop mixedSources: boolean = false;
  @Prop mineOnly: boolean = false;
  @Prop @Watch('syncRows') hasOlder: boolean = false;
  @Prop hasMoreCount: boolean = false;
  @Prop loadingOlder: boolean = false;
  onJump: (clientId: string) => void = () => {};
  onLoadEarlier: () => void = () => {};
  onMineOnlyChange: (mineOnly: boolean) => void = () => {};
  private listScroller: Scroller = new Scroller();
  private positioned: boolean = false;
  private dataSource: QuestionNavigatorDataSource = new QuestionNavigatorDataSource();

  private text(name: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  aboutToAppear(): void { this.syncRows(); }

  private syncRows(): void { this.dataSource.replace(this.questions, this.hasOlder); }

  private positionAtCurrent(): void {
    if (this.positioned) return;
    const index = this.dataSource.indexOf('question:' + this.currentClientId);
    if (index < 0) return;
    this.positioned = true;
    this.listScroller.scrollToIndex(index, false, ScrollAlign.CENTER);
  }

  private sourceLabel(question: QuestionEntry): string {
    if (question.sourceName.length > 0) return question.sourceName;
    switch (question.sourceKind) {
      case 'orca': return this.text('v143_ui_question_source_orca');
      case 'plugin': return this.text('v132_source_plugin');
      case 'automation': return this.text('v143_ui_question_source_automation');
      case 'session': return this.text('v132_session_origin');
      case 'im': return this.text('v143_ui_question_source_im');
      default: return '';
    }
  }

  private sourceSymbol(kind: string): Resource {
    switch (kind) {
      case 'orca': return $r('sys.symbol.person_2');
      case 'plugin': return $r('sys.symbol.puzzle');
      case 'automation': return $r('sys.symbol.clock');
      case 'session': return $r('sys.symbol.paperplane');
      default: return $r('sys.symbol.message');
    }
  }

  private previewText(question: QuestionEntry): string {
    return question.preview.length > 0 ? question.preview
      : this.text('v143_ui_question_attachments', question.attachmentCount);
  }

  private rowAccessibility(question: QuestionEntry): string {
    const source = question.isOwn ? '' : this.sourceLabel(question);
    return source.length > 0 ? `${source} · ${this.previewText(question)}` : this.previewText(question);
  }

  @Builder
  header() {
    Column({ space: UI_SPACE_INLINE }) {
      if (this.mixedSources) {
        UiSegmented({
          labels: [this.text('v143_ui_question_all'), this.text('v143_ui_question_mine')],
          selectedIndex: this.mineOnly ? 1 : 0,
          onSelectionChange: (index: number): void => {
            this.positioned = false;
            this.onMineOnlyChange(index === 1);
          },
        }).width('100%')
      }
      Text(this.text(this.hasMoreCount ? 'v166_question_count_more' : 'v143_ui_question_count', this.questions.length))
        .fontSize(UI_FONT_CAPTION)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_INLINE })
  }

  @Builder
  earlierRow() {
    Row() {
      if (this.loadingOlder) {
        LoadingProgress().width(16).height(16).color($r('app.color.text_secondary'))
      }
      Text(this.text(this.loadingOlder ? 'v143_ui_question_loading' : 'v143_ui_question_load_earlier'))
        .fontSize(UI_FONT_ACTION_SMALL)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
    }
    .width('100%')
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .justifyContent(FlexAlign.Center)
    .attributeModifier(new LocalControl())
    .opacity(this.loadingOlder ? 0.6 : 1)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .accessibilityGroup(true)
    .onClick(() => {
      if (!this.loadingOlder) this.onLoadEarlier();
    })
  }

  @Builder
  previewLine(question: QuestionEntry) {
    Row({ space: UI_SPACE_TIGHT }) {
      if (question.attachmentKind.length > 0) {
        SymbolGlyph(question.attachmentKind === 'image' ? $r('sys.symbol.picture') : $r('sys.symbol.doc_plaintext'))
          .fontSize(uiFontSize(16))
          .fontColor([$r('app.color.text_secondary')])
          .accessibilityLevel('no')
      }
      Text(this.previewText(question))
        .fontSize(UI_FONT_SECONDARY)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(question.isOwn ? 2 : 1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
    }
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  questionRow(question: QuestionEntry) {
    Row({ space: UI_SPACE_INLINE }) {
      Column()
        .width(QUESTION_MARKER_WIDTH)
        .alignSelf(ItemAlign.Stretch)
        .borderRadius(UI_RADIUS_PILL)
        .backgroundColor(question.clientId === this.currentClientId ? $r('app.color.text_primary') : Color.Transparent)
      if (question.isOwn) {
        Row() { this.previewLine(question) }
          .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
          .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN - 2 * UI_SPACE_TIGHT })
          .backgroundColor(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode))
          .border({ width: 1, color: $r('app.color.chat_bubble_border') })
          .borderRadius(UI_RADIUS_CONTAINER)
          .flexShrink(1)
      } else {
        Column({ space: UI_SPACE_TIGHT }) {
          if (this.sourceLabel(question).length > 0) {
            Row({ space: UI_SPACE_TIGHT }) {
              SymbolGlyph(this.sourceSymbol(question.sourceKind))
                .fontSize(QUESTION_SOURCE_ICON)
                .fontColor([$r('app.color.text_tertiary')])
                .accessibilityLevel('no')
              Text(this.sourceLabel(question))
                .fontSize(UI_FONT_CAPTION)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
            }
          }
          this.previewLine(question)
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
        .layoutWeight(1)
      }
      Blank()
      if (question.clientId === this.currentClientId) {
        Text(this.text('v143_ui_question_current'))
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.accent'))
        SymbolGlyph($r('sys.symbol.checkmark')).fontColor([$r('app.color.accent')]).accessibilityLevel('no')
      }
    }
    .width('100%')
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .backgroundColor(surfaceSelectionFill(question.clientId === this.currentClientId))
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
    .alignItems(VerticalAlign.Center)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .accessibilityGroup(true)
    .accessibilityText(this.rowAccessibility(question))
    .accessibilityDescription(question.clientId === this.currentClientId ? this.text('v143_ui_question_current') : '')
    .accessibilitySelected(question.clientId === this.currentClientId)
    .onClick(() => this.onJump(question.clientId))
  }

  build() {
    Column() {
      this.header()
      ModelProviderGroupHeading({ title: this.text('v143_ui_question_title') })
      Column() {
        GlassCard({ fillHeight: true }) {
          List({ scroller: this.listScroller }) {
            LazyForEach(this.dataSource, (row: QuestionNavigatorRow) => {
              ListItem() {
                if (row.question !== undefined) {
                  this.questionRow(row.question)
                } else {
                  this.earlierRow()
                }
              }
              .onSizeChange(() => this.sheetScroll?.measure())
            }, (row: QuestionNavigatorRow): string => row.key)
          }
          .width('100%')
          .layoutWeight(1)
          .edgeEffect(EdgeEffect.None)
          .attributeModifier(paneSheetList<ListAttribute>(this.sheetScroll, this.listScroller))
          .onScrollIndex(() => this.sheetScroll?.measure())
          .maintainVisibleContentPosition(true)
          .divider({ strokeWidth: SURFACE_LIST_DIVIDER_WIDTH, color: glassListDividerColor(),
            startMargin: SURFACE_LIST_DIVIDER_START, endMargin: SURFACE_LIST_DIVIDER_END })
          .scrollBar(BarState.Auto)
          .onAreaChange((_old: Area, next: Area) => {
            if (Number(next.height) > 0) this.positionAtCurrent();
          })
          .onScrollStart(() => { this.positioned = true; })
        }
      }.width('100%').layoutWeight(1)

    }
    .width('100%')
    .height('100%')
  }
}
