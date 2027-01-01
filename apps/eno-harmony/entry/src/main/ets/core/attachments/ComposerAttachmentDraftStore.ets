import { common } from '@kit.AbilityKit';
import { SecureStore } from '../storage/SecureStore';
import { RemoteImageRef, RemoteSerializedAttachment } from './AttachmentModels';
import { AttachmentOssRef, buildAttachmentOssRef, parseAttachmentOssRef } from './AttachmentOssRef';

const PREFIX = 'composer.attachments.v1.';

export class ComposerAttachmentDraft {
  images: RemoteImageRef[] = [];
  files: RemoteSerializedAttachment[] = [];
  interrupted: number = 0;
}

export interface ComposerAttachmentDraftCodec {
  encode(ref: AttachmentOssRef): string;
  decode(value: string): AttachmentOssRef | null;
}

class PlatformComposerAttachmentDraftCodec implements ComposerAttachmentDraftCodec {
  encode(ref: AttachmentOssRef): string { return buildAttachmentOssRef(ref); }
  decode(value: string): AttachmentOssRef | null { return parseAttachmentOssRef(value); }
}

function safeRef(value: string, codec: ComposerAttachmentDraftCodec): string {
  // Reject HTTP and picker URI schemes and reconstruct only the sealed OSS descriptor.
  if (!value.startsWith('xdt-oss-attach://m/') && !value.startsWith('cindy-oss-attach://m/')) return '';
  const ref = codec.decode(value);
  if (ref === null || /[?&#\s]/.test(ref.ossKey)) return '';
  return codec.encode(ref);
}

function str(row: Record<string, Object>, key: string): string {
  const value = row[key];
  return typeof value === 'string' ? value : '';
}

function encode(draft: ComposerAttachmentDraft, codec: ComposerAttachmentDraftCodec): string {
  const images: string[] = [];
  const files: Object[] = [];
  let interrupted = draft.interrupted;
  for (const image of draft.images) {
    const ref = safeRef(image.url, codec);
    if (ref) images.push(ref); else interrupted += 1;
  }
  for (const file of draft.files) {
    const ref = safeRef(file.path, codec);
    if (!ref) { interrupted += 1; continue; }
    const row: Record<string, Object> = {};
    row['ref'] = ref;
    row['ext'] = file.ext;
    row['category'] = file.category;
    files.push(row);
  }
  if (images.length === 0 && files.length === 0 && interrupted === 0) return '';
  const row: Record<string, Object> = {};
  row['images'] = images;
  row['files'] = files;
  row['interrupted'] = interrupted;
  return JSON.stringify(row);
}

function decode(value: string, codec: ComposerAttachmentDraftCodec): ComposerAttachmentDraft {
  const draft = new ComposerAttachmentDraft();
  if (!value) return draft;
  try {
    const row = JSON.parse(value) as Record<string, Object>;
    const count = row['interrupted'];
    if (typeof count === 'number') draft.interrupted = count;
    if (Array.isArray(row['images'])) {
      for (const value of row['images'] as Object[]) {
        if (typeof value !== 'string') continue;
        const url = safeRef(value, codec);
        const ref = url ? codec.decode(url) : null;
        if (ref === null) { draft.interrupted += 1; continue; }
        const image = new RemoteImageRef();
        image.url = url; image.originalName = ref.originalName; image.mimeType = ref.mimeType;
        image.size = ref.size; image.sha256 = ref.sha256;
        draft.images.push(image);
      }
    }
    if (Array.isArray(row['files'])) {
      for (const value of row['files'] as Object[]) {
        const item = value as Record<string, Object>;
        const path = safeRef(str(item, 'ref'), codec);
        const ref = path ? codec.decode(path) : null;
        if (ref === null) { draft.interrupted += 1; continue; }
        const file = new RemoteSerializedAttachment();
        file.id = path; file.path = path; file.name = ref.originalName; file.originalName = ref.originalName;
        file.mimeType = ref.mimeType; file.size = ref.size; file.sha256 = ref.sha256;
        file.ext = str(item, 'ext'); file.category = str(item, 'category');
        draft.files.push(file);
      }
    }
  } catch {
    draft.interrupted += 1;
  }
  return draft;
}

/** App-private sidecar. Existing document storage and incoming share journal are unchanged. */
export class ComposerAttachmentDraftStore {
  private store: SecureStore;
  private pending: Map<string, Promise<void>> = new Map();
  private epoch: number = 0;
  private lastWritten: Map<string, string> = new Map();

  private codec: ComposerAttachmentDraftCodec;

  constructor(store: SecureStore = new SecureStore(),
    codec: ComposerAttachmentDraftCodec = new PlatformComposerAttachmentDraftCodec()) {
    this.store = store;
    this.codec = codec;
  }
  async init(context: common.Context): Promise<void> { await this.store.init(context); }

  private key(owner: string, device: string, session: string): string {
    return PREFIX + encodeURIComponent(JSON.stringify([owner, device, session]));
  }

  async read(owner: string, device: string, session: string): Promise<ComposerAttachmentDraft> {
    if (!owner || !device || !session) return new ComposerAttachmentDraft();
    const key = this.key(owner, device, session);
    const epoch = this.epoch;
    await (this.pending.get(key) ?? Promise.resolve());
    const value = await this.store.get(key, '');
    if (epoch !== this.epoch) return new ComposerAttachmentDraft();
    return decode(value, this.codec);
  }

  async save(owner: string, device: string, session: string, draft: ComposerAttachmentDraft, append: boolean = false): Promise<void> {
    if (!owner || !device || !session) return;
    const key = this.key(owner, device, session);
    const encoded = encode(draft, this.codec);
    const previous = this.pending.get(key) ?? Promise.resolve();
    const next = previous.catch((): void => {}).then(async (): Promise<void> => {
      let value = encoded;
      if (append) {
        const current = decode(await this.store.get(key, ''), this.codec);
        const additions = decode(encoded, this.codec);
        for (const image of additions.images) {
          if (!current.images.some((item: RemoteImageRef): boolean => item.url === image.url)) current.images.push(image);
        }
        for (const file of additions.files) {
          if (!current.files.some((item: RemoteSerializedAttachment): boolean => item.path === file.path)) current.files.push(file);
        }
        current.interrupted = Math.max(0, current.interrupted - additions.images.length - additions.files.length);
        value = encode(current, this.codec);
      }
      if (this.lastWritten.get(key) === value) return;
      if (value) await this.store.set(key, value); else await this.store.remove(key);
      this.lastWritten.set(key, value);
    });
    this.pending.set(key, next);
    try { await next; } finally {
      if (this.pending.get(key) === next) this.pending.delete(key);
    }
  }

  async clearOwner(account: string): Promise<void> {
    const owner = JSON.stringify([account]).slice(0, -1) + ',';
    const prefix = PREFIX + encodeURIComponent(JSON.stringify([owner]).slice(0, -2));
    const writes: Promise<void>[] = [];
    this.pending.forEach((write: Promise<void>, key: string): void => {
      if (key.startsWith(prefix)) writes.push(write.catch((): void => {}));
    });
    await Promise.all(writes);
    for (const key of this.lastWritten.keys()) if (key.startsWith(prefix)) this.lastWritten.delete(key);
    await this.store.removeKeysWithPrefix(prefix);
  }

  async clearAll(): Promise<void> {
    this.epoch += 1;
    await Promise.all(Array.from(this.pending.values()).map((write: Promise<void>): Promise<void> =>
      write.catch((): void => {})));
    this.lastWritten.clear();
    await this.store.removeKeysWithPrefix(PREFIX);
  }
}
