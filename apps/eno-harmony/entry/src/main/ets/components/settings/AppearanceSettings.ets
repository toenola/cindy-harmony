import { LengthMetrics } from '@kit.ArkUI';
import { AppServices } from '../../core/AppServices';
import { AppAppearance, LANGUAGES, STYLES } from '../../core/settings/AppAppearance';
import { LANGUAGE_NAMES, classicalLanguage, languageIndex } from '../../core/settings/LanguageNames';
import { DEFAULT_READING_SIZE, DRAWER_RIGHT_KEY, FRIENDLY_STATUS_KEY, READING_SIZE_KEY, readingFont, readingStatusColor,
  StatusTone, WORKER_REPORTS_KEY } from '../../core/settings/ReadingAppearance';
import { UI_CHAT_BODY_LINE_HEIGHT, UI_FONT_CAPTION, UI_FONT_CHAT_BODY, UI_SPACE_INLINE, UI_SPACE_PAGE,
  UI_SPACE_TIGHT } from '../UiKit';
import { AppIconChoice } from '../auth/AppIconChoice';
import { UserBubblePanel } from '../auth/UserBubblePanel';
import { uiToast } from '../common/UiOverlay';
import { ImageChoice, ImageChoiceItem } from './ImageChoice';
import { SettingsCustomRow, SettingsRow, SettingsSection } from './SettingsList';
import { SettingsScaffold } from './SettingsScaffold';
import { SettingsSliderRow } from './SettingsSliderRow';
import { WallpaperSettings } from './WallpaperSettings';

type AppearancePage = 'main' | 'language' | 'script' | 'style';

const THEME_IDS: string[] = ['system', 'light', 'dark'];
const THEME_PICTURE_RATIO = 168 / 118;
const THEME_CHOICES: ImageChoiceItem[] = [
  { id: 'system', label: $r('app.string.display_system'), picture: $r('app.media.appearance_preview_system') },
  { id: 'light', label: $r('app.string.display_light'), picture: $r('app.media.appearance_preview_light') },
  { id: 'dark', label: $r('app.string.display_dark'), picture: $r('app.media.appearance_preview_dark') },
];
const SCRIPT_TAGS: string[] = ['zh-Hans-x-lzh', 'zh-Hant-x-lzh'];
const SCRIPT_NAMES: Resource[] = [$r('app.string.display_hans'), $r('app.string.display_hant')];
const STYLE_NAMES: Resource[] = [
  $r('app.string.display_style_prose'), $r('app.string.display_style_tang_poetry'), $r('app.string.display_style_song_ci'),
  $r('app.string.display_style_yuan_qu'), $r('app.string.display_style_chu_ci'), $r('app.string.display_style_parallel_prose'),
  $r('app.string.display_style_pre_qin'), $r('app.string.display_style_historian'),
  $r('app.string.display_style_ming_qing_essay'), $r('app.string.display_style_plain'),
];
const READING_SIZE_LABELS: string[] = ['88%', '94%', '100%', '112%', '125%'];

@Component
export struct AppearanceSettings {
  @Prop backHidden: boolean = false;
  onClose: () => void = () => {};
  registerBack: (handler: () => boolean) => void = (_handler: () => boolean): void => {};
  showBubbleEditor: () => void = () => {};
  @StorageProp('cindyLanguage') private effectiveLanguage: string = '';
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp(WORKER_REPORTS_KEY) private oneLineReports: boolean = false;
  @StorageProp(FRIENDLY_STATUS_KEY) private friendlyStatus: boolean = false;
  @StorageProp(DRAWER_RIGHT_KEY) private drawerRight: boolean = false;
  @State private previewSize: number = DEFAULT_READING_SIZE;
  @State private page: AppearancePage = 'main';
  @State private themeIndex: number = AppAppearance.instance.theme;
  @State private language: string = AppAppearance.instance.language;
  @State private styleId: string = AppAppearance.instance.style;
  @State private saving: boolean = false;

  aboutToAppear(): void {
    this.previewSize = this.readingSize;
    this.registerBack((): boolean => this.closeSubpage());
  }

  private closeSubpage(): boolean {
    if (this.page === 'main') return false;
    this.page = 'main';
    return true;
  }

