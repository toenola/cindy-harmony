import { extractPayloadToolCardIds } from '../plugin-view/view';
import type { CompanionReplyQuote } from './CompanionReplyQuote';
import { MemoryReceipt, projectMemoryReceipts } from './MakerMemoryEntry';
import { OrcaDispatchCall, OrcaDispatchTask, collectOrcaDispatchTasks, dispatchCall } from './OrcaDispatchPresentation';
/**
 * 消息渲染模型构建器（ArkTS 精简版）。
 *
 * 语义对齐 packages/maker-shared/src/messageNormalize.ts 与 messageRender.ts：
 * - tool_use / tool_result 按 toolUseId 配对（缺失时走紧邻下一跳兜底）；
 * - 连续 tool_use 聚合成 tool_group，result 到达后并入；
 * - todo 卡从 TodoWrite / update_plan / Task* 工具的 input 提取；
 * - thinking 独立折叠块；user/assistant/system/error 为消息块。
 *
 * work_group 按 shared 的 turn 规则聚合；agent_task 子代理卡、tool_media
 * 独立媒体项按托管引用抽取。原始 RemoteMessage 引用保留在渲染项里，
 * 供消息动作（复制/Fork/Rewind）与媒体识别使用。
 */

import { historyWorkSummary } from './HistoryWorkPresentation';
import { ToolPresentationHints, toolPresentationHints } from './ToolPresentationHints';
import {
  RemoteMessage, readBool, readStr, readObj, readAny,
} from '../tasks/TaskModels';
import { parseMarkdown, MdBlock } from './MarkdownParser';
import { RichPart, hasRichAnswer, richAnswerMediaSources, splitRichAnswer } from './RichAnswer';
import {
  ProcessMediaRef, readFailedImageDelivery, readToolProcessMedia, readToolProcessText,
} from './ToolProcessMedia';
import { sanitizeInternalOutput, stripGoalVerdictBlock } from './InternalOutputSanitizer';
import { hasToolResultDeliveryFields, parseToolResultCompactionMarker, toolResultCompactionPreview } from './ToolResultCompaction';
import { DeliveredFile, distinctDeliveredFiles, extractTurnFiles } from './DeliveredFiles';
import { RemoteImageRef, RemoteSerializedAttachment } from '../attachments/AttachmentModels';
import {
  RenderDiffPayload,
  RenderMediaPayload,
  buildToolDiff,
  extractToolResultMedia,
  parseMessageFiles,
} from './MessagePayload';
import {
  AgentTaskUpdate,
  deriveAgentTaskStatus,
  findAgentTaskUpdate,
  isAgentTaskToolName,
} from './AgentTaskStore';
import { isAutoResumeRowInFlight } from './AutoResumePresentation';
import { forwardedRequestDisplayText, sanitizeSourceName } from './MessageSourcePresentation';
import {
  answeredAsyncQuestionRequestId, AskQuestionHistoryItem, AskUserHistoryCard, ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX,
  classifyAskUserContent,
} from '../interactions/AskUserQuestions';
import {
  isContinuationText,
  findErrorTailClientId,
  agentErrorGuidance,
  errorContent,
} from './SessionTailPresentation';

const MAX_MARKDOWN_PARSE_CACHE_ENTRIES = 2048;

class MarkdownParseCacheEntry {
  text: string = '';
  blocks: MdBlock[] = [];
}

/**
 * 尾部增长会让渲染投影重扫当前历史窗。稳定消息按身份复用解析结果，流式消息
 * 原位替换同一身份的缓存，避免 token 数 × 历史长度的重复 Markdown 解析。
 */
const markdownParseCache: Map<string, MarkdownParseCacheEntry> = new Map();

/**
 * 流式尾部每次增长都会重新解析全文；内容未变的前序块继续复用原对象，让 ArkUI
 * 只重建正在增长的尾块。签名使用解析前保留在块上的原始字段，行内 token 由它们派生。
 */
function markdownBlockSignature(block: MdBlock): string {
  const rows: string[] = [];
  for (let i = 0; i < block.rows.length; i++) rows.push(block.rows[i].join('\u001f'));
  return [
    block.type,
    `${block.level}`,
    block.text,
    block.lang,
    block.code,
    block.items.join('\u001e'),
    block.itemMarkers.join('\u001e'),
    block.itemOrdered.map((value: boolean) => value ? '1' : '0').join(''),
    block.itemChecked.join(','),
    block.headers.join('\u001e'),
    rows.join('\u001d'),
  ].join('\u001c');
}

function parseMessageMarkdown(identity: string, text: string): MdBlock[] {
  if (identity.length === 0) return parseMarkdown(text);
  const cached = markdownParseCache.get(identity);
  if (cached !== undefined && cached.text === text) return cached.blocks;
  const parsed = parseMarkdown(text);
  if (cached !== undefined) {
    const reusableCount = Math.min(cached.blocks.length, parsed.length);
    for (let i = 0; i < reusableCount; i++) {
      if (markdownBlockSignature(cached.blocks[i]) === markdownBlockSignature(parsed[i])) {
        parsed[i] = cached.blocks[i];
      }
    }
  }
  const entry = new MarkdownParseCacheEntry();
  entry.text = text;
  entry.blocks = parsed;
  if (!markdownParseCache.has(identity)
    && markdownParseCache.size >= MAX_MARKDOWN_PARSE_CACHE_ENTRIES) {
    const oldest = markdownParseCache.keys().next();
    if (!oldest.done) markdownParseCache.delete(oldest.value);
  }
  markdownParseCache.set(identity, entry);
  return entry.blocks;
}

/** 对齐 Mobile `MarkdownBody`：只有显式 `cindy-ui` 围栏才切分，其余仍是一段 Markdown。 */
export function buildRichParts(identity: string, body: string, streaming: boolean): RenderRichPart[] {
  if (!hasRichAnswer(body)) return [];
  return splitRichAnswer(body).map((part: RichPart) => {
    const rendered = new RenderRichPart();
    rendered.kind = part.kind;
    rendered.key = part.key;
    rendered.source = part.source;
    rendered.complete = part.complete || !streaming;
    if (part.kind === 'markdown') {
      rendered.mdBlocks = identity.length > 0
        ? parseMessageMarkdown(`${identity}:rich-md:${part.key}`, part.source) : parseMarkdown(part.source);
    }
    return rendered;
  });
}

function richPartMarkdownBlocks(parts: RenderRichPart[]): MdBlock[] {
  const blocks: MdBlock[] = [];
  parts.forEach((part: RenderRichPart) => {
    part.mdBlocks.forEach((block: MdBlock) => blocks.push(block));
  });
  return blocks;
}

// ─── 渲染项类型 ──────────────────────────────────────────────────────────────

export class RenderItem {
  startsHiddenTurn: boolean = false;
  type: string = '';
  key: string = '';
}

class GroupedTurnResult {
  items: RenderItem[] = [];
  handled: boolean = false;
}

/** 粘贴区间（user 消息 content.pastedTextRanges，桌面端落库保留的结构）。 */
export class RenderPasteRange {
  start: number = 0;
  end: number = 0;
  display: string = '';
}

/** 用户消息按内容特征切出的文本段（长文本折叠 / 正常渲染）。 */
export class RenderTextSegment {
  seq: number = 0;
  text: string = '';
  isPasted: boolean = false;
  /** 粘贴段的 display 摘要（chip 显示用，对齐 iOS InlineReferenceChip）。 */
  display: string = '';
  mdBlocks: MdBlock[] = [];
}

/** assistant 正文中的一段：普通 Markdown，或一个 `cindy-ui` 富组件文档。 */
export class RenderRichPart {
  kind: string = 'markdown'; // markdown | rich
  key: number = 0;
  source: string = '';
  /** 富组件段已闭合，或整条消息已不在流式中。 */
  complete: boolean = false;
  mdBlocks: MdBlock[] = [];
}

/** 普通消息块（user / assistant / system / error / agent_switch …）。 */
export class RenderMessageItem extends RenderItem {
  restored: boolean = false;
  hasOpenQuestion: boolean = false;
  kind: string = '';
  label: string = '';
  body: string = '';
  originalBody: string | undefined = undefined;
  /** 预解析的 Markdown 块（渲染直接消费，避免 @Builder 内做逻辑）。 */
  mdBlocks: MdBlock[] = [];
  /** user 消息按内容特征切出的渲染段（长文本折叠 / 正常）。 */
  segments: RenderTextSegment[] = [];
  /** assistant 含 `cindy-ui` 围栏时的分段；为空时按 mdBlocks 渲染。 */
  richParts: RenderRichPart[] = [];
  /** user 消息携带的图片引用（content.images，URL 为 cindy-oss-attach 或 OSS 直链）。 */
  images: RemoteImageRef[] = [];
  /** user 消息携带的普通文件；与 Mobile 一致放在正文气泡外。 */
  files: RemoteSerializedAttachment[] = [];
  message: RemoteMessage | undefined = undefined;
  /** 自动续跑活动态由 projection owner 判定，不能仅靠 maker running 猜测。 */
  autoResumeInFlight: boolean = false;
  /** 合成输入仍作为 turn boundary，但不进入最终 UI。 */
  hidden: boolean = false;
  /** 旧历史缺 turn seal 时，由用户轮次边界推导出的最终 assistant。 */
  isTurnFinalAssistant: boolean = false;
  orcaCard: OrcaCollabPresentation | null = null;
  orcaDispatch: OrcaDispatchTask[] = [];
  companionReplyQuote: CompanionReplyQuote | null = null;
  memoryReads: MemoryReceipt[] = [];
  memoryWrites: MemoryReceipt[] = [];
  errorGuidance: string = '';
  errorProviderId: string = '';
  /** 提问历史的结构化分类；页面据此绘制卡片，不重新解析 JSON 或 Markdown。 */
  askHistoryCard: AskUserHistoryCard | null = null;
}

export class OrcaCollabPresentation {
  variant: string = '';
  titleKey: string = '';
  titleArgs: Record<string, Object> = {};
  body: string = '';
  bodyKey: string = '';
  bodyArgs: Record<string, Object> = {};
  defaultExpanded: boolean = false;
}

function renderRecord(value: Object | undefined): Record<string, Object> {
  let parsed = value;
  if (typeof parsed === 'string') {
    try {
      parsed = JSON.parse(parsed) as Object;
    } catch (error) {
      return {};
    }
  }
  return parsed !== undefined && parsed !== null && typeof parsed === 'object'
    && !Array.isArray(parsed) ? parsed as Record<string, Object> : {};
}

/** 已结束的提问历史按共享 classifyAskUserCard 分类；待回答项由实时交互卡承载。 */
function askUserHistoryCard(content: Object | undefined): AskUserHistoryCard | null {
  return classifyAskUserContent(renderRecord(content));
}

export function restoredQuestionItem(message: RemoteMessage): RenderMessageItem | null {
  const raw = renderRecord(message.content);
  if (message.role !== 'ask_user' || raw['status'] === 'answered') return null;
  const content: Record<string, Object> = {};
  for (const key of Object.keys(raw)) content[key] = raw[key];
  content['status'] = 'cancelled';
  const card = classifyAskUserContent(content);
  if (!card?.canFollowUp) return null;
  const row = new RenderMessageItem();
  row.type = 'message';
  row.key = 'restored:' + message.clientId;
  row.message = message;
  row.restored = true;
  row.askHistoryCard = card;
  return row;
}

/** 复制与无障碍用的纯文本，口径同 Mobile normalizeAskUser 的 body。 */
function askUserHistoryBody(card: AskUserHistoryCard): string {
  return card.items.map((entry: AskQuestionHistoryItem) => {
    if (entry.status === 'answered') return `Q: ${entry.title}\nA: ${entry.answerItems.join(', ')}`;
    if (entry.status === 'skipped') return `Q: ${entry.title}\nA: (skipped)`;
    if (entry.status === 'withdrawn') {
      return `Q: ${entry.title}\n无需再回答${card.withdrawalReason.length > 0 ? ` · ${card.withdrawalReason}` : ''}`;
    }
    return `Q: ${entry.title}\n未回答`;
  }).join('\n\n');
}

function askUserRequestId(message: RemoteMessage): string {
  return readStr(renderRecord(message.content), 'requestId');
}

function askUserAnswered(message: RemoteMessage): boolean {
  return readStr(renderRecord(message.content), 'status') === 'answered';
}

/** 挪动后的提问行副本：只换时间，不改 Store 里的原行。 */
function relocatedAskRow(ask: RemoteMessage, createdAt: string): RemoteMessage {
  const copy = new RemoteMessage();
  copy.id = ask.id;
  copy.clientId = ask.clientId;
  copy.sessionId = ask.sessionId;
  copy.rowid = ask.rowid;
  copy.role = ask.role;
  copy.content = ask.content;
  copy.toolUseId = ask.toolUseId;
  copy.agentMeta = ask.agentMeta;
  copy.localOnly = ask.localOnly;
  copy.createdAt = createdAt;
  return copy;
}

function interactionAcceptedAtMs(message: RemoteMessage | undefined): number {
  if (message === undefined) return 0;
  const acceptedAt = readObj(message.agentMeta, 'autoReviewUserText')['acceptedAt'];
  if (typeof acceptedAt !== 'number') return 0;
  const value = acceptedAt as number;
  return Number.isFinite(value) && value > 0 ? value : 0;
}

/**
 * 异步提问在提问时落库，作答则是之后一条隐藏的 `question-reply:answered:` 行。
 * 已答卡挪到配对回复之后，显示在用户真正作答的位置（对齐 shared placeAnsweredAsyncQuestionsAtReplies）；
 * 还没有回复行、带 optimisticAsyncAnswer 的本地作答暂放在末尾。
 */
export function placeAnsweredAsyncQuestionsAtReplies(rows: RemoteMessage[]): RemoteMessage[] {
  const replyIndexByRequestId = new Map<string, number>();
  let hasAnsweredAsk = false;
  for (let index = 0; index < rows.length; index++) {
    const row = rows[index];
    if (row.role === 'user') {
      const requestId = answeredAsyncQuestionRequestId(row.clientId);
      if (requestId.length > 0 && !replyIndexByRequestId.has(requestId)) replyIndexByRequestId.set(requestId, index);
    } else if (row.role === 'ask_user' && askUserAnswered(row) && askUserRequestId(row).length > 0) {
      hasAnsweredAsk = true;
    }
  }
  if (!hasAnsweredAsk) return rows;
  const moved = new Set<number>();
  const afterReply = new Map<number, RemoteMessage[]>();
  const tail: RemoteMessage[] = [];
  for (let index = 0; index < rows.length; index++) {
    const row = rows[index];
    if (row.role !== 'ask_user' || !askUserAnswered(row)) continue;
    const requestId = askUserRequestId(row);
    if (requestId.length === 0) continue;
    const replyIndex = replyIndexByRequestId.get(requestId);
    if (replyIndex !== undefined && replyIndex > index) {
      moved.add(index);
      const bucket = afterReply.get(replyIndex) ?? [];
      bucket.push(relocatedAskRow(row, rows[replyIndex].createdAt.length > 0 ? rows[replyIndex].createdAt : row.createdAt));
      afterReply.set(replyIndex, bucket);
    } else if (replyIndex === undefined && row.agentMeta['optimisticAsyncAnswer'] === true && index < rows.length - 1) {
      moved.add(index);
      const acceptedAt = interactionAcceptedAtMs(row);
      tail.push(acceptedAt > 0 ? relocatedAskRow(row, new Date(acceptedAt).toISOString()) : row);
    }
  }
  if (moved.size === 0) return rows;
  const result: RemoteMessage[] = [];
  for (let index = 0; index < rows.length; index++) {
    if (!moved.has(index)) result.push(rows[index]);
    const inserted = afterReply.get(index);
    if (inserted !== undefined) inserted.forEach((row: RemoteMessage) => result.push(row));
  }
  tail.forEach((row: RemoteMessage) => result.push(row));
  return result;
}

export function projectOrcaPersistedMessage(message: RemoteMessage): OrcaCollabPresentation | null {
  if (message.role !== 'user') return null;
  const record = renderRecord(message.content);
  const source = readStr(record, 'orcaSource');
  if (source !== 'worker' && source !== 'lead') return null;
  const card = new OrcaCollabPresentation();
  card.variant = source === 'lead' ? 'lead' : 'report';
  const origin = readObj(message.agentMeta, 'origin');
  const senderLabel = readStr(origin, 'kind') === 'orca'
    ? sanitizeSourceName(readStr(origin, 'senderLabel')) : '';
  const namedWorker = senderLabel.length > 0 && !/^(lead|worker)$/i.test(senderLabel);
  card.titleKey = source === 'lead' ? 'interaction.collab.fromLead'
    : namedWorker ? 'interaction.collab.fromWorkerNamed' : 'interaction.collab.fromWorker';
  if (namedWorker) card.titleArgs['role'] = senderLabel;
  card.body = readStr(record, 'content').trim();
  if (card.body.length === 0) card.bodyKey = 'interaction.collab.emptyMessageBody';
  return card;
}

