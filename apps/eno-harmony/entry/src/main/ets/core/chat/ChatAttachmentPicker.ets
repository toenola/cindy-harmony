import { common } from '@kit.AbilityKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { pickComposerMedia, takePhotoUri, buildImageCandidate } from '../attachments/ImagePicker';
import { COMPOSER_FILE_READ_FAILED, ComposerFileCandidate, composerFileCandidate } from '../attachments/ComposerFileCandidate';
import { composerFileMimeType } from '../attachments/AttachmentFileTypes';
import { ChatFilePut } from './ChatFilePut';
import { ChatUploadOperation, ChatUploadOperations } from './ChatUploadLifetime';
import { ChatBlock, ChatRequest } from './ChatModels';
import { uploadChatAttachment, ChatUploadCandidate } from './ChatUpload';
export type ChatAttachmentSource = 'photos' | 'camera' | 'files';

export type ChatAttachmentUploaded = (block: ChatBlock, imageUri: string, size: number) => void;

export interface ChatAttachmentPickerPort {
  uploadPhotos(room: string, uris: string[], uploaded: ChatAttachmentUploaded, operation: ChatUploadOperation): Promise<void>;
  pick(room: string, source: ChatAttachmentSource, remaining: number, uploaded: ChatAttachmentUploaded, operation: ChatUploadOperation): Promise<void>;
}
/** Native pickers authorize URI access; only sealed cloud media IDs enter the durable outbox. */
export class ChatAttachmentPicker implements ChatAttachmentPickerPort {
  private context: common.UIAbilityContext;
  private filePut: ChatFilePut;
  private request: ChatRequest;
  private current: () => boolean;
  private operations: ChatUploadOperations = new ChatUploadOperations();
  constructor(context: common.UIAbilityContext, request: ChatRequest, current: () => boolean) {
    this.context = context; this.filePut = new ChatFilePut(context); this.request = request; this.current = current;
  }
  dispose(): void { this.operations.cancel(); }

  async pick(room: string, source: ChatAttachmentSource, remaining: number, uploaded: ChatAttachmentUploaded,
    operation: ChatUploadOperation): Promise<void> {
    if (remaining <= 0 || !this.current() || !operation.active) return;
    this.operations.begin(operation);
    try {
      if (source === 'photos') {
        const selection = await pickComposerMedia(this.context, Math.min(20, remaining));
        await this.upload(room, selection.images, selection.files, uploaded, operation);
      } else if (source === 'camera') {
        const uri = await takePhotoUri(this.context);
        if (uri) await this.upload(room, [uri], [], uploaded, operation);
      } else {
        const view = new picker.DocumentViewPicker(this.context), options = new picker.DocumentSelectOptions();
        options.maxSelectNumber = Math.min(20, remaining); options.selectMode = picker.DocumentSelectMode.FILE;
        const uris = await view.select(options);
        await this.upload(room, [], uris.map((uri: string): ComposerFileCandidate => composerFileCandidate(uri)), uploaded, operation);
      }
    } finally { this.operations.finish(operation); }
  }

  async uploadPhotos(room: string, uris: string[], uploaded: ChatAttachmentUploaded, operation: ChatUploadOperation): Promise<void> {
    this.operations.begin(operation);
    try { await this.upload(room, uris, [], uploaded, operation); }
    finally { this.operations.finish(operation); }
  }

  private async upload(room: string, images: string[], files: ComposerFileCandidate[], uploaded: ChatAttachmentUploaded,
    operation: ChatUploadOperation): Promise<void> {
    const live = (): boolean => this.current() && operation.active;
    for (let i = 0; i < images.length + files.length; i++) {
      if (!live()) return;
      let candidate: ChatUploadCandidate;
      if (i < images.length) {
        const image = await buildImageCandidate(images[i], i);
        candidate = { name: image.name, uri: image.uri, size: image.size, type: image.mimeType };
      } else {
        const selected = files[i - images.length];
        let size: number;
        try {
          const file = fileIo.openSync(selected.uri, fileIo.OpenMode.READ_ONLY);
          try { size = fileIo.statSync(file.fd).size; } finally { fileIo.closeSync(file); }
        } catch (_) { throw new Error(COMPOSER_FILE_READ_FAILED); }
        candidate = { name: selected.name, uri: selected.uri, size, type: composerFileMimeType(selected.name, selected.mimeType) };
      }
      const block = await uploadChatAttachment(this.request, room, candidate, util.generateRandomUUID(),
        async (address: string, uri: string, mime: string): Promise<void> => {
          try { await this.filePut.put(address, uri, mime, candidate.size, operation, live); }
          catch (_) { operation.check(live); throw new Error('MEDIA_UPLOAD_FAILED'); }
        }, live);
      if (live()) uploaded(block, candidate.type.startsWith('image/') ? candidate.uri : '', candidate.size);
    }
  }
}
