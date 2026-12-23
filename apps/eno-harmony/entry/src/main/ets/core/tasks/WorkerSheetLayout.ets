export function workerSheetTarget(fromCollaboration: boolean, eligible: boolean): string {
  return eligible ? (fromCollaboration ? 'worker' : 'lead') : '';
}
