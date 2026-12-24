import { PROVIDER_SHARE_LINK_TTL_MS, providerShareDeepLink } from '../device-link/portable/index';
import { installSharingWebApis } from '../shared-tasks/portable/sharing';
import { sharingParseUrl, sharingQueryPairs } from '../shared-tasks/HarmonySharingNative';

export class ProviderShareLinkIntent {
  sequence: number = 0;
  private pending: string | null = null;
  private owner: string = '';
  private presented: string | null = null;
  private expiry: number = -1;
  private listeners: Set<() => void> = new Set();

  receive(uri: string, owner: string, switching: boolean): boolean {
    installSharingWebApis(sharingParseUrl, sharingQueryPairs);
    const link = providerShareDeepLink(uri);
    if (link === null) return false;
    clearTimeout(this.expiry);
    this.sequence++;
    this.pending = switching ? '' : link;
    this.owner = owner;
    this.presented = null;
    if (this.pending) this.expiry = setTimeout((): void => this.clear(), PROVIDER_SHARE_LINK_TTL_MS);
    this.notify();
    return true;
  }

  get link(): string | null { return this.pending; }

  updateOwner(owner: string): void {
    if (this.owner && this.owner !== owner) this.clear();
    else if (this.pending !== null && owner) this.owner = owner;
  }

  takePresentation(owner: string): boolean {
    if (this.pending === null || this.presented === owner) return false;
    this.presented = owner;
    return true;
  }

  take(): string | null {
    const link = this.pending;
    this.pending = null;
    clearTimeout(this.expiry);
    return link;
  }

  clear(): void {
    const active = this.pending !== null || !!this.owner;
    this.pending = null;
    this.owner = '';
    clearTimeout(this.expiry);
    if (active) { this.sequence++; this.notify(); }
  }

  onChanged(listener: () => void): () => void {
    this.listeners.add(listener);
    return (): void => { this.listeners.delete(listener); };
  }

  private notify(): void { this.listeners.forEach((listener: () => void): void => listener()); }
}
