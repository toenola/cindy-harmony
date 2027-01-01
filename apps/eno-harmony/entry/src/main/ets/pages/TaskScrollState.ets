import { TaskSplitDetailPresentation } from './TaskSplitLayout';
/** TaskPage 消息列表索引与贴底重试的纯逻辑。 */

import { deriveAgentTaskStatus, WorkflowProgressEntry } from '../core/messages/AgentTaskStore';
import { AskQuestionHistoryItem } from '../core/interactions/AskUserQuestions';
import {
  RenderAgentTaskItem,
  RenderItem,
  RenderMessageItem,
  RenderSubagentGroupItem,
  RenderThinkingItem,
  RenderTodoCardItem,
  RenderToolGroupItem,
  RenderToolMediaItem,
  RenderToolItem,
  RenderWorkGroupItem,
} from '../core/messages/MessageRender';

/** 等首轮布局、下一帧与较慢的复杂卡片测量分别收敛；新一轮更新会取消旧代次。 */
export const FOLLOW_LATEST_RETRY_DELAYS: number[] = [24, 80, 180];

/** 与 Mobile/iOS 一致：短首屏在没有用户手势时最多再补三页。 */
export const INITIAL_HISTORY_AUTOFILL_PAGES: number = 3;

export function canFollowLatest(followingLatest: boolean, listTouchActive: boolean,
  loadingOlder: boolean, hasContent: boolean): boolean {
  return followingLatest && !listTouchActive && !loadingOlder && hasContent;
}

/** 历史分页提前两个可视区域触发；至少保留 96vp，避免触顶后才开始请求。 */
export const HISTORY_PREFETCH_VIEWPORTS: number = 2;
export const HISTORY_PREFETCH_MIN_DISTANCE: number = 96;

/** Composer 只响应明确的连续浏览意图，过滤手指抖动和单帧布局位移。 */
export const COMPOSER_SCROLL_NOISE: number = 0.25;
export const COMPOSER_SCROLL_HIDE_DISTANCE: number = 10;
export const COMPOSER_SCROLL_SHOW_DISTANCE: number = 8;
export const COMPOSER_SCROLL_ACTION_NONE: number = 0;
export const COMPOSER_SCROLL_ACTION_HIDE: number = 1;
export const COMPOSER_SCROLL_ACTION_SHOW: number = -1;

export class ComposerScrollUpdate {
  intent: number = 0;
  action: number = COMPOSER_SCROLL_ACTION_NONE;

  constructor(intent: number, action: number) {
    this.intent = intent;
    this.action = action;
  }
}

/**
 * 会话详情中手指向上滑时隐藏 Composer，手指向下滑时恢复。
 * TaskPage 的 onDidScroll 实机方向为负值对应手指上滑、正值对应手指下滑，
 * 这里按用户手势而不是内容位移命名行为。
 * 正负方向切换会重新累计，避免一次犹豫手势把两种意图叠加；编辑、附件和运行态
 * 由 canHide 统一保护，此时任何滚动都只允许恢复，不允许继续隐藏。
 */
export function updateComposerScrollVisibility(
  currentIntent: number,
  scrollOffset: number,
  canHide: boolean,
): ComposerScrollUpdate {
  if (!canHide) {
    return new ComposerScrollUpdate(0, COMPOSER_SCROLL_ACTION_SHOW);
  }
  if (Math.abs(scrollOffset) < COMPOSER_SCROLL_NOISE) {
    return new ComposerScrollUpdate(currentIntent, COMPOSER_SCROLL_ACTION_NONE);
  }

  let nextIntent = currentIntent;
  if (scrollOffset > 0) {
    if (nextIntent < 0) nextIntent = 0;
    nextIntent += scrollOffset;
    if (nextIntent >= COMPOSER_SCROLL_SHOW_DISTANCE) {
      return new ComposerScrollUpdate(0, COMPOSER_SCROLL_ACTION_SHOW);
    }
    return new ComposerScrollUpdate(nextIntent, COMPOSER_SCROLL_ACTION_NONE);
  }

  if (nextIntent > 0) nextIntent = 0;
  nextIntent += scrollOffset;
  if (nextIntent <= -COMPOSER_SCROLL_HIDE_DISTANCE) {
    return new ComposerScrollUpdate(0, COMPOSER_SCROLL_ACTION_HIDE);
  }
  return new ComposerScrollUpdate(nextIntent, COMPOSER_SCROLL_ACTION_NONE);
}

