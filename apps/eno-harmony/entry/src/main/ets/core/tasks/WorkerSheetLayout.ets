export function workerSheetMaxHeight(paneHeight: number, windowHeight: number): number {
  return Math.max(0, Math.floor(Math.min(paneHeight, windowHeight * 2 / 3)));
}

export function workerSheetTarget(fromCollaboration: boolean, eligible: boolean): string {
  return eligible ? (fromCollaboration ? 'worker' : 'lead') : '';
}
