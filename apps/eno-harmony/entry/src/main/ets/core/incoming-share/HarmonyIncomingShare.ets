import { common, Want } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { systemShare } from '@kit.ShareKit';
import { MAX_ATTACHMENT_BYTES } from '../attachments/AttachmentModels';
import { IncomingShareFile, IncomingShareItem, IncomingShareStaging, IncomingShareStorage, IncomingShareStore } from './IncomingShareStore';

/** Private persistent inbox, not cacheDir: survives login/cold-start until explicit adoption/cancel. */
export class HarmonyIncomingShareStorage implements IncomingShareStorage {
  private path: string;
  constructor(context: common.Context) { this.path = context.filesDir + '/incoming-share-inbox-v1.json'; }
  async read(): Promise<string> { return fileIo.accessSync(this.path) ? fileIo.readTextSync(this.path) : ''; }
  async write(json: string): Promise<void> {
    const temp = this.path + '.tmp';
    const file = fileIo.openSync(temp, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try { fileIo.writeSync(file.fd, json); fileIo.fsyncSync(file.fd); } finally { fileIo.closeSync(file); }
    fileIo.renameSync(temp, this.path);
  }
}
export class HarmonyIncomingShareStaging implements IncomingShareStaging {
  private root: string;
  constructor(context: common.Context) {
    this.root = context.filesDir + '/incoming-share-files';
    if (!fileIo.accessSync(this.root)) fileIo.mkdirSync(this.root);
  }
  async stage(uri: string, name: string, mime: string): Promise<IncomingShareFile> {
    if (!uri.startsWith('file://') && !uri.startsWith('datashare://')) throw new Error('INCOMING_SHARE_URI_UNSUPPORTED');
    const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    const path = this.root + '/' + util.generateRandomUUID(false);
    try {
      const stat = await fileIo.stat(source.fd);
      if (!stat.isFile() || stat.size <= 0 || stat.size > MAX_ATTACHMENT_BYTES) throw new Error('INCOMING_SHARE_FILE_SIZE');
      await fileIo.copyFile(source.fd, path);
      const copied = await fileIo.stat(path);
      if (copied.size !== stat.size || copied.size > MAX_ATTACHMENT_BYTES) throw new Error('INCOMING_SHARE_FILE_CHANGED');
      const result = new IncomingShareFile(); result.uri = fileUri.getUriFromPath(path);
      result.name = name.slice(0, 256) || 'attachment'; result.mime = mime || 'application/octet-stream'; result.size = copied.size;
      return result;
    } catch (error) {
      if (fileIo.accessSync(path)) fileIo.unlinkSync(path);
      if (error instanceof Error) throw error; throw new Error('INCOMING_SHARE_FAILED');
    } finally { fileIo.closeSync(source); }
  }
  async remove(uri: string): Promise<void> {
    const path = new fileUri.FileUri(uri).path;
    const suffix = path.substring(this.root.length + 1);
    if (!path.startsWith(this.root + '/') || !/^[0-9a-f-]{36}$/i.test(suffix)) throw new Error('INCOMING_SHARE_NOT_OWNED');
    if (fileIo.accessSync(path)) fileIo.unlinkSync(path);
  }
}
/** API26 SDK: systemShare.getSharedData(Want).getRecords(). No guessed Want payload keys.
 * receiptId is the native ingress event identity. Repeated delivery of the same event must reuse it;
 * a deliberate later share of identical content must get a new identity. */
export async function receiveHarmonyShare(want: Want, receiptId: string, store: IncomingShareStore): Promise<boolean> {
  if (want.action !== 'ohos.want.action.sendData') return false;
  if (!receiptId) throw new Error('INCOMING_SHARE_RECEIPT_REQUIRED');
  const data = await systemShare.getSharedData(want);
  const records = data.getRecords();
  if (!records.length || records.length > 20) throw new Error('INCOMING_SHARE_ITEM_LIMIT');
  const items: IncomingShareItem[] = [];
  for (const record of records) {
    const item = new IncomingShareItem(); item.name = record.title ?? '';
    if (record.utd === 'general.hyperlink' && /^https?:\/\//i.test(record.uri ?? '')) {
      item.kind = 'url'; item.text = record.uri ?? '';
      if (record.content && record.content !== item.text) {
        items.push(item);
        const selection = new IncomingShareItem(); selection.kind = 'text'; selection.text = record.content;
        items.push(selection); continue;
      }
    } else if (record.content && (!record.uri || record.utd === 'general.hyperlink')) {
      const descriptor = uniformTypeDescriptor.getTypeDescriptor(record.utd);
      if (record.utd !== 'general.hyperlink' && !descriptor.belongsTo('general.text')) throw new Error('INCOMING_SHARE_TYPE_UNSUPPORTED');
      item.kind = record.utd === 'general.hyperlink' ? 'url' : 'text'; item.text = record.content;
    } else if (record.uri) {
      item.kind = 'file'; item.uri = record.uri;
      if (!item.name) item.name = new fileUri.FileUri(record.uri).name;
      try {
        const descriptor = uniformTypeDescriptor.getTypeDescriptor(record.utd);
        item.mime = descriptor.mimeTypes[0] ?? 'application/octet-stream';
        const extension = descriptor.filenameExtensions[0] ?? '';
        if (/^\.?[a-zA-Z0-9]{1,16}$/.test(extension)) {
          const suffix = extension.startsWith('.') ? extension : '.' + extension;
          if (!descriptor.filenameExtensions.some((ext: string): boolean => item.name.toLowerCase().endsWith(ext.startsWith('.') ? ext.toLowerCase() : '.' + ext.toLowerCase()))) item.name += suffix;
        }
        if (descriptor.belongsTo('general.image')) item.kind = 'image';
      } catch (_) { item.mime = 'application/octet-stream'; }
    } else throw new Error('INCOMING_SHARE_EMPTY_RECORD');
    items.push(item);
  }
  const digest = cryptoFramework.createMd('SHA256');
  await digest.update({ data: util.TextEncoder.create('utf-8').encodeInto(JSON.stringify(items)) });
  const bytes = (await digest.digest()).data; let fingerprint = '';
  for (let i = 0; i < bytes.length; i++) fingerprint += bytes[i].toString(16).padStart(2, '0');
  await store.receive(util.generateRandomUUID(false), receiptId, items, Date.now(), fingerprint); return true;
}

export function isAllowedIncomingFileUri(uri: string, ownBundle: string): boolean {
  if (typeof uri !== 'string' || typeof ownBundle !== 'string' || !ownBundle) return false;
  const match = /^file:\/\/([A-Za-z0-9_.-]+)(\/[^?#]*)(?:\?[^#]*)?$/.exec(uri);
  if (!match) return false;
  const authority = match[1];
  if (authority.toLowerCase() === ownBundle.toLowerCase()) return false;
  if (authority !== 'media' && authority !== 'docs'
    && !/^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$/.test(authority)) return false;
  try {
    return !decodeURIComponent(match[2]).split('/').some((part: string): boolean => part === '..' || part === '.');
  } catch (_) {
    return false;
  }
}

export function collectViewDataFileUris(want: Want): string[] {
  const candidates: string[] = [];
  if (typeof want.uri === 'string' && want.uri) candidates.push(want.uri);
  const stream = want.parameters?.['ability.params.stream'];
  if (Array.isArray(stream)) {
    for (let i = 0; i < stream.length; i++) {
      const item = stream[i];
      if (typeof item === 'string' && item) candidates.push(item);
    }
  }
  return candidates.filter((uri: string): boolean => /^file:/i.test(uri)).slice(0, 20);
}

export async function receiveViewDataFileShare(
  want: Want, receiptId: string, store: IncomingShareStore, ownBundle: string,
): Promise<boolean> {
  if (want.action !== 'ohos.want.action.viewData') return false;
  if (!receiptId) throw new Error('INCOMING_SHARE_RECEIPT_REQUIRED');
  const fileUris = collectViewDataFileUris(want);
  if (!fileUris.length) return false;
  const allowed = Array.from(new Set(fileUris.filter((uri: string): boolean => isAllowedIncomingFileUri(uri, ownBundle))));
  if (!allowed.length) throw new Error('INCOMING_SHARE_URI_UNSUPPORTED');
  const items: IncomingShareItem[] = [];
  for (let i = 0; i < allowed.length; i++) {
    const item = new IncomingShareItem();
    item.kind = 'file';
    item.uri = allowed[i];
    item.name = new fileUri.FileUri(allowed[i]).name;
    item.mime = 'application/octet-stream';
    items.push(item);
  }
  const digest = cryptoFramework.createMd('SHA256');
  await digest.update({ data: util.TextEncoder.create('utf-8').encodeInto(JSON.stringify(items)) });
  const bytes = (await digest.digest()).data; let fingerprint = '';
  for (let i = 0; i < bytes.length; i++) fingerprint += bytes[i].toString(16).padStart(2, '0');
  await store.receive(util.generateRandomUUID(false), receiptId, items, Date.now(), fingerprint);
  return true;
}

/** Reuses a receipt for repeated callbacks holding the same Want. Distinct Want objects with
 * equivalent content coalesce while pending by their SHA256 fingerprint; a later deliberate share
 * after adoption is allowed. The OS API exposes no documented universal cross-launch receipt ID. */
export class HarmonyIncomingShareReceiver {
  private receipts: WeakMap<Want, string> = new WeakMap();
  private store: IncomingShareStore;
  constructor(store: IncomingShareStore) { this.store = store; }
  receive(want: Want): Promise<boolean> {
    let receipt = this.receipts.get(want);
    if (!receipt) { receipt = util.generateRandomUUID(false); this.receipts.set(want, receipt); }
    return receiveHarmonyShare(want, receipt, this.store);
  }
  receiveViewDataFile(want: Want, ownBundle: string): Promise<boolean> {
    let receipt = this.receipts.get(want);
    if (!receipt) { receipt = util.generateRandomUUID(false); this.receipts.set(want, receipt); }
    return receiveViewDataFileShare(want, receipt, this.store, ownBundle);
  }
}