export function projectOrcaDispatchCard(toolName: string, input: Object | undefined): OrcaCollabPresentation | null {
  const normalized = toolName.replace(/^mcp__/, 'mcp:').replace(/__/g, ':');
  const kind = normalized === 'create_workers' || normalized.endsWith(':create_workers') ? 'batch'
    : normalized === 'create_worker' || normalized.endsWith(':create_worker') ? 'create'
      : normalized === 'send_to_worker' || normalized.endsWith(':send_to_worker') ? 'send' : '';
  if (kind.length === 0) return null;
  const record = renderRecord(input);
  const card = new OrcaCollabPresentation();
  card.variant = 'dispatch';
  if (kind === 'batch') {
    const workers = record['workers'];
    const summaries: string[] = [];
    if (Array.isArray(workers)) {
      for (let workerIndex = 0; workerIndex < workers.length; workerIndex++) {
        const worker = renderRecord(workers[workerIndex] as Object);
        const label = readStr(worker, 'label').trim() || readStr(worker, 'role').trim() || 'worker ' + (workerIndex + 1);
        const task = readStr(worker, 'initial_task').trim();
        summaries.push(task.length > 0 ? label + ': ' + task : label);
      }
    }
    card.titleKey = summaries.length > 0 ? 'interaction.collab.batchTitle' : 'interaction.collab.batchTitleGeneric';
    card.titleArgs['count'] = summaries.length;
    card.body = summaries.join('\n');
    if (card.body.length === 0) card.bodyKey = 'interaction.collab.batchBodyFallback';
  } else if (kind === 'create') {
    card.titleKey = 'interaction.collab.dispatchTitle';
    card.titleArgs['who'] = readStr(record, 'label').trim() || readStr(record, 'role').trim() || 'worker';
    card.body = readStr(record, 'initial_task').trim();
    if (card.body.length === 0) {
      const meta = [readStr(record, 'role').trim(), readStr(record, 'agent').trim()]
        .filter((value: string) => value.length > 0).join(' · ');
      card.bodyKey = meta.length > 0 ? 'interaction.collab.dispatchRole' : 'interaction.collab.dispatchBodyFallback';
      card.bodyArgs['meta'] = meta;
    }
  } else {
    card.titleKey = 'interaction.collab.sendTitle';
    card.body = readStr(record, 'message').trim();
    const target = readStr(record, 'target_session_id').trim();
    if (card.body.length === 0 && target.length > 0) card.body = '→ ' + target;
    if (card.body.length === 0) card.bodyKey = 'interaction.collab.sendBodyFallback';
  }
  return card;
}

export function orcaCollabCanExpand(card: OrcaCollabPresentation): boolean {
  return card.body.trim().length > 0 || card.bodyKey.length > 0;
}

export function orcaCollabExpansionKey(accountIdentity: string, deviceId: string, item: RenderMessageItem): string {
  return 'orca-expanded-' + JSON.stringify([accountIdentity, deviceId, item.message?.sessionId ?? '',
    item.key, item.orcaCard?.variant ?? '']);
}

function assistantDisplayBody(message: RemoteMessage): string {
  return stripGoalVerdictBlock(contentPreview(message.content));
}

export function isRenderContinuation(message: RemoteMessage | undefined): boolean {
  if (message === undefined || message.role !== 'user') return false;
  if (message.agentMeta['autoResume'] === true || message.systemCardType === 'auto-resume') return true;
  const record = renderRecord(message.content);
  const text = readStr(record, 'text')
    || (typeof message.content === 'string' ? message.content as string : '');
  return isContinuationText(text);
}

function isWorkRunUserBoundary(item: RenderItem): boolean {
  if (item.type !== 'message') return false;
  const messageItem = item as RenderMessageItem;
  return messageItem.orcaCard?.variant !== 'report'
    && readStr(messageItem.message?.agentMeta, 'delivery') !== 'steer'
    && (messageItem.kind === 'user' || messageItem.message?.role === 'user');
}

/** thinking 折叠块。 */
export class RenderThinkingItem extends RenderItem {
  body: string = '';
  mdBlocks: MdBlock[] = [];
  /** 思考时长 ms（落库 content.durationMs）。 */
  /** -1 = 上游没有提供时长（0 仍代表极短思考）。 */
  durationMs: number = -1;
  /** 已隐藏（redacted，无明文）。 */
  redacted: boolean = false;
  /** 落库时间 ISO（work_group 时长计算用）。 */
  createdAt: string = '';
  hostHasRunningTools: boolean = false;
}

export class ThinkingPresentation {
  body: string = '';
  durationMs: number = -1;
  redacted: boolean = false;
  startedAt: string = '';
}

export function parseThinkingPresentation(message: RemoteMessage): ThinkingPresentation | null {
  const out = new ThinkingPresentation();
  out.startedAt = message.createdAt;
  if (typeof message.content === 'string') {
    out.body = message.content;
    return out.body.trim().length > 0 ? out : null;
  }
  if (message.content === undefined || message.content === null
    || typeof message.content !== 'object' || Array.isArray(message.content)) return null;
  const record = message.content as Record<string, Object>;
  const text = record['text'];
  const thinking = record['thinking'];
  out.body = typeof text === 'string' ? text as string
    : typeof thinking === 'string' ? thinking as string : '';
  const duration = record['durationMs'];
  if (typeof duration === 'number' && Number.isFinite(duration)) out.durationMs = Math.max(0, duration);
  out.redacted = record['isRedacted'] === true;
  if (!out.redacted && out.body.trim().length === 0 && out.durationMs <= 0
    && Object.keys(readObj(message.agentMeta, 'historyWork')).length === 0) return null;
  let finishedAtMs = 0;
  const finishedAt = readObj(message.agentMeta, 'historyWork')['endedAtMs'] ?? record['finishedAt'];
  if (typeof finishedAt === 'number' && Number.isFinite(finishedAt)) finishedAtMs = finishedAt;
  else if (typeof finishedAt === 'string') finishedAtMs = Date.parse(finishedAt as string);
  if (!Number.isFinite(finishedAtMs) || finishedAtMs <= 0) finishedAtMs = Date.parse(message.createdAt);
  if (out.durationMs >= 0 && Number.isFinite(finishedAtMs) && finishedAtMs > 0) {
    out.startedAt = new Date(Math.max(0, finishedAtMs - out.durationMs)).toISOString();
  }
  return out;
}

export function turnFinalAssistantIds(
  messages: RemoteMessage[],
  isSessionStreaming: boolean,
): Set<string> {
  const result = new Set<string>();
  const suppressTailFinalAssistant = isSessionStreaming && hasActiveLoadedTail(messages);
  let candidate = '';
  let sealed: string[] = [];
  const settleTurn = (): void => {
    if (sealed.length > 0) sealed.forEach((id: string): void => { result.add(id); });
    else if (candidate.length > 0) result.add(candidate);
  };
  for (let i = 0; i < messages.length; i++) {
    const message = messages[i];
    if (isTurnUserBoundary(message)) {
      settleTurn();
      candidate = '';
      sealed = [];
      continue;
    }
    if (message.role !== 'assistant' || message.systemCardType.length > 0
      || isSubagentChildRow(message)
      || assistantDisplayBody(message).trim().length === 0) continue;
    candidate = message.id.length > 0 ? message.id : message.clientId;
    if (message.turnCompleted && candidate.length > 0) sealed.push(candidate);
  }
  if (!suppressTailFinalAssistant) settleTurn();
  return result;
}

function isSubagentChildRow(message: RemoteMessage): boolean {
  return readStr(message.agentMeta, 'parentUuid').length > 0;
}

/**
 * maker/session 的 running 可能先于新 user 行到达；必须看“已加载尾部”是否真的活动，
 * 否则上一轮已完成回答的操作行会在发送瞬间闪退。
 */
function hasActiveLoadedTail(messages: RemoteMessage[]): boolean {
  let lastUserIndex = -1;
  for (let i = messages.length - 1; i >= 0; i--) {
    if (isTurnUserBoundary(messages[i])) {
      lastUserIndex = i;
      break;
    }
  }
  const tailStart = lastUserIndex + 1;
  if (tailStart >= messages.length) return lastUserIndex >= 0;
  for (let i = tailStart; i < messages.length; i++) {
    if (messages[i].isStreaming) return true;
  }

  const settledUseIds = new Set<string>();
  for (let i = tailStart; i < messages.length; i++) {
    if (messages[i].role !== 'tool_result') continue;
    const useId = toolResultUseId(messages[i]);
    if (useId.length > 0) settledUseIds.add(useId);
  }
  for (let i = tailStart; i < messages.length; i++) {
    if (messages[i].role !== 'tool_use') continue;
    const useId = rawToolUseId(messages[i]);
    let settled = useId.length > 0 && settledUseIds.has(useId);
    if (!settled && i + 1 < messages.length && messages[i + 1].role === 'tool_result') {
      const adjacentUseId = toolResultUseId(messages[i + 1]);
      settled = useId.length === 0 || adjacentUseId.length === 0 || adjacentUseId === useId;
    }
    if (settled) continue;
    let answeredAfter = false;
    for (let j = i + 1; j < messages.length; j++) {
      if (messages[j].role === 'assistant' && !messages[j].isStreaming
        && contentPreview(messages[j].content).trim().length > 0) {
        answeredAfter = true;
        break;
      }
    }
    if (!answeredAfter) return true;
  }

  // 本地 system card 可能追加在已完成回答之后；跳过它再判断真正的内容尾部。
  for (let i = messages.length - 1; i >= tailStart; i--) {
    const message = messages[i];
    if (message.role === 'system' || message.systemCardType.length > 0) continue;
    if (message.role !== 'assistant' || contentPreview(message.content).trim().length === 0
      || isSubagentChildRow(message) || message.liveProjection) return true;
    if (message.turnCompleted) return false;
    for (let j = tailStart; j < messages.length; j++) {
      const other = messages[j];
      if (j !== i && other.role === 'assistant' && other.turnCompleted && !isSubagentChildRow(other)) return true;
    }
    return false;
  }
  return false;
}

function isTurnUserBoundary(message: RemoteMessage): boolean {
  return message.role === 'user' && message.systemCardType.length === 0
    && !message.isSyntheticTrigger && !message.presentedAsAgent
    && readStr(message.agentMeta, 'delivery') !== 'steer'
    && !isSubagentChildRow(message)
    && projectOrcaPersistedMessage(message)?.variant !== 'report';
}

/** 计划归属只把用户真正开启的新一轮视作边界；续跑、Hook、steer 与子代理行都属于原轮。 */
function isPlanUserBoundary(message: RemoteMessage): boolean {
  return message.role === 'user' && !isSyntheticPlanRow(message);
}

function isSyntheticPlanRow(message: RemoteMessage): boolean {
  return message.isSyntheticTrigger || message.presentedAsAgent || message.automationOrigin
    || readStr(message.agentMeta, 'delivery') === 'steer'
    || Object.keys(readObj(message.agentMeta, 'hookSource')).length > 0
    || hasSubagentPlanOwner(message);
}

/** 旧转录也把普通链边放进 parentUuid；只认 SDK/tool-use id 形态，避免误伤历史顶层计划。 */
function hasSubagentPlanOwner(message: RemoteMessage): boolean {
  const explicit = readStr(message.agentMeta, 'parentToolUseId')
    || readStr(message.agentMeta, 'parent_tool_use_id');
  if (explicit.length > 0) {
    return !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu.test(explicit.trim());
  }
  const parent = readStr(message.agentMeta, 'parentUuid').trim();
  // SDK tool-use id，含 HY4 的 chatcmpl-tool-*。
  return /^(?:(?:toolu|call)[_-]|chatcmpl-tool-)/iu.test(parent)
    || /^[A-Za-z][A-Za-z0-9_-]*_x*\d+(?:_dup\d+)?$/u.test(parent);
}

/** 单个工具调用（含配对结果）。 */
export class RenderToolItem {
  hints: ToolPresentationHints = new ToolPresentationHints();
  seq: number = 0;
  toolUseId: string = '';
  toolName: string = '';
  /** 完整 input JSON（todo/plan 解析用）。 */
  inputRaw: string = '';
  /** input 摘要（JSON 或文本）。 */
  inputText: string = '';
  /** 配对 result 的预览文本；空 = 未到达（running）。 */
  resultText: string = '';
  hasResult: boolean = false;
  /** result 明确表示失败；settled 不等于成功。 */
  hasError: boolean = false;
  /** 精确 tool_result 的落库时间；邻接兜底不伪造结束时间。 */
  settledAt: string = '';
  /** 配对 tool_result 中可直接展示的托管图片。 */
  media: RemoteImageRef[] = [];
  /** 视频、音频和图片的统一媒体描述；images 字段继续保留兼容旧视图。 */
  richMedia: RenderMediaPayload[] = [];
  /** 工具原生过程媒体（cindy_process_media 信封）；留在本工具步骤内，不升级为交付媒体。 */
  processMedia: ProcessMediaRef[] = [];
  /** Host 签发的生图交付失败记录；非空时可重试交付已有图片。 */
  failedImageDeliveryId: string = '';
  /** Edit / MultiEdit / Write 的结构化变更预览。 */
  diff: RenderDiffPayload | null = null;
  /** 调用发起时间 ISO（work_group 时长计算用）。 */
  createdAt: string = '';
  /** originating tool_use 上的 Desktop 持久终态。 */
  agentTaskStatus: string = '';
}

/** 连续工具调用聚合块。 */
export class RenderToolGroupItem extends RenderItem {
  tools: RenderToolItem[] = [];
}

/** 工具产出的独立图片媒体项；与 tool_group 分离，避免生成结果被折叠。 */
export class RenderToolMediaItem extends RenderItem {
  cardIds: string[] = [];
  cardImages: Map<string, string[]> = new Map();
  tools: RenderToolItem[] = [];
  images: RemoteImageRef[] = [];
  media: RenderMediaPayload[] = [];
  files: DeliveredFile[] = [];
}

/** Task / Agent / subagent / collab:* 的独立任务卡。 */
export class RenderAgentTaskItem extends RenderItem {
  tool: RenderToolItem | null = null;
  update: AgentTaskUpdate | null = null;
  createdAt: string = '';
}

/** Claude Agent parentUuid 递归组；最大五层，异常桶回退平铺。 */
export class RenderSubagentGroupItem extends RenderItem {
  provider: string = 'claude-code';
  runAlias: string = '';
  children: RenderItem[] = [];
  description: string = '';
  subagentType: string = '';
  summary: string = '';
  status: string = 'completed';
  durationMs: number = -1;
  update: AgentTaskUpdate | null = null;
}

export class RenderTodoItem {
  seq: number = 0;
  content: string = '';
  status: string = 'pending'; // 'pending' | 'in_progress' | 'completed'
}

/** 计划/待办卡。 */
export class RenderTodoCardItem extends RenderItem {
  todos: RenderTodoItem[] = [];
  /** 仅当前活动 turn 的计划为 true；历史遗留 in_progress 不应持续旋转。 */
  isStreaming: boolean = false;
}

/** 状态变化不进入签名；计划正文相同的快照可复用同一交互状态。 */
export function todoCardContentSignature(item: RenderTodoCardItem): string {
  const parts: string[] = [`${item.todos.length}`];
  for (let i = 0; i < item.todos.length; i++) parts.push(item.todos[i].content.trim());
  return parts.join('\u001f');
}

/** 同签名卡片从列表尾部数的相对序号；prepend 更早轮次后保持不变。 */
export function todoCardRankFromTail(
  cards: RenderTodoCardItem[],
  targetKey: string,
): number {
  let signature = '';
  for (let i = 0; i < cards.length; i++) {
    if (cards[i].key === targetKey) {
      signature = todoCardContentSignature(cards[i]);
      break;
    }
  }
  if (signature.length === 0) return 0;
  let rank = 0;
  for (let i = cards.length - 1; i >= 0; i--) {
    if (todoCardContentSignature(cards[i]) !== signature) continue;
    if (cards[i].key === targetKey) return rank;
    rank += 1;
  }
  return 0;
}

/** 在新列表中找到相同签名、相同尾部相对序号的卡片。 */
export function todoCardIndexAtRankFromTail(
  cards: RenderTodoCardItem[],
  signature: string,
  rank: number,
): number {
  let currentRank = 0;
  for (let i = cards.length - 1; i >= 0; i--) {
    if (todoCardContentSignature(cards[i]) !== signature) continue;
    if (currentRank === rank) return i;
    currentRank += 1;
  }
  return -1;
}

/** 工作过程聚合块（thinking / tool_group / todo 收进折叠面板，对齐 iOS work_group）。 */
export class RenderWorkGroupItem extends RenderItem {
  children: RenderItem[] = [];
  /** 工作过程时长 ms；-1 表示无法从历史时间戳计算。 */
  durationMs: number = -1;
  /** 首条真实活动的 Epoch ms；活动中的工作组用它驱动实时计时。 */
  startedAtMs: number = -1;
  /** 是否属于流式中的活动段（决定收起态是否显示活动预览）。 */
  isStreaming: boolean = false;
  hasRunningTools: boolean = false;
}

// ─── 工具函数 ────────────────────────────────────────────────────────────────

const ASYNC_QUESTION_LATE_CONTEXT = '\n\n<cindy_question_context>\nThis is a delayed answer to an earlier question. Check the current task state and whether the question still applies before acting; do not repeat work already completed. This context is added by Cindy, not part of the user\'s answer or new authorization.\n</cindy_question_context>';

/** 旧回复行可能只存了给模型的原生格式；历史气泡显示题目和答案。 */
export function asyncQuestionReplyDisplayText(raw: string): string {
  const text = raw.endsWith(ASYNC_QUESTION_LATE_CONTEXT) ? raw.slice(0, -ASYNC_QUESTION_LATE_CONTEXT.length) : raw;
  return nativeQuestionReplyDisplayText(text) ?? text;
}

export function codexImportUserDisplayText(clientId: string, raw: string): string {
  if (!clientId.startsWith('import:imp-codex-') && !clientId.startsWith('codex-import:')) return raw;
  const text = raw.endsWith(ASYNC_QUESTION_LATE_CONTEXT) ? raw.slice(0, -ASYNC_QUESTION_LATE_CONTEXT.length) : raw;
  return nativeQuestionReplyDisplayText(text) ?? raw;
}

function nativeQuestionReplyDisplayText(text: string): string | null {
  const open = '<send_user_message_question_reply>\n';
  const close = '\n</send_user_message_question_reply>';
  if (!text.startsWith(open) || !text.endsWith(close)) return null;
  try {
    const parsed = JSON.parse(text.slice(open.length, -close.length)) as Object;
    if (!Array.isArray(parsed)) return null;
    const lines: string[] = [];
    for (const value of parsed as Object[]) {
      if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
      const row = value as Record<string, Object>;
      if (typeof row['question'] !== 'string' || typeof row['answer'] !== 'string') return null;
      const quoted = (row['question'] as string).split('\n').map((part: string) => `> ${part}`).join('\n');
      const answer = row['answer'] as string;
      lines.push(answer.length > 0 ? `${quoted}\n\n${answer}` : quoted);
    }
    return lines.length > 0 ? lines.join('\n\n') : null;
  } catch (_error) { return null; }
}

