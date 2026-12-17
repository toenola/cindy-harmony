/** Presentation only. Retrying a directory offer asks for a fresh invitation, never a consumed code. */
export function relayJoinView(busy: boolean, joined: boolean, failed: boolean): string {
  if (joined) return 'joined';
  if (busy) return 'waiting';
  return failed ? 'failed' : 'ready';
}

export function relayJoinErrorKey(code: string, fromOffer: boolean): string {
  if (/OWNER_MISMATCH/.test(code)) return 'relay_owner_mismatch';
  if (/ACCOUNT_INVITATION/.test(code)) return 'relay_account_invitation';
  if (/REJECTED/.test(code)) return 'relay_rejected';
  if (code === 'RELAY_OWNER_UNAVAILABLE') return 'relay_owner_unavailable';
  if (/EXPIRED|TIMEOUT/.test(code)) {
    return fromOffer ? 'relay_sheet_timeout' : 'relay_expired';
  }
  if (/CODE_INVALID/.test(code)) return fromOffer ? 'relay_account_failed' : 'relay_expired';
  return fromOffer ? 'relay_account_failed' : 'relay_join_failed';
}

export function relayJoinCanRetry(fromOffer: boolean, link: string): boolean {
  return fromOffer || link.trim().length > 0;
}
