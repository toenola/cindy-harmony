import { common } from '@kit.AbilityKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { pickComposerMedia, takePhotoUri, buildImageCandidate } from '../attachments/ImagePicker';
import { COMPOSER_FILE_READ_FAILED, ComposerFileCandidate, composerFileCandidate, composerFileSizeError } from '../attachments/ComposerFileCandidate';
import { composerFileMimeType } from '../attachments/AttachmentFileTypes';
import { readFileBytes } from '../attachments/ImagePreprocess';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { ChatBlock, ChatRequest } from './ChatModels';
import { CHAT_MAX_ATTACHMENT_BYTES, uploadChatAttachment, ChatUploadCandidate } from './ChatUpload';
export type ChatAttachmentSource = 'photos' | 'camera' | 'files';

export type ChatAttachmentUploaded = (block: ChatBlock, imageUri: string, size: number) => void;

export interface ChatAttachmentPickerPort {
  uploadPhotos(room: string, uris: string[], uploaded: ChatAttachmentUploaded): Promise<void>;
  pick(room: string, source: ChatAttachmentSource, remaining: number, uploaded: ChatAttachmentUploaded): Promise<void>;
}
/** Native pickers authorize URI access; only sealed cloud media IDs enter the durable outbox. */
export class ChatAttachmentPicker implements ChatAttachmentPickerPort {
  private context: common.UIAbilityContext;
  private request: ChatRequest;
  private current: () => boolean;
  private generation: number = 0;
  constructor(context: common.UIAbilityContext, request: ChatRequest, current: () => boolean) {
    this.context = context; this.request = request; this.current = current;
  }
  dispose(): void { this.generation++; }
  async pick(room: string, source: ChatAttachmentSource, remaining: number, uploaded: ChatAttachmentUploaded): Promise<void> {
    if (remaining <= 0 || !this.current()) return;
    const g = this.generation;
    if (source === 'photos') {
      const selection = await pickComposerMedia(this.context, Math.min(20, remaining));
      if (g === this.generation) await this.upload(room, selection.images, selection.files, uploaded);
      return;
    }
    if (source === 'camera') {
      const uri = await takePhotoUri(this.context);
      if (uri && g === this.generation) await this.uploadPhotos(room, [uri], uploaded);
      return;
    }
    const view = new picker.DocumentViewPicker(this.context), options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = Math.min(20, remaining); options.selectMode = picker.DocumentSelectMode.FILE;
    const uris = await view.select(options);
    if (g === this.generation) await this.upload(room, [], uris.map((uri: string): ComposerFileCandidate => composerFileCandidate(uri)), uploaded);
  }

  async uploadPhotos(room: string, uris: string[], uploaded: ChatAttachmentUploaded): Promise<void> {
    await this.upload(room, uris, [], uploaded);
  }

  private async upload(room: string, images: string[], files: ComposerFileCandidate[], uploaded: ChatAttachmentUploaded): Promise<void> {
    const g = this.generation;
    const live = (): boolean => this.current() && g === this.generation;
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
          if (!live()) throw new Error('OWNER_CHANGED');
          const bytes = await readFileBytes(uri, (size: number): string => composerFileSizeError(size, CHAT_MAX_ATTACHMENT_BYTES)); if (!live()) throw new Error('OWNER_CHANGED');
          const headers: Record<string, string> = {}; headers['Content-Type'] = mime;
          try { const status = await new HarmonyHttp().uploadBytes(address, 'PUT', headers, bytes); if (status >= 300) throw new Error('MEDIA_UPLOAD_FAILED'); }
          catch (_) { throw new Error('MEDIA_UPLOAD_FAILED'); }
        }, live);
      if (live()) uploaded(block, candidate.type.startsWith('image/') ? candidate.uri : '', candidate.size);
    }
  }
}