/** content → 预览文本（对齐 messageContentToPreview）。 */
export function contentPreview(content: Object | undefined): string {
  if (content === undefined) {
    return '';
  }
  if (typeof content === 'string') {
    const compacted = toolResultCompactionPreview(content);
    return compacted.length > 0 ? compacted : sanitizeInternalOutput(content);
  }
  if (Array.isArray(content)) {
    const parts: string[] = [];
    const list: Object[] = content as Object[];
    for (let i = 0; i < list.length; i++) {
      const p = contentPreview(list[i]);
      if (p.length > 0) {
        parts.push(p);
      }
    }
    return parts.join('\n');
  }
  if (typeof content === 'object') {
    const record = content as Record<string, Object>;
    const compacted = toolResultCompactionPreview(content);
    if (compacted.length > 0) return compacted;
    // Object-form results carry the same explicit process-media envelope as JSON strings.
    // Keep its fields until readToolResult extracts the media and unwraps the text.
    if (Array.isArray(record['cindy_process_media']) || hasToolResultDeliveryFields(record)) {
      return sanitizeInternalOutput(JSON.stringify(content));
    }
    const kind = readStr(record, 'kind');
    const type = readStr(record, 'type');
    if (kind === 'thinking' || type === 'thinking') {
      // 落库格式 { kind:'thinking', text, durationMs } 或 SDK 格式 { type:'thinking', thinking }。
      const text = readStr(record, 'text');
      if (text.length > 0) return sanitizeInternalOutput(text);
      const thinking = readStr(record, 'thinking');
      if (thinking.length > 0) return sanitizeInternalOutput(thinking);
      return '';
    }
    if (type === 'text') {
      const text = readStr(record, 'text');
      if (text.length > 0) return sanitizeInternalOutput(text);
    }
    const text = readStr(record, 'text');
    if (text.length > 0) return sanitizeInternalOutput(text);
    const inner = readStr(record, 'content');
    if (inner.length > 0) return sanitizeInternalOutput(inner);
    return sanitizeInternalOutput(JSON.stringify(content));
  }
  return '';
}

/** 解析结果：tool_use 消息的结构化提取。 */
export class ToolUseInfo {
  deliveryToolName: string = '';
  hints: ToolPresentationHints = new ToolPresentationHints();
  toolUseId: string = '';
  toolName: string = '';
  /** 完整 input JSON（todo/plan 解析用，不截断）。 */
  inputRaw: string = '';
  /** 摘要（仅显示用）。 */
  inputText: string = '';
}

/** 解析 tool_use 消息。 */
export function parseToolUse(message: RemoteMessage): ToolUseInfo {
  const content = message.content;
  const info = new ToolUseInfo();
  info.toolUseId = message.toolUseId;
  info.hints = toolPresentationHints(content);
  let input: Object | undefined = undefined;
  if (content !== undefined && typeof content === 'object' && !Array.isArray(content)) {
    const record = content as Record<string, Object>;
    if (info.toolUseId.length === 0) {
      info.toolUseId = readStr(record, 'toolUseId');
    }
    info.toolName = readStr(record, 'toolName');
    info.deliveryToolName = readStr(record, 'mcpToolName') || info.toolName;
    input = readAny(record, 'input');
    if (info.deliveryToolName === 'cindy_mcp_call_tool') {
      const gateway = readObj(record, 'input');
      const server = readStr(gateway, 'server');
      const tool = readStr(gateway, 'tool');
      if (server && tool) info.deliveryToolName = `mcp:${server}:${tool}`;
    }
  }
  // 兼容旧 Harmony live projection 把 input 预先 JSON.stringify 后再塞回 content
  // 的双重编码。结构化字段恢复后，人话摘要才能读取 description/commandActions。
  if (typeof input === 'string') {
    const encoded = (input as string).trim();
    if (encoded.length > 0) {
      try {
        input = JSON.parse(encoded) as Object;
      } catch (e) {
        // 第三方工具确实可能使用字符串 input；保持原值走通用回退。
      }
    }
  }
  if (input !== undefined) {
    info.inputRaw = JSON.stringify(input);
  }
  info.inputText = input === undefined ? '' : summarizeJson(input);
  return info;
}

/** 解析 tool_result 消息，返回其归属的 toolUseId（无则空）。 */
export function toolResultUseId(message: RemoteMessage): string {
  if (message.toolUseId.length > 0) {
    return message.toolUseId;
  }
  const content = message.content;
  if (content !== undefined && typeof content === 'object' && !Array.isArray(content)) {
    const record = content as Record<string, Object>;
    const inner = readStr(record, 'toolUseId');
    if (inner.length > 0) {
      return inner;
    }
  }
  return '';
}

function isContentOutputToolName(toolName: string): boolean {
  const normalized = toolName.toLowerCase();
  return normalized === 'read' || normalized === 'glob' || normalized === 'grep'
    || normalized === 'search' || normalized === 'webfetch' || normalized === 'websearch'
    || normalized === 'file_read' || normalized === 'read_file' || normalized === 'list_files'
    || normalized.startsWith('mcp__') || normalized.startsWith('mcp:');
}

function hasStructuredToolFailure(record: Record<string, Object>): boolean {
  if (record['ok'] === false || record['success'] === false || record['isError'] === true
    || record['is_error'] === true) return true;
  const status = readStr(record, 'status').toLowerCase();
  if (status === 'error' || status === 'failed' || status === 'failure') return true;
  for (const key of ['error', 'errors', 'exception', 'stderr']) {
    const value = record[key];
    if (typeof value === 'string' ? value.trim().length > 0
      : Array.isArray(value) ? value.length > 0 : value !== undefined && value !== null) return true;
  }
  return false;
}

function toolFailureClassificationName(tool: ToolUseInfo): string {
  if (tool.hints.machineName) return 'mcp__' + tool.hints.machineName;
  if (tool.hints.kind === 'read') return 'Read';
  if (tool.hints.kind === 'search') return 'Grep';
  return tool.toolName;
}

export function toolResultHasError(message: RemoteMessage, toolName: string = ''): boolean {
  const content = message.content;
  if (parseToolResultCompactionMarker(content) !== null) return false;
  if (content !== undefined && typeof content === 'object' && !Array.isArray(content)
    && hasStructuredToolFailure(content as Record<string, Object>)) return true;
  const text = contentPreview(content).trim();
  if (text.length === 0) return false;
  if (text.startsWith('{')) {
    // Text results may contain JSON; malformed JSON is ordinary output, not a failure signal.
    let parsed: Object | undefined;
    try { parsed = JSON.parse(text) as Object; } catch (_) { parsed = undefined; }
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)
      && hasStructuredToolFailure(parsed as Record<string, Object>)) return true;
  }
  if (text.includes('<tool_use_error>')) return true;
  const firstLine = text.split('\n', 1)[0].trim();
  if (/^(error\b|mcp error(?:\s+-?\d+)?[：:]|request failed\b|failed to \S|enoent\b|eacces\b|permission denied\b|错误[：:]|(读取|搜索|请求|抓取)失败|无法(读取|访问|打开|获取))/i.test(firstLine)) return true;
  return !isContentOutputToolName(toolName) && (/^exit code:? ?[1-9]/im.test(text) || /^failed$/i.test(text));
}

/** 连续工具内部也要按历史空洞切组，不能等到遇到非工具消息才 flush。 */
export function shouldSplitToolGroup(previousEndAt: string, nextCreatedAt: string): boolean {
  const previous = Date.parse(previousEndAt);
  const next = Date.parse(nextCreatedAt);
  return Number.isFinite(previous) && Number.isFinite(next)
    && next - previous > 30 * 60 * 1000;
}

/** 从 tool_result JSON 提取生成图片；只接受 Desktop 媒体托管 scheme。 */
function extractToolResultImages(content: string): RemoteImageRef[] {
  if (content.length === 0
    || (!content.includes('xdt_image_url') && !content.includes('xdt_media_produced'))) {
    return [];
  }
  let parsed: Object;
  try {
    parsed = JSON.parse(content) as Object;
  } catch (e) {
    return [];
  }
  if (parsed === undefined || parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return [];
  }
  const record = parsed as Record<string, Object>;
  if (record['_xdt_render_image'] === false) return [];
  const out: RemoteImageRef[] = [];
  const seen = new Set<string>();
  const push = (url: string, title: string = ''): void => {
    if ((!url.startsWith('xdt-image://') && !url.startsWith('cindy-media://'))
      || seen.has(url)) return;
    seen.add(url);
    const ref = new RemoteImageRef();
    ref.url = url;
    ref.originalName = title;
    if (record['xdt_images_in_card'] === true) ref.cardId = readStr(record, 'xdt_anchor_card_id');
    out.push(ref);
  };
  const single = record['xdt_image_url'];
  if (typeof single === 'string') push(single);
  const many = record['xdt_image_urls'];
  if (Array.isArray(many)) {
    const list: Object[] = many as Object[];
    for (let i = 0; i < list.length; i++) {
      if (typeof list[i] === 'string') push(list[i] as string);
    }
  }
  const produced = record['xdt_media_produced'];
  if (Array.isArray(produced)) {
    const list: Object[] = produced as Object[];
    for (let i = 0; i < list.length; i++) {
      const raw = list[i];
      if (typeof raw === 'string') {
        push(raw as string);
      } else if (raw !== undefined && typeof raw === 'object' && !Array.isArray(raw)) {
        const media = raw as Record<string, Object>;
        const url = readStr(media, 'url').length > 0
          ? readStr(media, 'url')
          : readStr(media, 'xdt_image_url');
        push(url, readStr(media, 'title'));
      }
    }
  }
  return out;
}

/** 判断工具调用是否是 todo 载体（TodoWrite / update_plan / Task*）。 */
export function isPlanTool(toolName: string): boolean {
  return toolName === 'TodoWrite'
    || toolName === 'update_plan'
    || toolName === 'TaskCreate'
    || toolName === 'TaskUpdate'
    || toolName === 'TaskList'
    || toolName === 'TaskGet';
}

/** 从 tool input 提取 todos（对齐 extractTodos / extractPlanTodos 的语义子集）。 */
export function extractTodos(toolName: string, inputText: string): RenderTodoItem[] | null {
  let parsed: Object | undefined;
  try {
    parsed = JSON.parse(inputText) as Object;
  } catch (e) {
    return null;
  }
  if (parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return null;
  }
  const input = parsed as Record<string, Object>;
  const todos = input['todos'];
  if (Array.isArray(todos)) {
    return parseStructuredTodos(todos as Object[]);
  }
  // Codex update_plan 的结构化形态：新版本使用 plan，部分版本使用 items。
  // 之前 Harmony 只认 TodoWrite.todos / update_plan.text，导致 iOS/Desktop
  // 能看到的“2/3 · …”步骤卡在这里被静默丢掉。
  const structured = input['items'];
  if (Array.isArray(structured)) {
    return parseStructuredTodos(structured as Object[]);
  }
  const plan = input['plan'];
  if (Array.isArray(plan)) {
    return parseStructuredTodos(plan as Object[]);
  }
  // update_plan 的 text 形态（按行拆 pending 列表）。
  if (toolName === 'update_plan') {
    const text = readStr(input, 'text');
    if (text.trim().length === 0) {
      return null;
    }
    const lines = text.split('\n');
    const out: RenderTodoItem[] = [];
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const todo = new RenderTodoItem();
      todo.content = line
        .replace(/^\s*[-*•\d.)\s]+/, '')
        .replace(/^\s*\[[ xX-]\]\s+/, '');
      todo.status = i === 0 ? 'in_progress' : 'pending';
      out.push(todo);
    }
    return out.length > 0 ? out : null;
  }
  return null;
}

/** 解析 update_plan.items / update_plan.plan 的结构化步骤。 */
function parseStructuredTodos(list: Object[]): RenderTodoItem[] | null {
  const out: RenderTodoItem[] = [];
  for (let i = 0; i < list.length; i++) {
    const item = list[i];
    if (item === undefined || item === null || typeof item !== 'object' || Array.isArray(item)) {
      continue;
    }
    const record = item as Record<string, Object>;
    const todo = new RenderTodoItem();
    const rawStatus = readStr(record, 'status');
    if (rawStatus === 'completed' || rawStatus === 'pending') {
      todo.status = rawStatus;
    } else if (rawStatus === 'in_progress' || rawStatus === 'inProgress' || rawStatus === 'running') {
      todo.status = 'in_progress';
    } else {
      todo.status = 'pending';
    }
    todo.content = firstTodoText(record, 'content');
    if (todo.content.length === 0) todo.content = firstTodoText(record, 'text');
    if (todo.content.length === 0) todo.content = firstTodoText(record, 'step');
    if (todo.content.length === 0) todo.content = firstTodoText(record, 'title');
    if (todo.content.length > 0) out.push(todo);
  }
  return out.length > 0 ? out : null;
}

function firstTodoText(record: Record<string, Object>, key: string): string {
  const value = record[key];
  return typeof value === 'string' ? value.trim() : '';
}

export class TodoPlanInsertion {
  key: string = '';
  todos: RenderTodoItem[] = [];
}

class TodoPlanSession {
  todos: RenderTodoItem[] = [];
  firstIndex: number = -1;
  lastIndex: number = -1;
  source: string = '';
  /** 该 session 首条计划调用之前最近一条用户消息的下标（turn 所有权锚点）。 */
  userBoundaryIndex: number = -1;
}

function planSource(toolName: string): string {
  if (toolName === 'TodoWrite') return 'todo';
  if (toolName === 'update_plan') return 'codex';
  if (toolName === 'TaskCreate' || toolName === 'TaskUpdate'
    || toolName === 'TaskList' || toolName === 'TaskGet') return 'task';
  return '';
}

function planMessageKey(message: RemoteMessage, index: number): string {
  if (message.clientId.length > 0) return message.clientId;
  if (message.id.length > 0) return message.id;
  if (message.toolUseId.length > 0) return message.toolUseId;
  return `${message.createdAt}-${index}`;
}

export function planRowSealed(message: RemoteMessage | undefined): boolean {
  if (message === undefined) return false;
  if (message.terminalPlanSnapshot) return true;
  let content: Record<string, Object> = {};
  if (message.content !== undefined && typeof message.content === 'object'
    && !Array.isArray(message.content)) content = message.content as Record<string, Object>;
  return content['terminalPlanSnapshot'] === true;
}

export function planRowTurnFailed(message: RemoteMessage | undefined): boolean {
  if (message === undefined) return false;
  if (message.hasTurnCompleted && !message.turnCompleted) return true;
  let content: Record<string, Object> = {};
  if (message.content !== undefined && typeof message.content === 'object'
    && !Array.isArray(message.content)) content = message.content as Record<string, Object>;
  return content['turnCompleted'] === false;
}

/** Codex done 的权威计划快照与终态印记；取消优先于 completed。 */
export function applyCodexPlanSnapshotOnDone(
  messages: RemoteMessage[],
  snapshot: Object | undefined,
  turnId: string,
  terminalStatus: string,
  planUpdatedAtMs: number,
  cancelled: boolean,
  preserveTerminalStamp: boolean = false,
): boolean {
  const authoritative = Array.isArray(snapshot) ? snapshot as Object[] : null;
  const success = terminalStatus === 'completed' && !cancelled;
  const expectedUseId = turnId.length > 0 ? `plan:${turnId}` : '';
  for (let i = messages.length - 1; i >= 0; i--) {
    const message = messages[i];
    if (message.role !== 'tool_use') continue;
    const tool = parseToolUse(message);
    if (tool.toolName !== 'update_plan') continue;
    if (expectedUseId.length > 0 && tool.toolUseId !== expectedUseId) continue;
    if (message.content === undefined || typeof message.content !== 'object'
      || Array.isArray(message.content)) continue;
    const content = message.content as Record<string, Object>;
    const input = readObj(content, 'input');
    if (!Array.isArray(input['plan'])) continue;
    if (preserveTerminalStamp && (message.terminalPlanSnapshot || content['terminalPlanSnapshot'] === true
      || (message.hasTurnCompleted && !message.turnCompleted) || content['turnCompleted'] === false)) return false;
    if (authoritative !== null) input['plan'] = authoritative;
    content['input'] = input;
    if (turnId.length > 0 && success) {
      message.terminalPlanSnapshot = true;
      content['terminalPlanSnapshot'] = true;
      if (planUpdatedAtMs > 0) {
        message.terminalPlanAtMs = planUpdatedAtMs;
        content['terminalPlanAtMs'] = planUpdatedAtMs;
      }
    } else if (turnId.length > 0) {
      message.hasTurnCompleted = true;
      message.turnCompleted = false;
      content['turnCompleted'] = false;
    }
    message.content = content;
    return true;
  }
  return false;
}

/** terminal error 无 done 时，只给当前 turn 内最近的 Codex 计划写失败印记。 */
export function markCodexPlanTurnFailed(messages: RemoteMessage[]): boolean {
  for (let i = messages.length - 1; i >= 0; i--) {
    const message = messages[i];
    if (isPlanUserBoundary(message)) return false;
    if (message.role !== 'tool_use') continue;
    const tool = parseToolUse(message);
    if (tool.toolName !== 'update_plan') continue;
    if (planRowSealed(message) || planRowTurnFailed(message)) return false;
    message.hasTurnCompleted = true;
    message.turnCompleted = false;
    if (message.content !== undefined && typeof message.content === 'object'
      && !Array.isArray(message.content)) {
      const content = message.content as Record<string, Object>;
      content['turnCompleted'] = false;
      message.content = content;
    }
    return true;
  }
  return false;
}

function taskRecord(value: Object | undefined): Record<string, Object> | null {
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) return null;
  return value as Record<string, Object>;
}

function firstTaskString(record: Record<string, Object> | null, keys: string[]): string {
  if (record === null) return '';
  for (let i = 0; i < keys.length; i++) {
    const value = record[keys[i]];
    if (typeof value === 'string' && (value as string).trim().length > 0) return (value as string).trim();
  }
  return '';
}

