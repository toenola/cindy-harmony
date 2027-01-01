import { DlError } from '../device-link/DlProtocol';
import { RenderItem, RenderMessageItem } from './MessageRender';
import { forwardedRequestPreviewText, sanitizeSourceName } from './MessageSourcePresentation';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { RemoteImageRef, RemoteSerializedAttachment } from '../attachments/AttachmentModels';

export const QUESTION_PREVIEW_MAX_CHARS = 160;
export const QUESTION_NEWER_AUTO_LIMIT: number = 5;
export const QUESTION_SCROLL_STILL_MS: number = 160;

export function questionReadingNearEnd(lastTop: number, lastHeight: number, viewportHeight: number): boolean {
  return viewportHeight > 0 && lastHeight > 0 && lastTop + lastHeight - viewportHeight <= viewportHeight;
}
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
  createdAtMs: number = NaN;
  answerRequestId: string = '';
  preview: string = '';
  isOwn: boolean = true;
  sourceKind: string = '';
  sourceName: string = '';
  attachmentKind: string = '';
  attachmentCount: number = 0;
}

export function questionPreviewLine(visibleText: string, isOwn: boolean): string {
  const lines = visibleText.split(/\r?\n/).filter((line: string): boolean => line.trimStart() !== QUOTE_MARKER_LINE);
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
      entry.createdAtMs = Date.parse(message.createdAt);
      entry.answerRequestId = card.requestId;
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
    entry.createdAtMs = Date.parse(message.createdAt);
    entry.answerRequestId = reply;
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
  return questions.find((question: QuestionEntry): boolean => !!question.rowKey)?.clientId ?? questions[0].clientId;
}

export function questionSourcesMixed(questions: QuestionEntry[]): boolean {
  return questions.some((question: QuestionEntry): boolean => question.isOwn)
    && questions.some((question: QuestionEntry): boolean => !question.isOwn);
}

export function filterQuestionEntries(questions: QuestionEntry[], mineOnly: boolean): QuestionEntry[] {
  if (!mineOnly || !questionSourcesMixed(questions)) return questions;
  return questions.filter((question: QuestionEntry): boolean => question.isOwn);
}

export class QuestionIndexCursor {
  createdAt: number = 0;
  rowid: number = 0;
}

export class QuestionIndexPage {
  entries: QuestionEntry[] = [];
  before: QuestionIndexCursor | null = null;
  clearedAtMs: number | null = null;
}

function indexedQuestion(raw: Object): QuestionEntry | null {
  const row = recordOrEmpty(raw);
  const sender = recordOrEmpty(row['sender']);
  if (typeof row['id'] !== 'string' || !readStr(row, 'id').trim()
    || typeof row['isOwn'] !== 'boolean' || typeof row['preview'] !== 'string'
    || row['sender'] === null || typeof row['sender'] !== 'object' || Array.isArray(row['sender'])) return null;
  const entry = new QuestionEntry();
  entry.clientId = readStr(row, 'id');
  entry.createdAtMs = Date.parse(readStr(sender, 'createdAt'));
  entry.isOwn = row['isOwn'] === true;
  entry.preview = readStr(row, 'preview');
  const end = entry.clientId.lastIndexOf(':');
  const queuedRequest = QUEUED_REPLY.test(entry.clientId) && end > 'question-reply:'.length
    && end < entry.clientId.length - 1 ? entry.clientId.slice('question-reply:'.length, end) : '';
  entry.answerRequestId = readStr(row, 'answerRequestId') || queuedRequest;
  const attachments = row['attachmentsOnly'];
  if (typeof attachments === 'number' && Number.isSafeInteger(attachments) && attachments > 0) {
    entry.attachmentCount = attachments;
    const kind = readStr(row, 'attachmentKind');
    entry.attachmentKind = kind === 'image' || kind === 'file' ? kind : row['isAnswer'] === true ? 'image' : 'file';
  }
  if (entry.isOwn) return entry;
  const origin = readObj(sender, 'automationOrigin');
  const plugin = readObj(sender, 'sourcePlugin');
  const hook = readObj(sender, 'hookSource');
  const kind = readStr(origin, 'kind');
  const shared = sanitizeSourceName(readStr(sender, 'sharedAuthorName') || readStr(row, 'responderName'));
  if (readStr(row, 'orcaSource') || origin['orca'] === true) {
    entry.sourceKind = 'orca';
    entry.sourceName = sanitizeSourceName(readStr(origin, 'orcaSenderLabel'));
  } else if (readStr(plugin, 'pluginId')) {
    entry.sourceKind = 'plugin';
    entry.sourceName = sanitizeSourceName(readStr(plugin, 'name'));
  } else if (kind === 'session') {
    entry.sourceKind = 'session';
    entry.sourceName = sanitizeSourceName(readStr(origin, 'senderSessionTitle')
      || readStr(origin, 'senderBotName') || readStr(origin, 'senderBotId'));
  } else if (readStr(hook, 'im')) {
    entry.sourceKind = 'im';
    const author = readObj(readObj(hook, 'origin'), 'sender');
    entry.sourceName = sanitizeSourceName(readStr(author, 'name') || readStr(author, 'id'));
  } else if (kind === 'scheduler') {
    entry.sourceKind = 'automation';
    entry.sourceName = sanitizeSourceName(readStr(origin, 'scheduleName'));
  } else if (shared) {
    entry.sourceKind = 'shared';
    entry.sourceName = shared;
  }
  return entry;
}

