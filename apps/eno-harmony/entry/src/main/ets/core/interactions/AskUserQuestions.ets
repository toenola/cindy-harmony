/**
 * 提问卡的纯语义：推荐选项、历史分类、补答标识（对齐 packages/maker-shared/src/interaction.ts）。
 * 不依赖 Store，供实时卡、历史卡和消息渲染共用。
 */
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

export const ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX = 'question-reply:answered:';
export const ASYNC_QUESTION_FOLLOWUP_CLIENT_ID_PREFIX = 'question-reply:followup:';

const LATE_ANSWER_CONTEXT = '\n\n<cindy_question_context>\nThis is a delayed answer to an earlier question. Check the current task state and whether the question still applies before acting; do not repeat work already completed. This context is added by Cindy, not part of the user\'s answer or new authorization.\n</cindy_question_context>';

// ─── 推荐选项 ───────────────────────────────────────────────────────────────

const RECOMMENDATION_WORD = /recommended|推荐|推薦/i;
const RECOMMENDATION_PREFIX = /^(?:\s*(?:recommended|推荐|推薦)\s*(?:[:：—–]|-[ \t]))+\s*/i;
const RECOMMENDATION_SUFFIX = /(?:[ \t]-[ \t]+|[–—·]\s*)(?:recommended|推荐|推薦)\s*$/i;
const BRACKETED_RECOMMENDATION_SOURCE =
  '([ \\t]?)([([（【{])\\s*(?:recommended|推荐|推薦)\\s*(?:([)\\]）】}])([ \\t]?)|[,，、:：—–-][ \\t]*)';
const OPEN_BRACKETS = '([（【{';
const CLOSE_BRACKETS = ')]）】}';

export class RecommendedOptionLabel {
  displayLabel: string = '';
  recommended: boolean = false;
}

function recommendedLabel(displayLabel: string, recommended: boolean): RecommendedOptionLabel {
  const out = new RecommendedOptionLabel();
  out.displayLabel = displayLabel;
  out.recommended = recommended;
  return out;
}

function closingBracket(open: string): string {
  const index = OPEN_BRACKETS.indexOf(open);
  return index >= 0 ? CLOSE_BRACKETS.charAt(index) : '';
}

/** 行内代码区间 [start, end)，与 shared findInlineCodeRanges 同算法。 */
function inlineCodeRanges(segment: string): number[][] {
  if (segment.indexOf('`') < 0) return [];
  const starts: number[] = [];
  const ends: number[] = [];
  const lengths: number[] = [];
  const runIndicesByLen = new Map<number, number[]>();
  let pos = 0;
  while (pos < segment.length) {
    const tick = segment.indexOf('`', pos);
    if (tick < 0) break;
    let end = tick + 1;
    while (end < segment.length && segment.charAt(end) === '`') end += 1;
    const runIndex = starts.length;
    starts.push(tick);
    ends.push(end);
    lengths.push(end - tick);
    const list = runIndicesByLen.get(end - tick) ?? [];
    list.push(runIndex);
    runIndicesByLen.set(end - tick, list);
    pos = end;
  }
  const ranges: number[][] = [];
  const headByLen = new Map<number, number>();
  let r = 0;
  while (r < starts.length) {
    const list = runIndicesByLen.get(lengths[r]) ?? [];
    let head = headByLen.get(lengths[r]) ?? 0;
    while (head < list.length && list[head] <= r) head += 1;
    headByLen.set(lengths[r], head);
    if (head >= list.length) {
      r += 1;
      continue;
    }
    const closeIndex = list[head];
    headByLen.set(lengths[r], head + 1);
    ranges.push([starts[r], ends[closeIndex]]);
    r = closeIndex + 1;
  }
  return ranges;
}

/** 只有正文里成对的括号才能包住标记；代码里的括号不算。 */
function optionBracketPairs(label: string): Set<number> {
  const pairs = new Set<number>();
  const stack: number[] = [];
  const codeRanges = inlineCodeRanges(label);
  let rangeIndex = 0;
  for (let index = 0; index < label.length; index++) {
    const bracket = label.charAt(index);
    const isOpen = OPEN_BRACKETS.indexOf(bracket) >= 0;
    if (!isOpen && CLOSE_BRACKETS.indexOf(bracket) < 0) continue;
    while (rangeIndex < codeRanges.length && codeRanges[rangeIndex][1] <= index) rangeIndex++;
    if (rangeIndex < codeRanges.length && codeRanges[rangeIndex][0] <= index) continue;
    if (isOpen) {
      stack.push(index);
    } else if (stack.length > 0 && closingBracket(label.charAt(stack[stack.length - 1])) === bracket) {
      pairs.add(stack[stack.length - 1]);
      stack.pop();
    }
  }
  return pairs;
}