function taskId(record: Record<string, Object> | null): string {
  return firstTaskString(record, ['taskId', 'task_id', 'id']);
}

function taskContent(record: Record<string, Object> | null): string {
  return firstTaskString(record,
    ['subject', 'content', 'description', 'activeForm', 'active_form', 'title', 'text']);
}

function normalizedTaskStatus(value: Object | undefined): string {
  if (typeof value !== 'string') return '';
  const status = (value as string).trim().toLowerCase();
  if (status === 'completed' || status === 'done' || status === 'success') return 'completed';
  if (status === 'in_progress' || status === 'inprogress' || status === 'running' || status === 'active') {
    return 'in_progress';
  }
  if (status === 'pending' || status === 'queued' || status === 'todo') return 'pending';
  if (status === 'deleted' || status === 'removed') return 'deleted';
  return '';
}

function parseTaskCreatedLine(line: string): Record<string, Object> | null {
  const match = /^Task\s+#([^\s]+)\s+created successfully:\s*(.+)$/i.exec(line.trim());
  if (match === null || match.length < 3) return null;
  const out: Record<string, Object> = {};
  out['id'] = match[1];
  out['status'] = 'pending';
  out['subject'] = match[2].trim();
  return out;
}

function parseTaskSnapshotLine(line: string): Record<string, Object> | null {
  const match = /^#([^\s]+)\s+\[([^\]]+)\]\s+(.+)$/.exec(line.trim());
  if (match === null || match.length < 4) return null;
  let subject = match[3].trim();
  const trailingMeta = subject.lastIndexOf(' [');
  if (trailingMeta > 0 && subject.endsWith(']')) subject = subject.slice(0, trailingMeta).trim();
  if (subject.length === 0) return null;
  const out: Record<string, Object> = {};
  out['id'] = match[1];
  out['status'] = match[2];
  out['subject'] = subject;
  return out;
}

function taskRecordsFromResult(resultText: string): Array<Record<string, Object>> {
  const out: Array<Record<string, Object>> = [];
  if (resultText.trim().length === 0) return out;
  try {
    const parsed = JSON.parse(resultText) as Object;
    const record = taskRecord(parsed);
    if (record !== null) {
      const tasks = record['tasks'];
      if (Array.isArray(tasks)) {
        const list = tasks as Object[];
        for (let i = 0; i < list.length; i++) {
          const task = taskRecord(list[i]);
          if (task !== null) out.push(task);
        }
        return out;
      }
      const one = taskRecord(record['task']);
      if (one !== null) return [one];
      if (taskId(record).length > 0 || taskContent(record).length > 0) return [record];
    }
  } catch (e) {
    // Claude Task 工具的旧结果是人类可读文本，继续按行解析。
  }
  const lines = resultText.replace(/\r\n/g, '\n').split('\n');
  for (let i = 0; i < lines.length; i++) {
    const created = parseTaskCreatedLine(lines[i]);
    if (created !== null) {
      out.push(created);
      continue;
    }
    const snapshot = parseTaskSnapshotLine(lines[i]);
    if (snapshot !== null) out.push(snapshot);
  }
  return out;
}

function taskListResultIsAuthoritative(resultText: string): boolean {
  if (resultText.trim().length === 0) return false;
  try {
    const record = taskRecord(JSON.parse(resultText) as Object);
    return record !== null && Array.isArray(record['tasks']);
  } catch (e) {
    return false;
  }
}

function currentTaskTodos(taskState: Map<string, RenderTodoItem>): RenderTodoItem[] | null {
  const out: RenderTodoItem[] = [];
  taskState.forEach((todo: RenderTodoItem) => {
    if (todo.content.trim().length > 0) out.push(todo);
  });
  return out.length > 0 ? out : null;
}

function taskToolTargetsExistingTask(
  toolName: string,
  input: Record<string, Object> | null,
  resultText: string,
  taskState: Map<string, RenderTodoItem>,
): boolean {
  if (toolName === 'TaskCreate') return false;
  const resultTasks = taskRecordsFromResult(resultText);
  const directId = taskId(input);
  if (directId.length > 0 && taskState.has(directId)) return true;
  for (let i = 0; i < resultTasks.length; i++) {
    const id = taskId(resultTasks[i]);
    if (id.length > 0 && taskState.has(id)) return true;
  }
  return false;
}

function applyTaskPlanTool(
  taskState: Map<string, RenderTodoItem>,
  message: RemoteMessage,
  toolName: string,
  input: Record<string, Object> | null,
  resultText: string,
): RenderTodoItem[] | null {
  const resultTasks = taskRecordsFromResult(resultText);
  if (toolName === 'TaskList') {
    if (resultTasks.length === 0) {
      if (taskListResultIsAuthoritative(resultText)) {
        taskState.clear();
        return null;
      }
      return currentTaskTodos(taskState);
    }
    const previous = new Map<string, RenderTodoItem>(taskState);
    taskState.clear();
    for (let i = 0; i < resultTasks.length; i++) {
      const record = resultTasks[i];
      const id = taskId(record);
      if (id.length === 0) continue;
      const status = normalizedTaskStatus(record['status']);
      if (status === 'deleted') continue;
      const existing = previous.get(id);
      const content = taskContent(record) || existing?.content || '';
      if (content.length === 0) continue;
      const todo = new RenderTodoItem();
      todo.content = content;
      todo.status = status.length > 0 ? status : (existing?.status ?? 'pending');
      taskState.set(id, todo);
    }
    return currentTaskTodos(taskState);
  }

  const resultTask = resultTasks.length > 0 ? resultTasks[0] : null;
  if (toolName === 'TaskCreate') {
    const id = taskId(resultTask) || taskId(input)
      || `task-create:${message.toolUseId.length > 0 ? message.toolUseId : message.id}`;
    const content = taskContent(input) || taskContent(resultTask);
    if (content.length === 0) return currentTaskTodos(taskState);
    const status = resultTask === null ? '' : normalizedTaskStatus(resultTask['status']);
    const todo = new RenderTodoItem();
    todo.content = content;
    todo.status = status.length > 0 && status !== 'deleted' ? status : 'pending';
    taskState.set(id, todo);
    return currentTaskTodos(taskState);
  }

  const id = taskId(input) || taskId(resultTask);
  if (id.length === 0) return currentTaskTodos(taskState);
  const existing = taskState.get(id);
  const suppliedContent = taskContent(input) || taskContent(resultTask);
  // 分页窗口若缺少 TaskCreate，不能用 id-only 状态行伪造一张不完整计划卡。
  if (existing === undefined && suppliedContent.length === 0) return null;
  const rawStatus = input !== null && input['status'] !== undefined
    ? input['status'] : (resultTask === null ? undefined : resultTask['status']);
  const status = normalizedTaskStatus(rawStatus) || existing?.status || 'pending';
  if (status === 'deleted') {
    taskState.delete(id);
    return currentTaskTodos(taskState);
  }
  const todo = new RenderTodoItem();
  todo.content = suppliedContent || existing?.content || '';
  todo.status = status;
  if (todo.content.length > 0) taskState.set(id, todo);
  return currentTaskTodos(taskState);
}

/**
 * 按来源 + 完成态划分计划会话，并把卡片插到该会话最后一次更新的位置。
 * key 固定取首次 plan 调用，历史 prepend / 流式状态更新不会重置折叠态。
 */
export function findTodoPlanInsertions(messages: RemoteMessage[]): Map<number, TodoPlanInsertion> {
  const resultByUseId = new Map<string, string>();
  for (let i = 0; i < messages.length; i++) {
    const message = messages[i];
    if (message.role !== 'tool_result') continue;
    const useId = toolResultUseId(message);
    if (useId.length > 0) resultByUseId.set(useId, contentPreview(message.content));
  }

  const sessions: TodoPlanSession[] = [];
  const lastBySource = new Map<string, TodoPlanSession>();
  const taskState = new Map<string, RenderTodoItem>();
  let lastUserBoundaryIndex = -1;
  for (let i = 0; i < messages.length; i++) {
    const message = messages[i];
    if (message.role === 'user') {
      if (isPlanUserBoundary(message)) lastUserBoundaryIndex = i;
      continue;
    }
    if (hasSubagentPlanOwner(message)) continue;
    if (message.role !== 'tool_use') continue;
    const tool = parseToolUse(message);
    const source = planSource(tool.toolName);
    if (source.length === 0) continue;
    const resultText = resultByUseId.get(tool.toolUseId) ?? '';
    const previous = lastBySource.get(source);
    let previousAllDone = false;
    if (previous !== undefined && previous.todos.length > 0) {
      previousAllDone = true;
      for (let j = 0; j < previous.todos.length; j++) {
        if (previous.todos[j].status !== 'completed') {
          previousAllDone = false;
          break;
        }
      }
    }
    let input: Record<string, Object> | null = null;
    try {
      input = taskRecord(JSON.parse(tool.inputRaw) as Object);
    } catch (e) {
      input = null;
    }
    const continuesCompletedTask = source === 'task' && previousAllDone
      && taskToolTargetsExistingTask(tool.toolName, input, resultText, taskState);
    const previousSealed = previous !== undefined && planRowSealed(messages[previous.lastIndex]);
    // 普通用户 turn 是所有权边界：用户开了新话题，旧的未完成计划不得把新计划吞成
    // “续期”。锚点必须是 session 建立时固定的 userBoundaryIndex，不能用会随每次
    // 计划更新前移的 lastIndex——否则旧计划在新用户消息后更新一次就抹掉了边界，
    // 后续新计划全部串进上一轮。task source 例外：显式指向已有任务的操作仍是同一
    // 份清单的合法续写，但不因此搬动 session 的所有权锚点。
    const crossesUserBoundary = previous !== undefined
      && lastUserBoundaryIndex > previous.userBoundaryIndex
      && !(source === 'task'
        && taskToolTargetsExistingTask(tool.toolName, input, resultText, taskState));
    const startsNew = previous === undefined || previousSealed
      || crossesUserBoundary
      || (previousAllDone && !continuesCompletedTask);
    if (source === 'task' && startsNew) taskState.clear();
    const parsed = extractTodos(tool.toolName, tool.inputRaw)
      ?? (source === 'task'
        ? applyTaskPlanTool(taskState, message, tool.toolName, input, resultText) : null);
    if (parsed === null) continue;
    for (let j = 0; j < parsed.length; j++) parsed[j].seq = j;
    if (!startsNew && previous !== undefined) {
      previous.todos = parsed;
      previous.lastIndex = i;
    } else {
      const session = new TodoPlanSession();
      session.todos = parsed;
      session.firstIndex = i;
      session.lastIndex = i;
      session.source = source;
      session.userBoundaryIndex = lastUserBoundaryIndex;
      sessions.push(session);
      lastBySource.set(source, session);
    }
  }

  const out = new Map<number, TodoPlanInsertion>();
  for (let i = 0; i < sessions.length; i++) {
    const session = sessions[i];
    const insertion = new TodoPlanInsertion();
    insertion.key = `todo-${planMessageKey(messages[session.firstIndex], session.firstIndex)}`;
    insertion.todos = session.todos;
    out.set(session.lastIndex, insertion);
  }
  return out;
}

/**
 * 当前分页窗口能否完整重建最新 Task* 计划。未看到真实用户边界、权威 TaskList，
 * 或出现找不到 TaskCreate 的状态更新时，先继续回填历史，避免显示残缺的“1/1”。
 */
export function latestTaskPlanWindowResolved(
  messages: RemoteMessage[],
  hasEarlierMessages: boolean,
): boolean {
  let latestTaskIndex = -1;
  let lastUserBoundaryIndex = -1;
  for (let i = 0; i < messages.length; i++) {
    if (isPlanUserBoundary(messages[i])) lastUserBoundaryIndex = i;
    if (messages[i].role !== 'tool_use' || hasSubagentPlanOwner(messages[i])) continue;
    if (planSource(parseToolUse(messages[i]).toolName) === 'task') latestTaskIndex = i;
  }
  if (latestTaskIndex < 0 || !hasEarlierMessages) return true;

  const resultByUseId = new Map<string, string>();
  for (let i = 0; i < messages.length; i++) {
    if (messages[i].role !== 'tool_result') continue;
    const useId = toolResultUseId(messages[i]);
    if (useId.length > 0) resultByUseId.set(useId, contentPreview(messages[i].content));
  }
  const knownTaskIds = new Set<string>();
  const unresolvedTaskIds = new Set<string>();
  let boundaryKnown = lastUserBoundaryIndex >= 0 && lastUserBoundaryIndex < latestTaskIndex;
  const start = boundaryKnown ? lastUserBoundaryIndex + 1 : 0;
  for (let i = start; i <= latestTaskIndex; i++) {
    const message = messages[i];
    if (message.role !== 'tool_use' || hasSubagentPlanOwner(message)) continue;
    const tool = parseToolUse(message);
    if (planSource(tool.toolName) !== 'task') continue;
    let input: Record<string, Object> | null = null;
    try {
      input = taskRecord(JSON.parse(tool.inputRaw) as Object);
    } catch (_err) {
      input = null;
    }
    const resultText = resultByUseId.get(tool.toolUseId) ?? '';
    const resultTasks = taskRecordsFromResult(resultText);
    if (tool.toolName === 'TaskList' && taskListResultIsAuthoritative(resultText)) {
      boundaryKnown = true;
      knownTaskIds.clear();
      unresolvedTaskIds.clear();
      for (let j = 0; j < resultTasks.length; j++) {
        const id = taskId(resultTasks[j]);
        if (id.length > 0) knownTaskIds.add(id);
      }
      continue;
    }
    const id = taskId(input) || (resultTasks.length > 0 ? taskId(resultTasks[0]) : '');
    if (tool.toolName === 'TaskCreate') {
      if (id.length > 0) {
        knownTaskIds.add(id);
        unresolvedTaskIds.delete(id);
      }
    } else if (id.length > 0 && !knownTaskIds.has(id)) {
      unresolvedTaskIds.add(id);
    }
  }
  return boundaryKnown && unresolvedTaskIds.size === 0;
}

function visibleTodoPlanInsertions(
  messages: RemoteMessage[],
  taskHistoryMayBeIncomplete: boolean,
): Map<number, TodoPlanInsertion> {
  const insertions = findTodoPlanInsertions(messages);
  if (latestTaskPlanWindowResolved(messages, taskHistoryMayBeIncomplete)) return insertions;
  // 只压住最新的残缺 Task 卡；Codex/TodoWrite 与更早已完整计划仍正常显示。
  let latestTaskInsertionIndex = -1;
  insertions.forEach((_insertion: TodoPlanInsertion, index: number) => {
    if (index < 0 || index >= messages.length || messages[index].role !== 'tool_use') return;
    if (planSource(parseToolUse(messages[index]).toolName) === 'task') {
      latestTaskInsertionIndex = Math.max(latestTaskInsertionIndex, index);
    }
  });
  if (latestTaskInsertionIndex >= 0) insertions.delete(latestTaskInsertionIndex);
  return insertions;
}

/** JSON 摘要（截断避免大 input 撑爆 UI）。 */
export function summarizeJson(value: Object | undefined, maxLen: number = 160): string {
  if (value === undefined) {
    return '';
  }
  let s: string;
  if (typeof value === 'string') {
    s = value;
  } else {
    s = JSON.stringify(value);
  }
  const single = s.replace(/[\r\n]+/g, ' ');
  return single.length > maxLen ? `${single.slice(0, maxLen)}…` : single;
}

/** 摘要文本（换行折叠 + 截断）。 */
export function summarizeText(text: string, maxLen: number = 200): string {
  const single = text.replace(/[\r\n]+/g, ' ');
  return single.length > maxLen ? `${single.slice(0, maxLen)}…` : single;
}

/** user 消息 content 解析结果。 */
export class ParsedUserContent {
  text: string = '';
  ranges: RenderPasteRange[] = [];
  images: RemoteImageRef[] = [];
  files: RemoteSerializedAttachment[] = [];
}

/**
 * 解析 user 消息 content：text + pastedTextRanges 粘贴区间。
 * 桌面端对含 pastedTextRanges 的 content 保留结构（capReferenceMessageRows
 * 的 contentHasOmittedData 分支），粘贴的消息一定是对象形态。
 */
function parseUserContent(content: Object | undefined): ParsedUserContent {
  const out = new ParsedUserContent();
  if (content === undefined) {
    return out;
  }
  if (typeof content === 'string') {
    out.text = content;
    return out;
  }
  if (typeof content === 'object' && !Array.isArray(content)) {
    const record = content as Record<string, Object>;
    out.text = readStr(record, 'text');
    if (out.text.length === 0) {
      out.text = readStr(record, 'content');
    }
    const rawRanges = record['pastedTextRanges'];
    if (Array.isArray(rawRanges)) {
      const list: Object[] = rawRanges as Object[];
      for (let i = 0; i < list.length; i++) {
        const r = list[i];
        if (r === undefined || typeof r !== 'object' || Array.isArray(r)) {
          continue;
        }
        const rr = r as Record<string, Object>;
        const range = new RenderPasteRange();
        const start = rr['start'];
        const end = rr['end'];
        range.start = typeof start === 'number' ? start : 0;
        range.end = typeof end === 'number' ? end : 0;
        range.display = readStr(rr, 'display');
        out.ranges.push(range);
      }
    }
    const rawImages = record['images'];
    if (Array.isArray(rawImages)) {
      const list: Object[] = rawImages as Object[];
      for (let i = 0; i < list.length; i++) {
        const raw = list[i];
        if (raw === undefined || typeof raw !== 'object' || Array.isArray(raw)) {
          continue;
        }
        const rr = raw as Record<string, Object>;
        const ref = new RemoteImageRef();
        ref.url = readStr(rr, 'url');
        ref.base64 = readStr(rr, 'base64');
        ref.originalName = readStr(rr, 'originalName');
        ref.name = readStr(rr, 'name');
        if (ref.originalName.length === 0) ref.originalName = ref.name;
        ref.mimeType = readStr(rr, 'mimeType');
        if (ref.mimeType.length === 0) ref.mimeType = readStr(rr, 'type');
        const size = rr['size'];
        ref.size = typeof size === 'number' ? size : 0;
        ref.sha256 = readStr(rr, 'sha256');
        if (ref.url.length === 0 && ref.base64.length > 0) {
          const mimeType = ref.mimeType.length > 0 ? ref.mimeType : 'image/png';
          if (mimeType.toLowerCase().startsWith('image/')) {
            ref.url = `data:${mimeType};base64,${ref.base64}`;
          }
        }
        if (ref.url.length > 0) {
          out.images.push(ref);
        }
      }
    }
    out.files = parseMessageFiles(content);
  }
  return out;
}

