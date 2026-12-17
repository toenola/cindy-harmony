export interface ChatInviteReference { token: string; shareId: string; address?: string }

export function validGroupAddress(address: string): boolean {
  return /^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$/.test(address);
}

/** External intents only. Keep malformed invitations in the preview flow without retaining their payload. */
export function externalChatInvite(text: string): string {
  if (!/(?:(?:cindy|cindycn|cindydev):\/\/(?:public-group|chat-invite)(?:[/?#]|$)|https?:\/\/[^/\s]+\/(?:g|chat-invite)(?:[/?#]|$))/i.test(text)) return '';
  try {
    const ref = parseChatInviteReference(text);
    if (ref.address) return 'cindy://public-group/' + ref.address;
    if (ref.token) return 'cindy://chat-invite/' + ref.token;
    return text.trim();
  } catch (_) { return 'cindy://chat-invite/'; }
}

/** Port of device-link/chatInvitation.ts. An input hostname NEVER becomes an HTTP target. */
export function parseChatInviteReference(input: string): ChatInviteReference {
  if (input.length > 8192) throw new Error('INVALID_INVITATION_LINK');
  const text = input.trim();
  const address = /^(?:cindy|cindycn|cindydev):\/\/public-group\/([^/?#\s]+)$/.exec(text);
  if (address && validGroupAddress(address[1])) return { token: '', shareId: '', address: address[1] };
  if (/^[A-Za-z0-9_-]{43}$/.test(text)) return { token: text, shareId: '' };
  const native = /^(?:cindy|cindycn|cindydev):\/\/chat-invite\/([A-Za-z0-9_-]{43})$/.exec(text);
  if (native) return { token: native[1], shareId: '' };
  // Only parse the canonical invitation URL grammar; never ask a platform URL shim
  // to normalize an input hostname into a network destination.
  const matches = text.match(/https?:\/\/(?:\[[0-9A-Fa-f:.]+\])?[^\s<>"'，。！？、（）「」“”‘’[\])]+/g) ?? [];
  const candidates: ChatInviteUrl[] = [];
  matches.forEach((value: string): void => {
    if (!/^https?:\/\/[^/\s]+\/(?:g|chat-invite)\//.test(value)) return;
    const parsed = canonicalInviteUrl(value.replace(/[.,;!]+$/, ''));
    if (!parsed) throw new Error('INVALID_INVITATION_LINK');
    candidates.push(parsed);
  });
  if (candidates.length !== 1) throw new Error('INVALID_INVITATION_LINK');
  const parsed = candidates[0];
  if (parsed.scheme !== 'https' && !(parsed.scheme === 'http' && ['localhost', '127.0.0.1', '[::1]'].includes(parsed.host))) throw new Error('INVALID_INVITATION_LINK');
  if (parsed.path.startsWith('/g/') && validGroupAddress(parsed.path.slice(3))) return { token: '', shareId: '', address: parsed.path.slice(3) };
  const share = /^\/chat-invite\/([A-Za-z0-9_-]{32})$/.exec(parsed.path);
  if (!share) throw new Error('INVALID_INVITATION_LINK');
  return { token: '', shareId: share[1] };
}
interface ChatInviteUrl { scheme: string; host: string; path: string }
function canonicalInviteUrl(value: string): ChatInviteUrl | null {
  // Username/password, query/hash, escaped authority and invalid ports are rejected.
  const parts=/^(https?):\/\/(\[[0-9A-Fa-f:.]+\]|[^\/:@?#\\\s%\[\]]+)(?::([0-9]{1,5}))?(\/[^?#]*)$/.exec(value);
  if(!parts || (parts[3] && Number(parts[3])>65535))return null;
  const host=parts[2].toLowerCase();
  if(host.startsWith('[')) {
    const address=host.slice(1,-1),compress=address.indexOf('::');
    if(compress!==address.lastIndexOf('::') || address.includes('.'))return null;
    const groups=address.split(':').filter((part:string):boolean=>part.length>0);
    if(groups.some((part:string):boolean=>!/^[0-9a-f]{1,4}$/.test(part)) || (compress>=0?groups.length>=8:groups.length!==8))return null;
  }
  return {scheme:parts[1],host,path:parts[4]};
}