/** 与 Mobile 同源：按可视区域高度计算历史预加载距离，未测量时退回最小阈值。 */
export function historyPrefetchDistance(viewportHeight: number): number {
  const measuredHeight = Number.isFinite(viewportHeight) && viewportHeight > 0
    ? viewportHeight : 0;
  return Math.max(
    HISTORY_PREFETCH_MIN_DISTANCE,
    measuredHeight * HISTORY_PREFETCH_VIEWPORTS,
  );
}

/**
 * 根据 Scroller 的绝对 yOffset 判断是否接近历史起点。
 * List 的 currentOffset().yOffset 在起点为 0，向列表末尾移动时递增；
 * atStart 用于 onReachStart 已经确认边界、但 offset 尚未完成同步的那一帧。
 */
export function isNearHistoryStart(
  yOffset: number,
  viewportHeight: number,
  atStart: boolean = false,
): boolean {
  if (atStart) return true;
  if (!Number.isFinite(yOffset)) return false;
  return yOffset <= historyPrefetchDistance(viewportHeight);
}

/**
 * 尾部跟随是否应被接管。
 *
 * 用户主动发送被接受（`sendAccepted`）时必须无条件接管：即使当前正在阅读历史，
 * 也要回到底部并持续跟随流式回复（对齐 Mobile 显式重锚语义）。
 *
 * 收到新 push 时**不得**无条件抢回阅读位置：只有本就贴底跟随才继续跟随，
 * 否则保留用户当前位置并提示有新消息。
 */
export function shouldTakeOverTail(
  sendAccepted: boolean,
  followingLatest: boolean,
): boolean {
  return sendAccepted || followingLatest;
}

/**
 * 历史自动预取的电平判定。用户已明确回看时不受首屏预算限制；冷开只使用
 * 有界预算。同一首项已经尝试过则必须停止，避免空页、重复页或失败请求自旋。
 */
export function shouldAutoLoadEarlier(
  userReviewIntent: boolean,
  initialAutofillRemaining: number,
  followingLatest: boolean,
  sessionOpenResolved: boolean,
  initialScrollSettling: boolean,
  loadingOlder: boolean,
  nearStart: boolean,
  hasMore: boolean,
  itemCount: number,
  firstItemKey: string,
  lastAttemptedFirstItemKey: string,
): boolean {
  if (!userReviewIntent && (!followingLatest || initialAutofillRemaining <= 0)) return false;
  if (!sessionOpenResolved || initialScrollSettling || loadingOlder || !nearStart || !hasMore) {
    return false;
  }
  if (itemCount <= 0 || firstItemKey.length === 0) return false;
  return firstItemKey !== lastAttemptedFirstItemKey;
}

/** List 顶部可能有“加载更早”入口；把可见 List index 换算成渲染项 index。 */
export function firstVisibleMessageRenderIndex(
  hasMore: boolean,
  visibleStartIndex: number,
  messageItemCount: number,
): number {
  if (messageItemCount <= 0) return -1;
  const historyHeaderCount = hasMore ? 1 : 0;
  return Math.max(0, Math.min(
    messageItemCount - 1,
    visibleStartIndex - historyHeaderCount,
  ));
}

export function messageListBottomIndex(
  hasMore: boolean,
  messageItemCount: number,
  hasQueueStateBanner: boolean,
  hasTailBanner: boolean,
  queueBubbleCount: number,
): number {
  return (hasMore ? 1 : 0)
    + Math.max(0, messageItemCount)
    + (hasQueueStateBanner ? 1 : 0)
    + (hasTailBanner ? 1 : 0)
    + Math.max(0, queueBubbleCount);
}

/**
 * ArkUI ForEach 会按 key 复用普通对象节点。工作组从 live 收口为 done 时业务 key
 * 必须保持稳定（展开态、搜索和滚动锚点都依赖它），但渲染节点 key 需要带状态位，
 * 才能让“正在工作”立即重建为“已工作”。所有节点统一加类型命名空间；可选的
 * presentationState 负责计划、Agent 和工作步骤等同业务 key 下的展示变化。
 */
export function messageListRenderNodeKey(
  baseKey: string,
  itemType: string,
  isStreaming: boolean,
  presentationState: string = '',
): string {
  // 所有渲染节点都进入同一套带长度的命名空间，避免远端消息 id 恰好与
  // work_group 派生 key 同名时产生跨类型碰撞；业务 key 本身不受影响。
  const identity = `render:${itemType.length}:${itemType}:${baseKey.length}:${baseKey}`;
  const lifecycle = itemType === 'work_group'
    ? `${identity}:work:${isStreaming ? 'live' : 'done'}`
    : identity;
  if (presentationState.length > 0) {
    return `${lifecycle}:state:${presentationState.length}:${presentationState}`;
  }
  return lifecycle;
}

