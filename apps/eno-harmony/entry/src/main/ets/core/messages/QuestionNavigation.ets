import { RenderItem, RenderMessageItem } from './MessageRender';
import { forwardedRequestPreviewText, sanitizeSourceName } from './MessageSourcePresentation';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { RemoteImageRef, RemoteSerializedAttachment } from '../attachments/AttachmentModels';

export const QUESTION_PREVIEW_MAX_CHARS = 160;
const QUEUED_REPLY = /^question-reply:(?!answered:|followup:)(.+)$/;
function replyRequest(clientId: string, requests: Set<string>): string {
  const id = QUEUED_REPLY.exec(clientId)?.[1] ?? '';
  if (requests.has(id)) return id;
  const suffix = id.lastIndexOf(':');
  return suffix > 0 ? id.slice(0, suffix) : id;
}
const QUOTE_MARKER_LINE = '> <!-- cindy-composer-quote -->';
const HOOK_SCHEDULE_ID_PREFIX = 'hook:';

export class QuestionEntry {
  clientId: string = '';
  rowKey: string = '';
  preview: string = '';
  isOwn: boolean = true;
  sourceKind: string = '';
  sourceName: string = '';
  attachmentKind: string = '';
  attachmentCount: number = 0;
}

export function questionPreviewLine(visibleText: string, isOwn: boolean): string {
  const lines = visibleText.split('\n').filter((line: string): boolean => line.trimStart() !== QUOTE_MARKER_LINE);
  const ownLines = lines.filter((line: string): boolean => line.trim().length > 0 && !line.trimStart().startsWith('>'));
  const own = isOwn ? ownLines.join(' ') : (ownLines.length > 0 ? ownLines[0] : '');
  const anyLine = lines.find((line: string): boolean => line.trim().length > 0) ?? '';
  const preview = (own.length > 0 ? own : anyLine).replace(/^\s*>\s?/, '').trim();
  return isOwn ? preview.replace(/\s+/g, ' ').slice(0, QUESTION_PREVIEW_MAX_CHARS) : preview;
}

function hookRecord(meta: Record<string, Object>): Record<string, Object> {
  const im = readObj(meta, 'imSource');
  return Object.keys(im).length > 0 ? im : readObj(meta, 'hookSource');
}

function questionSourceKind(item: RenderMessageItem, meta: Record<string, Object>, originKind: string,
  hasHook: boolean): string {
  if (item.orcaCard !== null) return 'orca';
  if (readStr(readObj(meta, 'sourcePlugin'), 'pluginId').trim().length > 0) return 'plugin';
  if (originKind === 'scheduler' || originKind === 'orca') return 'automation';
  if (originKind === 'session') return 'session';
  if (hasHook) return 'im';
  if (readStr(readObj(meta, 'sharedTaskAuthor'), 'displayName').length > 0) return 'shared';
  return '';
}

function questionSourceName(kind: string, meta: Record<string, Object>, hook: Record<string, Object>): string {
  if (kind === 'plugin') return sanitizeSourceName(readStr(readObj(meta, 'sourcePlugin'), 'name'));
  if (kind === 'session') return sanitizeSourceName(readStr(readObj(meta, 'origin'), 'senderSessionTitle'));
  if (kind === 'shared') return sanitizeSourceName(readStr(readObj(meta, 'sharedTaskAuthor'), 'displayName').slice(0, 128));
  if (kind === 'im') {
    const sender = readObj(readObj(hook, 'origin'), 'sender');
    const name = sanitizeSourceName(readStr(sender, 'name'));
    return name.length > 0 ? name : sanitizeSourceName(readStr(sender, 'id'));
  }
  return '';
}

function questionIsOwn(item: RenderMessageItem, meta: Record<string, Object>, hook: Record<string, Object>,
  hasHook: boolean): boolean {
  if (item.orcaCard !== null) return false;
  if (readStr(readObj(meta, 'sourcePlugin'), 'pluginId').trim().length > 0) return false;
  if (readStr(readObj(meta, 'sharedTaskAuthor'), 'displayName').length > 0) return false;
  const origin = readObj(meta, 'origin');
  const originKind = readStr(origin, 'kind');
  const automation = originKind === 'scheduler' || originKind === 'session' || originKind === 'orca';
  if (automation && !(hasHook && originKind === 'scheduler'
    && readStr(origin, 'scheduleId').startsWith(HOOK_SCHEDULE_ID_PREFIX))) return false;
  const senderValue = readObj(hook, 'origin')['sender'];
  if (senderValue === undefined || senderValue === null || typeof senderValue !== 'object') return true;
  return (senderValue as Record<string, Object>)['isOwner'] === true;
}

function questionVisibleText(item: RenderMessageItem, hook: Record<string, Object>, originKind: string,
  hasHook: boolean): string {
  if (originKind === 'session' && !hasHook && item.orcaCard === null) {
    return forwardedRequestPreviewText(item.originalBody ?? item.body);
  }
  const userText = readStr(hook, 'userText');
  return hasHook && userText.length > 0 ? userText : item.body;
}

function attachmentNames(item: RenderMessageItem): string[] {
  const names: string[] = [];
  item.images.forEach((image: RemoteImageRef): void => {
    const name = image.originalName.length > 0 ? image.originalName : image.name;
    if (name.length > 0) names.push(name);
  });
  item.files.forEach((file: RemoteSerializedAttachment): void => {
    if (file.name.length > 0) names.push(file.name);
  });
  return names;
}

