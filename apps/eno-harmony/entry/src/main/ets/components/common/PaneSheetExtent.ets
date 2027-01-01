export const PANE_SHEET_HANDLE_EXTENT = 22;
const PANE_SHEET_CLOSE_DISTANCE = 72;
const PANE_SHEET_CLOSE_VELOCITY = 520;
const PANE_SHEET_EXPAND_VELOCITY = 420;

export function paneSheetHalfExtent(paneExtent: number, keyboardInset: number): number {
  return Math.floor((paneExtent + keyboardInset) / 2);
}

export function paneSheetMaximumExtent(paneExtent: number, keyboardInset: number): number {
  return Math.floor(keyboardInset > 0 ? paneExtent : paneExtent * 0.92);
}

export function paneSheetRestExtent(paneExtent: number, keyboardInset: number, contentExtent: number,
  expanded: boolean, fitContent: boolean = false): number {
  const half = paneSheetHalfExtent(paneExtent, keyboardInset);
  const maximum = paneSheetMaximumExtent(paneExtent, keyboardInset);
  if (fitContent && contentExtent > 0) return Math.min(maximum, contentExtent);
  if (expanded) return maximum;
  return Math.min(maximum, keyboardInset > 0 ? Math.max(half, contentExtent) : half);
}

export function paneSheetUsesEdgePan(offset: number, contentOffset: number, atEnd: boolean,
  height: number, maximum: number): boolean {
  return offset > 0 ? contentOffset <= 0 : offset < 0 && atEnd && height < maximum;
}

export function paneSheetDragLimit(paneExtent: number, keyboardInset: number, contentExtent: number,
  restExtent: number, independentPreview: boolean = false): number {
  return independentPreview || contentExtent > paneSheetHalfExtent(paneExtent, keyboardInset)
    ? paneSheetMaximumExtent(paneExtent, keyboardInset) : restExtent;
}

export class PaneSheetDrag {
  private start: number = 0;
  private startedAtTop: boolean = true;
  extent: number = 0;

  begin(extent: number, contentOffset: number = 0): void {
    this.startedAtTop = contentOffset <= 0;
    this.start = extent;
    this.extent = extent;
  }

  consume(offset: number, contentOffset: number, maximum: number): number {
    const sheetOffset = offset < 0 ? Math.min(0, offset + Math.max(0, contentOffset)) : offset;
    const next = Math.max(0, Math.min(maximum, this.extent + sheetOffset));
    const used = next - this.extent;
    this.extent = next;
    return offset - used;
  }

  settle(velocity: number, maximum: number, expanded: boolean, requestClose: () => void): boolean {
    const distance = this.start - this.extent;
    this.extent = this.start;
    if (distance >= PANE_SHEET_CLOSE_DISTANCE || (this.startedAtTop && distance > 0 && velocity >= PANE_SHEET_CLOSE_VELOCITY)) {
      requestClose();
      return expanded;
    }
    return expanded || (maximum > this.start && distance < 0 &&
      (-distance >= (maximum - this.start) / 2 || velocity <= -PANE_SHEET_EXPAND_VELOCITY));
  }
}

export function paneSheetScrimScale(paneExtent: number, keyboardGap: number): number {
  return paneExtent > 0 ? (paneExtent + keyboardGap) / paneExtent : 1;
}

export function paneSheetInputScrollDelta(inputTop: number, inputHeight: number, viewportTop: number,
  viewportHeight: number): number {
  if (inputHeight <= 0 || viewportHeight <= 0) return 0;
  const relativeTop = inputTop - viewportTop;
  if (relativeTop < 0 || inputHeight > viewportHeight) return relativeTop;
  return Math.max(0, relativeTop + inputHeight - viewportHeight);
}
