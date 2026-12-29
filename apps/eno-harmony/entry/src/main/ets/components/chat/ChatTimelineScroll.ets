import { LengthMetrics } from '@kit.ArkUI';
import { hasReadableGroupMention } from '../../core/chat/groupCards';
import { CONVERSATION_LIST_TOP_INSET } from '../common/UiSurfaceTokens';

const HISTORY_LOAD_DISTANCE = 160;

export interface ChatReadingPosition {
  id: string;
  y: number;
  atEnd: boolean;
}

export class ChatTimelineScroll {
  private first: number = -1;
  private last: number = -1;
  private pinned: boolean = false;
  private suspended: boolean = false;
  private ids: string[] = [];
  private tailHeight: number = 0;
  viewportHeight: number = 0;

  reset(ids: string[] = []): void {
    this.first = -1;
    this.last = -1;
    this.pinned = false;
    this.suspended = false;
    this.ids = ids;
    this.tailHeight = 0;
  }

  readingPosition(scroller: Scroller): ChatReadingPosition | undefined {
    const id = this.ids[this.first];
    if (!id) return undefined;
    const box = scroller.getItemRect(this.first);
    if (box.height <= 0) return undefined;
    return { id, y: box.y, atEnd: scroller.isAtEnd() };
  }

  layout(first: number, last: number, openAtBottom: boolean, scroller: Scroller, position?: ChatReadingPosition): void {
    if (first < 0) return;
    const initial = this.first < 0;
    this.first = first;
    this.last = last;
    if (!initial || this.suspended) return;
    if (openAtBottom || position?.atEnd) this.jumpLatest(scroller);
    else if (position) {
      const index = this.ids.indexOf(position.id);
      if (index >= 0) {
        this.release();
        scroller.scrollToIndex(index, false, ScrollAlign.START,
          { extraOffset: LengthMetrics.vp(CONVERSATION_LIST_TOP_INSET - position.y) });
      }
    }
  }

  viewport(atEnd: boolean): void { if (atEnd && !this.suspended) this.pinned = true; }

  release(): void {
    this.pinned = false;
    this.suspended = true;
  }

  userScroll(): void {
    this.pinned = false;
    this.suspended = false;
  }

  jumpLatest(scroller: Scroller): void {
    this.suspended = false;
    this.pinned = true;
    scroller.scrollEdge(Edge.Bottom);
  }

  readable(id: string, scroller: Scroller): boolean {
    const index = this.ids.indexOf(id);
    if (index < this.first || index > this.last || index < 0) return false;
    const box = scroller.getItemRect(index);
    const visible = Math.min(box.y + box.height, this.viewportHeight) - Math.max(box.y, 0);
    return hasReadableGroupMention(visible, box.height, this.viewportHeight);
  }

  displayed(id: string): boolean {
    const index = this.ids.indexOf(id);
    return index >= 0 && index >= this.first && index <= this.last;
  }

  readIds(visible: Set<string>, atEnd: boolean): string[] {
    const ids = Array.from(visible);
    const tail = this.ids[this.ids.length - 1];
    if (atEnd && this.last === this.ids.length - 1 && tail && !visible.has(tail)) ids.push(tail);
    return ids;
  }

  update(ids: string[], scroller: Scroller, replaceRows: () => void = (): void => {}): boolean {
    const box = this.firstBox(scroller);
    replaceRows();
    const old = this.ids;
    const oldTail = old[old.length - 1] ?? '';
    const tail = ids[ids.length - 1] ?? '';
    const appended = !!oldTail && tail !== oldTail && ids.includes(oldTail);
    if (tail !== oldTail) this.tailHeight = 0;
    this.ids = ids;
    const index = this.first >= 0 ? ids.indexOf(old[this.first]) : -1;
    const moved = index >= 0 && index !== this.first;
    if (this.pinned && (appended || moved)) {
      scroller.scrollToIndex(ids.length - 1, false, ScrollAlign.END);
      return false;
    }
    if (moved) this.hold(index, box, scroller);
    return appended;
  }

  holdFirst(scroller: Scroller): void { if (this.first === 0) this.hold(0, this.firstBox(scroller), scroller); }

  private firstBox(scroller: Scroller): RectResult | undefined {
    return this.first >= 0 ? scroller.getItemRect(this.first) : undefined;
  }

  private hold(index: number, box: RectResult | undefined, scroller: Scroller): void {
    if (!box || box.height <= 0) return;
    scroller.scrollToIndex(index, false, ScrollAlign.END,
      { extraOffset: LengthMetrics.vp(this.viewportHeight - box.y - box.height) });
    this.first = index;
  }

  nearStart(offset: number, scroller: Scroller): boolean {
    return scroller.currentOffset().yOffset + offset < HISTORY_LOAD_DISTANCE;
  }

  underfilled(scroller: Scroller): boolean {
    if (this.first !== 0 || !scroller.isAtEnd()) return false;
    const box = scroller.getItemRect(0);
    return box.height > 0 && Math.round(box.y) >= CONVERSATION_LIST_TOP_INSET;
  }

  rowResized(id: string, oldHeight: number, height: number, scroller: Scroller): void {
    if (id !== this.ids[this.ids.length - 1] || height <= 0) return;
    const previous = this.tailHeight || oldHeight;
    this.tailHeight = height;
    if (this.pinned && previous > 0 && height > previous) scroller.scrollEdge(Edge.Bottom);
  }
}
