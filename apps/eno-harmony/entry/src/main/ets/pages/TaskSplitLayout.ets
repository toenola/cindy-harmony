import { SPLIT_HANDLE_THRESHOLD_VP } from '../components/common/SplitHandleInteraction';

export const WIDE_TASK_LAYOUT_MIN_WIDTH = 600;
const THREE_TASK_PANES_MIN_WIDTH = 840;
const HORIZONTAL_FOLD_MIN_HEIGHT = 280;
export const WIDE_TASK_LAYOUT_MIN_SAFE_HEIGHT = 480;
export const WIDE_TASK_LAYOUT_ENTER_SAFE_HEIGHT = 492;
export const TASK_SPLIT_HANDOFF_TTL_MS = 2500;
export const TASK_SPLIT_HANDOFF_PARAM = 'splitHandoffToken';
export const TASK_SPLIT_DIVIDER_WIDTH = 24;
export const TASK_SPLIT_MIN_LIST_WIDTH = 260;
export const TASK_SPLIT_MIN_DETAIL_WIDTH = 320;
export const TASK_SPLIT_MAX_LIST_WIDTH = 420;
export const ORCA_MIN_PANE_WIDTH = TASK_SPLIT_MIN_DETAIL_WIDTH;
export const ORCA_DETAIL_MIN_WIDTH = ORCA_MIN_PANE_WIDTH * 2;

export function isWideSingleTaskPane(width: number, split: boolean): boolean {
  return !split && width >= WIDE_TASK_LAYOUT_MIN_WIDTH;
}

export function orcaLeadPaneWidth(width: number, fraction: number): number {
  if (width < ORCA_DETAIL_MIN_WIDTH) return Math.max(0, width);
  return Math.min(width - ORCA_MIN_PANE_WIDTH, Math.max(ORCA_MIN_PANE_WIDTH, Math.round(width * fraction)));
}
/**
 * 独立详情页转入宽屏双栏时，先把当前任务交还给仍在路由栈中的列表页。
 * 这是一次性内存交接，不持久化，也不会覆盖用户之后在列表中的选择。
 */
/** In-memory presentation only. Draft text and attachment data stay in ComposerDraftStore. */
export class TaskSplitDetailPresentation {
  readingVisit: number = 0;
  panel: string = '';
  accountEpoch: number = -1;
  deviceId: string = '';
  sessionId: string = '';
  sideId: string = '';
  sideIds: string[] = [];
  sideOpen: boolean = false;
  sideMessage: string = '';
  supportsChildId: boolean = false;
  workerId: string = '';
  workerPaneOpen: boolean = false;
  workerExpanded: boolean = false;
  leadPaneFraction: number = 0.5;
  leadMessageClientId: string = '';
  workerMessageClientId: string = '';
  focus: string = '';
  selectionStart: number = 0;
  selectionEnd: number = 0;
}

export class TaskSplitRouteSelection {
  deviceId: string = '';
  sessionId: string = '';
  messageClientId: string = '';
  presentation?: TaskSplitDetailPresentation;
}

let pendingTaskSplitRouteSelection: TaskSplitRouteSelection | null = null;
let pendingHandoffToken: string = '';
let pendingHandoffExpiresAt: number = 0;
let pendingHandoffIsRouteBound: boolean = false;
let pendingHandoffTimer: number = -1;
let handoffGeneration: number = 0;

/** Revokes only the originating attempt, never a newer handoff. */
export function cancelTaskSplitRouteSelection(token: string): void {
  if (token.length === 0 || token !== pendingHandoffToken) return;
  pendingTaskSplitRouteSelection = null;
  pendingHandoffToken = '';
  pendingHandoffExpiresAt = 0;
  pendingHandoffIsRouteBound = false;
  if (pendingHandoffTimer >= 0) clearTimeout(pendingHandoffTimer);
  pendingHandoffTimer = -1;
}

export function handoffTaskSplitRouteSelection(
  deviceId: string,
  sessionId: string,
  messageClientId: string = '',
  presentation?: TaskSplitDetailPresentation,
  routeBound: boolean = false,
  now: number = Date.now(),
): string {
  cancelTaskSplitRouteSelection(pendingHandoffToken);
  const selection = new TaskSplitRouteSelection();
  selection.deviceId = deviceId;
  selection.sessionId = sessionId;
  selection.messageClientId = messageClientId;
  selection.presentation = presentation;
  const token = String(++handoffGeneration);
  pendingHandoffToken = token;
  pendingHandoffExpiresAt = now + TASK_SPLIT_HANDOFF_TTL_MS;
  pendingHandoffIsRouteBound = routeBound;
  pendingTaskSplitRouteSelection = selection;
  pendingHandoffTimer = setTimeout((): void => cancelTaskSplitRouteSelection(token), TASK_SPLIT_HANDOFF_TTL_MS);
  return token;
}

