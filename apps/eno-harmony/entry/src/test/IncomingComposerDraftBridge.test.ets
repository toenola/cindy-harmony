import { CHAT_UPLOAD_CACHE_PREFIX, WORKDIR_DOWNLOAD_CACHE_PREFIX, expiredTransferCache } from '../main/ets/core/files/TransferCache';
import { ChatUploadOperation, ChatUploadOperations } from '../main/ets/core/chat/ChatUploadLifetime';
import { HttpPreviewPrefix } from '../main/ets/network/HttpPreviewPrefix';
import { TEXT_ATTACHMENT_PREVIEW_BYTES, textPreviewUtf8PrefixLength } from '../main/ets/core/files/TextAttachmentPreview';
import { readExactFileBytes } from '../main/ets/core/attachments/ReadExactFileBytes';
import { parseMessageFiles } from '../main/ets/core/messages/MessagePayload';
import { attachmentCategoryForName, composerFileMimeType } from '../main/ets/core/attachments/AttachmentFileTypes';
import { composerFileSizeError, composerMediaSelection, resolveComposerMediaSelection, ComposerMediaAsset } from '../main/ets/core/attachments/ComposerFileCandidate';
import { CHAT_MAX_ATTACHMENT_BYTES, assertChatUploadSize, uploadChatAttachment } from '../main/ets/core/chat/ChatUpload';
import { ChatRequest } from '../main/ets/core/chat/ChatModels';
import { MAX_ATTACHMENT_BYTES } from '../main/ets/core/attachments/AttachmentModels';
import { ComposerAttachmentDraft, ComposerAttachmentDraftCodec, ComposerAttachmentDraftStore } from '../main/ets/core/attachments/ComposerAttachmentDraftStore';
import { AttachmentOssRef } from '../main/ets/core/attachments/AttachmentOssRef';
import { RemoteImageRef, RemoteSerializedAttachment } from '../main/ets/core/attachments/AttachmentModels';
import { IncomingComposerIdleGate } from '../main/ets/core/incoming-share/IncomingComposerIdleGate';
import { restoreIncomingNewSessionDraft } from '../main/ets/core/incoming-share/IncomingNewSessionDrafts';
import { ComposerDraftStore, composerDraftStorageKey } from '../main/ets/core/messages/ComposerDraftStore';
import { SecureStore } from '../main/ets/core/storage/SecureStore';
import { InputQueueStore } from '../main/ets/core/messages/InputQueueStore';
import { SerializedComposerDocument } from '../main/ets/core/messages/ComposerDocument';
import { mergeMessageEditDraft } from '../main/ets/core/messages/MessageEdit';
import { RemoteSession } from '../main/ets/core/tasks/TaskModels';
import { describe, expect, it } from '@ohos/hypium';
import { ComposerDocument, composerDocumentProjectedText, composerDocumentToStorage,
  parseStoredComposerDocument, reconcileComposerProjectedText, textComposerDocument, textNode, quoteNode } from '../main/ets/core/messages/ComposerDocument';
import { IncomingShareDestination, IncomingShareFile } from '../main/ets/core/incoming-share/IncomingShareStore';
import { IncomingComposerDraftBridge, IncomingComposerFile, IncomingComposerDocuments, IncomingComposerFiles, IncomingComposerStorage,
  incomingComposerReceipts } from '../main/ets/core/incoming-share/IncomingComposerDraftBridge';
// Production entry and observable outcome: durable bridge adopt/consume/ack and restart retain the
// exact draft once, private attachment ownership and original outbox clientId. Rule: v1.3.9 F1 /
// credentials-and-local-storage and ComposerDocument semantic invariants. Prior IncomingShare tests
// stop at the draft port and cannot cover its two-ledger crash windows. Minimal failures are one
// copied file before a failed journal write, or doc flush before a failed bridge ack. Unit tier,
// real common document serializer/parser with in-memory disk/files ports, no sleeps/network.
// Runtime is pending Lead's serial Hvigor. Requires the declared common receipt metadata patch.
class MemoryDraftStorage extends SecureStore {
  values: Map<string, string> = new Map();
  beforeSet: () => void = (): void => {};
  async get(key: string, fallback: string): Promise<string> { return this.values.get(key) ?? fallback; }
  async set(key: string, value: string): Promise<void> {
    const before = this.beforeSet; this.beforeSet = (): void => {}; before(); this.values.set(key, value);
  }
  async remove(key: string): Promise<void> { this.values.delete(key); }
}
// The local runner stubs system Base64 encoding to an empty segment. Replace
// only the native codec boundary; the store still validates and persists real URI shapes.
class DraftAttachmentCodecFixture implements ComposerAttachmentDraftCodec {
  private readonly sealed: string =
    'xdt-oss-attach://m/eyJvc3NLZXkiOiJ0ZXN0L2RyYWZ0Iiwib3JpZ2luYWxOYW1lIjoiZHJhZnQucG5nIn0';

  private readonly file: string =
    'xdt-oss-attach://m/eyJvc3NLZXkiOiJ0ZXN0L2FyY2hpdmUifQ';

