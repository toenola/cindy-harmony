const AUTHOR_GROUP_MS = 5 * 60_000;

export function chatSameDay(first: number, second: number): boolean {
  return new Date(first).toDateString() === new Date(second).toDateString();
}

export function chatContinuesAuthor(previousAuthor: string, author: string, previousAt: number, at: number): boolean {
  return previousAuthor === author && at >= previousAt && at - previousAt < AUTHOR_GROUP_MS && chatSameDay(previousAt, at);
}

export function chatMentionQuery(text: string): string | undefined {
  return /(?:^|\s)@([^\s@]*)$/.exec(text)?.[1];
}

export function chatInsertMention(text: string, label: string): string {
  const query = chatMentionQuery(text);
  const prefix = query === undefined ? text + (text && !/\s$/.test(text) ? ' ' : '') : text.slice(0, -query.length - 1);
  return prefix + label + ' ';
}

export function groupReplyDrag(offset: number, threshold: number, limit: number, drawerRight: boolean = false): number {
  const distance = Math.max(0, drawerRight ? offset : -offset);
  return Math.min(limit, distance <= threshold ? distance : threshold + (distance - threshold) * 0.3);
}

export function groupImageRatio(width: number, height: number): number {
  return width > 0 && height > 0 ? width / height : 1;
}

export interface ThreadResponder { id: string; name: string }

export function latestThreadResponders(newest: ThreadResponder[]): ThreadResponder[] {
  const seen = new Set<string>();
  return newest.filter((author: ThreadResponder): boolean => {
    if (seen.has(author.id)) return false;
    seen.add(author.id);
    return true;
  }).slice(0, 3).reverse();
}
export function groupReplyDirection(x: number, y: number, start: number, drawerRight: boolean = false): boolean {
  const travel = drawerRight ? x : -x;
  return travel >= start && travel > Math.abs(y) * 1.5;
}

export function chatEntryIndex(ids: string[], target: string, unread: string, hasEarlier: boolean = false, firstMessage: string = ''): number {
  const targetIndex = target ? ids.indexOf(target) : -1;
  if (targetIndex >= 0) return targetIndex;
  const unreadIndex = unread && (hasEarlier || unread !== (firstMessage || ids[0])) ? ids.indexOf(unread) : -1;
  return unreadIndex >= 0 ? unreadIndex : Math.max(0, ids.length - 1);
}
