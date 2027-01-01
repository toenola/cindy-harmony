import { DRAFT_FILE_LIMIT } from '../messages/ComposerDraftSync';
import { RelayRoute } from '../device-link/RelayRoute';
import { BackgroundUpload } from './BackgroundUpload';
import { CreationAttachmentFiles } from './CreationAttachmentFiles';
import { ComposerImage, ComposerFile } from './ComposerAttachmentItems';
import { RemoteImageRef, RemoteSerializedAttachment } from './AttachmentModels';
import { buildImageCandidate } from './ImagePicker';
import { parseAttachmentOssRef } from './AttachmentOssRef';
import { deleteUpload, uploadImage, uploadDocument } from './AttachmentUpload';
export class NewSessionAttachmentAccess {
  token: () => Promise<string | null> = (): Promise<string | null> => Promise.resolve(null);
  rememberImage: (deviceId: string, url: string, uri: string) => void =
    (_deviceId: string, _url: string, _uri: string): void => {};
}

/** Owns the original picker objects and their in-flight uploads after the editor leaves. */
export class NewSessionAttachments {
  images: ComposerImage[];
  files: ComposerFile[];
  private device: string;
  private original?: NewSessionAttachments;
  failureText: string = '';
  constructor(device: string, images: ComposerImage[], files: ComposerFile[]) {
    this.device = device; this.images = images.slice(); this.files = files.slice();
  }
  transferIds(): string[] {
    return this.images.map((image: ComposerImage): string => image.localId)
      .concat(this.files.map((file: ComposerFile): string => file.localId));
  }

  restoreTransferIds(ids: Object | undefined): void {
    if (!Array.isArray(ids)) return;
    let index = 0;
    const next = (original: string): string => {
      const id = (ids as Object[])[index++];
      return typeof id === 'string' && /^composer-[a-z0-9]+-[a-z0-9]+$/.test(id) ? id : original;
    };
    for (const image of this.images) image.localId = next(image.localId);
    for (const file of this.files) file.localId = next(file.localId);
  }

  claim(): void {
    this.original?.claim();
    for (const image of this.images) image.creationOwned = true;
    for (const file of this.files) file.creationOwned = true;
  }
  release(): void {
    this.original?.release();
    for (const image of this.images) image.creationOwned = false;
    for (const file of this.files) file.creationOwned = false;
  }
  cancel(): void {
    this.original?.cancel();
    for (const image of this.images) { BackgroundUpload.cancel(image.localId); image.removed = true; image.uploadRevision += 1; }
    for (const file of this.files) { BackgroundUpload.cancel(file.localId); file.removed = true; file.uploadRevision += 1; }
  }
  async discardUploads(access: NewSessionAttachmentAccess): Promise<void> {
    this.cancel();
    const refs = this.images.map((image: ComposerImage): string => image.ref?.url ?? '')
      .concat(this.files.map((file: ComposerFile): string => file.ref?.path ?? ''));
    const token = await access.token();
    if (!token) return;
    await Promise.allSettled(refs.map((ref: string): Promise<void> => {
      const parsed = parseAttachmentOssRef(ref);
      return parsed?.ossKey ? deleteUpload(parsed.ossKey, token) : Promise.resolve();
    }));
  }

  previewImages(): RemoteImageRef[] {
    return this.images.map((image: ComposerImage): RemoteImageRef => {
      if (image.ref !== null) return image.ref;
      const ref = new RemoteImageRef(); ref.url = image.uri; ref.originalName = image.name; return ref;
    });
  }
  previewFiles(): RemoteSerializedAttachment[] {
    return this.files.map((file: ComposerFile): RemoteSerializedAttachment => {
      if (file.ref !== null) return file.ref;
      const ref = new RemoteSerializedAttachment();
      ref.id = file.localId; ref.path = file.uri; ref.name = file.name; ref.size = file.size; ref.mimeType = file.mimeType; return ref;
    });
  }
  async copyForCreation(files: CreationAttachmentFiles, sessionId: string): Promise<NewSessionAttachments> {
    const images: ComposerImage[] = [];
    const documents: ComposerFile[] = [];
    let index = 0;
    for (const source of this.images) {
      const image = new ComposerImage();
      image.localId = source.localId; image.name = source.name; image.ref = source.ref;
      image.status = image.ref === null ? 'failed' : 'ready';
      image.uri = image.ref === null ? await files.copy(sessionId, index++, source.uri) : source.uri;
      if (source.status === 'uploading' || source.ref !== null) {
        image.status = 'uploading';
        image.uploadTask = source.uploadTask.then((): void => {
          image.ref = source.ref;
          image.status = source.status;
          image.name = source.name;
        });
      }
      images.push(image);
    }
    for (const source of this.files) {
      const document = new ComposerFile();
      document.localId = source.localId; document.name = source.name; document.size = source.size; document.mimeType = source.mimeType; document.ref = source.ref;
      document.status = document.ref === null ? 'failed' : 'ready';
      document.uri = document.ref === null ? await files.copy(sessionId, index++, source.uri) : source.uri;
      if (source.status === 'uploading' || source.ref !== null) {
        document.status = 'uploading';
        document.uploadTask = source.uploadTask.then((): void => {
          document.ref = source.ref;
          document.status = source.status;
          document.name = source.name;
        });
      }
      documents.push(document);
    }
    const result = new NewSessionAttachments(this.device, images, documents);
    result.failureText = this.failureText;
    result.original = this;
    return result;
  }

