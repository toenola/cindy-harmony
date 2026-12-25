import { LengthMetrics } from '@kit.ArkUI';
import { CONVERSATION_LIST_TOP_INSET } from '../common/UiSurfaceTokens';

export class ChatTimelineScroll {
  private first: number = -1;
  private pinned: boolean = false;
  private tail: string = '';
  private tailHeight: number = 0;
  private anchor: string = '';
  private anchorY: number = 0;

  reset(ids: string[] = []): void {
    this.first = -1;
    this.pinned = false;
    this.tail = ids[ids.length - 1] ?? '';
    this.tailHeight = 0;
    this.anchor = '';
  }

  visibleIndex(first: number): void { this.first = first; }

  viewport(atEnd: boolean): void { if (atEnd) this.pinned = true; }

  release(): void {
    this.pinned = false;
    this.anchor = '';
  }

  capture(ids: string[], scroller: Scroller): void {
    const id = ids[this.first];
    if (!id) return;
    const box = scroller.getItemRect(this.first);
    if (box.height <= 0) return;
    this.anchor = id;
    this.anchorY = box.y;
  }

  clearAnchor(): void { this.anchor = ''; }

  update(ids: string[], scroller: Scroller): boolean {
    const tail = ids[ids.length - 1] ?? '';
    const appended = !!this.tail && tail !== this.tail && ids.includes(this.tail);
    if (tail !== this.tail) this.tailHeight = 0;
    this.tail = tail;
    if (this.anchor) {
      const index = ids.indexOf(this.anchor);
      if (index >= 0 && index !== this.first) {
        this.first = index;
        this.anchor = '';
        scroller.scrollToIndex(index, false, ScrollAlign.START,
          { extraOffset: LengthMetrics.vp(CONVERSATION_LIST_TOP_INSET - this.anchorY) });
      }
    }
    if (appended && this.pinned && !this.anchor) {
      scroller.scrollToIndex(ids.length - 1, false, ScrollAlign.END);
      return false;
    }
    return appended && !this.pinned;
  }

  rowResized(id: string, oldHeight: number, height: number, scroller: Scroller): void {
    if (id !== this.tail || height <= 0) return;
    const previous = this.tailHeight || oldHeight;
    this.tailHeight = height;
    if (this.pinned && previous > 0 && height > previous && !this.anchor) scroller.scrollEdge(Edge.Bottom);
  }
}