  encode(ref: AttachmentOssRef): string { return ref.ossKey === 'test/archive' ? this.file : this.sealed; }
  decode(value: string): AttachmentOssRef | null {
    const ref = new AttachmentOssRef();
    if (value === this.file) {
      ref.ossKey = 'test/archive'; ref.originalName = 'archive.custom';
      ref.mimeType = 'application/octet-stream'; ref.size = 1024;
      return ref;
    }
    if (value !== this.sealed) throw new Error('Unexpected reference reached OSS codec');
    ref.ossKey = 'test/draft'; ref.originalName = 'draft.png';
    return ref;
  }
}
class BridgeStorage implements IncomingComposerStorage {
  json: string = ''; writes: number = 0; failAt: number = -1;
  read(): string { return this.json; }
  write(json: string): void { this.writes++; if (this.writes === this.failAt) throw new Error('SIMULATED_CRASH'); this.json = json; }
}
class BridgeFiles implements IncomingComposerFiles {
  contents: Map<string, string> = new Map(); removed: string[] = []; sequence: number = 0;
  blockCopy: boolean = false; release: () => void = (): void => {};
  failRemove: boolean = false;
  allocate(name: string): string { return 'draft-owned-' + (++this.sequence) + '/' + name; }
  async copy(source: string, owned: string, _size: number): Promise<void> {
    if (this.blockCopy) await new Promise<void>((resolve) => { this.release = resolve; });
    if (!this.contents.has(owned)) this.contents.set(owned, source);
  }
  async remove(owned: string): Promise<void> {
    if (this.failRemove) throw new Error('GC_UNAVAILABLE');
    this.contents.delete(owned); this.removed.push(owned);
  }
}
class BridgeDocuments implements IncomingComposerDocuments {
  stored: string = composerDocumentToStorage(textComposerDocument('Existing'));
  crashAfterSave: boolean = false; refuse: number = 0; memory: string = ''; failFlush: boolean = false;
  async read(_target: IncomingShareDestination): Promise<ComposerDocument> {
    const document = parseStoredComposerDocument(this.memory || this.stored); if (!document) throw new Error('INVALID_TEST_DOCUMENT'); return document;
  }
  async compareAndSave(_target: IncomingShareDestination, expected: string, document: ComposerDocument): Promise<boolean> {
    // The production page compares its live document, not the bytes loaded from disk.
    // Parsing normalizes adjacent text nodes; CAS must use that same observable revision.
    const current = await this.read(_target);
    if (this.refuse-- > 0 || composerDocumentToStorage(current) !== expected) return false;
    this.memory = composerDocumentToStorage(document);
    if (this.failFlush) throw new Error('DRAFT_FLUSH_FAILED');
    this.stored = this.memory;
    if (this.crashAfterSave) { this.crashAfterSave = false; throw new Error('CRASH_AFTER_DOCUMENT_FLUSH'); }
    return true;
  }
}
function target(device: string = 'computer'): IncomingShareDestination {
  const target = new IncomingShareDestination(); target.ownerKey = 'owner'; target.deviceId = device; target.sessionId = 'session'; return target;
}
function source(name: string = 'report.txt'): IncomingShareFile {
  const file = new IncomingShareFile(); file.uri = 'inbox-owned/' + name; file.name = name; file.mime = 'text/plain'; file.size = 3; return file;
}
async function failure(promise: Promise<Object | void>): Promise<string> {
  try { await promise; return ''; } catch (error) { return String(error); }
}
export default function incomingComposerDraftBridgeTests(): void {
  describe('composerFileSelection', () => {
    it('keeps_the_rest_of_a_mixed_selection_when_one_asset_cannot_be_read', 0, async () => {
      const selection = await resolveComposerMediaSelection(['photo', 'gone', 'clip'], async (uri: string): Promise<ComposerMediaAsset> => {
        if (uri === 'gone') throw new Error('ASSET_UNAVAILABLE');
        return { uri, name: uri, mimeType: '', isVideo: uri === 'clip' };
      });
      expect(selection.images.join(',')).assertEqual('photo');
      expect(selection.files.length).assertEqual(1);
      expect(selection.files[0].uri).assertEqual('clip');
    });
    it('preserves_files_with_image_like_names_when_legacy_mime_is_not_an_image', 0, () => {
      const content = JSON.parse('{"files":[{"name":"export.png","path":"file-ref","mimeType":"application/octet-stream"},{"name":"photo.png","path":"image-ref","mimeType":"image/png"}]}') as Object;
      const files = parseMessageFiles(content);
      expect(files.length).assertEqual(1);
      expect(files[0].name).assertEqual('export.png');
      expect(files[0].category).assertEqual('file');
    });
    it('copies_short_reads_at_the_next_destination_offset', 0, () => {
      let offset = 0;
      const bytes = new Uint8Array(readExactFileBytes(5, (chunk: ArrayBuffer, length: number): number => {
        const count = Math.min(length, 2);
        const target = new Uint8Array(chunk);
        for (let index = 0; index < count; index++) target[index] = ++offset;
        return count;
      }));
      expect(bytes.join(',')).assertEqual('1,2,3,4,5');
    });
    it('rejects_eof_before_the_reported_file_size', 0, () => {
      let requests = 0;
      let error = '';
      try {
        readExactFileBytes(5, (_chunk: ArrayBuffer, _length: number): number => ++requests === 1 ? 2 : 0);
      } catch (e) {
        error = (e as Error).message;
      }
      expect(requests).assertEqual(2);
      expect(error).assertEqual('ATTACHMENT_READ_FAILED');
    });
    it('caps_the_utf8_preview_without_splitting_a_multibyte_character', 0, () => {
      const limit = TEXT_ATTACHMENT_PREVIEW_BYTES;
      const bytes = new Uint8Array(limit + 1);
      bytes.fill(65);
      expect(textPreviewUtf8PrefixLength(bytes.subarray(0, limit), limit)).assertEqual(limit);
      expect(textPreviewUtf8PrefixLength(bytes, limit)).assertEqual(limit);
      bytes[limit - 2] = 0xe4;
      bytes[limit - 1] = 0xb8;
      bytes[limit] = 0xad;
      expect(textPreviewUtf8PrefixLength(bytes, limit)).assertEqual(limit - 2);
    });
    it('rejects_a_staged_upload_that_no_longer_matches_its_presigned_size', 0, () => {
      assertChatUploadSize(CHAT_MAX_ATTACHMENT_BYTES, CHAT_MAX_ATTACHMENT_BYTES);
      let error = '';
      try { assertChatUploadSize(100, 99); } catch (e) { error = (e as Error).message; }
      expect(error).assertEqual('ATTACHMENT_READ_FAILED');
    });
    it('expires_only_old_inactive_cache_files_with_the_requested_prefix', 0, () => {
      const uuid = '00000000-0000-0000-0000-000000000001';
      const now = 7200000;
      for (const prefix of [CHAT_UPLOAD_CACHE_PREFIX, WORKDIR_DOWNLOAD_CACHE_PREFIX]) {
        const name = prefix + uuid;
        expect(expiredTransferCache(prefix, name, 3600, now, false)).assertTrue();
        expect(expiredTransferCache(prefix, name, 3600, now, true)).assertFalse();
        expect(expiredTransferCache(prefix, name, 3601, now, false)).assertFalse();
        expect(expiredTransferCache(prefix, prefix + 'other', 3600, now, false)).assertFalse();
      }
      expect(expiredTransferCache(WORKDIR_DOWNLOAD_CACHE_PREFIX, CHAT_UPLOAD_CACHE_PREFIX + uuid, 3600, now, false)).assertFalse();
      expect(expiredTransferCache(WORKDIR_DOWNLOAD_CACHE_PREFIX, uuid + '.part', 3600, now, false)).assertFalse();
    });
    it('cancels_only_the_upload_owned_by_the_page_that_leaves', 0, () => {
      const picker = new ChatUploadOperations();
      const leaving = new ChatUploadOperation();
      const staying = new ChatUploadOperation();
      let removed = 0;
      picker.begin(leaving);
      picker.begin(staying);
      leaving.onCancel((): void => { removed += 1; });
      staying.onCancel((): void => { removed += 10; });
      leaving.cancel();
      expect(removed).assertEqual(1);
      expect(staying.active).assertTrue();
      picker.finish(leaving);
      picker.cancel();
      expect(removed).assertEqual(11);
    });
    it('cancels_each_active_upload_even_when_no_progress_event_arrives', 0, () => {
      const operations = new ChatUploadOperations();
      const running = operations.begin();
      const staging = operations.begin();
      const finished = operations.begin();
      let interrupted = 0;
      running.onCancel((): void => { interrupted++; });
      finished.onCancel((): void => { interrupted += 100; });
      operations.finish(finished);
      operations.cancel();
      expect(interrupted).assertEqual(1);
      staging.onCancel((): void => { interrupted++; });
      expect(interrupted).assertEqual(2);
      operations.cancel();
      expect(interrupted).assertEqual(2);
    });
    it('can_stop_a_full_200_response_as_soon_as_the_preview_prefix_is_complete', 0, () => {
      const prefix = new HttpPreviewPrefix(5);
      const headers: Record<string, string> = { 'HTTP/1.1 200 OK': '' };
      prefix.headers(headers);
      const first = new ArrayBuffer(2);
      new Uint8Array(first).fill(3);
      prefix.append(first);
      expect(prefix.ready()).assertFalse();
      const remainder = new ArrayBuffer(12);
      new Uint8Array(remainder).fill(7);
      prefix.append(remainder);
      expect(prefix.ready()).assertTrue();
      expect(new Uint8Array(prefix.result()).join(',')).assertEqual('3,3,7,7,7');
    });
    it('does_not_treat_a_large_error_body_as_a_truncated_success', 0, () => {
      const prefix = new HttpPreviewPrefix(5);
      const headers: Record<string, string> = { 'HTTP/1.1 403 Forbidden': '' };
      prefix.headers(headers);
      prefix.append(new ArrayBuffer(12));
      expect(prefix.ready()).assertFalse();
    });
    it('routes_original_video_to_the_file_upload_with_its_mime', 0, async () => {
      const selection = composerMediaSelection([
        { uri: 'file://photo', name: 'photo.jpg', mimeType: 'image/jpeg', isVideo: false },
        { uri: 'file://clip', name: 'clip.mov', mimeType: 'video/quicktime', isVideo: true },
      ]);
      expect(selection.images.join(',')).assertEqual('file://photo');
      expect(selection.files.length).assertEqual(1);
      const file = selection.files[0];
      let declaredType = '';
      const request: ChatRequest = async (path: string, _method: string, body?: Object): Promise<Object> => {
        if (path.endsWith('/complete')) return new Object();
        declaredType = (body as Record<string, string>)['type'];
        const result: Record<string, string> = { 'id': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'uploadUrl': 'https://example.invalid/upload' };
        return result;
      };
      const uploaded = await uploadChatAttachment(request, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
        { name: file.name, uri: file.uri, size: CHAT_MAX_ATTACHMENT_BYTES, type: composerFileMimeType(file.name, file.mimeType) },
        'one', async (_address: string, uri: string, mime: string): Promise<void> => {
          expect(uri).assertEqual('file://clip');
          expect(mime).assertEqual('video/quicktime');
        }, (): boolean => true);
      expect(declaredType).assertEqual('video/quicktime');
      expect(uploaded.caption).assertEqual('clip.mov');
      expect(attachmentCategoryForName(file.name)).assertEqual('file');
    });
    it('allows_unknown_extensions_and_rejects_oversized_files_before_presign', 0, async () => {
      expect(attachmentCategoryForName('archive.custom')).assertEqual('file');
      expect(attachmentCategoryForName('.unknown')).assertEqual('file');
      expect(attachmentCategoryForName('project.csproj.user')).assertEqual('text');
      expect(composerFileMimeType('archive.custom', '')).assertEqual('application/octet-stream');
      expect(composerFileSizeError(MAX_ATTACHMENT_BYTES)).assertEqual('');
      expect(composerFileSizeError(MAX_ATTACHMENT_BYTES + 1)).assertEqual('ATTACHMENT_TOO_LARGE');
      let requests = 0;
      const request: ChatRequest = async (): Promise<Object> => { requests++; return new Object(); };
      const outcome = await failure(uploadChatAttachment(request, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
        { name: 'archive.custom', uri: 'file://archive', size: CHAT_MAX_ATTACHMENT_BYTES + 1, type: 'application/octet-stream' },
        'oversize', async (): Promise<void> => {}, (): boolean => true));
      expect(outcome.includes('ATTACHMENT_TOO_LARGE')).assertTrue();
      expect(requests).assertEqual(0);
    });
  });
  describe('composerAttachmentDraft', () => {
    // Unit: real save/read with a fresh store; existing tests only exercise the text document
    // and incoming-share bridge. Regression input: one uploaded image, one file and one signed preview URL.
    it('reopens_sealed_attachments_in_only_the_original_scope_and_clears_after_send', 0, async () => {
      const disk = new MemoryDraftStorage();
      const codec = new DraftAttachmentCodecFixture();
      const writer = new ComposerAttachmentDraftStore(disk, codec);
      const draft = new ComposerAttachmentDraft();
      const descriptor = new AttachmentOssRef();
      descriptor.ossKey = 'test/draft';
      descriptor.originalName = 'draft.png';
      const image = new RemoteImageRef();
      image.url = codec.encode(descriptor);
      const preview = new RemoteImageRef();
      preview.url = 'https://example.invalid/draft.png?signature=never-persist';
      const file = new RemoteSerializedAttachment();
      const document = new AttachmentOssRef();
      document.ossKey = 'test/archive'; document.originalName = 'archive.custom';
      document.mimeType = 'application/octet-stream'; document.size = 1024;
      file.path = codec.encode(document); file.category = 'file'; file.ext = 'custom';
      draft.images = [image, preview]; draft.files = [file]; draft.interrupted = 1;
      await writer.save('owner', 'device', 'task', draft);
      const restarted = new ComposerAttachmentDraftStore(disk, codec);
      const restored = await restarted.read('owner', 'device', 'task');
      expect(restored.images.length).assertEqual(1);
      expect(restored.images[0].url).assertEqual(image.url);
      expect(restored.files[0].category).assertEqual('file');
      expect(restored.files[0].name).assertEqual('archive.custom');
      expect(restored.files[0].mimeType).assertEqual('application/octet-stream');
      expect(restored.files[0].size).assertEqual(1024);
      expect(restored.interrupted).assertEqual(2);
      expect(Array.from(disk.values.values()).join('').indexOf('never-persist')).assertEqual(-1);
      expect((await restarted.read('other-account', 'device', 'task')).images.length).assertEqual(0);
      expect((await restarted.read('owner', 'device', 'other-task')).images.length).assertEqual(0);
      await restarted.save('owner', 'device', 'task', new ComposerAttachmentDraft());
      const afterSend = new ComposerAttachmentDraftStore(disk, codec);
      expect((await afterSend.read('owner', 'device', 'task')).images.length).assertEqual(0);
    });
  });
  describe('IncomingComposerDraftBridge', () => {
    // Actual migration/Store and scheduler boundaries: no legacy claiming, no native storage,
    // no clock waits. Minimal failures are one foreign global edit or two same-turn idle events.
    it('idle_notifications_coalesce_and_old_lifecycle_does_not_import', 0, async () => {
      const gate = new IncomingComposerIdleGate(); let generation = 1, imports = 0;
      const request = (): void => {
        const captured = generation;
        gate.request(captured, (): boolean => generation === captured, (): void => { imports++; });
      };
      request(); request(); await Promise.resolve(); expect(imports).assertEqual(1);
      request(); generation = 2; request(); request(); await Promise.resolve(); expect(imports).assertEqual(2);
      request(); generation = 3; await Promise.resolve(); expect(imports).assertEqual(2);
    });
    it('persists_task_A_while_clearing_B_across_store_restart', 0, async () => {
      const disk = new MemoryDraftStorage(), store = new ComposerDraftStore(disk);
      store.save('B', textComposerDocument('old'), 'pc');
      await store.flush('B', 'pc');
      store.save('A', textComposerDocument('kept'), 'pc');
      store.clear('B', 'pc');
      await Promise.all([store.flush('A', 'pc'), store.flush('B', 'pc')]);
      const restarted = new ComposerDraftStore(disk);
      expect(composerDocumentProjectedText(await restarted.read('A', 'pc') as ComposerDocument)).assertEqual('kept');
      expect(await restarted.read('B', 'pc') === null).assertTrue();
    });
    it('scoped_only_reads_and_cleanup_never_claim_or_remove_the_global_draft', 0, async () => {
      const disk = new MemoryDraftStorage(), store = new ComposerDraftStore(disk);
      const global = textComposerDocument('Global new draft'), scoped = textComposerDocument('Scoped old draft');
      disk.values.set(composerDraftStorageKey('new'), composerDocumentToStorage(global));
      expect((await store.readScopedOnly('new', 'computer')) === null).assertTrue();
      expect(disk.values.get(composerDraftStorageKey('new'))).assertEqual(composerDocumentToStorage(global));
      disk.values.set(composerDraftStorageKey('new', 'computer'), composerDocumentToStorage(scoped));
      expect(await store.clearScopedOnly('new', 'computer', composerDocumentToStorage(scoped))).assertTrue();
      expect(disk.values.has(composerDraftStorageKey('new', 'computer'))).assertFalse();
      expect(disk.values.get(composerDraftStorageKey('new'))).assertEqual(composerDocumentToStorage(global));
    });
    it('ordinary_scoped_recovery_moves_to_empty_global_and_future_devices_share_it', 0, async () => {
      const disk = new MemoryDraftStorage(), store = new ComposerDraftStore(disk), old = textComposerDocument('Ordinary');
      disk.values.set(composerDraftStorageKey('new', 'A'), composerDocumentToStorage(old));
      const restored = await restoreIncomingNewSessionDraft(store, 'new', 'A', false, (): boolean => true);
      expect(restored.deviceId).assertEqual(''); expect(composerDocumentProjectedText(restored.document as ComposerDocument)).assertEqual('Ordinary');
      expect(disk.values.has(composerDraftStorageKey('new', 'A'))).assertFalse();
      const other = await restoreIncomingNewSessionDraft(store, 'new', 'B', false, (): boolean => true);
      expect(composerDocumentProjectedText(other.document as ComposerDocument)).assertEqual('Ordinary');
    });
    it('migration_preserves_existing_global_and_retains_scoped_source_on_a_concurrent_new_edit', 0, async () => {
      const disk = new MemoryDraftStorage(), store = new ComposerDraftStore(disk), old = textComposerDocument('Old source');
      disk.values.set(composerDraftStorageKey('new', 'A'), composerDocumentToStorage(old));
      disk.beforeSet = (): void => { store.save('new', textComposerDocument('Concurrent new global')); };
      const restored = await restoreIncomingNewSessionDraft(store, 'new', 'A', false, (): boolean => true);
      expect(restored.deviceId).assertEqual('');
      expect(composerDocumentProjectedText(restored.document as ComposerDocument)).assertEqual('Concurrent new global');
      expect(disk.values.get(composerDraftStorageKey('new'))).assertEqual(composerDocumentToStorage(textComposerDocument('Concurrent new global')));
      expect(disk.values.has(composerDraftStorageKey('new', 'A'))).assertTrue();
      const again = await restoreIncomingNewSessionDraft(store, 'new', 'A', false, (): boolean => true);
      expect(composerDocumentProjectedText(again.document as ComposerDocument)).assertEqual('Concurrent new global');
    });
    it('only_pending_import_or_actual_receipt_restores_a_device_scoped_composer', 0, async () => {
      const disk = new MemoryDraftStorage(), store = new ComposerDraftStore(disk), incoming = textComposerDocument('Shared');
      incoming.incomingShareBatchIds = ['receipt']; disk.values.set(composerDraftStorageKey('new', 'A'), composerDocumentToStorage(incoming));
      const receipt = await restoreIncomingNewSessionDraft(store, 'new', 'A', false, (): boolean => true);
      expect(receipt.deviceId).assertEqual('A'); expect(receipt.document?.incomingShareBatchIds[0]).assertEqual('receipt');
      const pending = await restoreIncomingNewSessionDraft(store, 'other', 'B', true, (): boolean => true);
      expect(pending.deviceId).assertEqual('B');
    });

    // New-task production prepare/owned/restart entry: the editable composer may differ
    // from its initial imported delivery. Recovery must retain the actual sent snapshot.
    it('new_task_owned_receipt_keeps_the_live_edited_snapshot_and_original_identity', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(), documents = new BridgeDocuments();
      let bridge = new IncomingComposerDraftBridge(storage, files); const newTask = target(); newTask.sessionId = '';
      await bridge.setOwner('owner', 1); await bridge.adopt('batch', newTask, 'Shared', []);
      const delivery = await bridge.consume(newTask, documents);
      const live = reconcileComposerProjectedText(delivery.document, 'Edited before send');
      delivery.document = live; bridge.prepareInput(delivery, 'original-client', 'original-session');
      await bridge.reconcileInput(newTask, 'original-client', 'owned');
      bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 2);
      const recovered = bridge.committedInputs(newTask, incomingComposerReceipts(live))[0];
      expect(recovered.clientId).assertEqual('original-client'); expect(recovered.sessionId).assertEqual('original-session');
      expect(recovered.documentStorage).assertEqual(composerDocumentToStorage(live));
      const newer = reconcileComposerProjectedText(live, 'New draft after ownership');
      expect(recovered.documentStorage === composerDocumentToStorage(newer)).assertFalse();
      expect(composerDocumentProjectedText(parseStoredComposerDocument(recovered.documentStorage) as ComposerDocument)).assertEqual('Edited before send');
    });

    // Production boundaries: command intent vs normal input, exact local rollback, and
    // semantic stash merge. One batch/file or two deferred IDs is the minimal failure.
    // Unit tier, in-memory ports; no real RPC, timers, native account or source scanning.
    it('learn_unknown_intent_survives_restart_and_cannot_be_retried_as_an_input', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(), documents = new BridgeDocuments();
      let bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 1);
      await bridge.adopt('learn', target(), '/learn explain', []); const delivery = await bridge.consume(target(), documents);
      bridge.ack(delivery, []); bridge.prepareCommand(delivery, 'action');
      bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 2);
      expect(bridge.pendingCommands(target())[0]).assertEqual('action'); expect(bridge.pendingInputs(target()).length).assertEqual(0);
      let retryBlocked = false; try { bridge.prepareCommand(delivery, 'second-action'); } catch { retryBlocked = true; }
      expect(retryBlocked).assertTrue();
      let absenceBlocked = false; try { await bridge.reconcileInput(target(), 'action', 'absent'); } catch { absenceBlocked = true; }
      expect(absenceBlocked).assertTrue();
      expect((await bridge.consume(target(), documents)).batchIds.length).assertEqual(0);
      await bridge.completeCommand(target(), 'action', 'actual-host-run');
      bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 3);
      expect(bridge.pendingCommands(target()).length).assertEqual(0);
      expect(bridge.committedInputs(target(), ['learn'])[0].clientId).assertEqual('action');
      expect(storage.json.includes('actual-host-run')).assertTrue();
    });
    it('deferred_reservation_rollback_removes_the_original_memory_input_before_another_tap', 0, async () => {
      const queue = new InputQueueStore(), session = new RemoteSession(); session.id = 'session'; session.agentKind = 'codex';
      session.agentDeviceId = 'source-computer'; session.providerId = 'provider';
      const document = new SerializedComposerDocument(); document.text = 'Shared';
      const storage = new BridgeStorage(), bridge = new IncomingComposerDraftBridge(storage, new BridgeFiles());
      await bridge.setOwner('owner', 1); await bridge.adopt('batch', target(), 'Shared', []);
      const delivery = await bridge.consume(target(), new BridgeDocuments()); bridge.prepareInput(delivery, 'original');
      queue.deferDocument('computer', session, document, [], [], 'original');
      storage.failAt = storage.writes + 1;
      let failed = false; try { await bridge.reconcileInput(target(), 'original', 'owned'); } catch { failed = true; }
      expect(failed).assertTrue();
      queue.discardReserved('computer', 'session', 'original');
      expect(queue.getBubbles('session', 'computer').length).assertEqual(0);
      storage.failAt = -1; await bridge.reconcileInput(target(), 'original', 'absent'); bridge.prepareInput(delivery, 'second');
      queue.deferDocument('computer', session, document, [], [], 'second');
      const remaining = queue.takeDeferred('session'); expect(remaining.length).assertEqual(1);
      expect(remaining[0].clientId).assertEqual('second');
      const options = remaining[0].raw['createOpts'] as Record<string, Object>;
      expect(options['agentDeviceId']).assertEqual('source-computer');
      session.agentDeviceId = ''; queue.deferDocument('computer', session, document, [], [], 'local');
      const local = queue.takeDeferred('session')[0].raw['createOpts'] as Record<string, Object>;
      expect(local['agentDeviceId'] === undefined).assertTrue();
    });
    it('editing_an_old_message_preserves_text_and_receipt_only_stashed_imports', 0, () => {
      const stash = textComposerDocument('Shared'); stash.incomingShareBatchIds = ['body'];
      const receiptsOnly = new ComposerDocument(); receiptsOnly.incomingShareBatchIds = ['attachment', 'body'];
      const merged = mergeMessageEditDraft(receiptsOnly, stash, null);
      expect(composerDocumentProjectedText(merged)).assertEqual('Shared');
      expect(merged.incomingShareBatchIds.length).assertEqual(2);
      expect(merged.incomingShareBatchIds.includes('attachment')).assertTrue();
      const restored = parseStoredComposerDocument(composerDocumentToStorage(merged));
      expect(restored?.incomingShareBatchIds.length).assertEqual(2);
      const replacement = textComposerDocument('Replacement');
      mergeMessageEditDraft(null, stash, replacement);
      expect(composerDocumentProjectedText(replacement)).assertEqual('Replacement');
      expect(composerDocumentProjectedText(stash)).assertEqual('Shared');
    });
    it('attachment_only_import_restarts_with_its_empty_document_receipt_and_same_owned_file', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(), documents = new BridgeDocuments();
      documents.stored = composerDocumentToStorage(new ComposerDocument());
      let bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 1);
      await bridge.adopt('attachment', target(), '', [source()]);
      const first = await bridge.consume(target(), documents); bridge.ack(first, first.files.map((file: IncomingComposerFile): string => file.uri));
      bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 2); documents.memory = '';
      const restored = await bridge.consume(target(), documents);
      expect(restored.document.nodes.length).assertEqual(0); expect(restored.document.incomingShareBatchIds[0]).assertEqual('attachment');
      expect(restored.files[0].uri).assertEqual(first.files[0].uri);
    });

    it('durable_adopt_owns_distinct_files_and_repeat_batch_cannot_append_or_retarget', 0, async () => {
      const files = new BridgeFiles(), bridge = new IncomingComposerDraftBridge(new BridgeStorage(), files), documents = new BridgeDocuments();
      await bridge.setOwner('owner', 1); await bridge.adopt('batch', target(), 'Shared', [source()]);
      await bridge.adopt('batch', target(), 'Shared', [source()]); expect(files.contents.size).assertEqual(1);
      expect((await failure(bridge.adopt('batch', target('different'), 'Shared', [source()]))).includes('BATCH_MISMATCH')).assertTrue();
      const delivery = await bridge.consume(target(), documents); bridge.ack(delivery, delivery.files.map((file: IncomingComposerFile): string => file.uri));
      expect(composerDocumentProjectedText(delivery.document)).assertEqual('Existing\n\nShared');
      expect(incomingComposerReceipts(delivery.document)[0]).assertEqual('batch');
      const again = await bridge.consume(target(), documents); expect(composerDocumentProjectedText(again.document)).assertEqual('Existing\n\nShared');
      expect(again.files[0].uri === source().uri).assertFalse();
    });
    it('copy_completed_before_journal_failure_resumes_the_same_owned_destination', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(); let bridge = new IncomingComposerDraftBridge(storage, files);
      await bridge.setOwner('owner', 1); storage.failAt = storage.writes + 2;
      expect((await failure(bridge.adopt('batch', target(), 'Shared', [source()]))).includes('SIMULATED_CRASH')).assertTrue();
      const owned = Array.from(files.contents.keys())[0]; bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 2);
      await bridge.adopt('batch', target(), 'Shared', [source()]);
      const delivery = await bridge.consume(target(), new BridgeDocuments()); expect(delivery.files[0].uri).assertEqual(owned); expect(files.contents.size).assertEqual(1);
    });
    it('document_flush_before_bridge_ack_recovers_by_persisted_receipt_without_duplicate_text', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(), documents = new BridgeDocuments();
      const original = textComposerDocument('Existing'); original.nodes.unshift(quoteNode('Quoted semantics', 'file.ts', 1, 2));
      documents.stored = composerDocumentToStorage(original);
      let bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 1); await bridge.adopt('batch', target(), 'Shared', [source()]);
      documents.crashAfterSave = true; expect((await failure(bridge.consume(target(), documents))).includes('CRASH_AFTER_DOCUMENT_FLUSH')).assertTrue();
      bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 2);
      const recovered = await bridge.consume(target(), documents);
      expect(composerDocumentProjectedText(recovered.document)).assertEqual('Existing\n\nShared'); expect(recovered.document.nodes[0].type).assertEqual('quote');
      expect(recovered.files.length).assertEqual(1); expect(incomingComposerReceipts(recovered.document).length).assertEqual(1);
    });
    it('receipt_visible_in_memory_after_failed_flush_is_flushed_again_before_ack', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(), documents = new BridgeDocuments();
      const bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 1);
      await bridge.adopt('batch', target(), 'Shared', []); documents.failFlush = true;
      expect((await failure(bridge.consume(target(), documents))).includes('DRAFT_FLUSH_FAILED')).assertTrue();
      expect(documents.stored.includes('Shared')).assertFalse(); documents.failFlush = false;
      await bridge.consume(target(), documents); documents.memory = '';
      const restarted = new IncomingComposerDraftBridge(storage, files); await restarted.setOwner('owner', 2);
      const recovered = await restarted.consume(target(), documents);
      expect(composerDocumentProjectedText(recovered.document)).assertEqual('Existing\n\nShared');
      expect(incomingComposerReceipts(recovered.document).length).assertEqual(1);
    });
    it('partial_queue_acceptance_never_acks_and_removed_attachment_does_not_return_on_restart', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(); let bridge = new IncomingComposerDraftBridge(storage, files);
      const documents = new BridgeDocuments(); await bridge.setOwner('owner', 1); await bridge.adopt('batch', target(), 'Shared', [source('a.txt'), source('b.txt')]);
      const delivery = await bridge.consume(target(), documents); let rejected = false;
      try { bridge.ack(delivery, [delivery.files[0].uri]); } catch { rejected = true; }
      expect(rejected).assertTrue(); await bridge.removeFile(target(), delivery.files[1].id);
      bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 2);
      const restored = await bridge.consume(target(), documents); expect(restored.files.length).assertEqual(1); expect(restored.files[0].name).assertEqual('a.txt');
    });
    it('old_account_copy_cannot_commit_and_only_its_owned_copy_is_cleaned', 0, async () => {
      const files = new BridgeFiles(), bridge = new IncomingComposerDraftBridge(new BridgeStorage(), files); await bridge.setOwner('owner', 1);
      files.blockCopy = true; const adopting = failure(bridge.adopt('batch', target(), 'Private', [source()]));
      await Promise.resolve(); const changed = bridge.setOwner('other', 2); files.release(); await changed;
      expect((await adopting).includes('STALE')).assertTrue(); expect(files.contents.size).assertEqual(0);
      const other = target(); other.ownerKey = 'other'; const restored = await bridge.consume(other, new BridgeDocuments()); expect(restored.files.length).assertEqual(0);
    });
    it('unknown_input_receipt_never_becomes_a_new_draft_send_and_absence_uses_same_content_once', 0, async () => {
      const files = new BridgeFiles(), bridge = new IncomingComposerDraftBridge(new BridgeStorage(), files), documents = new BridgeDocuments();
      await bridge.setOwner('owner', 1); await bridge.adopt('batch', target(), 'Shared', [source()]);
      const delivery = await bridge.consume(target(), documents); bridge.prepareInput(delivery, 'original-client-id');
      await bridge.reconcileInput(target(), 'original-client-id', 'unknown');
      expect(bridge.pendingInputIds(target())[0]).assertEqual('original-client-id'); expect((await bridge.consume(target(), documents)).files.length).assertEqual(0);
      await bridge.reconcileInput(target(), 'original-client-id', 'absent'); expect((await bridge.consume(target(), documents)).files.length).assertEqual(1);
      expect(composerDocumentProjectedText(await documents.read(target()))).assertEqual('Existing\n\nShared');
      bridge.prepareInput(delivery, 'original-client-id'); await bridge.reconcileInput(target(), 'original-client-id', 'owned');
      expect(files.contents.size).assertEqual(0); await bridge.adopt('batch', target(), 'Shared', [source()]); expect(files.contents.size).assertEqual(0);
    });
    it('changed_document_CAS_is_retried_boundedly_and_share_is_merged_once', 0, async () => {
      const bridge = new IncomingComposerDraftBridge(new BridgeStorage(), new BridgeFiles()), documents = new BridgeDocuments();
      await bridge.setOwner('owner', 1); await bridge.adopt('batch', target(), 'Shared', []); documents.refuse = 2;
      const delivery = await bridge.consume(target(), documents); expect(composerDocumentProjectedText(delivery.document)).assertEqual('Existing\n\nShared');
      expect(incomingComposerReceipts(delivery.document).length).assertEqual(1);
    });
    it('stored_adjacent_text_is_normalized_before_comparing_the_live_document_revision', 0, async () => {
      const bridge = new IncomingComposerDraftBridge(new BridgeStorage(), new BridgeFiles()), documents = new BridgeDocuments();
      const original = textComposerDocument('Existing'); original.nodes.push(textNode(' tail'));
      documents.stored = composerDocumentToStorage(original);
      await bridge.setOwner('owner', 1); await bridge.adopt('batch', target(), 'Shared', []);
      const delivery = await bridge.consume(target(), documents);
      expect(composerDocumentProjectedText(delivery.document)).assertEqual('Existing tail\n\nShared');
      expect(delivery.document.nodes.length).assertEqual(1);
      documents.memory = ''; expect(composerDocumentProjectedText(await documents.read(target()))).assertEqual('Existing tail\n\nShared');
    });
    it('owned_commit_survives_cleanup_failure_and_recovers_original_new_task_identity', 0, async () => {
      const storage = new BridgeStorage(), files = new BridgeFiles(), documents = new BridgeDocuments();
      let bridge = new IncomingComposerDraftBridge(storage, files); const newTask = target(); newTask.sessionId = '';
      await bridge.setOwner('owner', 1); await bridge.adopt('batch', newTask, 'Shared', [source()]);
      const delivery = await bridge.consume(newTask, documents); bridge.prepareInput(delivery, 'original-id', 'original-session');
      expect(bridge.pendingInputs(newTask)[0].sessionId).assertEqual('original-session');
      files.failRemove = true; await bridge.reconcileInput(newTask, 'original-id', 'owned');
      expect(bridge.cleanupPending()).assertTrue(); expect(bridge.pendingInputs(newTask).length).assertEqual(0);
      bridge = new IncomingComposerDraftBridge(storage, files); await bridge.setOwner('owner', 2);
      const committed = bridge.committedInputs(newTask, incomingComposerReceipts(await documents.read(newTask)));
      expect(committed.length).assertEqual(1); expect(committed[0].clientId).assertEqual('original-id');
      expect(committed[0].sessionId).assertEqual('original-session'); expect(bridge.hasCommittedInput(newTask)).assertTrue();
      expect(bridge.committedInputs(newTask, []).length).assertEqual(0);
      files.failRemove = false; await bridge.retryCleanup(); expect(files.contents.size).assertEqual(0);
    });
  });
}