  private async choose(key: string, value: string | number): Promise<void> {
    try { await AppAppearance.instance.change(key, value); }
    catch (_) { uiToast(this.getUIContext(), $r('app.string.display_failed')); }
    this.themeIndex = AppAppearance.instance.theme;
    this.language = AppAppearance.instance.language;
    this.styleId = AppAppearance.instance.style;
  }

  private pickLanguage(index: number): void {
    if (index === languageIndex(this.language)) return;
    if (LANGUAGES[index] !== 'classical') void this.choose('language', LANGUAGES[index]);
    else void this.choose('language', this.effectiveLanguage === 'zh-TW' ? 'zh-Hant-x-lzh' : 'zh-Hans-x-lzh');
  }

  private subpageHeading(): Resource {
    if (this.page === 'script') return $r('app.string.display_script');
    return this.page === 'style' ? $r('app.string.display_style') : $r('app.string.display_language');
  }

  private subpageOptions(): Resource[] {
    if (this.page === 'script') return SCRIPT_NAMES;
    return this.page === 'style' ? STYLE_NAMES : LANGUAGE_NAMES;
  }

  private subpageIndex(): number {
    if (this.page === 'script') return SCRIPT_TAGS.indexOf(this.language);
    return this.page === 'style' ? STYLES.indexOf(this.styleId) : languageIndex(this.language);
  }

  private pickOption(index: number): void {
    if (this.page === 'language') {
      this.pickLanguage(index);
    } else if (index !== this.subpageIndex()) {
      if (this.page === 'script') void this.choose('language', SCRIPT_TAGS[index]);
      else void this.choose('classical', STYLES[index]);
    }
  }

  private async save(write: () => Promise<void>): Promise<boolean> {
    if (this.saving) return false;
    this.saving = true;
    try {
      await write();
      return true;
    } catch (_) {
      uiToast(this.getUIContext(), $r('app.string.reading_appearance_save_failed'));
      return false;
    } finally {
      this.saving = false;
    }
  }

  private saveReadingSize(index: number): Promise<boolean> {
    return this.save((): Promise<void> => AppServices.instance.readingAppearance.setReadingSize(index));
  }

  private saveOneLineReports(enabled: boolean): void {
    if (enabled !== this.oneLineReports) void this.save((): Promise<void> =>
      AppServices.instance.readingAppearance.setOneLineReports(enabled));
  }

  private saveFriendlyStatus(friendly: boolean): void {
    if (friendly !== this.friendlyStatus) void this.save((): Promise<void> =>
      AppServices.instance.readingAppearance.setFriendlyStatus(friendly));
  }

  private saveDrawerPosition(right: boolean): void {
    if (right !== this.drawerRight) void this.save((): Promise<void> =>
      AppServices.instance.readingAppearance.setDrawerRight(right));
  }

  @Builder
  private statusSample(label: Resource, tone: StatusTone, normal: Resource) {
    Row({ space: UI_SPACE_TIGHT }) {
      Circle().width(UI_SPACE_INLINE).height(UI_SPACE_INLINE).fill(readingStatusColor(tone, this.friendlyStatus, normal))
        .accessibilityLevel('no')
      Text(label).fontSize(readingFont(UI_FONT_CAPTION, this.readingSize)).fontColor($r('app.color.text_secondary'))
    }
  }

  @Builder
  private displaySection() {
    SettingsSection({ heading: $r('app.string.appearance_group_display') }) {
      SettingsCustomRow() {
        ImageChoice({ items: THEME_CHOICES, selectedId: THEME_IDS[this.themeIndex], pictureRatio: THEME_PICTURE_RATIO,
          onPick: (id: string): void => {
            if (THEME_IDS.indexOf(id) !== this.themeIndex) void this.choose('theme', THEME_IDS.indexOf(id));
          } })
      }
      SettingsRow({ label: $r('app.string.display_language'), value: LANGUAGE_NAMES[languageIndex(this.language)], chevron: true,
        onRowClick: (): void => { this.page = 'language'; } })
      if (classicalLanguage(this.language)) {
        SettingsRow({ label: $r('app.string.display_script'), value: SCRIPT_NAMES[SCRIPT_TAGS.indexOf(this.language)],
          chevron: true, onRowClick: (): void => { this.page = 'script'; } })
        SettingsRow({ label: $r('app.string.display_style'), value: STYLE_NAMES[STYLES.indexOf(this.styleId)],
          chevron: true, onRowClick: (): void => { this.page = 'style'; } })
      }
    }
  }

