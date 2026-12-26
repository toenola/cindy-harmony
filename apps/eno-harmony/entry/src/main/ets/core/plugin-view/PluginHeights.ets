import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { McpAppMeasuredHeights, PluginMeasurement } from './view';

const HEIGHTS_STORE: string = 'cindy_plugin_heights';

export class PluginHeights {
  static readonly instance: PluginHeights = new PluginHeights();
  private account: string = '';
  private heights?: McpAppMeasuredHeights;
  private writing: Promise<void> = Promise.resolve();
  private listeners: Set<() => void> = new Set<() => void>();

  subscribe(listener: () => void): () => void {
    this.listeners.add(listener);
    return (): void => { this.listeners.delete(listener); };
  }

  open(context: common.Context, account: string): McpAppMeasuredHeights {
    if (this.heights !== undefined && this.account === account) return this.heights;
    this.heights?.dispose();
    this.account = account;
    const heights = new McpAppMeasuredHeights(undefined, (snapshot: PluginMeasurement[]): Promise<void> => {
      this.writing = this.save(context, account, JSON.stringify(snapshot)).catch((): void => {});
      return this.writing;
    });
    this.heights = heights;
    void this.restore(context, account, heights);
    return heights;
  }

  private async save(context: common.Context, account: string, value: string): Promise<void> {
    const store = await preferences.getPreferences(context, { name: HEIGHTS_STORE });
    await store.put(account, value);
    await store.flush();
  }

  private async restore(context: common.Context, account: string, heights: McpAppMeasuredHeights): Promise<void> {
    await this.writing;
    let stored: string | null = null;
    try {
      const store = await preferences.getPreferences(context, { name: HEIGHTS_STORE });
      stored = await store.get(account, '') as string;
    } catch (_) {
      stored = null;
    }
    if (this.heights !== heights) return;
    heights.restore(stored);
    this.listeners.forEach((listener: () => void): void => listener());
  }
}