export function parseQuestionIndexPage(raw: Object | undefined, clearedAtMs: number | null,
  visibleAfter: number): QuestionIndexPage | null {
  const result = new QuestionIndexPage();
  result.clearedAtMs = clearedAtMs;
  const record = recordOrEmpty(raw);
  const rows = Array.isArray(raw) ? raw : record['entries'];
  if (!Array.isArray(rows)) return null;
  if (!Array.isArray(raw)) {
    const boundary = record['clearedAtMs'];
    if (typeof record['hasMore'] !== 'boolean'
      || (boundary !== null && (typeof boundary !== 'number' || !Number.isFinite(boundary)))) return null;
    result.clearedAtMs = typeof boundary === 'number' ? boundary : null;
    const cursor = record['nextCursor'];
    if (cursor === null) {
      if (record['hasMore'] === true) return null;
    } else {
      const next = recordOrEmpty(cursor);
      const createdAt = next['createdAt'];
      const rowid = next['rowid'];
      if (typeof createdAt !== 'number' || !Number.isFinite(createdAt)
        || typeof rowid !== 'number' || !Number.isSafeInteger(rowid) || rowid <= 0) return null;
      if (record['hasMore'] === true && !(createdAt < visibleAfter)) {
        const before = new QuestionIndexCursor();
        before.createdAt = createdAt;
        before.rowid = rowid;
        result.before = before;
      }
    }
  }
  for (const rawRow of rows as Object[]) {
    const entry = indexedQuestion(rawRow);
    if (entry === null) return null;
    if (entry.createdAtMs < visibleAfter) {
      result.before = null;
    } else {
      result.entries.push(entry);
    }
  }
  return result;
}

export async function readQuestionIndexPage(invoke: (args: Object[]) => Promise<Object | undefined>,
  sessionId: string, before: QuestionIndexCursor | null, clearedAtMs: number | null,
  visibleAfter: number, previous: QuestionIndexPage | null = null): Promise<QuestionIndexPage | null> {
  const options: Record<string, Object | null> = { 'limit': 200, 'before': before, 'clearedAtMs': clearedAtMs };
  try {
    const result = parseQuestionIndexPage(await invoke([sessionId, options]), clearedAtMs, visibleAfter);
    const next = result?.before;
    if (next && before && result?.clearedAtMs === clearedAtMs
      && (next.createdAt > before.createdAt || (next.createdAt === before.createdAt && next.rowid >= before.rowid))) return previous;
    return result ?? previous;
  } catch (error) {
    const message = error instanceof Error ? error.message.slice(0, 240) : '';
    const prefix = /^(?:\[IPC_ERROR\]\s*)?\[([A-Z_0-9]+)\]/.exec(message)?.[1] ?? message;
    const code = error instanceof DlError && error.code !== 'IPC_ERROR' ? error.code : prefix;
    return code === 'UNSUPPORTED_CAPABILITY' || code === 'DEVICE_LINK_CHANNEL_NOT_ALLOWED' || code === 'CHANNEL_NOT_ALLOWED'
      || code === 'PERMISSION_DENIED' || code === 'ACCESS_REVOKED' || code === 'PAYLOAD_TOO_LARGE'
      || (code === 'PRECONDITION_FAILED' && /\bREMOTE_NAV_INDEX_TOO_LARGE\b/.test(message)) ? null : previous;
  }
}