/** A void router.back is not an acknowledgement. Only the target carrying the token can claim it. */
export function consumeTaskSplitRouteSelection(token: string = '', now: number = Date.now()): TaskSplitRouteSelection | null {
  if (pendingTaskSplitRouteSelection === null) return null;
  if (now >= pendingHandoffExpiresAt) {
    cancelTaskSplitRouteSelection(pendingHandoffToken);
    return null;
  }
  if ((pendingHandoffIsRouteBound || token.length > 0) && token !== pendingHandoffToken) return null;
  const selection = pendingTaskSplitRouteSelection;
  cancelTaskSplitRouteSelection(pendingHandoffToken);
  return selection;
}

export function isWideTaskLayout(
  viewportWidth: number,
  safeWidth: number,
  safeHeight: number,
  wasWide: boolean = false,
): boolean {
  return taskPaneLayout({
    safeWidth: Math.min(viewportWidth, safeWidth), safeHeight, wasWide,
  }).windowWide;
}

export interface TaskPaneInput {
  safeWidth: number;
  safeHeight: number;
  wasWide?: boolean;
  creaseStart?: number;
  creaseEnd?: number;
  horizontalHover?: boolean;
  aboveCrease?: number;
  belowCrease?: number;
  detailOpen?: boolean;
  auxOpen?: boolean;
  auxListShown?: boolean;
  auxExpanded?: boolean;
  listCollapsed?: boolean;
  listFullscreen?: boolean;
  requestedListWidth?: number;
}

export type TaskPaneMode = 'single' | 'double' | 'triple';

export class TaskPaneLayout {
  mode: TaskPaneMode = 'single';
  windowWide: boolean = false;
  horizontalFold: boolean = false;
  lowerRegion: boolean = false;
  naturalDivider: boolean = false;
  offsetX: number = 0;
  foregroundWidth: number = 0;
  gapWidth: number = 0;
  listWidth: number = 0;
  retractedListWidth: number = 0;
  detailWidth: number = 0;
  auxWidth: number = 0;
  minListWidth: number = 0;
  maxListWidth: number = 0;
  allowSideBySide: boolean = false;
  canToggleAuxList: boolean = false;
  manualKeyboardAvoidance: boolean = false;
}

export function taskPaneLayout(input: TaskPaneInput): TaskPaneLayout {
  const layout = new TaskPaneLayout();
  const above = input.aboveCrease ?? 0;
  const below = input.belowCrease ?? 0;
  const regionHeight = Math.max(above, below);
  layout.horizontalFold = !!input.horizontalHover && regionHeight >= HORIZONTAL_FOLD_MIN_HEIGHT;
  layout.lowerRegion = layout.horizontalFold && below > above;
  const height = layout.horizontalFold ? Math.min(input.safeHeight, regionHeight) : input.safeHeight;
  const heightReady = height >= (input.wasWide ? WIDE_TASK_LAYOUT_MIN_SAFE_HEIGHT : WIDE_TASK_LAYOUT_ENTER_SAFE_HEIGHT);
  const width = input.safeWidth;
  const leading = Math.max(0, input.creaseStart ?? 0);
  const end = input.creaseEnd ?? 0;
  const trailing = Math.max(0, width - end);
  const aux = !!input.detailOpen && !!input.auxOpen && !input.listFullscreen;
  const vertical = !aux && end > 0 && !layout.horizontalFold;
  layout.naturalDivider = vertical && heightReady && leading >= TASK_SPLIT_MIN_LIST_WIDTH
    && trailing >= TASK_SPLIT_MIN_DETAIL_WIDTH && leading + trailing >= WIDE_TASK_LAYOUT_MIN_WIDTH;
  const available = !vertical ? width : layout.naturalDivider ? leading + trailing : Math.max(leading, trailing);
  layout.windowWide = heightReady && available >= WIDE_TASK_LAYOUT_MIN_WIDTH;
  layout.manualKeyboardAvoidance = layout.windowWide || !!input.detailOpen;
  const listOnly = layout.windowWide && !!input.listFullscreen;
  const triple = available >= THREE_TASK_PANES_MIN_WIDTH
    && (!aux || available >= TASK_SPLIT_MIN_LIST_WIDTH + ORCA_DETAIL_MIN_WIDTH);
  layout.allowSideBySide = heightReady && width >= ORCA_DETAIL_MIN_WIDTH;
  if (layout.windowWide && (!aux || layout.allowSideBySide)) layout.mode = triple ? 'triple' : 'double';
  layout.canToggleAuxList = aux && layout.mode === 'triple';
  const showList = listOnly || (layout.windowWide
    ? (aux ? layout.canToggleAuxList && !!input.auxListShown : !(input.detailOpen && input.listCollapsed))
    : !input.detailOpen);
  const showContent = !listOnly && (layout.windowWide || !!input.detailOpen);
  layout.foregroundWidth = width;
  if (layout.naturalDivider && showList && showContent) {
    layout.gapWidth = end - leading;
  } else if (vertical) {
    const useRight = layout.naturalDivider ? !showList : trailing > leading;
    layout.offsetX = useRight ? end : 0;
    layout.foregroundWidth = useRight ? trailing : leading;
  }
  if (layout.windowWide && !listOnly) {
    const minimumContent = layout.canToggleAuxList ? ORCA_DETAIL_MIN_WIDTH : TASK_SPLIT_MIN_DETAIL_WIDTH;
    layout.minListWidth = TASK_SPLIT_MIN_LIST_WIDTH;
    layout.maxListWidth = Math.min(TASK_SPLIT_MAX_LIST_WIDTH, available - minimumContent);
    const requested = input.requestedListWidth || 400;
    const listWidth = Math.min(layout.maxListWidth, Math.max(layout.minListWidth, Math.round(requested)));
    if (showList) layout.listWidth = layout.naturalDivider ? leading : listWidth;
    else if (aux && !input.listCollapsed) layout.retractedListWidth = listWidth;
  } else if (showList) {
    layout.listWidth = layout.foregroundWidth;
  }
  const content = layout.foregroundWidth - layout.listWidth - layout.gapWidth;
  if (aux) {
    layout.detailWidth = input.auxExpanded || !layout.allowSideBySide ? 0 : orcaLeadPaneWidth(content, 0.5);
    layout.auxWidth = content - layout.detailWidth;
  } else {
    layout.detailWidth = content;
  }
  return layout;
}

