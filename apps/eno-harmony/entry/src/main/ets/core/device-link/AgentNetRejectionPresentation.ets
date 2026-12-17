export const REENROLLMENT_APPROVAL = 'DEVICE_REENROLLMENT_REQUIRES_APPROVAL';

const AGENT_NET_REJECTION_NOTICE_CODES: string[] = [
  REENROLLMENT_APPROVAL, 'AGENT_NET_UPGRADE_401', 'AGENT_NET_UPGRADE_403',
  'AGENT_NET_CLOSED_4401', 'AGENT_NET_CLOSED_4403', 'AGENT_NET_CLOSED_4410',
];

export function agentNetRejectionNoticeShown(code: string): boolean {
  return AGENT_NET_REJECTION_NOTICE_CODES.includes(code);
}

export function agentNetRejoinSheetMode(openMode: string, hasMatchingOffer: boolean): string {
  if (openMode === 'link' || openMode === 'offer') return openMode;
  return hasMatchingOffer ? 'offer' : 'link';
}
