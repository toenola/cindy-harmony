import { ComposerImage } from '../../components/ConversationComposer';
import { ComposerFile } from './ComposerFileQueue';
import { RemoteImageRef, RemoteSerializedAttachment } from './AttachmentModels';
import { buildImageCandidate } from './ImagePicker';
import { uploadImage, uploadDocument } from './AttachmentUpload';
import { AppServices } from '../AppServices';

/** Owns the original picker objects and their in-flight uploads after the editor leaves. */
export class NewSessionAttachments {
  images: ComposerImage[];
  files: ComposerFile[];
  private device: string;
  private attempted: boolean = false;
  failureText: string = '';
  constructor(device: string, images: ComposerImage[], files: ComposerFile[]) {
    this.device = device; this.images = images.slice(); this.files = files.slice();
  }
  claim(): void {
    for (const image of this.images) image.creationOwned = true;
    for (const file of this.files) file.creationOwned = true;
  }
  release(): void {
    for (const image of this.images) image.creationOwned = false;
    for (const file of this.files) file.creationOwned = false;
  }
  cancel(): void {
    for (const image of this.images) { image.removed = true; image.uploadRevision += 1; }
    for (const file of this.files) { file.removed = true; file.uploadRevision += 1; }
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
      ref.id = file.localId; ref.path = file.uri; ref.name = file.name; ref.size = file.size; return ref;
    });
  }
  async prepare(current: () => boolean): Promise<void> {
    if (this.attempted && (this.images.some((image: ComposerImage): boolean => image.status === 'failed')
      || this.files.some((file: ComposerFile): boolean => file.status === 'failed'))) {
      const token = await AppServices.instance.auth.getAccessToken();
      if (!current()) return;
      if (!token) throw new Error(this.failureText);
      for (let index = 0; index < this.images.length; index++) {
        const image = this.images[index];
        if (image.status !== 'failed') continue;
        image.status = 'uploading';
        image.uploadTask = buildImageCandidate(image.uri, index).then((candidate) => {
          if (!current()) throw new Error('NEW_SESSION_PREPARATION_CANCELLED');
          if (image.name) candidate.name = image.name;
          return uploadImage(candidate, token, this.device);
        }).then((ref: RemoteImageRef): void => {
          if (!current()) return;
          image.ref = ref; image.status = 'ready';
        }, (error: Error): void => { image.status = 'failed'; throw error; });
      }
      for (const file of this.files) {
        if (file.status !== 'failed') continue;
        file.status = 'uploading';
        file.uploadTask = uploadDocument(file.uri, file.name, token, this.device).then((ref: RemoteSerializedAttachment): void => {
          if (!current()) return;
          file.ref = ref; file.status = 'ready';
        }, (error: Error): void => { file.status = 'failed'; throw error; });
      }
    }
    this.attempted = true;
    const pending = this.images.map((image: ComposerImage): Promise<void> => image.uploadTask)
      .concat(this.files.map((file: ComposerFile): Promise<void> => file.uploadTask));
    // Wait for every original upload before offering an editable recovery tray.
    await Promise.allSettled(pending);
    if (!current()) return;
    for (const image of this.images) {
      if (image.ref !== null) AppServices.instance.localAttachmentPreviews.remember(this.device, image.ref.url, image.uri);
    }
    if (this.images.some((image: ComposerImage): boolean => image.status !== 'ready' || image.ref === null)
      || this.files.some((file: ComposerFile): boolean => file.status !== 'ready' || file.ref === null)) {
      throw new Error(this.failureText);
    }
  }
}
