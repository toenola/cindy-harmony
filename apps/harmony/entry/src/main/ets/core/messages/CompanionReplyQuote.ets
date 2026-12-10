import { readObj, readStr } from '../tasks/TaskModels';
import { RenderItem, RenderMessageItem } from './MessageRender';

const IM_PLATFORMS = ['slack', 'telegram', 'x', 'feishu', 'lark', 'discord', 'wechat', 'wecom', 'dingtalk', 'imessage'];

export class CompanionReplyQuote {
  clientId: string = '';
  excerpt: string = '';
  attachmentName: string = '';
  attachmentCount: number = 0;
}

function messageId(item: RenderMessageItem): string {
  return item.message?.clientId || item.message?.id || item.key;
}

function userMessage(item: RenderMessageItem): boolean {
  const message = item.message;
  if (item.kind !== 'user' || message === undefined || item.hidden || message.isSyntheticTrigger
    || message.automationOrigin || message.systemCardType.length > 0) return false;
  const meta = message.agentMeta;
  const im = readObj(meta, 'imSource');
  const hook = meta['imSource'] !== undefined && meta['imSource'] !== null && typeof meta['imSource'] === 'object'
    && !Array.isArray(meta['imSource']) ? im : readObj(meta, 'hookSource');
  const origin = readObj(meta, 'origin');
  const kind = readStr(origin, 'kind');
  return !IM_PLATFORMS.includes(readStr(hook, 'im')) && kind !== 'session'
    && !(kind === 'orca' && readStr(origin, 'senderSessionId').trim());
}

export function attachCompanionReplyQuotes(items: RenderItem[]): void {
  const messages = new Map<string, RenderMessageItem>();
  for (const item of items) {
    if (item.type !== 'message') continue;
    const row = item as RenderMessageItem;
    const id = messageId(row);
    if (!messages.has(id)) messages.set(id, row);
  }
  const answered = new Set<string>();
  for (let index = items.length - 1; index >= 0; index--) {
    if (items[index].type !== 'message') continue;
    const row = items[index] as RenderMessageItem;
    if (row.kind !== 'assistant' || row.message === undefined) continue;
    const target = readStr(row.message.agentMeta, 'replyToClientId');
    if (!target || answered.has(target)) continue;
    answered.add(target);
    const source = messages.get(target);
    if (source === undefined || !userMessage(source)) continue;
    const quote = new CompanionReplyQuote();
    quote.clientId = target;
    const text = (source.originalBody ?? source.body).replace(/\s+/g, ' ').trim();
    quote.excerpt = text.length > 280 ? `${text.slice(0, 279)}…` : text;
    const names = [
      ...source.images.map(image => image.originalName || image.name),
      ...source.files.map(file => file.name || file.originalName),
    ].filter(name => !!name);
    quote.attachmentName = names[0] ?? '';
    quote.attachmentCount = names.length;
    row.companionReplyQuote = quote;
  }
}