/** 仅用于显示：选择、草稿与提交仍用原始 label。没有明写标记或 recommended 字段时不推断。 */
export function parseRecommendedOptionLabel(label: string, explicitRecommended: boolean = false): RecommendedOptionLabel {
  if (!RECOMMENDATION_WORD.test(label)) return recommendedLabel(label, explicitRecommended);
  const pairs = optionBracketPairs(label);
  const pattern = new RegExp(BRACKETED_RECOMMENDATION_SOURCE, 'gi');
  let stripped = '';
  let last = 0;
  let match = pattern.exec(label);
  while (match !== null) {
    const whole = match[0];
    const offset = match.index;
    const left = match[1] ?? '';
    const open = match[2] ?? '';
    const close = match[3] ?? '';
    const right = match[4] ?? '';
    stripped += label.slice(last, offset);
    last = offset + whole.length;
    if (!pairs.has(offset + left.length) || (close.length > 0 && close !== closingBracket(open))) {
      stripped += whole;
    } else if (close.length === 0) {
      stripped += left + open;
    } else {
      const before = offset > 0 ? label.charAt(offset - 1) : '';
      const after = label.charAt(offset + whole.length);
      if (before.length > 0 && after.length > 0 && !/^[：:，,.。;；!?！？)）]/.test(after)) {
        const joinsWords = /[a-z0-9]/i.test(before) && /[a-z0-9]/i.test(after);
        stripped += left.length > 0 || right.length > 0 || joinsWords ? ' ' : '';
      }
    }
    match = pattern.exec(label);
  }
  stripped += label.slice(last);
  const cleaned = stripped.replace(RECOMMENDATION_PREFIX, '').replace(RECOMMENDATION_SUFFIX, '');
  const detected = cleaned !== label;
  return recommendedLabel(detected ? (cleaned.trim() || label) : label, detected || explicitRecommended);
}

// ─── 问题读取 ───────────────────────────────────────────────────────────────

function readRecord(value: Object | undefined): Record<string, Object> {
  return value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value)
    ? value as Record<string, Object> : {};
}

function readText(record: Record<string, Object>, key: string): string {
  const value = record[key];
  return typeof value === 'string' ? value as string : '';
}

export function askQuestionKey(question: Record<string, Object>): string {
  const id = readText(question, 'id');
  return id.length > 0 ? id : readText(question, 'question');
}

function rawOptions(question: Record<string, Object>): Record<string, Object>[] {
  const raw = question['options'];
  if (!Array.isArray(raw)) return [];
  const out: Record<string, Object>[] = [];
  for (const option of raw as Object[]) {
    const record = readRecord(option);
    if (readText(record, 'label').length > 0) out.push(record);
  }
  return out;
}

/** 历史答案只在与选项逐字相同时才标推荐。 */
export function presentAskAnswerItem(answer: string, question: Record<string, Object>): RecommendedOptionLabel {
  const option = rawOptions(question).find((entry: Record<string, Object>) => readText(entry, 'label') === answer);
  return option === undefined ? recommendedLabel(answer, false)
    : parseRecommendedOptionLabel(answer, option['recommended'] === true);
}

export function canSupplementSingleAsk(
  question: Record<string, Object>, withdrawalReason: Object | undefined,
): boolean {
  return typeof withdrawalReason !== 'string' && question['multiSelect'] !== true
    && !question['answerConstraints'] && rawOptions(question).some(
      (option: Record<string, Object>): boolean => readText(option, 'label').trim().length > 0);
}

export function encodeSingleAskAnswer(label: string, input: string, supplement: boolean): string {
  const custom = input.trim();
  return supplement && label.length > 0 && custom.length > 0
    ? JSON.stringify([label, custom]) : custom || label;
}

