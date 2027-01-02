import { LANGUAGES } from './AppAppearance';

export const LANGUAGE_NAMES: Resource[] = [
  $r('app.string.display_lang_system'), $r('app.string.display_lang_en'), $r('app.string.display_lang_zh_CN'),
  $r('app.string.display_lang_zh_TW'), $r('app.string.display_lang_ja'), $r('app.string.display_lang_ko'),
  $r('app.string.display_lang_es'), $r('app.string.display_lang_fr'), $r('app.string.display_lang_de'),
  $r('app.string.display_lang_pt_PT'), $r('app.string.display_lang_pt_BR'), $r('app.string.display_lang_id'),
  $r('app.string.display_lang_classical'),
];

export function classicalLanguage(language: string): boolean {
  return language.endsWith('-x-lzh');
}

export function languageIndex(language: string): number {
  return LANGUAGES.indexOf(classicalLanguage(language) ? 'classical' : language);
}