function textRevision(value: string): string {
  let hash = 2166136261;
  for (let i = 0; i < value.length; i++) {
    hash ^= value.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return `${value.length}:${(hash >>> 0).toString(36)}`;
}

function toolPresentationState(tool: RenderToolItem): string {
  const mediaState: string[] = [];
  for (let i = 0; i < tool.media.length; i++) {
    mediaState.push(textRevision(tool.media[i].url));
  }
  for (let i = 0; i < tool.richMedia.length; i++) {
    mediaState.push(`${tool.richMedia[i].kind}:${textRevision(tool.richMedia[i].url)}`);
  }
  for (let i = 0; i < tool.processMedia.length; i++) {
    mediaState.push(`p:${tool.processMedia[i].kind}:${textRevision(tool.processMedia[i].url)}`);
  }
  return [
    `id:${textRevision(tool.toolUseId)}`,
    `n:${textRevision(tool.toolName)}`,
    `i:${textRevision(tool.inputRaw)}`,
    `r:${tool.hasResult ? '1' : '0'}`,
    `e:${tool.hasError ? '1' : '0'}`,
    `o:${textRevision(tool.resultText)}`,
    `a:${textRevision(tool.agentTaskStatus)}`,
    `d:${tool.diff === null ? '0' : '1'}`,
    `m:${mediaState.join(',')}`,
    `f:${textRevision(tool.failedImageDeliveryId)}`,
  ].join('|');
}

function workflowPresentationState(entries: WorkflowProgressEntry[]): string {
  const states: string[] = [];
  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    states.push([
      entry.index.toString(),
      textRevision(entry.type),
      textRevision(entry.state),
      textRevision(entry.label),
      textRevision(entry.title),
      textRevision(entry.lastToolName),
      textRevision(entry.resultPreview),
      textRevision(entry.error),
    ].join(':'));
  }
  return states.join(',');
}

function agentTaskPresentationState(item: RenderAgentTaskItem): string {
  const tool = item.tool;
  const update = item.update;
  const status = deriveAgentTaskStatus(
    update?.status ?? '',
    tool?.toolName ?? '',
    tool?.inputRaw ?? '',
    tool?.resultText ?? '',
    tool?.agentTaskStatus ?? '',
  );
  const usage = update?.usage;
  return [
    `s:${status}`,
    `t:${tool === null ? '' : toolPresentationState(tool)}`,
    `u:${update === null ? '' : textRevision(update.updatedAt)}`,
    `p:${update === null ? '' : textRevision(update.provider)}`,
    `h:${update === null ? '' : textRevision(update.title)}`,
    `d:${update === null ? '' : textRevision(update.description)}`,
    `m:${update === null ? '' : textRevision(update.summary)}`,
    `f:${update === null ? '' : textRevision(update.outputFile)}`,
    `l:${update === null ? '' : textRevision(update.lastToolName)}`,
    `w:${update === null ? '' : workflowPresentationState(update.workflowProgress)}`,
    `g:${usage === null || usage === undefined
      ? '' : `${usage.totalTokens}:${usage.toolUses}:${usage.durationMs}`}`,
  ].join('|');
}

/**
 * 普通 RenderItem 不是 @Observed 对象；ForEach 业务 key 相同就会继续持有旧 Builder
 * 参数。这里只编码会改变卡片展示的状态/内容，业务 key 仍由消息、折叠态和滚动锚点持有。
 */