export function withdrawnAskDraftText(selectedLabels: string[], customInput: string): string {
  const parts = selectedLabels.filter((label: string): boolean => label !== customInput.trim());
  if (customInput.length > 0) parts.push(customInput);
  return parts.join('\n');
}

export class SingleAskSelection {
  selectedLabels: string[] = [];
  customInput: string = '';
}

export function restoreSingleAskSelection(
  answer: string, question: Record<string, Object>, options: string[], withdrawalReason: Object | undefined,
): SingleAskSelection {
  const selection = new SingleAskSelection();
  if (canSupplementSingleAsk(question, withdrawalReason)) {
    const parts = parseAskAnswerItems(answer, question);
    if (parts.length === 2) {
      selection.selectedLabels = [parts[0]];
      selection.customInput = parts[1];
      return selection;
    }
  }
  if (options.includes(answer)) {
    selection.selectedLabels = [answer];
  } else {
    selection.customInput = answer;
  }
  return selection;
}

/** 单选答案本身可能是 JSON；只有「选项 + 补充」的二元组才拆成两项。 */
export function parseAskAnswerItems(answer: string, question: Record<string, Object>): string[] {
  const trimmed = answer.trim();
  if (trimmed.length === 0) return [];
  let parsed: Object | undefined = undefined;
  try {
    parsed = JSON.parse(trimmed) as Object;
  } catch (_error) {
    return [answer];
  }
  if (!Array.isArray(parsed)) return [answer];
  const items = parsed as Object[];
  const options = rawOptions(question);
  if (question['multiSelect'] !== true && options.length > 0) {
    const offered = (value: Object): boolean => options.some((option: Record<string, Object>): boolean => {
      const label = readText(option, 'label');
      return label === value || (!question['answerConstraints'] && label.trim() === value);
    });
    if (offered(answer) || items.length !== 2 || !offered(items[0])) return [answer];
  }
  return items.map((value: Object) => `${value}`).filter((value: string) => value.trim().length > 0);
}

// ─── 历史卡分类 ─────────────────────────────────────────────────────────────

export class AskQuestionHistoryItem {
  question: Record<string, Object> = {};
  title: string = '';
  key: string = '';
  /** answered | skipped | unanswered | withdrawn */
  status: string = 'unanswered';
  answerItems: string[] = [];
}

export class AskUserHistoryCard {
  requestId: string = '';
  /** answered | partial | skipped | unanswered | withdrawn */
  kind: string = 'unanswered';
  items: AskQuestionHistoryItem[] = [];
  answeredCount: number = 0;
  withdrawalReason: string = '';
  /** owner | shared_member | '' */
  answeredByKind: string = '';
  answeredByName: string = '';
  canFollowUp: boolean = false;
}

function hasOwnKey(record: Record<string, Object>, key: string): boolean {
  return key.length > 0 && Object.keys(record).indexOf(key) >= 0;
}

function normalizedSkippedKeys(value: Object | undefined): string[] | null {
  if (!Array.isArray(value)) return null;
  const keys: string[] = [];
  for (const raw of value as Object[]) {
    if (typeof raw !== 'string') continue;
    const key = (raw as string).trim();
    if (key.length > 0 && keys.indexOf(key) < 0) keys.push(key);
  }
  return keys.length > 0 ? keys : null;
}

/**
 * 已结束的 ask_user 行按共享 classifyAskUserCard 分类：
 * 有 skippedKeys 时按它判定跳过；旧行没有 skippedKeys 时，键存在且为空才算跳过，键缺失算未答。
 * 非 answered 的行（cancelled / expired）按过期处理。
 */