/** 手打消息收起后保留的正文行数，对齐 mobile userMessageCollapse.ts。 */
export const LONG_USER_MESSAGE_COLLAPSED_LINES = 10;
/** 自动化消息收起后保留的正文行数。 */
export const AUTOMATION_USER_MESSAGE_COLLAPSED_LINES = 3;

export function collapsedUserMessageLineLimit(isAutomation: boolean): number {
  return isAutomation
    ? AUTOMATION_USER_MESSAGE_COLLAPSED_LINES
    : LONG_USER_MESSAGE_COLLAPSED_LINES;
}

/** 手打消息收起阈值（视觉行），对齐 mobile userMessageCollapse.ts。 */
const LONG_USER_MESSAGE_VISUAL_LINE_THRESHOLD = 14;
/** 自动化注入消息收起阈值。 */
const AUTOMATION_USER_MESSAGE_VISUAL_LINE_THRESHOLD = 4;
/** 每个视觉行约可容纳的半宽字符单位数（对齐 mobile 常量）。 */
const HALF_WIDTH_UNITS_PER_VISUAL_LINE = 34;

/** 全宽字符（CJK/假名/谚文/全宽标点），估算行宽用。 */
const WIDE_CHAR_RE = /[\u1100-\u115f\u2e80-\u303e\u3041-\u33ff\u3400-\u4dbf\u4e00-\u9fff\ua000-\ua4cf\uac00-\ud7a3\uf900-\ufaff\ufe30-\ufe4f\uff00-\uff60\uffe0-\uffe6]/g;

/** 估算单个逻辑行的视觉行数（全宽字符算 2 单位）。 */
function estimateVisualLineCount(line: string): number {
  if (line.length === 0) {
    return 1;
  }
  const matches = line.match(WIDE_CHAR_RE);
  const wideCount = matches === null ? 0 : matches.length;
  const units = line.length + wideCount;
  return Math.max(1, Math.ceil(units / HALF_WIDTH_UNITS_PER_VISUAL_LINE));
}

/**
 * 判断 user 消息正文是否超长需要折叠（对齐 mobile shouldAutoCollapseUserMessageContent）。
 * 视觉行数按纯文本估算（宽字符 + 换行），超过阈值即折叠成文本块。
 */
export function shouldAutoCollapseUserMessage(
  content: string,
  isAutomation: boolean,
): boolean {
  const trimmed = content.trim();
  if (trimmed.length === 0) {
    return false;
  }
  const threshold = isAutomation ? AUTOMATION_USER_MESSAGE_VISUAL_LINE_THRESHOLD : LONG_USER_MESSAGE_VISUAL_LINE_THRESHOLD;
  const lines = trimmed.split('\n');
  let visualLines = 0;
  for (let i = 0; i < lines.length; i++) {
    visualLines += estimateVisualLineCount(lines[i]);
    if (visualLines > threshold) {
      return true;
    }
  }
  return false;
}

/**
 * 把 user 消息正文切成渲染段：
 * - 有 pastedTextRanges：按区间切（手打段正常 / 粘贴段 chip）；
 * - 无粘贴标记但超长（14/4 视觉行）：整段折叠块；
 * - 否则：整段正常渲染。
 */
function buildSegments(
  text: string,
  ranges: RenderPasteRange[],
  isAutomation: boolean,
  messageIdentity: string,
): RenderTextSegment[] {
  const out: RenderTextSegment[] = [];
  let seq = 0;
  const push = (segText: string, isPasted: boolean, display: string): void => {
    const seg = new RenderTextSegment();
    seg.seq = seq;
    seq += 1;
    seg.text = segText;
    seg.isPasted = isPasted;
    seg.display = display;
    seg.mdBlocks = messageIdentity.length > 0
      ? parseMessageMarkdown(`${messageIdentity}:segment:${seq - 1}`, segText)
      : parseMarkdown(segText);
    out.push(seg);
  };
  if (ranges.length > 0) {
    // 按 start 排序后切分
    const sorted = ranges.slice().sort((a: RenderPasteRange, b: RenderPasteRange) => a.start - b.start);
    let cursor = 0;
    for (let i = 0; i < sorted.length; i++) {
      const r = sorted[i];
      if (r.start > cursor) {
        push(text.slice(cursor, r.start), false, '');
      }
      const pasteEnd = Math.min(r.end, text.length);
      if (pasteEnd > r.start) {
        push(text.slice(r.start, pasteEnd), true, r.display);
      }
      cursor = Math.max(cursor, pasteEnd);
    }
    if (cursor < text.length) {
      push(text.slice(cursor), false, '');
    }
    return out;
  }
  push(text, shouldAutoCollapseUserMessage(text, isAutomation), '');
  return out;
}

// ─── 渲染项构建 ──────────────────────────────────────────────────────────────

function hasVisibleAutoResumeBoundary(message: RemoteMessage): boolean {
  if (message.systemCardType.length > 0) return true;
  if (message.isSyntheticTrigger || message.role === 'thinking') return false;
  if (message.role === 'tool_use' || message.role === 'tool_result') return true;
  let body = contentPreview(message.content);
  if (message.role === 'user') {
    const parsed = parseUserContent(message.content);
    if (parsed.images.length > 0 || parsed.files.length > 0) return true;
    body = parsed.text;
  }
  return body.replace(/[\s\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2060-\u206F\uFEFF]/g, '')
    .length > 0;
}

/** 同一次中断只展示最新状态；旧行仍留在输入序列中作为 turn boundary。 */
export function collapseConsecutiveAutoResumeCards(messages: RemoteMessage[]): void {
  let hasNewerCard = false;
  for (let i = messages.length - 1; i >= 0; i--) {
    const message = messages[i];
    message.autoResumeHidden = false;
    if (message.systemCardType === 'auto-resume') {
      message.autoResumeHidden = hasNewerCard;
      hasNewerCard = true;
    } else if (hasVisibleAutoResumeBoundary(message)) {
      hasNewerCard = false;
    }
  }
}

/**
 * 把升序消息数组构建成渲染项列表。
 * 消息流结构：
 *   user/assistant → message 块
 *   thinking      → thinking 折叠块
 *   tool_use      → 进入 tool_group（pending，等 result）
 *   tool_result   → 配对到所属 tool_use（byId 优先，邻接兜底）
 *   TodoWrite/update_plan/Task* → 额外产出 todo 卡
 *   system/error/agent_switch → 系统消息块
 */
