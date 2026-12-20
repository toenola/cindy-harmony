import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

export const GROUP_REACTION_EMOJIS: string[] = [
  '👍', '❤️', '😂', '🎉', '👀', '🙏', '✅', '🤔', '🔥', '👏', '🚀', '💯', '😀', '😄', '😊', '😍', '🥰', '😎',
  '🤣', '😅', '🥹', '😭', '😮', '😱', '😢', '😡', '🤯', '😴', '🤦', '🤷', '👌', '🤝', '💪', '🙌', '👋', '✨',
];
const LIMIT = 6;
interface ReactionUse { emoji: string; order: number }

export function quickGroupReactions(recent: string[]): string[] {
  return Array.from(new Set(recent.concat(GROUP_REACTION_EMOJIS))).slice(0, LIMIT);
}

export class ChatRecentReactions {
  private pref: preferences.Preferences | undefined;
  private key: string;
  private rows: ReactionUse[] = [];
  private order: number = 0;

  constructor(context: common.Context, owner: string) {
    this.key = encodeURIComponent(owner);
    try {
      this.pref = preferences.getPreferencesSync(context, { name: 'cindy_group_reactions' });
      const saved = JSON.parse(this.pref.getSync(this.key, '[]') as string) as ReactionUse[];
      this.rows = saved.slice(0, LIMIT).filter((row: ReactionUse): boolean => !!row.emoji && Number.isFinite(row.order));
      this.order = this.rows.reduce((latest: number, row: ReactionUse): number => Math.max(latest, row.order), 0);
    } catch (_) {}
  }

  choices(): string[] { return quickGroupReactions(this.rows.map((row: ReactionUse): string => row.emoji)); }

  reserve(): number { return ++this.order; }

  accept(emoji: string, order: number): string[] {
    this.rows = this.rows.concat([{ emoji, order }]).sort((a: ReactionUse, b: ReactionUse): number => b.order - a.order)
      .filter((row: ReactionUse, index: number, rows: ReactionUse[]): boolean => rows.findIndex((other: ReactionUse): boolean => other.emoji === row.emoji) === index)
      .slice(0, LIMIT);
    try {
      this.pref?.putSync(this.key, JSON.stringify(this.rows));
      void this.pref?.flush().catch((): void => {});
    } catch (_) {}
    return this.choices();
  }
}
