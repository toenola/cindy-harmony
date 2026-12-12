import { AppAppearance, LANGUAGES, STYLES } from '../../core/settings/AppAppearance';
import { uiToast } from '../common/UiOverlay';

@Component
struct AppearanceChoice {
  @Prop label: string;
  @Prop options: string[];
  @Prop currentIndex: number;
  onPick: (i: number) => void = () => {};

  build() {
    Row() {
      Text(this.label).fontColor($r('app.color.text_primary')).layoutWeight(1)
      Select(this.options.map((title: string): SelectOption => ({ value: title })))
        .selected(this.currentIndex).value(this.options[this.currentIndex])
        .onSelect((i: number) => {
          if (i !== this.currentIndex) this.onPick(i);
        })
    }.width('100%').constraintSize({ minHeight: 48 })
  }
}

@Component
export struct AppearanceControls {
  @State private themeIndex: number = AppAppearance.instance.theme;
  @State private language: string = AppAppearance.instance.language;
  @State private styleId: string = AppAppearance.instance.style;
  @StorageProp('cindyLanguage') effective: string = '';

  private label(key: string): string {
    return getContext(this).resourceManager.getStringByNameSync('display_' + key.replace(/-/g, '_'));
  }

  private async choose(key: string, value: string | number): Promise<void> {
    try { await AppAppearance.instance.change(key, value); }
    catch (_) { uiToast(this.getUIContext(), this.label('failed')); }
    this.themeIndex = AppAppearance.instance.theme;
    this.language = AppAppearance.instance.language;
    this.styleId = AppAppearance.instance.style;
  }

  build() {
    Column({ space: 4 }) {
      AppearanceChoice({ label: this.label('theme'), options: ['system', 'light', 'dark'].map((k: string) => this.label(k)), currentIndex: this.themeIndex,
        onPick: (i: number) => { void this.choose('theme', i); } })
      AppearanceChoice({ label: this.label('language'), options: LANGUAGES.map((k: string) => this.label('lang_' + k)), currentIndex: LANGUAGES.indexOf(this.language.endsWith('-x-lzh') ? 'classical' : this.language),
        onPick: (i: number) => {
          if (LANGUAGES[i] !== 'classical') void this.choose('language', LANGUAGES[i]);
          else if (!this.language.endsWith('-x-lzh')) void this.choose('language',
            this.effective === 'zh-TW' ? 'zh-Hant-x-lzh' : 'zh-Hans-x-lzh');
        } })
      if (this.language.endsWith('-x-lzh')) {
        AppearanceChoice({ label: this.label('script'), options: [this.label('hans'), this.label('hant')], currentIndex: this.language === 'zh-Hans-x-lzh' ? 0 : 1,
          onPick: (i: number) => { void this.choose('language', i === 0 ? 'zh-Hans-x-lzh' : 'zh-Hant-x-lzh'); } })
        AppearanceChoice({ label: this.label('style'), options: STYLES.map((k: string) => this.label('style_' + k)), currentIndex: STYLES.indexOf(this.styleId),
          onPick: (i: number) => { void this.choose('classical', STYLES[i]); } })
      }
    }.width('100%').padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }
}