class OrderedQuestion {
  question: QuestionEntry = new QuestionEntry();
  time: number = Number.NEGATIVE_INFINITY;
  anchor: number = 0;
}

function orderQuestions(items: QuestionEntry[], otherTimes: Map<string, number>,
  indexed: Map<string, OrderedQuestion> | null, indexedLength: number): OrderedQuestion[] {
  let nextTime = Number.NEGATIVE_INFINITY;
  let nextAnchor = indexedLength;
  const rows: OrderedQuestion[] = new Array<OrderedQuestion>(items.length);
  for (let i = items.length - 1; i >= 0; i--) {
    const question = items[i];
    const known = indexed?.get(question.clientId);
    const time = Number.isFinite(question.createdAtMs) ? question.createdAtMs : otherTimes.get(question.clientId);
    if (known) nextAnchor = known.anchor;
    if (time !== undefined && Number.isFinite(time)) nextTime = time;
    else if (known) nextTime = known.time;
    const row = new OrderedQuestion();
    row.question = question;
    row.time = nextTime;
    row.anchor = known?.anchor ?? (indexed !== null ? nextAnchor - (items.length - i) / (items.length + 1) : i);
    rows[i] = row;
  }
  let prior = Number.NEGATIVE_INFINITY;
  for (const row of rows) {
    if (Number.isFinite(row.time)) prior = row.time;
    else row.time = prior;
  }
  return rows;
}

export function mergeQuestionIndex(indexed: QuestionEntry[] | null, loaded: QuestionEntry[]): QuestionEntry[] {
  if (indexed === null) return loaded;
  const indexedTimes = new Map<string, number>();
  const loadedTimes = new Map<string, number>();
  for (const entry of indexed) indexedTimes.set(entry.clientId, entry.createdAtMs);
  for (const entry of loaded) loadedTimes.set(entry.clientId, entry.createdAtMs);
  const byId = new Map<string, OrderedQuestion>();
  const base = orderQuestions(indexed, loadedTimes, null, indexed.length);
  for (const row of base) byId.set(row.question.clientId, row);
  for (const row of orderQuestions(loaded, indexedTimes, byId, indexed.length)) {
    if (!byId.has(row.question.clientId) || row.question.rowKey) byId.set(row.question.clientId, row);
  }
  const rows = Array.from(byId.values()).sort((a: OrderedQuestion, b: OrderedQuestion): number =>
    (a.time === b.time ? 0 : a.time < b.time ? -1 : 1) || a.anchor - b.anchor);
  const byAnswer = new Map<string, QuestionEntry>();
  for (const row of rows) {
    const question = row.question;
    if (!question.answerRequestId) continue;
    const existing = byAnswer.get(question.answerRequestId);
    const reply = QUEUED_REPLY.test(question.clientId);
    const existingReply = existing !== undefined && QUEUED_REPLY.test(existing.clientId);
    if (!existing || (reply && !existingReply) || (reply === existingReply && question.rowKey && !existing.rowKey)) {
      byAnswer.set(question.answerRequestId, question);
    }
  }
  return rows.map((row: OrderedQuestion): QuestionEntry => row.question).filter((question: QuestionEntry): boolean =>
    !question.answerRequestId || byAnswer.get(question.answerRequestId) === question);
}
