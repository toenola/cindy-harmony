import { resolveSystemLocale, isClassicalReplyStyle, parseUserBubblePreference } from './display';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { i18n } from '@kit.LocalizationKit';
import { AppConfig } from '../../AppConfig';

export const LANGUAGES: string[] = ['system', 'en', 'zh-CN', 'zh-TW', 'ja', 'ko', 'es', 'fr', 'de', 'pt-PT', 'pt-BR', 'id', 'classical'];
export const STYLES: string[] = ['prose', 'tang-poetry', 'song-ci', 'yuan-qu', 'chu-ci', 'parallel-prose', 'pre-qin',
  'historian', 'ming-qing-essay', 'plain'];

export function effectiveLanguage(tag: string): string {
  return resolveSystemLocale(tag);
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
    if (!isClassicalReplyStyle(this.style)) this.style = 'prose';
    AppStorage.setOrCreate('cindyUserBubble', parseUserBubblePreference(this.store.getSync('userBubble', 'default') as string));
    this.applyTheme();
    this.syncSystemLanguage();
  }

  syncSystemLanguage(): void {
    AppConfig.locale = this.language === 'system' ? effectiveLanguage(i18n.System.getSystemLanguage()) : this.language;
    AppStorage.setOrCreate('cindyLanguage', AppConfig.locale);
    AppStorage.setOrCreate('cindyClassicalStyle', this.replyStyle());
  }

  replyStyle(): string {
    return AppConfig.locale.endsWith('-x-lzh') ? this.style : '';
  }

  private applyTheme(): void {
    const mode = this.theme === 1 ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT :
      this.theme === 2 ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    this.app?.setColorMode(mode);
  }

  async bubble(preference: string): Promise<void> {
    const parsed = parseUserBubblePreference(preference);
    AppStorage.setOrCreate('cindyUserBubble', parsed);
    if (parsed === 'default') this.store?.deleteSync('userBubble');
    else this.store?.putSync('userBubble', parsed);
    await this.store?.flush();
  }

  async change(key: string, value: number | string): Promise<void> {
    if (key === 'theme') {
      this.theme = value as number;
      this.applyTheme();
    } else if (key === 'language') {
      const language = value as string;
      const tag = language === 'system' ? 'default' : language === 'zh-Hans-x-lzh' ? 'lzh-Hans' :
        language === 'zh-Hant-x-lzh' ? 'lzh-Hant' : language;
      i18n.System.setAppPreferredLanguage(tag);
      this.app?.setLanguage(language === 'system' ? i18n.System.getSystemLanguage() : tag);
      this.language = language;
      this.syncSystemLanguage();
    } else {
      this.style = value as string;
      this.syncSystemLanguage();
    }
    if (key === 'language' && value === 'system') this.store?.deleteSync(key);
    else this.store?.putSync(key, value);
    await this.store?.flush();
  }
}