export function classifyAskUserContent(content: Record<string, Object>): AskUserHistoryCard | null {
  const status = readText(content, 'status');
  if (status !== 'answered' && status !== 'cancelled' && status !== 'expired') return null;
  const card = new AskUserHistoryCard();
  card.requestId = readText(content, 'requestId');
  card.withdrawalReason = status === 'cancelled' ? readText(content, 'withdrawalReason').trim() : '';
  const answers = readRecord(content['answers']);
  const skipped = status === 'answered' ? normalizedSkippedKeys(content['skippedKeys']) : null;
  const hasSkippedField = Array.isArray(content['skippedKeys']);
  const responder = readRecord(content['answeredBy']);
  const responderKind = readText(responder, 'kind');
  if (responderKind === 'owner' || responderKind === 'shared_member') {
    card.answeredByKind = responderKind;
    card.answeredByName = readText(responder, 'displayName').trim();
  }
  const questions: Record<string, Object>[] = [];
  const rawQuestions = content['questions'];
  if (Array.isArray(rawQuestions)) {
    for (const raw of rawQuestions as Object[]) {
      const question = readRecord(raw);
      if (readText(question, 'question').length > 0) questions.push(question);
    }
  }
  const legacyQuestion = readText(content, 'question').trim();
  const usesLegacy = questions.length === 0 && legacyQuestion.length > 0;
  if (usesLegacy) {
    const legacy: Record<string, Object> = {};
    legacy['question'] = legacyQuestion;
    questions.push(legacy);
  }
  const legacyReply = content['reply'];
  for (const question of questions) {
    const item = new AskQuestionHistoryItem();
    item.question = question;
    item.title = readText(question, 'question');
    item.key = askQuestionKey(question);
    const id = readText(question, 'id');
    const hasIdKey = hasOwnKey(answers, id);
    const hasTextKey = hasOwnKey(answers, item.title);
    const raw: Object | undefined = hasIdKey ? answers[id] : hasTextKey ? answers[item.title]
      : (usesLegacy && typeof legacyReply === 'string' ? legacyReply : undefined);
    item.answerItems = typeof raw === 'string' ? parseAskAnswerItems(raw as string, question) : [];
    if (item.answerItems.length > 0) {
      item.status = 'answered';
    } else if (card.withdrawalReason.length > 0) {
      item.status = 'withdrawn';
    } else if (status === 'answered' && (hasSkippedField
      ? skipped !== null && (skipped.indexOf(item.key) >= 0 || skipped.indexOf(item.title) >= 0
        || (id.length > 0 && skipped.indexOf(id) >= 0))
      : (hasIdKey || hasTextKey))) {
      item.status = 'skipped';
    }
    card.items.push(item);
  }
  let answered = 0;
  let skippedCount = 0;
  let unanswered = 0;
  let withdrawn = 0;
  for (const item of card.items) {
    if (item.status === 'answered') answered += 1;
    else if (item.status === 'skipped') skippedCount += 1;
    else if (item.status === 'withdrawn') withdrawn += 1;
    else unanswered += 1;
  }
  card.answeredCount = answered;
  if (answered > 0 && unanswered === 0) card.kind = 'answered';
  else if ((answered > 0 || skippedCount > 0) && unanswered > 0) card.kind = 'partial';
  else if (withdrawn > 0) card.kind = 'withdrawn';
  else if (skippedCount > 0 && unanswered === 0) card.kind = 'skipped';
  else card.kind = 'unanswered';
  card.canFollowUp = unanswered > 0 && card.kind !== 'withdrawn';
  return card.items.length > 0 ? card : null;
}

// ─── 作答与补答 ─────────────────────────────────────────────────────────────

/** 关闭（dismissed 或没有答案键、跳过项和附件）不是作答，Host 也按 cancelled 落库。 */
export function isAskUserDecisionCancelled(decision: Record<string, Object>): boolean {
  if (decision['dismissed'] === true) return true;
  const hasAnswerKeys = Object.keys(readRecord(decision['answers'])).length > 0;
  const attachments = decision['attachments'];
  const hasAttachments = Array.isArray(attachments) && (attachments as Object[]).length > 0;
  return !hasAnswerKeys && normalizedSkippedKeys(decision['skippedKeys']) === null && !hasAttachments;
}

/** `question-reply:answered:<requestId>[:<digest>]` → requestId；requestId 本身可能含冒号。 */
export function answeredAsyncQuestionRequestId(clientId: string): string {
  if (!clientId.startsWith(ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX)) return '';
  const rest = clientId.slice(ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX.length);
  const sep = rest.lastIndexOf(':');
  return sep > 0 ? rest.slice(0, sep) : rest;
}

