import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

export const WORKER_REPORTS_KEY = 'cindyOneLineWorkerReports';
export const READING_SIZE_KEY = 'cindyReadingSize';
export const FRIENDLY_STATUS_KEY = 'cindyFriendlyStatus';
export const DRAWER_RIGHT_KEY = 'cindyDrawerRight';
export const DRAWER_WIDTH_KEY = 'cindyDrawerWidth';
export const QUESTION_FILTER_MINE_KEY = 'cindyQuestionFilterMine';
export const DEFAULT_READING_SIZE = 2;
const READING_MULTIPLIERS: number[] = [0.88, 0.94, 1, 1.12, 1.25];

export function readingMultiplier(index: number): number {
  return READING_MULTIPLIERS[index] ?? 1;
}

/** Scale app reading roles while leaving ArkUI to apply the system font preference. */
export function readingFont(base: string, index: number): string {
  return Math.round(parseFloat(base) * readingMultiplier(index) * 100) / 100 + 'fp';
}

export type StatusTone = 'positive' | 'attention' | 'error' | 'awaiting';

/** Opt in at the indicator, not at the danger/accent theme token. */
export function readingStatusColor(tone: StatusTone, friendly: boolean, normal: Resource): Resource {
  if (!friendly) return normal;
  switch (tone) {
    case 'positive': return $r('app.color.status_friendly_positive');
    case 'attention': return $r('app.color.status_friendly_attention');
    case 'error': return $r('app.color.status_friendly_error');
    case 'awaiting': return $r('app.color.status_friendly_awaiting');
  }
}

/** Device-wide appearance, independent of account, network and connection state. */
export class ReadingAppearance {
  private store: preferences.Preferences | undefined;

  async init(context: common.Context): Promise<void> {
    try {
      const store = await preferences.getPreferences(context, { name: 'cindy_reading_appearance' });
      this.store = store;
      AppStorage.setOrCreate<boolean>(WORKER_REPORTS_KEY, await store.get(WORKER_REPORTS_KEY, false) === true);
      const index = await store.get(READING_SIZE_KEY, DEFAULT_READING_SIZE);
      const friendly = await store.get(FRIENDLY_STATUS_KEY, false);
      const questionMine = await store.get(QUESTION_FILTER_MINE_KEY, false);
      const drawerRight = await store.get(DRAWER_RIGHT_KEY, false);
      const drawerWidth = await store.get(DRAWER_WIDTH_KEY, 0);
      AppStorage.setOrCreate<boolean>(DRAWER_RIGHT_KEY, drawerRight === true);
      AppStorage.setOrCreate<number>(DRAWER_WIDTH_KEY, typeof drawerWidth === 'number'
        && Number.isFinite(drawerWidth) && drawerWidth > 0 ? drawerWidth : 0);
      AppStorage.setOrCreate<number>(READING_SIZE_KEY, typeof index === 'number'
        && Number.isInteger(index) && index >= 0 && index < READING_MULTIPLIERS.length ? index : DEFAULT_READING_SIZE);
      AppStorage.setOrCreate<boolean>(FRIENDLY_STATUS_KEY, friendly === true);
      AppStorage.setOrCreate<boolean>(QUESTION_FILTER_MINE_KEY, questionMine === true);
    } catch (_) {
      // An unavailable optional appearance store must not block app startup.
    }
  }

  async setReadingSize(index: number): Promise<void> {
    await this.save(READING_SIZE_KEY, index, DEFAULT_READING_SIZE);
    AppStorage.setOrCreate<number>(READING_SIZE_KEY, index);
  }

  async setOneLineReports(enabled: boolean): Promise<void> {
    await this.save(WORKER_REPORTS_KEY, enabled, false);
    AppStorage.setOrCreate<boolean>(WORKER_REPORTS_KEY, enabled);
  }

  async setFriendlyStatus(friendly: boolean): Promise<void> {
    await this.save(FRIENDLY_STATUS_KEY, friendly, false);
    AppStorage.setOrCreate<boolean>(FRIENDLY_STATUS_KEY, friendly);
  }

  async setDrawerRight(right: boolean): Promise<void> {
    await this.save(DRAWER_RIGHT_KEY, right, false);
    AppStorage.setOrCreate<boolean>(DRAWER_RIGHT_KEY, right);
  }

  async setDrawerWidth(width: number): Promise<void> {
    AppStorage.setOrCreate<number>(DRAWER_WIDTH_KEY, width);
    await this.save(DRAWER_WIDTH_KEY, width, 0);
  }

  async setQuestionFilterMine(mine: boolean): Promise<void> {
    AppStorage.setOrCreate<boolean>(QUESTION_FILTER_MINE_KEY, mine);
    await this.save(QUESTION_FILTER_MINE_KEY, mine, false);
  }

  private async save(key: string, value: number | boolean, defaultValue: number | boolean): Promise<void> {
    const store = this.store;
    if (store === undefined) throw new Error('Appearance preferences unavailable');
    const previous = await store.get(key, defaultValue);
    if (value === defaultValue) await store.delete(key);
    else await store.put(key, value);
    try {
      await store.flush();
    } catch (error) {
      if (previous === defaultValue) await store.delete(key);
      else await store.put(key, previous);
      throw error instanceof Error ? error : new Error('Appearance preference was not saved');
    }
  }
}
