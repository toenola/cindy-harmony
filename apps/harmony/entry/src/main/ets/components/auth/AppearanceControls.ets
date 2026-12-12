import { AppAppearance, LANGUAGES, STYLES } from '../../core/settings/AppAppearance';
import { uiToast } from '../common/UiOverlay';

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

  @Builder
  private choiceRow(label: string, options: string[], index: number, select: (i: number) => void) {
    Row() {
      Text(label).fontColor($r('app.color.text_primary')).layoutWeight(1)
      Select(options.map((title: string): SelectOption => ({ value: title })))
        .selected(index).value(options[index]).onSelect((i: number) => select(i))
    }.width('100%').constraintSize({ minHeight: 48 })
  }

  build() {
    Column({ space: 4 }) {
      this.choiceRow(this.label('theme'), ['system', 'light', 'dark'].map((k: string) => this.label(k)), this.themeIndex,
        (i: number) => { void this.choose('theme', i); })
      this.choiceRow(this.label('language'), LANGUAGES.map((k: string) => this.label('lang_' + k)), LANGUAGES.indexOf(this.language.endsWith('-x-lzh') ? 'classical' : this.language),
        (i: number) => {
          if (LANGUAGES[i] !== 'classical') void this.choose('language', LANGUAGES[i]);
          else if (!this.language.endsWith('-x-lzh')) void this.choose('language',
            this.effective === 'zh-TW' ? 'zh-Hant-x-lzh' : 'zh-Hans-x-lzh');
        })
      if (this.language.endsWith('-x-lzh')) {
        this.choiceRow(this.label('script'), [this.label('hans'), this.label('hant')], this.language === 'zh-Hans-x-lzh' ? 0 : 1,
          (i: number) => { void this.choose('language', i === 0 ? 'zh-Hans-x-lzh' : 'zh-Hant-x-lzh'); })
        this.choiceRow(this.label('style'), STYLES.map((k: string) => this.label('style_' + k)), STYLES.indexOf(this.styleId),
          (i: number) => { void this.choose('classical', STYLES[i]); })
      }
    }.width('100%').padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }
}