export class TaskSafeWindowSize {
  width: number = 0;
  height: number = 0;
}

/** Keep the last non-IME metrics. Until the first sample, stay in the single-pane layout. */
export function effectiveTaskSafeWindow(
  viewportWidth: number,
  safeWidth: number,
  safeHeight: number,
): TaskSafeWindowSize {
  const size = new TaskSafeWindowSize();
  size.width = Math.min(viewportWidth, safeWidth);
  size.height = safeHeight;
  return size;
}

export type TaskSplitDragTarget = 'none' | 'detail' | 'list';

export class TaskSplitDrag {
  width: number = 0;
  overrun: number = 0;
  target: TaskSplitDragTarget = 'none';
}

export function taskSplitDrag(layout: TaskPaneLayout, startWidth: number, deltaX: number): TaskSplitDrag {
  const result = new TaskSplitDrag();
  const minimum = layout.minListWidth;
  const maximum = layout.maxListWidth;
  const raw = startWidth + deltaX;
  result.width = Math.min(maximum, Math.max(minimum, Math.round(raw)));
  const overshoot = raw < minimum ? raw - minimum : (raw > maximum ? raw - maximum : 0);
  result.overrun = overshoot;
  if (overshoot <= -SPLIT_HANDLE_THRESHOLD_VP) result.target = 'detail';
  if (overshoot >= SPLIT_HANDLE_THRESHOLD_VP) result.target = 'list';
  return result;
}

/**
 * 展开屏键盘只占用详情栏的可用高度；列表栏仍保持全高并由键盘覆盖。
 */
export function taskDetailKeyboardInset(layout: TaskPaneLayout, keyboardHeight: number): number {
  if (!layout.manualKeyboardAvoidance) return 0;
  if (!Number.isFinite(keyboardHeight) || keyboardHeight <= 0) return 0;
  return keyboardHeight;
}

export class TaskHeaderTitleSpace {
  private barWidth: number;
  private left: number;
  private right: number;

  constructor(barWidth: number, leadingWidth: number, trailingWidth: number, edgeAndGap: number) {
    this.barWidth = barWidth;
    this.left = leadingWidth + edgeAndGap;
    this.right = barWidth - trailingWidth - edgeAndGap;
  }

  width(): number {
    return Math.max(0, this.right - this.left);
  }

  titleX(titleWidth: number): number {
    const centered = (this.barWidth - titleWidth) / 2;
    if (centered >= this.left && centered + titleWidth <= this.right) return centered;
    return (this.left + this.right - titleWidth) / 2;
  }

  statusX(titleWidth: number, gap: number): number {
    return this.titleX(titleWidth) + titleWidth + gap;
  }

  statusWidth(titleWidth: number, gap: number, minimumWidth: number): number {
    const available = this.right - this.statusX(titleWidth, gap);
    return available >= minimumWidth ? available : 0;
  }
}

let readingVisitSequence: number = 0;

export function nextTaskReadingVisit(): number {
  return ++readingVisitSequence;
}