export function messageListItemPresentationState(item: RenderItem): string {
  if (item.type === 'todo') {
    const todo = item as RenderTodoCardItem;
    const states: string[] = [];
    for (let i = 0; i < todo.todos.length; i++) {
      states.push(`${todo.todos[i].seq}:${todo.todos[i].status}:${textRevision(todo.todos[i].content)}`);
    }
    return `todo:${todo.isStreaming ? 'live' : 'done'}:${states.join(',')}`;
  }
  if (item.type === 'agent_task') {
    return `agent:${agentTaskPresentationState(item as RenderAgentTaskItem)}`;
  }
  if (item.type === 'tool_media') {
    const media = item as RenderToolMediaItem;
    return 'media:' + textRevision(JSON.stringify([media.cardIds, Array.from(media.cardImages.entries()), media.images, media.media, media.files]));
  }
  if (item.type === 'tool_group') {
    const group = item as RenderToolGroupItem;
    const states: string[] = [];
    for (let i = 0; i < group.tools.length; i++) {
      states.push(`${i}:${toolPresentationState(group.tools[i])}`);
    }
    return `tools:${states.join(',')}`;
  }
  if (item.type === 'thinking') {
    const thinking = item as RenderThinkingItem;
    return `thinking:${thinking.redacted ? '1' : '0'}:${thinking.durationMs}:${textRevision(thinking.body)}`;
  }
  if (item.type === 'work_group') {
    const work = item as RenderWorkGroupItem;
    const states: string[] = [];
    for (let i = 0; i < work.children.length; i++) {
      const child = work.children[i];
      const state = messageListItemPresentationState(child);
      states.push(`${i}:${textRevision(child.key)}:${state.length}:${state}`);
    }
    return `work:${work.isStreaming ? 'live' : work.hasRunningTools ? 'background' : 'done'}:${states.join(',')}`;
  }
  if (item.type === 'message') {
    // 提问卡从乐观作答到落库会换状态与作答时刻，节点必须随之重建。
    const message = item as RenderMessageItem;
    const card = message.askHistoryCard;
    if (card !== null) {
      const statuses = card.items.map((entry: AskQuestionHistoryItem) => `${entry.status}:${entry.answerItems.length}`);
      return `ask:${card.kind}:${statuses.join(',')}:${message.message?.createdAt ?? ''}`;
    }
    return [message.kind, textRevision(message.body), String(message.message?.isStreaming === true),
      String(message.isTurnFinalAssistant), String(message.hidden), textRevision(message.message?.sessionId ?? ''),
      textRevision(message.message?.createdAt ?? ''), textRevision(JSON.stringify(message.images)),
      textRevision(JSON.stringify(message.files)), message.errorGuidance, message.errorProviderId,
      message.orcaDispatch.length > 0 ? textRevision(JSON.stringify(message.orcaDispatch)) : '',
      message.companionReplyQuote === null ? '' : textRevision(JSON.stringify(message.companionReplyQuote)),
      message.memoryReads.length > 0 ? textRevision(JSON.stringify(message.memoryReads)) : '',
      message.memoryWrites.length > 0 ? textRevision(JSON.stringify(message.memoryWrites)) : '', textRevision(JSON.stringify(message.message?.systemCardData ?? null))].join(':');
  }
  if (item.type === 'subagent_group') {
    const group = item as RenderSubagentGroupItem;
    const states: string[] = [];
    for (let i = 0; i < group.children.length; i++) {
      const child = group.children[i];
      const state = messageListItemPresentationState(child);
      states.push(`${i}:${textRevision(child.key)}:${state.length}:${state}`);
    }
    const updateState = group.update === null
      ? '' : `${textRevision(group.update.updatedAt)}:${workflowPresentationState(group.update.workflowProgress)}`;
    return [
      `subagent:${group.status}`,
      `d:${group.durationMs}`,
      `m:${textRevision(group.summary)}`,
      `u:${updateState}`,
      `c:${states.join(',')}`,
    ].join('|');
  }
  return '';
}

/** Capture and restore both reject stale presentations, even if only one identity component changed. */
export function taskSplitPresentationFor(
  snapshot: TaskSplitDetailPresentation | undefined, accountEpoch: number, deviceId: string, sessionId: string,
): TaskSplitDetailPresentation | undefined {
  if (snapshot === undefined || accountEpoch < 0 || !deviceId || !sessionId ||
    snapshot.accountEpoch !== accountEpoch || snapshot.deviceId !== deviceId || snapshot.sessionId !== sessionId) {
    return undefined;
  }
  return snapshot;
}

export type WorkerPaneIntentChange = 'inactive' | 'task' | 'role';

export class WorkerPaneIntent {
  open: boolean = false;
  expanded: boolean = false;
}

/** Hiding a resident detail suspends it but doesn't discard the user's pane intent. */
export function workerPaneIntentAfterChange(
  change: WorkerPaneIntentChange, open: boolean, expanded: boolean,
): WorkerPaneIntent {
  const intent = new WorkerPaneIntent();
  if (change === 'inactive') {
    intent.open = open;
    intent.expanded = expanded;
  }
  return intent;
}

/** Recheck both panes after every asynchronous flush, then commit without yielding again. */
export async function flushStableSplitDrafts(
  revision: () => string, flush: () => Promise<void>, current: () => boolean, commit: () => void,
): Promise<void> {
  while (current()) {
    const before = revision();
    await flush();
    if (!current()) return;
    if (revision() === before) {
      commit();
      return;
    }
  }
}

