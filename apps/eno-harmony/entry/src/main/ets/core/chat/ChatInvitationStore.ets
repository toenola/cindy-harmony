import { ChatPendingJoinRequest, chatJoinApprovalRequired } from './ChatJoinControl';
import { parseChatInviteReference } from './ChatInviteLink';
import { ChatServerApi } from './ChatServerApi';
import { ChatHttpError, chatId, chatError } from './ChatModels';

export interface ChatInvitationPreview {
  groupId: string; name: string; inviterName?: string; publicAddress?: string; joined: boolean;
  expiresAt?: string | null; reusable?: boolean; avatar?: string | null; memberCount?: number;
  requiresApproval?: boolean; pendingRequest?: ChatPendingJoinRequest | null; orgName?: string | null;
}
export { parseChatInviteReference } from './ChatInviteLink';
export interface ChatInviteShares {
  publicLink(address: string): string;
  resolve(shareId: string): Promise<string>;
  create(groupId: string, token: string, actorId: string): Promise<string>;
  revoked?(shareId: string): Promise<void>;
}
/** Preview is always read-only. Accept is a separate explicit action with stable operation ID. */
export class ChatInvitationStore {
  phase: string = 'input';
  preview: ChatInvitationPreview | null = null;
  error: string = '';
  joinedRoom: string = '';
  private token: string = '';
  private address: string = '';
  private operationId: string = '';
  private operationNote: string = '';
  private withdrawalId: string = '';
  private epoch: number = 0;
  private disposed: boolean = false;
  private listeners: Array<() => void> = [];
  readonly owner: string;
  private api: ChatServerApi;
  private shares: ChatInviteShares;
  private newId: () => string;
  private current: () => boolean;
  private now: () => number;
  constructor(owner: string, api: ChatServerApi, shares: ChatInviteShares, newId: () => string, current: () => boolean, now: () => number = (): number => Date.now()) { this.owner = owner; this.api = api; this.shares = shares; this.newId = newId; this.current = current; this.now = now;}
  onChanged(fn: () => void): () => void {
    this.listeners.push(fn); return (): void => { this.listeners = this.listeners.filter((l: () => void): boolean => l !== fn); };
  }
  private notify(): void { this.listeners.forEach((fn: () => void): void => fn()); }
  private live(epoch: number): boolean { return !this.disposed && this.current() && epoch === this.epoch; }
  async read(link: string): Promise<void> {
    if (this.phase === 'joining') return;
    const epoch = ++this.epoch;
    this.preview = null; this.token = ''; this.address = ''; this.operationId = ''; this.operationNote = ''; this.withdrawalId = ''; this.joinedRoom = ''; this.phase = 'reading'; this.error = ''; this.notify();
    try {
      const ref = parseChatInviteReference(link);
      this.address = ref.address ?? '';
      let token = ref.token;
      if (ref.shareId) token = await this.shares.resolve(ref.shareId);
      if (!this.live(epoch)) return;
      const preview = (this.address ? await this.api.previewPublicAddress(this.address) : await this.api.previewInvite(token)) as ChatInvitationPreview;
      if (!this.live(epoch)) return;
      if (!preview || typeof preview.name !== 'string' || (!this.address && typeof preview.inviterName !== 'string')
        || typeof preview.joined !== 'boolean' || (!this.address && preview.expiresAt === null && preview.reusable !== true)
        || (!this.address && preview.expiresAt !== undefined && preview.expiresAt !== null && !Number.isFinite(Date.parse(preview.expiresAt)))) throw new Error('INVALID_CHAT_RESPONSE');
      if (this.address) {
        preview.publicAddress = this.address;
        preview.expiresAt = null;
        preview.reusable = true;
      }
      const pending = preview.pendingRequest?.status === 'pending' && !!preview.pendingRequest.id;
      const advertised = preview.requiresApproval === true || pending;
      const supported = !preview.joined && advertised && await this.api.joinControlAvailable();
      if (!this.live(epoch)) return;
      preview.requiresApproval = chatJoinApprovalRequired(supported, preview.joined, preview.requiresApproval);
      preview.pendingRequest = supported && pending ? preview.pendingRequest : null;
      chatId(preview.groupId); this.token = token; this.preview = preview;
      if (!preview.joined && this.expired()) throw new Error('INVITATION_EXPIRED');
      this.phase = 'preview';
    } catch (e) { if (this.live(epoch)) { this.phase = 'error'; this.error = this.failure(e); } }
    finally { if (this.live(epoch)) this.notify(); }
  }
  private failure(error: Object): string {
    if (error instanceof ChatHttpError) {
      if (this.address && (error.status === 410 || ['ADDRESS_NOT_FOUND', 'ADDRESS_UNAVAILABLE', 'INVALID_INPUT'].includes(error.code))) return 'ADDRESS_UNAVAILABLE';
      if (this.address && [404, 405, 501].includes(error.status)) return 'PUBLIC_ADDRESS_UNSUPPORTED';
      if (error.code.startsWith('INVITATION_') || ['ORG_MEMBERSHIP_REQUIRED', 'MEMBER_BANNED', 'JOIN_DISABLED', 'JOIN_APPROVAL_REQUIRED'].includes(error.code)) return error.code;
      return error.message;
    }
    return chatError(error);
  }
  resetInput(): void {
    if (this.phase === 'joining') return;
    this.epoch++;
    this.token = ''; this.address = ''; this.operationId = ''; this.operationNote = ''; this.withdrawalId = '';
    this.phase = 'input'; this.preview = null; this.error = ''; this.joinedRoom = '';
    this.notify();
  }
  expired(): boolean { return !!this.preview?.expiresAt && Date.parse(this.preview.expiresAt) <= this.now(); }
  async accept(note: string = ''): Promise<void> {
    if (!this.preview || this.preview.pendingRequest || (this.phase !== 'preview' && this.phase !== 'uncertain') || this.disposed || !this.current()) return;
    const uncertain = this.phase === 'uncertain';
    if (!uncertain && this.expired() && !this.preview.joined) { this.phase = 'error'; this.error = 'INVITATION_EXPIRED'; this.notify(); return; }
    const epoch = this.epoch;
    if (this.preview.joined) { this.joinedRoom = this.preview.groupId; this.phase = 'joined'; this.notify(); return; }
    if (!this.operationId) { this.operationId = this.newId(); this.operationNote = note; }
    this.phase = 'joining'; this.error = ''; this.notify();
    try {
      const receipt = this.preview.requiresApproval ?
        await this.api.requestJoin(this.address || this.token, !!this.address, this.operationId, this.operationNote) :
        this.address ? await this.api.joinPublicAddress(this.address, this.operationId) : await this.api.join(this.token, this.operationId);
      if (!this.live(epoch)) return;
      if (receipt.status === 'pending') {
        this.preview.requiresApproval = true;
        this.preview.pendingRequest = { id: receipt.requestId ?? this.operationId, status: 'pending',
          createdAt: new Date(this.now()).toISOString(), expiresAt: receipt.expiresAt ?? null };
        this.phase = 'preview';
      } else {
        this.joinedRoom = receipt.groupId; this.phase = 'joined';
      }
    } catch (e) {
      if (!this.live(epoch)) return;
      this.error = this.failure(e);
      this.phase = this.error === 'PUBLIC_ADDRESS_UNSUPPORTED' || e instanceof ChatHttpError && e.status >= 400 && e.status < 500 && e.status !== 408 ? 'error' : 'uncertain';
    } finally { if (this.live(epoch)) this.notify(); }
  }
  async withdraw(): Promise<void> {
    if (!this.preview?.pendingRequest || this.preview.joined || this.phase !== 'preview' || this.disposed || !this.current()) return;
    const epoch = this.epoch;
    if (!this.withdrawalId) this.withdrawalId = this.newId();
    this.phase = 'joining'; this.error = ''; this.notify();
    try {
      await this.api.withdrawJoinRequest(this.preview.groupId, this.withdrawalId);
      if (!this.live(epoch)) return;
      this.preview.pendingRequest = null;
      this.operationId = ''; this.operationNote = ''; this.withdrawalId = '';
      this.phase = 'preview';
    } catch (e) {
      if (!this.live(epoch)) return;
      this.error = this.failure(e); this.phase = 'preview';
    } finally { if (this.live(epoch)) this.notify(); }
  }
  dispose(): void {
    this.epoch++; this.disposed = true; this.preview = null; this.token = ''; this.address = ''; this.operationId = ''; this.operationNote = ''; this.withdrawalId = ''; this.joinedRoom = ''; this.phase = 'input'; this.notify(); this.listeners = [];
  }
}
