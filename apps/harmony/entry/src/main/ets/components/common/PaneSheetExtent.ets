export const PANE_SHEET_HANDLE_EXTENT = 22;
export const PANE_SHEET_TALL_RATIO = 0.78;

export function paneSheetTallExtent(paneExtent: number, contentExtent: number, chromeExtent: number): string {
  if (contentExtent <= 0 || paneExtent <= 0) return `${PANE_SHEET_TALL_RATIO * 100}%`;
  return `${Math.min(chromeExtent + contentExtent, paneExtent * PANE_SHEET_TALL_RATIO) / paneExtent * 100}%`;
}

export function paneSheetScrimScale(paneExtent: number, keyboardGap: number): number {
  return paneExtent > 0 ? (paneExtent + keyboardGap) / paneExtent : 1;
}