  @Builder
  private readingSection() {
    SettingsSection({ heading: $r('app.string.appearance_group_reading'), footer: $r('app.string.reading_appearance_local') }) {
      SettingsCustomRow() {
        SettingsSliderRow({ label: $r('app.string.reading_appearance_size'), stepLabels: READING_SIZE_LABELS,
          savedIndex: this.readingSize, smallGlyph: $r('sys.symbol.textformat'), largeGlyph: $r('sys.symbol.textformat'),
          rowEnabled: !this.saving,
          onPreview: (index: number): void => { this.previewSize = index; },
          onCommit: (index: number): Promise<boolean> => this.saveReadingSize(index) })
      }
      SettingsCustomRow() {
        Column({ space: UI_SPACE_INLINE }) {
          Text($r('app.string.reading_appearance_preview')).fontSize(readingFont(UI_FONT_CHAT_BODY, this.previewSize))
            .lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.previewSize)).fontColor($r('app.color.text_primary')).width('100%')
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(UI_SPACE_PAGE), cross: LengthMetrics.vp(UI_SPACE_INLINE) } }) {
            this.statusSample($r('app.string.reading_appearance_online'), 'positive', $r('app.color.success'))
            this.statusSample($r('app.string.reading_appearance_connecting'), 'attention', $r('app.color.warn'))
            this.statusSample($r('app.string.reading_appearance_offline'), 'error', $r('app.color.danger'))
          }.width('100%')
        }.width('100%')
      }
      SettingsRow({ label: $r('app.string.reading_appearance_colors'), switchValue: this.friendlyStatus, rowEnabled: !this.saving,
        onSwitch: (friendly: boolean): void => this.saveFriendlyStatus(friendly) })
      SettingsRow({ label: $r('app.string.v171_workerReports'), switchValue: this.oneLineReports, rowEnabled: !this.saving,
        onSwitch: (enabled: boolean): void => this.saveOneLineReports(enabled) })
    }
  }

  @Builder
  private mainContent() {
    this.displaySection()
    WallpaperSettings()
    SettingsSection({ heading: $r('app.string.appearance_group_bubble') }) {
      UserBubblePanel({ showEditor: (): void => this.showBubbleEditor() })
    }
    AppIconChoice()
    this.readingSection()
    SettingsSection({ heading: $r('app.string.v166_drawer_position') }) {
      SettingsRow({ label: $r('app.string.v166_drawer_left'), checkedRow: !this.drawerRight, rowEnabled: !this.saving,
        onRowClick: (): void => this.saveDrawerPosition(false) })
      SettingsRow({ label: $r('app.string.v166_drawer_right'), checkedRow: this.drawerRight, rowEnabled: !this.saving,
        onRowClick: (): void => this.saveDrawerPosition(true) })
    }
  }

  @Builder
  private subpageContent() {
    SettingsSection() {
      ForEach(this.subpageOptions(), (option: Resource, index: number) => {
        SettingsRow({ label: option, checkedRow: this.subpageIndex() === index,
          onRowClick: (): void => this.pickOption(index) })
      }, (_option: Resource, index: number): string => this.page + index)
    }
  }

  build() {
    Stack() {
      SettingsScaffold({ heading: $r('app.string.v143_ui_settings_appearance'), backHidden: this.backHidden,
        goBack: (): void => this.onClose(), content: (): void => { this.mainContent(); } })
        .visibility(this.page === 'main' ? Visibility.Visible : Visibility.Hidden)
        .accessibilityLevel(this.page === 'main' ? 'auto' : 'no-hide-descendants')
      if (this.page !== 'main') {
        SettingsScaffold({ heading: this.subpageHeading(), goBack: (): void => { this.closeSubpage(); },
          content: (): void => { this.subpageContent(); } })
      }
    }.width('100%').height('100%')
  }
}
