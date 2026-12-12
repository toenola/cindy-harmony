import { DraftAttachment } from '../messages/ComposerDraftSync';
import { ComposerFile, ComposerImage } from './ComposerAttachmentItems';
import { RemoteImageRef, RemoteSerializedAttachment } from './AttachmentModels';
import { parseAttachmentOssRef } from './AttachmentOssRef';

export class DraftTray {
  images: ComposerImage[] = [];
  files: ComposerFile[] = [];
}

export function imageDraftId(image: ComposerImage): string {
  return image.draftId || image.localId;
}

export function markedImageIndex(images: ComposerImage[], draftId: string): number {
  return images.findIndex((row: ComposerImage): boolean => imageDraftId(row) === draftId && row.status === 'ready');
}

export function fileDraftId(file: ComposerFile): string {
  return file.draftId || file.localId;
}

export function draftAttachments(images: ComposerImage[], files: ComposerFile[]): DraftAttachment[] {
  const result: DraftAttachment[] = [];
  for (const image of images) {
    const ref = image.ref;
    if (image.status !== 'ready' || ref === null || parseAttachmentOssRef(ref.url) === null) continue;
    const item = new DraftAttachment();
    item.id = imageDraftId(image);
    item.name = ref.originalName || image.name;
    item.originalName = item.name;
    item.category = 'image';
    item.size = ref.size;
    item.mimeType = ref.mimeType;
    item.remoteRef = ref.url;
    result.push(item);
  }
  for (const file of files) {
    const ref = file.ref;
    if (file.status !== 'ready' || ref === null || parseAttachmentOssRef(ref.path) === null) continue;
    const item = new DraftAttachment();
    item.id = fileDraftId(file);
    item.name = ref.name || file.name;
    item.originalName = ref.originalName || item.name;
    item.ext = ref.ext;
    item.category = ref.category === 'office' ? 'file' : (ref.category || 'file');
    item.size = ref.size;
    item.mimeType = ref.mimeType;
    item.remoteRef = ref.path;
    result.push(item);
  }
  return result;
}

export function mergeDraftTray(images: ComposerImage[], files: ComposerFile[],
  attachments: DraftAttachment[], previous: string[]): DraftTray {
  const next = new DraftTray();
  const incoming = attachments.map((item: DraftAttachment): string => item.id);
  for (const item of attachments) {
    if (item.category === 'image') {
      const existing = images.find((image: ComposerImage): boolean => imageDraftId(image) === item.id
        || image.ref?.url === item.mediaUrl);
      if (existing?.ref?.url === item.mediaUrl) {
        existing.draftId = item.id;
        next.images.push(existing);
        continue;
      }
      const ref = new RemoteImageRef();
      ref.url = item.mediaUrl;
      ref.originalName = item.originalName || item.name;
      ref.mimeType = item.mimeType;
      ref.size = item.size;
      const image = new ComposerImage();
      image.draftId = item.id;
      image.uri = existing?.uri ?? '';
      image.name = item.name;
      image.status = 'ready';
      image.ref = ref;
      next.images.push(image);
    } else {
      const path = item.stagedPath || item.mediaUrl;
      const existing = files.find((file: ComposerFile): boolean => fileDraftId(file) === item.id || file.ref?.path === path);
      if (existing?.ref?.path === path) {
        existing.draftId = item.id;
        next.files.push(existing);
        continue;
      }
      const ref = new RemoteSerializedAttachment();
      ref.id = item.id;
      ref.name = item.name;
      ref.originalName = item.originalName || item.name;
      ref.path = path;
      ref.url = item.mediaUrl;
      ref.mimeType = item.mimeType;
      ref.ext = item.ext;
      ref.category = item.category;
      ref.size = item.size;
      const file = new ComposerFile();
      file.draftId = item.id;
      file.name = item.name;
      file.size = item.size;
      file.status = 'ready';
      file.ref = ref;
      next.files.push(file);
    }
  }
  next.images.push(...images.filter((item: ComposerImage): boolean => {
    const id = imageDraftId(item);
    return !incoming.includes(id) && !previous.includes(id) && !next.images.includes(item);
  }));
  next.files.push(...files.filter((item: ComposerFile): boolean => {
    const id = fileDraftId(item);
    return !incoming.includes(id) && !previous.includes(id) && !next.files.includes(item);
  }));
  return next;
}
