import { i18n } from '@kit.LocalizationKit';
import { common } from '@kit.AbilityKit';

/**
 * v1.2.0 新增界面文案的统一资源读取入口。
 *
 * 静态组件直接使用 $r('app.string.v12_*')，需要拼接运行时参数的状态
 * 通过这里读取，确保格式化仍然走当前系统的 locale 资源，而不是回到硬编码。
 */
export function harmonyV12String(
  context: common.Context | undefined,
  name: string,
  ...args: Array<string | number>
): string {
  if (context === undefined) return '';
  try {
    return context.resourceManager.getStringByNameSync(name, ...args);
  } catch (_error) {
    return '';
  }
}

export function localDateLabel(timestamp: number, withTime: boolean = false,
  locale: string = i18n.System.getSystemLocale()): string {
  if (!(timestamp > 0)) return '';
  const date = new Date(timestamp);
  try {
    const sameYear = date.getFullYear() === new Date().getFullYear();
    const format = sameYear
      ? new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' })
      : new Intl.DateTimeFormat(locale, { year: 'numeric', month: 'short', day: 'numeric' });
    const day = format.format(date);
    if (!withTime) return day;
    const clock = new Intl.DateTimeFormat(locale, { hour: '2-digit', minute: '2-digit', hour12: false });
    return day + ' ' + clock.format(date);
  } catch (_error) {
    return date.toLocaleDateString();
  }
}
