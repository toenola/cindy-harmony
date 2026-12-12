import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { i18n } from '@kit.LocalizationKit';
import { AppConfig } from '../../AppConfig';

export const LANGUAGES: string[] = ['system', 'en', 'zh-CN', 'zh-TW', 'ja', 'ko', 'es', 'fr', 'de', 'pt-PT', 'pt-BR', 'id', 'classical'];
export const STYLES: string[] = ['prose', 'tang-poetry', 'song-ci', 'yuan-qu', 'chu-ci', 'parallel-prose', 'pre-qin',
  'historian', 'ming-qing-essay', 'plain'];

export function effectiveLanguage(tag: string): string {
  const normalized = tag.trim().toLowerCase().replace(/_/g, '-');
  if (normalized === 'zh-hans-x-lzh') return 'zh-Hans-x-lzh';
  if (normalized === 'zh-hant-x-lzh') return 'zh-Hant-x-lzh';
  if (normalized.startsWith('zh')) {
    if (normalized.includes('hans')) return 'zh-CN';
    return /-(hant|tw|hk|mo)\b/.test(normalized) ? 'zh-TW' : 'zh-CN';
  }
  const base = normalized.split('-')[0];
  if (base === 'pt') return normalized.includes('-br') ? 'pt-BR' : 'pt-PT';
  return LANGUAGES.slice(1, -1).includes(base) ? base : 'en';
}

export class AppAppearance {
  static readonly instance: AppAppearance = new AppAppearance();
  theme: number = 0;
  language: string = 'system';
  style: string = 'prose';
  private store?: preferences.Preferences;
  private app?: common.ApplicationContext;

  initialize(context: common.Context): void {
    this.app = context.getApplicationContext();
    this.store = preferences.getPreferencesSync(context, { name: 'cindy_display' });
    this.theme = this.store.getSync('theme', 0) as number;
    this.language = this.store.getSync('language', 'system') as string;
    this.style = this.store.getSync('classical', 'prose') as string;
    this.applyTheme();
    this.syncSystemLanguage();
  }

  syncSystemLanguage(): void {
    AppConfig.locale = this.language === 'system' ? effectiveLanguage(i18n.System.getSystemLanguage()) : this.language;
    AppStorage.setOrCreate('cindyLanguage', AppConfig.locale);
    AppStorage.setOrCreate('cindyClassicalStyle', this.replyStyle());
  }

  replyStyle(): string {
    return this.language.endsWith('-x-lzh') ? this.style : '';
  }

  private applyTheme(): void {
    const mode = this.theme === 1 ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT :
      this.theme === 2 ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    this.app?.setColorMode(mode);
  }

  async change(key: string, value: number | string): Promise<void> {
    if (key === 'theme') {
      this.theme = value as number;
      this.applyTheme();
    } else if (key === 'language') {
      const language = value as string;
      const tag = language === 'system' ? 'default' : language === 'zh-Hans-x-lzh' ? 'zh-CN' :
        language === 'zh-Hant-x-lzh' ? 'zh-TW' : language;
      i18n.System.setAppPreferredLanguage(tag);
      this.language = language;
      this.syncSystemLanguage();
    } else {
      this.style = value as string;
      this.syncSystemLanguage();
    }
    this.store?.putSync(key, value);
    await this.store?.flush();
  }
}