export function deriveQuestionEntries(items: RenderItem[]): QuestionEntry[] {
  const questions: QuestionEntry[] = [];
  const seen = new Set<string>();
  const answered = new Set<string>();
  const requests = new Set<string>();
  for (const item of items) {
    if (item.type !== 'message') continue;
    const card = (item as RenderMessageItem).askHistoryCard;
    if (card?.requestId) requests.add(card.requestId);
  }
  const replies = new Map<string, string>();
  for (const row of items) {
    if (row.type !== 'message') continue;
    const visible = row as RenderMessageItem;
    const source = visible.message;
    if (!source || visible.hidden || visible.kind !== 'user' || source.isSyntheticTrigger || source.systemCardType
      || source.agentMeta['delivery'] === 'steer') continue;
    const request = replyRequest(source.clientId, requests);
    if (request && !replies.has(request)) replies.set(request, source.clientId);
  }
  for (const raw of items) {
    if (raw.type !== 'message') continue;
    const item = raw as RenderMessageItem;
    const message = item.message;
    if (!message || item.hidden) continue;
    const card = item.askHistoryCard;
    if (card !== null && message.role === 'ask_user') {
      const content = recordOrEmpty(message.content);
      if (card.withdrawalReason || content['status'] !== 'answered' || (card.requestId && (answered.has(card.requestId) || replies.has(card.requestId)))) continue;
      const entry = new QuestionEntry();
      entry.clientId = message.clientId || message.id;
      entry.rowKey = item.key;
      entry.isOwn = card.answeredByKind !== 'shared_member';
      if (!entry.isOwn) { entry.sourceKind = 'shared'; entry.sourceName = sanitizeSourceName(card.answeredByName); }
      const parts: string[] = [];
      for (const part of card.items) if (part.status === 'answered') parts.push(...part.answerItems);
      entry.preview = questionPreviewLine(parts.join(' · '), true);
      const images = content['images'];
      if (!entry.preview && Array.isArray(images)) { entry.attachmentKind = 'image'; entry.attachmentCount = images.length; }
      if ((!entry.preview && !entry.attachmentCount) || !entry.clientId || seen.has(entry.clientId)) continue;
      if (card.requestId) answered.add(card.requestId);
      seen.add(entry.clientId);
      questions.push(entry);
      continue;
    }
    const reply = replyRequest(message.clientId, requests);
    if (reply && replies.get(reply) !== message.clientId) continue;
    if (message.role !== 'user' || item.kind !== 'user'
      || message.isSyntheticTrigger || message.systemCardType.length > 0) continue;
    const meta = message.agentMeta;
    if (readStr(meta, 'delivery') === 'steer') continue;
    const hook = hookRecord(meta);
    const hasHook = Object.keys(hook).length > 0;
    const originKind = readStr(readObj(meta, 'origin'), 'kind');
    if ((message.automationOrigin || originKind === 'scheduler') && !hasHook && item.orcaCard === null
      && !readStr(readObj(meta, 'origin'), 'scheduleId').startsWith(HOOK_SCHEDULE_ID_PREFIX)) continue;
    const entry = new QuestionEntry();
    entry.clientId = message.clientId.length > 0 ? message.clientId : message.id;
    entry.rowKey = item.key;
    entry.isOwn = questionIsOwn(item, meta, hook, hasHook);
    if (!entry.isOwn) {
      entry.sourceKind = questionSourceKind(item, meta, originKind, hasHook);
      entry.sourceName = questionSourceName(entry.sourceKind, meta, hook);
    }
    let preview = questionPreviewLine(questionVisibleText(item, hook, originKind, hasHook), entry.isOwn);
    const count = item.images.length + item.files.length;
    if (preview.length === 0 && count > 0) {
      entry.attachmentKind = item.files.length === 0 ? 'image' : 'file';
      preview = attachmentNames(item).join(' · ');
    }
    entry.preview = preview.slice(0, QUESTION_PREVIEW_MAX_CHARS);
    if (entry.preview.length === 0 && count === 0) continue;
    if (entry.preview.length === 0) entry.attachmentCount = count;
    if (entry.clientId.length === 0 || seen.has(entry.clientId)) continue;
    seen.add(entry.clientId);
    questions.push(entry);
  }
  return questions;
}

export function currentQuestionClientId(questions: QuestionEntry[], items: RenderItem[],
  anchorIndex: number, atEnd: boolean): string {
  if (questions.length === 0) return '';
  const last = questions[questions.length - 1].clientId;
  if (atEnd || anchorIndex < 0 || anchorIndex >= items.length) return last;
  const byRow = new Map<string, string>();
  questions.forEach((question: QuestionEntry): void => {
    byRow.set(question.rowKey, question.clientId);
  });
  for (let index = anchorIndex; index >= 0; index--) {
    const clientId = byRow.get(items[index].key);
    if (clientId !== undefined) return clientId;
  }
  return questions[0].clientId;
}

export function questionSourcesMixed(questions: QuestionEntry[]): boolean {
  return questions.some((question: QuestionEntry): boolean => question.isOwn)
    && questions.some((question: QuestionEntry): boolean => !question.isOwn);
}

export function filterQuestionEntries(questions: QuestionEntry[], mineOnly: boolean): QuestionEntry[] {
  if (!mineOnly || !questionSourcesMixed(questions)) return questions;
  return questions.filter((question: QuestionEntry): boolean => question.isOwn);
}