function buildLinearRenderItems(
  messages: RemoteMessage[],
  isSessionStreaming: boolean = false,
  taskUpdates: Map<string, AgentTaskUpdate> | undefined = undefined,
  renderOrphanTaskUpdates: boolean = false,
  continuationTurnClientId: string = '',
  continuationCapability: string = 'unknown',
  makerTurnRunning: boolean = false,
  lastUserInputClientId: string = '',
  taskHistoryMayBeIncomplete: boolean = false,
  keepHiddenDispatchBoundaries: boolean = false,
  hasActiveError: boolean = false,
): RenderItem[] {
  const items: RenderItem[] = [];
  const errorTailClientId = hasActiveError ? '' : findErrorTailClientId(messages);
  const finalAssistantIds = turnFinalAssistantIds(messages, isSessionStreaming);
  const todoInsertAt = visibleTodoPlanInsertions(messages, taskHistoryMayBeIncomplete);
  const renderedTaskKeys = new Set<string>();
  // 同一轮的富组件已显示的媒体，不再从工具结果里重复出一次；先整轮收集再投影，
  // 工具步骤本身保持原样，展开工作过程仍能看到结果（对齐共享 buildLinearItems）。
  const inlineMediaByMessageId = new Map<string, Set<string>>();
  let inlineMedia = new Set<string>();
  for (const message of messages) {
    if (isPlanUserBoundary(message)) inlineMedia = new Set<string>();
    inlineMediaByMessageId.set(message.id, inlineMedia);
    if (message.role === 'assistant' && message.isStreaming !== true && !message.failedSamplingAttempt) {
      const turnMedia = inlineMedia;
      richAnswerMediaSources(assistantDisplayBody(message)).forEach((url: string) => turnMedia.add(url));
    }
  }
  const inlineMediaByTool = new Map<RenderToolItem, Set<string>>();

  // 结果必须只作为 tool_use 的 secondary body 消费。之前把 tool_result 再建成一个
  // tool_group，导致同一条 Bash 在鸿蒙端出现两次，正是截图里“重复调用 bash”的来源。
  const toolNameByUseId = new Map<string, string>();
  const toolFailureNameByUseId = new Map<string, string>();
  const resultByUseId = new Map<string, string>();
  const resultAtByUseId = new Map<string, string>();
  const resultErrorByUseId = new Map<string, boolean>();
  const filesByResultKey = new Map<string, DeliveredFile[]>();
  const deliveryToolByUseId = new Map<string, string>();
  const mediaByUseId = new Map<string, RemoteImageRef[]>();
  const richMediaByUseId = new Map<string, RenderMediaPayload[]>();
  const settledUseIds = new Set<string>();
  const adjacentResultByMessageId = new Map<string, string>();
  const adjacentMediaByMessageId = new Map<string, RemoteImageRef[]>();
  const adjacentRichMediaByMessageId = new Map<string, RenderMediaPayload[]>();
  const processMediaByKey = new Map<string, ProcessMediaRef[]>();
  const failedImageByKey = new Map<string, string>();
  // 信封在这里统一剥掉：媒体与交付记录先从原文读出，下游解析与展示只看信封里的文字。
  const readToolResult = (key: string, raw: string): string => {
    const media = readToolProcessMedia(raw);
    if (media.length > 0) processMediaByKey.set(key, media);
    const failed = readFailedImageDelivery(raw);
    if (failed.length > 0) failedImageByKey.set(key, failed);
    return readToolProcessText(raw);
  };
  const adjacentErrorMessageIds = new Set<string>();
  const adjacentSettledMessageIds = new Set<string>();
  for (let i = 0; i < messages.length; i++) {
    const m = messages[i];
    if (m.role === 'tool_use') {
      const tool = parseToolUse(m);
      if (tool.toolUseId.length > 0) {
        toolNameByUseId.set(tool.toolUseId, tool.toolName);
        toolFailureNameByUseId.set(tool.toolUseId, toolFailureClassificationName(tool));
        deliveryToolByUseId.set(tool.toolUseId, tool.deliveryToolName);
      }
    }
  }
  for (let i = 0; i < messages.length; i++) {
    const m = messages[i];
    if (m.role !== 'tool_result') continue;
    const useId = toolResultUseId(m);
    if (useId.length === 0) continue;
    settledUseIds.add(useId);
    resultAtByUseId.set(useId, m.createdAt);
    const resultKey = `use:${useId}`;
    const fullResult = readToolResult(resultKey, contentPreview(m.content));
    const files = extractTurnFiles(deliveryToolByUseId.get(useId) ?? '', fullResult);
    if (files.length > 0) filesByResultKey.set(resultKey, files);
    if (toolResultHasError(m, toolFailureNameByUseId.get(useId) ?? '')) resultErrorByUseId.set(useId, true);
    const media = extractToolResultImages(fullResult);
    const richMedia = extractToolResultMedia(fullResult);
    if (media.length > 0) mediaByUseId.set(useId, media);
    if (richMedia.length > 0) richMediaByUseId.set(useId, richMedia);
    if (!shouldHideToolResult(toolNameByUseId.get(useId) ?? '', fullResult)) {
      resultByUseId.set(useId, fullResult);
    }
  }
  // 旧历史里仍有“tool_use 紧邻 tool_result、但 useId 没落在 result 行”的数据，
  // 只把正文做邻接兜底，不拿邻接时间冒充精确 settle 时间。
  for (let i = 0; i + 1 < messages.length; i++) {
    const use = messages[i];
    const result = messages[i + 1];
    if (use.role !== 'tool_use' || result.role !== 'tool_result') continue;
    const useInfo = parseToolUse(use);
    adjacentSettledMessageIds.add(use.id);
    if (toolResultHasError(result, toolFailureClassificationName(useInfo))) adjacentErrorMessageIds.add(use.id);
    const resultKey = `adjacent:${use.id}`;
    const fullResult = readToolResult(resultKey, contentPreview(result.content));
    if (toolResultUseId(result).length === 0) {
      const files = extractTurnFiles(useInfo.deliveryToolName, fullResult);
      if (files.length > 0) filesByResultKey.set(resultKey, files);
    }
    const media = extractToolResultImages(fullResult);
    const richMedia = extractToolResultMedia(fullResult);
    if (media.length > 0) adjacentMediaByMessageId.set(use.id, media);
    if (richMedia.length > 0) adjacentRichMediaByMessageId.set(use.id, richMedia);
    if (!shouldHideToolResult(useInfo.toolName, fullResult)) {
      adjacentResultByMessageId.set(use.id, fullResult);
    }
  }

  const turnCards = new Map<string, string[]>();
  let turnFiles: DeliveredFile[] = [];
  let turnFirstFileKey = '';
  const flushTurnFiles = (): void => {
    if (turnFiles.length === 0) return;
    const item = new RenderToolMediaItem();
    item.type = 'tool_media';
    item.key = `turn-end-media-${turnFirstFileKey}`;
    item.files = distinctDeliveredFiles(turnFiles);
    items.push(item);
    turnFiles = [];
    turnFirstFileKey = '';
  };
  let pendingTools: RenderToolItem[] = [];
  let pendingToolEndAt = '';
  // 工具仍在流式追加时，必须保持 tool_group 的 key 不变，否则 ArkUI
  // 会把整组已有步骤当成新节点重建，表现为工作内容跳变/闪烁。
  let pendingFirstKey = '';
  const flushTools = (): void => {
    if (pendingTools.length === 0) return;
    const group = new RenderToolGroupItem();
    group.type = 'tool_group';
    group.key = pendingFirstKey.length > 0 ? pendingFirstKey : pendingTools[0].toolUseId;
    group.tools = pendingTools;
    items.push(group);
    const mediaTools: RenderToolItem[] = [];
    const media = new RenderToolMediaItem();
    media.type = 'tool_media';
    media.key = `media-${group.key}`;
    const seenMedia = new Set<string>();
    for (let i = 0; i < pendingTools.length; i++) {
      const tool = pendingTools[i];
      const inline = inlineMediaByTool.get(tool);
      let shown = false;
      for (const id of extractPayloadToolCardIds(tool.resultText)) {
        if (turnCards.has(id)) continue;
        const urls: string[] = [];
        turnCards.set(id, urls);
        media.cardImages.set(id, urls);
        media.cardIds.push(id);
        shown = true;
      }
      for (let j = 0; j < tool.media.length; j++) {
        const ref = tool.media[j];
        if (inline?.has(ref.url)) continue;
        if (seenMedia.has(ref.url)) continue;
        seenMedia.add(ref.url);
        const anchored = turnCards.get(ref.cardId);
        if (anchored) {
          if (!anchored.includes(ref.url)) anchored.push(ref.url);
        } else {
          shown = true;
          media.images.push(ref);
        }
      }
      for (let j = 0; j < tool.richMedia.length; j++) {
        const payload = tool.richMedia[j];
        if (inline?.has(payload.url)) continue;
        if (seenMedia.has(payload.url)) continue;
        seenMedia.add(payload.url);
        const anchored = turnCards.get(payload.cardId);
        if (anchored) {
          if (!anchored.includes(payload.url)) anchored.push(payload.url);
        } else {
          shown = true;
          media.media.push(payload);
        }
      }
      if (shown) mediaTools.push(tool);
    }
    if (mediaTools.length > 0) {
      media.tools = mediaTools;
      items.push(media);
    }
    pendingTools = [];
    pendingFirstKey = '';
    pendingToolEndAt = '';
  };

  for (let i = 0; i < messages.length; i++) {
    const m = messages[i];
    const role = m.role;
    if (role === 'user' && !m.isSyntheticTrigger && readStr(m.agentMeta, 'delivery') !== 'steer') {
      flushTools();
      turnCards.clear();
      if (isTurnUserBoundary(m)) flushTurnFiles();
    }

    if (role === 'tool_use') {
      const tool = parseToolUse(m);
      const dispatchCard = projectOrcaDispatchCard(tool.toolName, tool.inputRaw);
      if (dispatchCard !== null) {
        flushTools();
        const dispatch = new RenderMessageItem();
        dispatch.type = 'message';
        dispatch.key = m.id;
        dispatch.kind = 'system';
        dispatch.label = 'Cindy';
        dispatch.body = dispatchCard.body;
        dispatch.message = m;
        dispatch.orcaCard = dispatchCard;
        items.push(dispatch);
        continue;
      }
      if (isAgentTaskToolName(tool.toolName) && isSubagentCall(tool, m, taskUpdates)) {
        flushTools();
        const task = new RenderToolItem();
        task.toolUseId = tool.toolUseId;
        task.toolName = tool.toolName;
        task.inputRaw = tool.inputRaw;
        task.hints = tool.hints;
        task.inputText = tool.inputText;
        task.createdAt = m.createdAt;
        task.agentTaskStatus = m.agentTaskStatus;
        if (task.toolUseId.length > 0 && settledUseIds.has(task.toolUseId)) {
          task.resultText = resultByUseId.get(task.toolUseId) ?? '';
          task.hasResult = true;
          task.hasError = resultErrorByUseId.get(task.toolUseId) ?? false;
          task.settledAt = resultAtByUseId.get(task.toolUseId) ?? '';
        } else if (adjacentSettledMessageIds.has(m.id)) {
          task.resultText = adjacentResultByMessageId.get(m.id) ?? '';
          task.hasResult = true;
          task.hasError = adjacentErrorMessageIds.has(m.id);
        }
        const clientKey = m.clientId.length > 0 ? m.clientId : m.id;
        const update = findAgentTaskUpdate(taskUpdates, task.toolUseId, clientKey);
        const card = new RenderAgentTaskItem();
        card.type = 'agent_task';
        const linkKey = task.toolUseId.length > 0 ? task.toolUseId : clientKey;
        card.key = `task-${linkKey}`;
        card.tool = task;
        card.update = update ?? null;
        card.createdAt = m.createdAt;
        renderedTaskKeys.add(linkKey);
        if (update !== undefined) {
          renderedTaskKeys.add(update.taskId);
          if (update.parentToolUseId.length > 0) renderedTaskKeys.add(update.parentToolUseId);
        }
        items.push(card);
        continue;
      }
      if (isPlanTool(tool.toolName)) {
        const insertion = todoInsertAt.get(i);
        if (insertion !== undefined) {
          flushTools();
          const card = new RenderTodoCardItem();
          card.type = 'todo';
          card.key = insertion.key;
          card.todos = insertion.todos;
          // 活动态必须在 turn 分组完成后按最后一个已完成边界计算；这里只保留
          // 协议内容，避免旧历史里的 in_progress 计划被误判为当前执行中。
          card.isStreaming = false;
          items.push(card);
        }
        continue;
      }
      const item = new RenderToolItem();
      item.seq = pendingTools.length;
      item.toolUseId = tool.toolUseId;
      item.toolName = tool.toolName;
      item.inputRaw = tool.inputRaw;
      item.hints = tool.hints;
      item.inputText = tool.inputText.length > 0 ? summarizeText(tool.inputText) : '';
      item.diff = buildToolDiff(tool.toolName, tool.inputRaw);
      let delivered: DeliveredFile[] = [];
      if (item.toolUseId.length > 0 && settledUseIds.has(item.toolUseId)) {
        item.resultText = resultByUseId.get(item.toolUseId) ?? '';
        item.hasResult = true;
        item.hasError = resultErrorByUseId.get(item.toolUseId) ?? false;
        delivered = filesByResultKey.get(`use:${item.toolUseId}`) ?? [];
        item.settledAt = resultAtByUseId.get(item.toolUseId) ?? '';
        item.media = mediaByUseId.get(item.toolUseId) ?? [];
        item.richMedia = richMediaByUseId.get(item.toolUseId) ?? [];
        item.processMedia = processMediaByKey.get(`use:${item.toolUseId}`) ?? [];
        item.failedImageDeliveryId = failedImageByKey.get(`use:${item.toolUseId}`) ?? '';
      } else if (adjacentSettledMessageIds.has(m.id)) {
        item.resultText = adjacentResultByMessageId.get(m.id) ?? '';
        item.hasResult = true;
        item.hasError = adjacentErrorMessageIds.has(m.id);
        delivered = filesByResultKey.get(`adjacent:${m.id}`) ?? [];
        item.media = adjacentMediaByMessageId.get(m.id) ?? [];
        item.richMedia = adjacentRichMediaByMessageId.get(m.id) ?? [];
        item.processMedia = processMediaByKey.get(`adjacent:${m.id}`) ?? [];
        item.failedImageDeliveryId = failedImageByKey.get(`adjacent:${m.id}`) ?? '';
      }
      if (!item.hasError && delivered.length > 0) {
        if (turnFiles.length === 0) turnFirstFileKey = m.id;
        for (const file of delivered) turnFiles.push(file);
      }
      if (item.toolName === 'generate_image' && item.richMedia.length === 0 && item.media.length === 0) {
        const generated = item.processMedia.filter((ref: ProcessMediaRef): boolean => ref.kind === 'image');
        item.media = generated.map((ref: ProcessMediaRef): RemoteImageRef => {
          const image = new RemoteImageRef();
          image.url = ref.url;
          return image;
        });
        item.processMedia = item.processMedia.filter((ref: ProcessMediaRef): boolean => ref.kind !== 'image');
      }
      item.createdAt = m.createdAt;
      if (pendingTools.length > 0 && shouldSplitToolGroup(pendingToolEndAt, item.createdAt)) {
        flushTools();
      }
      if (pendingTools.length === 0) pendingFirstKey = m.id;
      const turnMedia = inlineMediaByMessageId.get(m.id);
      if (turnMedia !== undefined && turnMedia.size > 0) inlineMediaByTool.set(item, turnMedia);
      pendingTools.push(item);
      const itemEndAt = item.settledAt.length > 0 ? item.settledAt : item.createdAt;
      if (pendingToolEndAt.length === 0
        || Date.parse(itemEndAt) > Date.parse(pendingToolEndAt)) pendingToolEndAt = itemEndAt;
      continue;
    }

    if (pendingTools.length > 0) flushTools();
    // tool_result 已在上面的预扫描中配对，绝不能再单独产出一个可见工具行。
    if (role === 'tool_result') continue;

    if (role === 'thinking') {
      const presentation = parseThinkingPresentation(m);
      if (presentation === null) continue;
      const item = new RenderThinkingItem();
      item.type = 'thinking';
      item.key = m.id;
      item.body = presentation.body;
      item.durationMs = presentation.durationMs;
      item.redacted = presentation.redacted;
      item.createdAt = presentation.startedAt;
      item.hostHasRunningTools = readBool(historyWorkSummary(m), 'hasRunningTools', false);
      const thinkingIdentity = m.id.length > 0 ? m.id : m.clientId;
      item.mdBlocks = thinkingIdentity.length > 0
        ? parseMessageMarkdown(`${m.sessionId}:${thinkingIdentity}:thinking`, item.body)
        : parseMarkdown(item.body);
      items.push(item);
      continue;
    }

    // systemCardType 是消息协议上的渲染边界，不是普通 user/assistant 正文。
    // 尤其 compact 在桌面端表现为“自动压缩”分隔条；如果按 role=user 走下去，
    // 鸿蒙会把它渲染成一条用户气泡，且会破坏前后 work_group 的边界。
    if (m.systemCardType.length > 0) {
      const item = new RenderMessageItem();
      item.type = 'message';
      item.key = m.id;
      item.kind = m.systemCardType === 'auto-resume' ? 'user' : 'system';
      item.label = `system:${m.systemCardType}`;
      item.body = '';
      item.mdBlocks = [];
      item.message = m;
      item.hidden = m.autoResumeHidden;
      if (m.systemCardType === 'auto-resume') {
        const clientId = m.clientId.length > 0 ? m.clientId : m.id;
        item.autoResumeInFlight = isAutoResumeRowInFlight(
          clientId,
          continuationTurnClientId,
          continuationCapability,
          makerTurnRunning,
          clientId.length > 0 && clientId === lastUserInputClientId,
        );
      }
      items.push(item);
      continue;
    }

    if (role === 'user') {
      const item = new RenderMessageItem();
      item.type = 'message';
      item.key = m.id;
      // The answer is already on the async question card. Keep its timeline slot without a duplicate bubble.
      if (m.isSyntheticTrigger || m.clientId.startsWith(ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX)) {
        item.kind = 'user';
        item.label = '你';
        item.body = '';
        item.message = m;
        item.hidden = true;
        items.push(item);
        continue;
      }
      const orcaCard = projectOrcaPersistedMessage(m);
      if (orcaCard !== null) {
        item.kind = orcaCard.variant === 'lead' ? 'user' : 'system';
        item.label = 'Cindy';
        item.body = orcaCard.body;
        item.message = m;
        item.orcaCard = orcaCard;
        items.push(item);
        continue;
      }
      if (m.presentedAsAgent) {
        item.kind = 'system';
        item.label = m.originLabel.length > 0 ? m.originLabel : 'Cindy';
        item.body = m.originBody;
        const agentIdentity = m.id.length > 0 ? m.id : m.clientId;
        item.mdBlocks = agentIdentity.length > 0
          ? parseMessageMarkdown(`${m.sessionId}:${agentIdentity}:presented-agent`, item.body)
          : parseMarkdown(item.body);
        item.message = m;
        items.push(item);
        continue;
      }
      item.kind = 'user';
      item.label = '你';
      const parsed = parseUserContent(m.content);
      const rawIdentity = m.id.length > 0 ? m.id : m.clientId;
      const identity = rawIdentity.length > 0 ? `${m.sessionId}:${rawIdentity}` : '';
      const displayText = m.clientId.startsWith('question-reply:')
        ? asyncQuestionReplyDisplayText(parsed.text) : codexImportUserDisplayText(m.clientId, parsed.text);
      item.body = readStr(readObj(m.agentMeta, 'origin'), 'kind') === 'session'
        ? forwardedRequestDisplayText(displayText) : displayText;
      if (item.body !== parsed.text) item.originalBody = parsed.text;
      item.segments = buildSegments(item.body, item.originalBody === undefined ? parsed.ranges : [],
        m.automationOrigin, identity);
      item.mdBlocks = item.segments.length > 0
        ? item.segments[0].mdBlocks : parseMessageMarkdown(identity, item.body);
      item.images = parsed.images;
      item.files = parsed.files;
      item.message = m;
      items.push(item);
      continue;
    }

    const askCard = role === 'ask_user' ? askUserHistoryCard(m.content) : null;
    if (role === 'ask_user' && askCard === null) {
      if (renderRecord(m.content)['status'] === 'pending') {
        for (let index = items.length - 1; index >= 0; index--) {
          if (items[index].type === 'message' && (items[index] as RenderMessageItem).kind === 'user') {
            (items[index] as RenderMessageItem).hasOpenQuestion = true;
            break;
          }
        }
      }
      continue;
    }
    const item = new RenderMessageItem();
    item.type = 'message';
    item.key = m.id;
    item.kind = normalizeKind(role);
    item.label = labelOf(role);
    item.askHistoryCard = askCard;
    item.body = askCard !== null ? askUserHistoryBody(askCard)
      : item.kind === 'assistant' ? assistantDisplayBody(m) : contentPreview(m.content);
    // 空的 assistant 是协议占位，不应在真实答复下方制造一条空消息。
    if (item.kind === 'assistant' && item.body.trim().length === 0) continue;
    const rawIdentity = m.id.length > 0 ? m.id : m.clientId;
    const identity = rawIdentity.length > 0 ? `${m.sessionId}:${rawIdentity}` : '';
    item.richParts = item.kind === 'assistant'
      ? buildRichParts(identity, item.body, m.isStreaming === true) : [];
    item.mdBlocks = item.richParts.length > 0
      ? richPartMarkdownBlocks(item.richParts) : parseMessageMarkdown(identity, item.body);
    item.message = m;
    if (item.kind === 'assistant') {
      if (m.agentMeta['memoryReads'] !== undefined) item.memoryReads = projectMemoryReceipts(m.agentMeta['memoryReads'], false);
      if (m.agentMeta['botLearning'] !== undefined) item.memoryWrites = projectMemoryReceipts(m.agentMeta['botLearning'], true);
      item.isTurnFinalAssistant = rawIdentity.length > 0 && finalAssistantIds.has(rawIdentity);
    }
    if (item.kind === 'error') {
      const error = errorContent(m.content);
      item.errorProviderId = error.providerId || readStr(m.agentMeta, 'errorProviderId').trim();
      item.errorGuidance = agentErrorGuidance(error.text, error.reason, item.errorProviderId);
    }
    if (item.kind === 'error' && errorTailClientId.length > 0
      && (m.clientId === errorTailClientId || m.id === errorTailClientId)) item.hidden = true;
    items.push(item);
  }
  flushTools();
  flushTurnFiles();
  if (renderOrphanTaskUpdates && taskUpdates !== undefined) {
    const seen = new Set<string>();
    taskUpdates.forEach((update: AgentTaskUpdate) => {
      const primaryKey = update.parentToolUseId.length > 0 ? update.parentToolUseId : update.taskId;
      if (seen.has(update.taskId) || renderedTaskKeys.has(primaryKey) || renderedTaskKeys.has(update.taskId)) return;
      seen.add(update.taskId);
      const card = new RenderAgentTaskItem();
      card.type = 'agent_task';
      card.key = `task-update-${primaryKey}`;
      card.update = update;
      card.createdAt = update.updatedAt.length > 0 ? update.updatedAt : update.createdAt;
      items.push(card);
    });
  }
  scopeUnsettledToolsToActiveTail(items, isSessionStreaming);
  return groupMessageWorkRuns(items, isSessionStreaming, keepHiddenDispatchBoundaries);
}

function isHiddenOrcaDispatchBoundary(item: RenderItem): boolean {
  if (item.type !== 'message') return false;
  const row = item as RenderMessageItem;
  const message = row.message;
  return row.hidden && row.kind === 'user' && message !== undefined && message.isSyntheticTrigger
    && !message.systemCardType && !message.clientId.startsWith(ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX)
    && readStr(message.agentMeta, 'delivery') !== 'steer' && !isRenderContinuation(message);
}

function attachOrcaDispatch(items: RenderItem[], messages: RemoteMessage[]): RenderItem[] {
  let boundary = false;
  const visible = items.filter((item: RenderItem): boolean => {
    if (isHiddenOrcaDispatchBoundary(item)) {
      boundary = true;
      return false;
    }
    item.startsHiddenTurn = boundary;
    boundary = false;
    return true;
  });
  const calls = new Map<string, OrcaDispatchCall>();
  for (const message of messages) {
    if (message.role !== 'tool_use') continue;
    const data = renderRecord(message.content);
    const name = readStr(data, 'mcpToolName') || readStr(data, 'toolName');
    if (!name.startsWith('mcp:cindy_orca:') && !name.startsWith('mcp__cindy_orca__')) continue;
    const tool = parseToolUse(message);
    if (!tool.toolUseId) continue;
    const call = dispatchCall(name, tool.inputRaw);
    if (call !== undefined) calls.set(tool.toolUseId, call);
  }
  if (!calls.size) return visible;
  const results = new Map<string, Object>();
  for (const message of messages) {
    if (message.role !== 'tool_result' || message.content === undefined) continue;
    const id = toolResultUseId(message);
    if (calls.has(id)) results.set(id, message.content);
  }
  if (!results.size) return visible;
  const pending = new Set<string>();
  const tasks = new Map<string, OrcaDispatchTask>();
  let reply: RenderMessageItem | undefined = undefined;
  const finish = (): void => {
    if (reply !== undefined && tasks.size > 0) reply.orcaDispatch = Array.from(tasks.values());
    reply = undefined;
    tasks.clear();
    pending.clear();
  };
  const addReceipt = (useId: string): void => {
    const call = calls.get(useId);
    if (call === undefined) return;
    for (const task of collectOrcaDispatchTasks(call, results.get(useId), pending)) {
      const key = (task.workerRef ? 'ref:' : '') + task.sessionId;
      task.title = task.title || tasks.get(key)?.title || '';
      tasks.set(key, task);
    }
  };
  let previousEnd = 0;
  for (const item of items) {
    const row = item.type === 'message' ? item as RenderMessageItem : undefined;
    if (row?.hidden && !isHiddenOrcaDispatchBoundary(item)) continue;
    const message = row?.message;
    const group = item.type === 'work_group' ? item as RenderWorkGroupItem : undefined;
    const start = group !== undefined && group.startedAtMs > 0 ? group.startedAtMs : itemStartTimestamp(item);
    const boundary = message?.role === 'user' && !message.systemCardType
      && !message.clientId.startsWith(ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX)
      && row?.orcaCard === null && readStr(message.agentMeta, 'delivery') !== 'steer';
    if (boundary || (start > 0 && previousEnd > 0 && start - previousEnd > HISTORY_GAP_SPLIT_MS)) finish();
    const groupEnd = group !== undefined && start > 0 && group.durationMs >= 0 ? start + group.durationMs : 0;
    previousEnd = Math.max(previousEnd, itemEndTimestamp(item), groupEnd);
    collectVisibleOrcaDispatch(item, addReceipt);
    if (row !== undefined && row.kind === 'assistant' && message !== undefined
      && !message.failedSamplingAttempt && !message.systemCardType && row.orcaCard === null) {
      reply = row;
      if (message.turnCompleted) finish();
    }
  }
  finish();
  return visible;
}

function collectVisibleOrcaDispatch(item: RenderItem, addReceipt: (useId: string) => void): void {
  if (item.type === 'message') {
    const message = (item as RenderMessageItem).message;
    if (message?.role === 'tool_use') addReceipt(rawToolUseId(message));
  } else if (item.type === 'tool_group') {
    for (const tool of (item as RenderToolGroupItem).tools) addReceipt(tool.toolUseId);
  } else if (item.type === 'work_group') {
    for (const child of (item as RenderWorkGroupItem).children) collectVisibleOrcaDispatch(child, addReceipt);
  } else if (item.type === 'subagent_group') {
    for (const child of (item as RenderSubagentGroupItem).children) collectVisibleOrcaDispatch(child, addReceipt);
  }
}

const MAX_SUBAGENT_NEST_DEPTH = 5;

class SubagentResultMeta {
  createdAtMs: number = 0;
  summary: string = '';
}

/**
 * 五层 parentUuid 递归分组。父 Agent 不在当前分页窗口、超深、环和未消费桶
 * 一律回退平铺；每条原始消息只进入一个线性构建窗口。
 */
/**
 * 错误条正在展示的终止错误不在历史里重复出现（对齐 Mobile mobileHistoryRender activeErrorClientId：
 * 在渲染结果上过滤）。只认事件里的落库身份，不按文本猜；清除后历史行恢复显示。
 */