/** Wait for a real pane measurement before mounting the editable surface. */
export function composerEditorExpanded(paneHeight: number, requested: boolean): boolean {
  return Number.isFinite(paneHeight) && paneHeight > 0 && requested;
}

/** The supplied pane height already excludes IME; reserve chrome and bottom safe inset once. */
export function composerEditingBodyLimit(paneHeight: number, bottomInset: number, chrome: number): number {
  return Math.max(1, paneHeight - Math.max(0, bottomInset) - Math.max(0, chrome));
}

export function composerEditorViewport(top: number, bottom: number, headerBottom: number, accessories: number): number {
  return Math.max(0, bottom - Math.max(top, headerBottom) - accessories);
}

export function composerBodyMinimum(limit: number, dragged: number): number {
  return Math.min(limit, Math.max(52, dragged));
}

export function latestTurnReplyIndex(items: RenderItem[]): number {
  let reply = -1;
  for (let i = items.length - 1; i >= 0; i--) {
    const item = items[i];
    if (item.type === 'work_group' || item.type === 'tool_group' || item.type === 'subagent_group'
      || item.type === 'agent_task' || item.type === 'thinking' || item.type === 'todo'
      || (item.type === 'tool_media' && !item.key.startsWith('turn-end-media-'))) break;
    if (item.type !== 'message') continue;
    const row = item as RenderMessageItem;
    const message = row.message;
    if (row.kind === 'error') return -1;
    if (row.kind === 'user' || message?.role === 'user' || message?.isSyntheticTrigger === true
      || message?.role === 'ask_user' || message?.role === 'plan_review'
      || message?.agentMeta?.['assistantPhase'] === 'commentary') break;
    if (row.kind !== 'assistant' || row.hidden || row.orcaCard !== null || message?.systemCardType
      || message?.failedSamplingAttempt || !row.body.trim()) continue;
    if (reply >= 0 && (message?.turnCompleted === true || row.isTurnFinalAssistant)) break;
    reply = i;
  }
  return reply;
}

export function replyQuestionIndex(items: RenderItem[], reply: number): number {
  for (let i = reply - 1; i >= 0; i--) {
    if (items[i].type !== 'message') continue;
    const row = items[i] as RenderMessageItem;
    if (row.kind === 'user') return row.hidden || row.message?.isSyntheticTrigger || row.message?.systemCardType ? -1 : i;
    if (row.askHistoryCard !== null || row.isTurnFinalAssistant || row.message?.turnCompleted) return -1;
  }
  return -1;
}

// 虚拟列表回收提问后，只估算短文本和单个已折叠的工作组。
export function estimatedQuestionLead(items: RenderItem[], question: number, reply: number, expanded: string[] = []): number {
  if (question < 0 || reply >= items.length) return 0;
  let work = 0;
  if (reply === question + 2) {
    const item = items[question + 1];
    if (item.type !== 'work_group' || (item as RenderWorkGroupItem).isStreaming || expanded.includes(item.key)) return 0;
    work = 64;
  } else if (reply !== question + 1) return 0;
  const row = items[question] as RenderMessageItem;
  if (row.images.length || row.files.length || !row.body || row.body.length > 80) return 0;
  const lines = row.body.split(String.fromCharCode(10));
  let count = 0;
  for (const line of lines) count += Math.max(1, Math.ceil(line.length / 12));
  return work + 64 + count * 28;
}

export function longReplyTarget(reply: number, question: number, lead: number, height: number, viewport: number): number {
  if (viewport <= 0 || height <= 0) return -1;
  const fits = question >= 0 && lead > 0 && lead <= viewport - 16 - 120;
  if (height + (fits ? lead : 0) <= Math.max(120, viewport - 16)) return -1;
  return fits ? question : reply;
}

export class SendTailFollow {
  active: boolean = false;
  revision: number = 0;

  private question: string = '';
  private previousReply: string = '';

  accepted(question: string, previousReply: string): void {
    this.question = question;
    this.previousReply = previousReply;
    this.active = true;
    this.revision++;
  }

  observeReply(key: string, question: string): void {
    if (this.active && key && key !== this.previousReply && (!this.question || this.question === question)) this.review();
  }

  review(): void {
    this.active = false;
  }

  ready(paneActive: boolean, resuming: boolean, touching: boolean): boolean {
    return this.active && paneActive && !resuming && !touching;
  }
}