  static fromCreationPreview(deviceId: string, images: RemoteImageRef[], files: RemoteSerializedAttachment[]): NewSessionAttachments {
    const imageRows = images.map((ref: RemoteImageRef): ComposerImage => {
      const image = new ComposerImage();
      image.name = ref.originalName; image.uri = ref.url;
      image.status = ref.url.startsWith('file://') ? 'failed' : 'ready';
      if (image.status === 'ready') image.ref = ref;
      return image;
    });
    const fileRows = files.map((ref: RemoteSerializedAttachment): ComposerFile => {
      const file = new ComposerFile();
      file.name = ref.name; file.uri = ref.path; file.size = ref.size; file.mimeType = ref.mimeType;
      file.status = ref.path.startsWith('file://') ? 'failed' : 'ready';
      if (file.status === 'ready') file.ref = ref;
      return file;
    });
    return new NewSessionAttachments(deviceId, imageRows, fileRows);
  }

  async prepare(current: () => boolean, access: NewSessionAttachmentAccess, save?: () => void): Promise<void> {
    const jobs: (() => Promise<void>)[] = [];
    if (this.images.some((image: ComposerImage): boolean => image.status === 'failed')
      || this.files.some((file: ComposerFile): boolean => file.status === 'failed' || file.status === 'local')) {
      const token = await access.token();
      if (!current()) return;
      if (!token) throw new Error(this.failureText);
      for (let index = 0; index < this.images.length; index++) {
        const image = this.images[index];
        if (image.status !== 'failed') continue;
        jobs.push(async (): Promise<void> => {
          image.status = 'uploading';
          image.uploadTask = buildImageCandidate(image.uri, index).then((candidate) => {
            if (!current()) throw new Error('NEW_SESSION_PREPARATION_CANCELLED');
            if (image.name) candidate.name = image.name;
            return uploadImage(candidate, token, this.device, image.localId, (): boolean => current() && !image.removed, undefined, true);
          }).then((ref: RemoteImageRef): void => {
            if (!current()) {
              const parsed = parseAttachmentOssRef(ref.url);
              if (parsed?.ossKey) void deleteUpload(parsed.ossKey, token).catch((): void => {});
              return;
            }
            image.ref = ref; image.status = 'ready';
          }, (error: Error): void => { image.status = 'failed'; throw error; });
          await image.uploadTask;
        });
      }
      for (const file of this.files) {
        if (file.status !== 'failed' && file.status !== 'local') continue;
        jobs.push(async (): Promise<void> => {
          file.status = 'uploading';
          file.uploadTask = uploadDocument(file.uri, file.name, token, this.device, file.localId, (): boolean => current() && !file.removed, undefined, true, file.mimeType).then((ref: RemoteSerializedAttachment): void => {
            if (!current()) {
              const parsed = parseAttachmentOssRef(ref.path);
              if (parsed?.ossKey) void deleteUpload(parsed.ossKey, token).catch((): void => {});
              return;
            }
            file.ref = ref; file.status = 'ready';
          }, (error: Error): void => { file.status = 'failed'; throw error; });
          await file.uploadTask;
        });
      }
    }
    const active: Promise<void>[] = [];
    for (const image of this.images) if (image.status === 'uploading') active.push(image.uploadTask);
    for (const file of this.files) if (file.status === 'uploading') active.push(file.uploadTask);
    const checkpoint = (): void => { if (current()) save?.(); };
    const worker = async (): Promise<void> => {
      while (current() && jobs.length) {
        const job = jobs.shift();
        if (!job) return;
        await job();
        checkpoint();
      }
    };
    const largeTransfer = this.files.some((file: ComposerFile): boolean =>
      (file.status === 'local' || file.status === 'failed') && file.size > DRAFT_FILE_LIMIT) && RelayRoute.instance.agentNet;
    if (largeTransfer) await Promise.allSettled(active);
    const pending = active.map((task: Promise<void>): Promise<void> => task.then(checkpoint));
    const limit = largeTransfer ? 1 : 3;
    for (let i = 0, count = Math.min(limit, jobs.length); i < count; i++) pending.push(worker());
    const results = await Promise.allSettled(pending);
    if (current() && results.some((result) => result.status === 'rejected')) throw new Error(this.failureText);
    this.original = undefined;
    if (!current()) return;
    for (const image of this.images) {
      if (image.ref !== null) access.rememberImage(this.device, image.ref.url, image.uri);
    }
    if (this.images.some((image: ComposerImage): boolean => image.status !== 'ready' || image.ref === null)
      || this.files.some((file: ComposerFile): boolean => file.status !== 'ready' || file.ref === null)) {
      throw new Error(this.failureText);
    }
  }
}