export function withoutActiveErrorRow(items: RenderItem[], activeErrorClientId: string): RenderItem[] {
  if (activeErrorClientId.length === 0) return items;
  const isActive = (item: RenderItem): boolean => {
    if (item.type !== 'message') return false;
    const row = item as RenderMessageItem;
    const message = row.message;
    return row.kind === 'error' && message !== undefined
      && (message.clientId === activeErrorClientId || message.id === activeErrorClientId);
  };
  const out: RenderItem[] = [];
  for (const item of items) {
    if (isActive(item)) continue;
    if (item.type === 'work_group') {
      const group = item as RenderWorkGroupItem;
      if (group.children.some(isActive)) group.children = group.children.filter((child: RenderItem) => !isActive(child));
    }
    out.push(item);
  }
  return out;
}

export function buildRenderItems(
  sourceMessages: RemoteMessage[],
  isSessionStreaming: boolean = false,
  taskUpdates: Map<string, AgentTaskUpdate> | undefined = undefined,
  renderOrphanTaskUpdates: boolean = false,
  continuationTurnClientId: string = '',
  continuationCapability: string = 'unknown',
  makerTurnRunning: boolean = false,
  taskHistoryMayBeIncomplete: boolean = false,
  keepHiddenDispatchBoundaries: boolean = false,
  hasActiveError: boolean = false,
): RenderItem[] {
  collapseConsecutiveAutoResumeCards(sourceMessages);
  const messages = placeAnsweredAsyncQuestionsAtReplies(sourceMessages);
  let lastUserInputClientId = '';
  for (let i = messages.length - 1; i >= 0; i--) {
    if (messages[i].role !== 'user' || readStr(messages[i].agentMeta, 'delivery') === 'steer') continue;
    lastUserInputClientId = messages[i].clientId.length > 0 ? messages[i].clientId : messages[i].id;
    break;
  }
  const presentAgentIds = new Set<string>();
  let hasAgent = false;
  for (let i = 0; i < messages.length; i++) {
    if (!isRawAgentToolUse(messages[i], taskUpdates)) continue;
    hasAgent = true;
    const id = rawToolUseId(messages[i]);
    if (id.length > 0) presentAgentIds.add(id);
  }
  if (!hasAgent) {
    return attachOrcaDispatch(buildLinearRenderItems(
      messages, isSessionStreaming, taskUpdates, renderOrphanTaskUpdates,
      continuationTurnClientId, continuationCapability, makerTurnRunning, lastUserInputClientId,
      taskHistoryMayBeIncomplete, keepHiddenDispatchBoundaries, hasActiveError), messages);
  }

  const byParent = new Map<string, RemoteMessage[]>();
  const topLevel: RemoteMessage[] = [];
  for (let i = 0; i < messages.length; i++) {
    const parent = readStr(messages[i].agentMeta, 'parentUuid');
    if (parent.length > 0 && presentAgentIds.has(parent)) {
      const bucket = byParent.get(parent) ?? [];
      bucket.push(messages[i]);
      byParent.set(parent, bucket);
    } else {
      topLevel.push(messages[i]);
    }
  }
  byParent.forEach((bucket: RemoteMessage[]) => bucket.sort(compareRemoteMessages));
  const resultMeta = buildSubagentResultMeta(messages);
  const consumed = new Set<string>();
  const out = buildSubagentLevel(
    topLevel, byParent, resultMeta, isSessionStreaming, taskUpdates, 0, consumed,
    continuationTurnClientId, continuationCapability, makerTurnRunning, lastUserInputClientId,
    taskHistoryMayBeIncomplete, keepHiddenDispatchBoundaries, hasActiveError);

  const leftover: RemoteMessage[] = [];
  byParent.forEach((bucket: RemoteMessage[], parent: string) => {
    if (!consumed.has(parent)) for (let i = 0; i < bucket.length; i++) leftover.push(bucket[i]);
  });
  if (leftover.length > 0) {
    leftover.sort(compareRemoteMessages);
    const flat = buildLinearRenderItems(
      leftover, isSessionStreaming, taskUpdates, false,
      continuationTurnClientId, continuationCapability, makerTurnRunning, lastUserInputClientId,
      false, keepHiddenDispatchBoundaries);
    for (let i = 0; i < flat.length; i++) out.push(flat[i]);
  }
  if (renderOrphanTaskUpdates && taskUpdates !== undefined) {
    appendUnrenderedTaskUpdates(out, taskUpdates);
  }
  return attachOrcaDispatch(out, messages);
}

function rawToolUseId(message: RemoteMessage): string {
  const direct = message.toolUseId;
  if (direct.length > 0) return direct;
  if (message.content !== undefined && typeof message.content === 'object' && !Array.isArray(message.content)) {
    return readStr(message.content as Record<string, Object>, 'toolUseId');
  }
  return '';
}

function isSubagentCall(tool: ToolUseInfo, message: RemoteMessage, updates?: Map<string, AgentTaskUpdate>): boolean {
  const hints = tool.hints;
  return (!hints.kind && hints.path === undefined && !hints.machineName)
    || findAgentTaskUpdate(updates, tool.toolUseId, message.clientId || message.id) !== undefined;
}

function isRawAgentToolUse(message: RemoteMessage, updates?: Map<string, AgentTaskUpdate>): boolean {
  if (message.role !== 'tool_use') return false;
  const tool = parseToolUse(message);
  return tool.toolName === 'Agent' && isSubagentCall(tool, message, updates);
}

function compareRemoteMessages(left: RemoteMessage, right: RemoteMessage): number {
  const byTime = left.createdAt.localeCompare(right.createdAt);
  if (byTime !== 0) return byTime;
  const leftKey = left.id.length > 0 ? left.id : left.clientId;
  const rightKey = right.id.length > 0 ? right.id : right.clientId;
  return leftKey.localeCompare(rightKey);
}

function buildSubagentResultMeta(messages: RemoteMessage[]): Map<string, SubagentResultMeta> {
  const out = new Map<string, SubagentResultMeta>();
  for (let i = 0; i < messages.length; i++) {
    if (messages[i].role !== 'tool_result') continue;
    const id = toolResultUseId(messages[i]);
    if (id.length === 0) continue;
    const item = new SubagentResultMeta();
    const timestamp = Date.parse(messages[i].createdAt);
    item.createdAtMs = Number.isFinite(timestamp) ? timestamp : 0;
    item.summary = contentPreview(messages[i].content);
    out.set(id, item);
  }
  return out;
}

function buildSubagentLevel(
  level: RemoteMessage[],
  byParent: Map<string, RemoteMessage[]>,
  resultMeta: Map<string, SubagentResultMeta>,
  streaming: boolean,
  taskUpdates: Map<string, AgentTaskUpdate> | undefined,
  depth: number,
  consumed: Set<string>,
  continuationTurnClientId: string,
  continuationCapability: string,
  makerTurnRunning: boolean,
  lastUserInputClientId: string,
  taskHistoryMayBeIncomplete: boolean,
  keepHiddenDispatchBoundaries: boolean = false,
  hasActiveError: boolean = false,
): RenderItem[] {
  const out: RenderItem[] = [];
  let run: RemoteMessage[] = [];
  const flushRun = (): void => {
    if (run.length === 0) return;
    const built = buildLinearRenderItems(
      run, streaming, taskUpdates, false,
      continuationTurnClientId, continuationCapability, makerTurnRunning, lastUserInputClientId,
      taskHistoryMayBeIncomplete, keepHiddenDispatchBoundaries, hasActiveError);
    for (let i = 0; i < built.length; i++) out.push(built[i]);
    run = [];
  };
  for (let i = 0; i < level.length; i++) {
    const message = level[i];
    if (isRawAgentToolUse(message, taskUpdates) && depth < MAX_SUBAGENT_NEST_DEPTH) {
      flushRun();
      out.push(buildSubagentGroup(
        message, byParent, resultMeta, streaming, taskUpdates, depth, consumed,
        continuationTurnClientId, continuationCapability, makerTurnRunning, lastUserInputClientId,
        taskHistoryMayBeIncomplete));
    } else {
      run.push(message);
    }
  }
  flushRun();
  return out;
}

function buildSubagentGroup(
  message: RemoteMessage,
  byParent: Map<string, RemoteMessage[]>,
  resultMeta: Map<string, SubagentResultMeta>,
  streaming: boolean,
  taskUpdates: Map<string, AgentTaskUpdate> | undefined,
  depth: number,
  consumed: Set<string>,
  continuationTurnClientId: string,
  continuationCapability: string,
  makerTurnRunning: boolean,
  lastUserInputClientId: string,
  taskHistoryMayBeIncomplete: boolean,
): RenderSubagentGroupItem {
  const id = rawToolUseId(message);
  if (id.length > 0) consumed.add(id);
  const childMessages = id.length > 0 ? (byParent.get(id) ?? []) : [];
  const group = new RenderSubagentGroupItem();
  group.type = 'subagent_group';
  group.runAlias = id;
  group.key = `subagent-${id.length > 0 ? id : message.id}`;
  group.children = buildSubagentLevel(
    childMessages, byParent, resultMeta, streaming, taskUpdates, depth + 1, consumed,
    continuationTurnClientId, continuationCapability, makerTurnRunning, lastUserInputClientId, false);
  const tool = parseToolUse(message);
  try {
    const input = JSON.parse(tool.inputRaw) as Object;
    if (input !== undefined && input !== null && typeof input === 'object' && !Array.isArray(input)) {
      group.description = readStr(input as Record<string, Object>, 'description');
      group.subagentType = readStr(input as Record<string, Object>, 'subagent_type');
    }
  } catch (e) {
    // 损坏的历史 input 不影响 children 展示。
  }
  const result = id.length > 0 ? resultMeta.get(id) : undefined;
  if (result !== undefined) group.summary = result.summary;
  group.update = findAgentTaskUpdate(
    taskUpdates, id, message.clientId.length > 0 ? message.clientId : message.id) ?? null;
  group.status = deriveAgentTaskStatus(
    group.update?.status ?? '', tool.toolName, tool.inputRaw, result?.summary ?? '',
    message.agentTaskStatus);
  const start = Date.parse(message.createdAt);
  if (result !== undefined && Number.isFinite(start) && result.createdAtMs >= start) {
    group.durationMs = result.createdAtMs - start;
  }
  return group;
}

function appendUnrenderedTaskUpdates(
  items: RenderItem[],
  updates: Map<string, AgentTaskUpdate>,
): void {
  const rendered = new Set<string>();
  collectRenderedTaskKeys(items, rendered);
  const seen = new Set<string>();
  updates.forEach((update: AgentTaskUpdate) => {
    const primary = update.parentToolUseId.length > 0 ? update.parentToolUseId : update.taskId;
    if (seen.has(update.taskId) || rendered.has(primary) || rendered.has(update.taskId)) return;
    seen.add(update.taskId);
    const card = new RenderAgentTaskItem();
    card.type = 'agent_task';
    card.key = `task-update-${primary}`;
    card.update = update;
    card.createdAt = update.updatedAt.length > 0 ? update.updatedAt : update.createdAt;
    items.push(card);
  });
}

function collectRenderedTaskKeys(items: RenderItem[], out: Set<string>): void {
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (item.type === 'agent_task') {
      const task = item as RenderAgentTaskItem;
      if (task.tool !== null && task.tool.toolUseId.length > 0) out.add(task.tool.toolUseId);
      if (task.update !== null) {
        out.add(task.update.taskId);
        if (task.update.parentToolUseId.length > 0) out.add(task.update.parentToolUseId);
      }
    } else if (item.type === 'subagent_group') {
      const group = item as RenderSubagentGroupItem;
      out.add(item.key.replace(/^subagent-/, ''));
      collectRenderedTaskKeys(group.children, out);
    } else if (item.type === 'work_group') {
      collectRenderedTaskKeys((item as RenderWorkGroupItem).children, out);
    }
  }
}

/**
 * 对齐 Mobile scopeUnsettledToolsToActiveTail：被中断的旧轮次可能永久缺少
 * tool_result，只有最后一条真实用户消息后的 active tail 可以保持运行态。
 */
function scopeUnsettledToolsToActiveTail(items: RenderItem[], isSessionStreaming: boolean): void {
  let lastUserIndex = -1;
  for (let i = items.length - 1; i >= 0; i--) {
    if (isWorkRunUserBoundary(items[i])) {
      lastUserIndex = i;
      break;
    }
  }
  if (lastUserIndex < 0) return;

  let settleBeforeIndex = lastUserIndex;
  for (let i = items.length - 1; i > lastUserIndex; i--) {
    if (items[i].type !== 'message') continue;
    const messageItem = items[i] as RenderMessageItem;
    if (messageItem.kind === 'assistant'
      && messageItem.body.trim().length > 0
      && messageItem.message !== undefined
      && !messageItem.message.isStreaming
      && (!isSessionStreaming || messageItem.message.turnCompleted)) {
      settleBeforeIndex = i;
      break;
    }
  }
  for (let i = 0; i < settleBeforeIndex; i++) {
    if (items[i].type !== 'tool_group') continue;
    const tools = (items[i] as RenderToolGroupItem).tools;
    for (let j = 0; j < tools.length; j++) {
      if (!tools[j].hasResult) tools[j].hasResult = true;
    }
  }
}

const HISTORY_GAP_SPLIT_MS = 30 * 60 * 1000;
const DELIVERY_PROSE_MIN_LENGTH = 600;
const MARKDOWN_HEADING_RE = /^[ \t]{0,3}#{1,6}[ \t]+\S/m;
const MARKDOWN_TABLE_DIVIDER_RE = /^[ \t]{0,3}\|?[ \t]*:?-{3,}:?[ \t]*\|[-:| \t]*$/m;
const MARKDOWN_LIST_ITEM_RE = /^[ \t]{0,3}(?:[-*+][ \t]+|\d{1,3}[.)][ \t]+)\S/gm;

/** 与 packages/maker-shared/src/messageRender.ts 同口径：user / 空洞是 turn 边界。 */
function groupMessageWorkRuns(
  items: RenderItem[], isSessionStreaming: boolean, keepHiddenDispatchBoundaries: boolean,
): RenderItem[] {
  const out: RenderItem[] = [];
  let currentTurn: RenderItem[] = [];
  let prevEndMs = 0;
  let hasPrevEnd = false;
  // 本轮用户消息时间：完成态工作过程的时长起点优先锚它，而不是段内首个 activity，
  // 否则用户发送到首个动作之间的等待时间被吞掉（与共享投影 turnStartMs 同口径）。
  let turnStartMs = 0;
  const flushTurn = (activeTail: boolean, resumed: boolean = false): void => {
    if (currentTurn.length === 0) return;
    if (activeTail && isSessionStreaming) {
      let completedIndex = -1;
      for (let itemIndex = currentTurn.length - 1; itemIndex >= 0; itemIndex--) {
        const item = currentTurn[itemIndex];
        if (isAssistantAnswerCandidate(item) && (item as RenderMessageItem).message?.turnCompleted) {
          completedIndex = itemIndex;
          break;
        }
      }
      let activeStartMs = turnStartMs;
      if (completedIndex >= 0) {
        const completed = currentTurn.slice(0, completedIndex + 1);
        const answered = groupAnsweredTurnItems(completed, turnStartMs);
        const grouped = answered.handled ? answered.items : completed;
        for (let itemIndex = 0; itemIndex < grouped.length; itemIndex++) out.push(grouped[itemIndex]);
        activeStartMs = boundaryTimestamp(currentTurn[completedIndex]);
      }
      const active = groupActiveWorkRuns(currentTurn.slice(completedIndex + 1), activeStartMs);
      for (let i = 0; i < active.length; i++) out.push(active[i]);
    } else {
      const answered = groupAnsweredTurnItems(currentTurn, turnStartMs, resumed);
      const grouped = answered.handled ? answered.items
        : groupLegacyWorkRuns(currentTurn, turnStartMs);
      for (let i = 0; i < grouped.length; i++) out.push(grouped[i]);
    }
    currentTurn = [];
  };
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (item.type === 'message' && (item as RenderMessageItem).hidden
      && (item as RenderMessageItem).kind !== 'user') continue;
    const start = itemStartTimestamp(item);
    if (hasPrevEnd && start > 0 && start - prevEndMs > HISTORY_GAP_SPLIT_MS) {
      flushTurn(false);
      turnStartMs = 0;
    }
    if (isWorkRunUserBoundary(item)) {
      flushTurn(false, isRenderContinuation((item as RenderMessageItem).message));
      if (!(item as RenderMessageItem).hidden
        || (keepHiddenDispatchBoundaries && isHiddenOrcaDispatchBoundary(item))) out.push(item);
      const userEnd = itemEndTimestamp(item);
      if (userEnd > 0) {
        prevEndMs = hasPrevEnd ? Math.max(prevEndMs, userEnd) : userEnd;
        hasPrevEnd = true;
      }
      turnStartMs = itemStartTimestamp(item);
      continue;
    }
    currentTurn.push(item);
    const end = itemEndTimestamp(item);
    if (end > 0) {
      prevEndMs = hasPrevEnd ? Math.max(prevEndMs, end) : end;
      hasPrevEnd = true;
    }
  }
  flushTurn(true);
  return out;
}

