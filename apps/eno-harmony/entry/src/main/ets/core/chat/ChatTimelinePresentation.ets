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
