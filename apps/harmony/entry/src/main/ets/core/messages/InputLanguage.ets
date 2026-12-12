import { AppConfig } from '../../AppConfig';
import { AppAppearance } from '../settings/AppAppearance';

export function applyInputLanguage(item: Record<string, Object>): void {
  item['uiLanguage'] = AppConfig.locale;
  const style = AppAppearance.instance.replyStyle();
  if (style) item['classicalStyle'] = style;
  else if (item['classicalStyle'] !== undefined) {
    const fields = item as Record<string, Object | undefined>;
    fields['classicalStyle'] = undefined;
  }
}