function groupAnsweredTurnItems(items: RenderItem[], turnStartMs: number = 0,
  resumed: boolean = false): GroupedTurnResult {
  const result = new GroupedTurnResult();
  const answers = new Set<number>();
  const sealed: number[] = [];
  let lastAnswerIndex = -1;
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (isAssistantAnswerCandidate(item)) {
      lastAnswerIndex = i;
      const message = (item as RenderMessageItem).message;
      if (message !== undefined && message.turnCompleted) {
        sealed.push(i);
      }
    }
  }
  if (lastAnswerIndex < 0 && !resumed) {
    result.items = items.slice();
    result.handled = false;
    return result;
  }

  if (sealed.length > 0) {
    let segmentStart = 0;
    for (let sealIndex = 0; sealIndex < sealed.length; sealIndex++) {
      const sealedIndex = sealed[sealIndex];
      let lastWork = -1;
      for (let itemIndex = sealedIndex - 1; itemIndex >= segmentStart; itemIndex--) {
        if (isWorkActivityItem(items[itemIndex])) {
          lastWork = itemIndex;
          break;
        }
      }
      let answerStart = sealedIndex;
      while (answerStart > lastWork + 1
        && answerStart > segmentStart
        && isAssistantAnswerCandidate(items[answerStart - 1])
        && canPrependToAnswer(items[answerStart - 1])) {
        answerStart -= 1;
      }
      let keep = !resumed && sealIndex === sealed.length - 1;
      for (let itemIndex = answerStart; itemIndex <= sealedIndex && !keep; itemIndex++) {
        keep = isAssistantAnswerCandidate(items[itemIndex]) && isDeliveryProseItem(items[itemIndex]);
      }
      if (keep) {
        for (let itemIndex = answerStart; itemIndex <= sealedIndex; itemIndex++) {
          if (isAssistantAnswerCandidate(items[itemIndex])) answers.add(itemIndex);
        }
      }
      segmentStart = sealedIndex + 1;
    }
  } else if (!resumed) {
    let hasWorkAfter = false;
    for (let i = lastAnswerIndex + 1; i < items.length; i++) {
      if (isWorkActivityItem(items[i])) hasWorkAfter = true;
    }
    // 旧数据没有 turn seal 且最后一条正文后还有工具：无法安全判断终稿，保留旧兼容路径。
    if (hasWorkAfter) {
      result.items = items.slice();
      result.handled = false;
      return result;
    }
    let lastWork = -1;
    for (let i = lastAnswerIndex - 1; i >= 0; i--) {
      if (isWorkActivityItem(items[i])) {
        lastWork = i;
        break;
      }
    }
    let answerStart = lastAnswerIndex;
    while (answerStart > lastWork + 1 && isAssistantAnswerCandidate(items[answerStart - 1])
      && canPrependToAnswer(items[answerStart - 1])) {
      answerStart -= 1;
    }
    for (let i = answerStart; i <= lastAnswerIndex; i++) {
      if (isAssistantAnswerCandidate(items[i])) answers.add(i);
    }
  }

  const out: RenderItem[] = [];
  let run: RenderItem[] = [];
  let previousBoundaryMs = turnStartMs;
  const flushRun = (nextItem?: RenderItem): void => {
    if (run.length === 0) return;
    out.push(createCompletedWorkGroup(run, nextItem, previousBoundaryMs));
    run = [];
  };
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (!answers.has(i) && !isDeliveryProseItem(item) && isWorkChild(item)) {
      run.push(item);
    } else {
      flushRun(item);
      out.push(item);
      previousBoundaryMs = boundaryTimestamp(item);
    }
  }
  flushRun();
  result.items = out;
  result.handled = true;
  return result;
}

function groupLegacyWorkRuns(items: RenderItem[], turnStartMs: number = 0): RenderItem[] {
  const out: RenderItem[] = [];
  let run: RenderItem[] = [];
  let previousBoundaryMs = turnStartMs;
  const flushRun = (nextItem?: RenderItem): void => {
    if (run.length === 0) return;
    out.push(createWorkGroup(run, nextItem, false, previousBoundaryMs));
    run = [];
  };
  for (let i = 0; i < items.length; i++) {
    if (isWorkActivityItem(items[i])) run.push(items[i]);
    else {
      flushRun(items[i]);
      out.push(items[i]);
      previousBoundaryMs = boundaryTimestamp(items[i]);
    }
  }
  flushRun();
  return foldFinishedWorkPhases(out, turnStartMs);
}

/** 流式尾部保留 assistant 正文，动作按连续段折叠，避免生成过程中跳动整屏。 */
function groupActiveWorkRuns(items: RenderItem[], turnStartMs: number = 0): RenderItem[] {
  let lastCompletedBoundaryIndex = -1;
  let streamingActivityIndex = -1;
  for (let i = items.length - 1; i >= 0; i--) {
    if (isAssistantAnswerCandidate(items[i]) || isCompactBoundaryItem(items[i])) {
      lastCompletedBoundaryIndex = i;
      break;
    }
    if (streamingActivityIndex < 0 && isWorkActivityItem(items[i])) streamingActivityIndex = i;
  }
  for (let i = 0; i < items.length; i++) {
    if (items[i].type === 'todo') {
      (items[i] as RenderTodoCardItem).isStreaming = i > lastCompletedBoundaryIndex;
    }
  }

  const out: RenderItem[] = [];
  let run: RenderItem[] = [];
  let runLastIndex = -1;
  let previousBoundaryMs = turnStartMs;
  const flushRun = (nextItem?: RenderItem): void => {
    if (run.length === 0) return;
    out.push(createWorkGroup(run, nextItem, runLastIndex === streamingActivityIndex,
      previousBoundaryMs, true));
    run = [];
    runLastIndex = -1;
  };
  for (let i = 0; i < items.length; i++) {
    if (isWorkActivityItem(items[i])) {
      run.push(items[i]);
      runLastIndex = i;
    }
    else {
      flushRun(items[i]);
      out.push(items[i]);
      previousBoundaryMs = boundaryTimestamp(items[i]);
    }
  }
  flushRun();
  return foldFinishedWorkPhases(out, turnStartMs, true);
}

/** Fold a completed prefix, leaving the current phase and its narration as normal list rows. */
function foldFinishedWorkPhases(items: RenderItem[], turnStartMs: number, activeTurn: boolean = false): RenderItem[] {
  let lastWork = -1;
  let terminalAnswerStart = items.length;
  for (let i = items.length - 1; i >= 0; i--) {
    if (items[i].type === 'work_group') { lastWork = i; break; }
    if (isAssistantAnswerCandidate(items[i])) {
      terminalAnswerStart = i;
      while (terminalAnswerStart > 0 && isAssistantAnswerCandidate(items[terminalAnswerStart - 1])) {
        terminalAnswerStart--;
      }
      break;
    }
  }
  const foldable = (index: number): boolean => items[index].type === 'work_group'
    || (index < terminalAnswerStart && isWorkChild(items[index]) && !isDeliveryProseItem(items[index]));
  const out: RenderItem[] = [];
  let start = 0;
  const flush = (end: number): void => {
    let stop = end;
    if (lastWork >= 0 && end - 1 === lastWork) {
      stop--;
      while (stop > start && items[stop - 1].type !== 'work_group') stop--;
    }
    const children = items.slice(start, stop);
    if (children.length < 2 || !children.some((child: RenderItem): boolean => child.type === 'work_group')) {
      for (let i = start; i < end; i++) out.push(items[i]);
      return;
    }
    const flat: RenderItem[] = [];
    for (const child of children) {
      if (child.type === 'work_group') {
        for (const step of (child as RenderWorkGroupItem).children) flat.push(step);
      } else flat.push(child);
    }
    const group = createWorkGroup(flat, items[stop], false,
      start === 0 ? turnStartMs : boundaryTimestamp(items[start - 1]), activeTurn);
    group.key = 'work-summary-' + workChildKey(flat[0]);
    group.children = children;
    out.push(group);
    for (let i = stop; i < end; i++) out.push(items[i]);
  };
  for (let index = 0; index < items.length; index++) {
    if (foldable(index)) continue;
    flush(index);
    out.push(items[index]);
    start = index + 1;
  }
  flush(items.length);
  return out;
}

function isAssistantAnswerCandidate(item: RenderItem): boolean {
  if (item.type !== 'message') return false;
  const message = (item as RenderMessageItem).message;
  return (item as RenderMessageItem).kind === 'assistant'
    && message !== undefined
    && !message.failedSamplingAttempt
    && (item as RenderMessageItem).body.trim().length > 0;
}

function canPrependToAnswer(item: RenderItem): boolean {
  return item.type !== 'message' || readStr((item as RenderMessageItem).message?.agentMeta, 'assistantPhase') !== 'commentary';
}

/** 已证实失败的采样输出：沿用工作过程折叠，绝不当最终回答（对齐共享 isWorkActivityItem）。 */
function isFailedSamplingItem(item: RenderItem): boolean {
  if (item.type !== 'message') return false;
  const message = (item as RenderMessageItem).message;
  return (item as RenderMessageItem).kind === 'assistant' && message !== undefined && message.failedSamplingAttempt;
}

function isCompactBoundaryItem(item: RenderItem): boolean {
  if (item.type !== 'message') return false;
  const message = (item as RenderMessageItem).message;
  return (item as RenderMessageItem).kind === 'system'
    && message !== undefined
    && message.systemCardType === 'compact';
}

function isWorkActivityItem(item: RenderItem): boolean {
  if (item.type === 'agent_task') {
    const task = item as RenderAgentTaskItem;
    const tool = task.tool;
    return deriveAgentTaskStatus(
      task.update?.status ?? '',
      tool?.toolName ?? '',
      tool?.inputRaw ?? '',
      tool?.resultText ?? '',
      tool?.agentTaskStatus ?? '',
    ) !== 'running';
  }
  return item.type === 'thinking' || item.type === 'tool_group' || isFailedSamplingItem(item);
}

function isWorkChild(item: RenderItem): boolean {
  return isWorkActivityItem(item) || isAssistantAnswerCandidate(item);
}

function isDeliveryProseItem(item: RenderItem): boolean {
  if (!isAssistantAnswerCandidate(item)) return false;
  const body = ((item as RenderMessageItem).body).trim();
  // 对齐共享 isDeliveryProseText：富组件回答本身就是交付内容。
  if ((item as RenderMessageItem).richParts.length > 0 || hasRichAnswer(body)) return true;
  if (body.length >= DELIVERY_PROSE_MIN_LENGTH) return true;
  if (MARKDOWN_HEADING_RE.test(body) || MARKDOWN_TABLE_DIVIDER_RE.test(body)) return true;
  if (/!\[[^\]\n]*\]\([^)\s]+(?:\s[^)]*)?\)/.test(body)
    || /<img(?=[\s/>])[^<>]*\ssrc\s*=\s*["']?[^\s"'<>]+[^<>]*>/i.test(body)) return true;
  const listItems = body.match(MARKDOWN_LIST_ITEM_RE);
  return listItems !== null && listItems.length >= 3;
}

/** 边界项（用户消息 / assistant 正文）的时间戳；非 message 卡片不作为时间边界。
 *  交互卡按作答确认时刻（没有则退回段内首个活动），不把等人回答的时间算进工作时长。 */
function boundaryTimestamp(item?: RenderItem): number {
  if (item === undefined || item.type !== 'message') return 0;
  const message = (item as RenderMessageItem).message;
  if (message !== undefined && (message.role === 'ask_user' || message.role === 'plan_review')) {
    return interactionAcceptedAtMs(message);
  }
  return itemStartTimestamp(item);
}

function workChildrenHaveRunningTool(children: RenderItem[]): boolean {
  return children.some((child: RenderItem): boolean => {
    if (child.type === 'tool_group') {
      return (child as RenderToolGroupItem).tools.some((tool: RenderToolItem): boolean => !tool.hasResult);
    }
    if (child.type === 'thinking') return (child as RenderThinkingItem).hostHasRunningTools;
    return child.type === 'work_group' && workChildrenHaveRunningTool((child as RenderWorkGroupItem).children);
  });
}

function createWorkGroup(
  children: RenderItem[],
  nextItem?: RenderItem,
  isStreaming: boolean = false,
  previousBoundaryMs: number = 0,
  activeTurn: boolean = false,
): RenderWorkGroupItem {
  const group = new RenderWorkGroupItem();
  group.type = 'work_group';
  // 失败采样正文也会进组：组身份与时长起点优先锚第一个真实动作（对齐共享 firstActivity）。
  let firstActivity = children[0];
  for (let i = 0; i < children.length; i++) {
    if (!isFailedSamplingItem(children[i])) {
      firstActivity = children[i];
      break;
    }
  }
  group.key = `work-${workChildKey(firstActivity)}`;
  group.children = children.slice();
  group.isStreaming = isStreaming;
  group.hasRunningTools = activeTurn && !isStreaming && workChildrenHaveRunningTool(children);
  const anchor = itemStartTimestamp(firstActivity);
  // 段起点优先锚上一个边界（本轮用户消息 / 上一句正文），与桌面活表口径一致；
  // 边界缺失（窗口截断、历史空洞）或时序异常时退回段内首个动作时间。
  const start = previousBoundaryMs > 0 && (anchor <= 0 || previousBoundaryMs <= anchor)
    ? previousBoundaryMs
    : anchor;
  if (start > 0) group.startedAtMs = start;
  // 隐藏的异步作答行只占时间线位置，不是工作结束的时刻。
  const nextIsHiddenAsyncAnswer = nextItem !== undefined && nextItem.type === 'message'
    && ((nextItem as RenderMessageItem).message?.clientId ?? '').startsWith(ASYNC_QUESTION_ANSWERED_CLIENT_ID_PREFIX);
  const nextStart = nextItem === undefined || nextIsHiddenAsyncAnswer ? 0 : itemStartTimestamp(nextItem);
  const end = nextStart > 0 ? nextStart : workRunFallbackEnd(children);
  if (start > 0 && end >= start) group.durationMs = end - start;
  return group;
}

function createCompletedWorkGroup(
  run: RenderItem[],
  nextItem?: RenderItem,
  previousBoundaryMs: number = 0,
): RenderWorkGroupItem {
  let hasAssistantText = false;
  for (let i = 0; i < run.length; i++) {
    if (isAssistantAnswerCandidate(run[i])) hasAssistantText = true;
  }
  if (!hasAssistantText) return createWorkGroup(run, nextItem, false, previousBoundaryMs);

  const children: RenderItem[] = [];
  let activityRun: RenderItem[] = [];
  let innerPreviousBoundaryMs = previousBoundaryMs;
  const flushActivityRun = (nextActivity?: RenderItem): void => {
    if (activityRun.length === 0) return;
    children.push(createWorkGroup(activityRun, nextActivity, false, innerPreviousBoundaryMs));
    activityRun = [];
  };
  for (let i = 0; i < run.length; i++) {
    const item = run[i];
    if (isWorkActivityItem(item)) {
      activityRun.push(item);
    } else {
      flushActivityRun(item);
      children.push(item);
      innerPreviousBoundaryMs = boundaryTimestamp(item);
    }
  }
  flushActivityRun(nextItem);
  const outer = createWorkGroup(run, nextItem, false, previousBoundaryMs);
  outer.key = `work-summary-${workChildKey(run[0])}`;
  outer.children = children;
  outer.isStreaming = false;
  return outer;
}

function workRunFallbackEnd(run: RenderItem[]): number {
  let latest = 0;
  for (let i = 0; i < run.length; i++) {
    latest = Math.max(latest, itemEndTimestamp(run[i]));
  }
  return latest;
}

function workChildKey(item: RenderItem): string {
  return item.key.length > 0 ? item.key : 'activity';
}

function itemStartTimestamp(item: RenderItem): number {
  if (item.type === 'thinking') return parseIsoMs((item as RenderThinkingItem).createdAt);
  if (item.type === 'tool_group') {
    const tools = (item as RenderToolGroupItem).tools;
    return tools.length > 0 ? parseIsoMs(tools[0].createdAt) : 0;
  }
  if (item.type === 'message') {
    const message = (item as RenderMessageItem).message;
    return message === undefined ? 0 : parseIsoMs(message.createdAt);
  }
  if (item.type === 'agent_task') return parseIsoMs((item as RenderAgentTaskItem).createdAt);
  if (item.type === 'work_group') {
    const children = (item as RenderWorkGroupItem).children;
    return children.length > 0 ? itemStartTimestamp(children[0]) : 0;
  }
  return 0;
}

function itemEndTimestamp(item: RenderItem): number {
  if (item.type === 'thinking') {
    const thinking = item as RenderThinkingItem;
    const start = parseIsoMs(thinking.createdAt);
    return start > 0 ? start + Math.max(0, thinking.durationMs) : 0;
  }
  if (item.type === 'tool_group') {
    const tools = (item as RenderToolGroupItem).tools;
    let latest = 0;
    for (let i = 0; i < tools.length; i++) {
      latest = Math.max(latest, parseIsoMs(tools[i].createdAt), parseIsoMs(tools[i].settledAt));
    }
    return latest;
  }
  if (item.type === 'work_group') {
    const children = (item as RenderWorkGroupItem).children;
    let latest = 0;
    for (let i = 0; i < children.length; i++) latest = Math.max(latest, itemEndTimestamp(children[i]));
    return latest;
  }
  if (item.type === 'agent_task') {
    const task = item as RenderAgentTaskItem;
    let latest = parseIsoMs(task.createdAt);
    if (task.update !== null) latest = Math.max(latest, parseIsoMs(task.update.updatedAt));
    if (task.tool !== null) latest = Math.max(latest, parseIsoMs(task.tool.settledAt));
    return latest;
  }
  return itemStartTimestamp(item);
}

function parseIsoMs(iso: string): number {
  if (iso.length === 0) {
    return 0;
  }
  const ts = Date.parse(iso);
  return Number.isFinite(ts) ? ts : 0;
}

function normalizeKind(role: string): string {
  if (role === 'user') return 'user';
  if (role === 'assistant') return 'assistant';
  if (role === 'error') return 'error';
  if (role === 'agent_switch') return 'agent_switch';
  if (role === 'ask_user') return 'ask_user';
  return 'system';
}

function labelOf(role: string): string {
  switch (role) {
    case 'user':
      return '你';
    case 'assistant':
      return '助手';
    case 'error':
      return '错误';
    case 'agent_switch':
      return '切换';
    case 'ask_user':
      return '询问';
    case 'plan_review':
      return '计划';
    default:
      return role;
  }
}

/** orca 通讯工具的空结果隐藏（对齐 shouldHideToolResult）。 */
function shouldHideToolResult(toolName: string, content: string): boolean {
  const normalized = toolName.replace(/^mcp__/, 'mcp:').replace(/__/g, ':');
  const isOrca = normalized === 'mcp:orca_worker_bridge:send_to_lead'
    || normalized === 'mcp:orca_worker_bridge:read_lead'
    || normalized === 'mcp:orca_worker_bridge:lead_status'
    || toolName === 'send_to_lead'
    || toolName === 'read_lead'
    || toolName === 'lead_status';
  if (!isOrca) {
    return false;
  }
  if (content.trim().length === 0) {
    return true;
  }
  return false;
}