/** `question-reply:followup:<requestId>:<hash>` → requestId；无 requestId 的 history 兜底不互相匹配。 */
export function parseAskUserFollowUpClientId(clientId: string): string {
  if (!clientId.startsWith(ASYNC_QUESTION_FOLLOWUP_CLIENT_ID_PREFIX)) return '';
  const rest = clientId.slice(ASYNC_QUESTION_FOLLOWUP_CLIENT_ID_PREFIX.length);
  const sep = rest.lastIndexOf(':');
  if (sep <= 0 || sep === rest.length - 1) return '';
  const requestId = rest.slice(0, sep).trim();
  return requestId === 'history' ? '' : requestId;
}

class AsyncQuestionReply {
  question: string = '';
  answer: string = '';
  questionItemId: string = '';
}

function asyncQuestionReplies(questions: Record<string, Object>[], answers: Map<string, string>): AsyncQuestionReply[] {
  const replies: AsyncQuestionReply[] = [];
  for (const question of questions) {
    const title = readText(question, 'question');
    const answer = answers.get(askQuestionKey(question)) ?? answers.get(title) ?? '';
    if (answer.trim().length === 0) continue;
    const reply = new AsyncQuestionReply();
    reply.question = title;
    reply.questionItemId = readText(question, 'id');
    reply.answer = rawOptions(question).some((option: Record<string, Object>) => option['label'] === answer)
      ? answer : answer.trim();
    replies.push(reply);
  }
  return replies;
}

/** 补答是普通输入，附带原题；late 时追加由 Cindy 加注的过期说明。 */
export function formatAsyncQuestionSupplement(
  questions: Record<string, Object>[],
  answers: Map<string, string>,
  late: boolean,
): string {
  const replies = asyncQuestionReplies(questions, answers);
  if (replies.length === 0) return '';
  let message = '';
  if (questions.every((question: Record<string, Object>) =>
    readText(question, 'id').startsWith('["request_user_input_async",'))) {
    const wire: Record<string, Object>[] = replies.map((reply: AsyncQuestionReply) => {
      const entry: Record<string, Object> = {};
      if (reply.questionItemId.length > 0) entry['questionItemId'] = reply.questionItemId;
      entry['question'] = reply.question;
      entry['answer'] = reply.answer;
      return entry;
    });
    message = `<send_user_message_question_reply>\n${JSON.stringify(wire)}\n</send_user_message_question_reply>`;
  } else {
    message = replies.map((reply: AsyncQuestionReply) => {
      const quoted = reply.question.split('\n').map((line: string) => `> ${line}`).join('\n');
      return reply.answer.length > 0 ? `${quoted}\n\n${reply.answer}` : quoted;
    }).join('\n\n');
  }
  return late ? message + LATE_ANSWER_CONTEXT : message;
}

/** 补答身份：同一题同一份答案只得到同一个 clientId，读回即可防重。 */
export function askUserFollowUpClientId(
  requestId: string,
  questions: Record<string, Object>[],
  answers: Map<string, string>,
): string {
  const digest = cryptoFramework.createMd('SHA256');
  digest.updateSync({ data: new util.TextEncoder().encodeInto(formatAsyncQuestionSupplement(questions, answers, false)) });
  const bytes = digest.digestSync().data;
  let hex = '';
  for (let i = 0; i < bytes.length; i++) hex += (bytes[i] < 16 ? '0' : '') + bytes[i].toString(16);
  return `${ASYNC_QUESTION_FOLLOWUP_CLIENT_ID_PREFIX}${requestId.length > 0 ? requestId : 'history'}:${hex}`;
}

export class AskUserFollowUpEntry {
  /** sent | sending */
  status: string = '';
  clientId: string = '';
}

/** 已加载的 user 行与待发队列读回补答状态；待发更新，覆盖已发送。 */
export function buildAskUserFollowUpIndex(
  userClientIds: string[],
  pendingClientIds: string[],
): Map<string, AskUserFollowUpEntry> {
  const index = new Map<string, AskUserFollowUpEntry>();
  const record = (clientId: string, status: string): void => {
    const requestId = parseAskUserFollowUpClientId(clientId);
    if (requestId.length === 0) return;
    const entry = new AskUserFollowUpEntry();
    entry.status = status;
    entry.clientId = clientId;
    index.set(requestId, entry);
  };
  for (const clientId of userClientIds) record(clientId, 'sent');
  for (const clientId of pendingClientIds) record(clientId, 'sending');
  return index;
}
