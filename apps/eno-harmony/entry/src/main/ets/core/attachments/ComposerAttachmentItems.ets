import { RemoteImageRef, RemoteSerializedAttachment, createComposerAttachmentLocalId } from './AttachmentModels';

export class ComposerImage {
  creationOwned: boolean = false;
  uploadedHere: boolean = false;
  draftId: string = '';
  draftPreviewPending: boolean = false;
  uploadTask: Promise<void> = Promise.resolve();
  localId: string = createComposerAttachmentLocalId();
  uri: string = '';
  name: string = '';
  status: string = 'uploading';
  ref: RemoteImageRef | null = null;
  removed: boolean = false;
  uploadRevision: number = 0;
  uploadPercent: number = 0;
  onTransferredProgress?: () => void;
}

export class ComposerFile {
  creationOwned: boolean = false;
  uploadedHere: boolean = false;
  draftId: string = '';
  uploadTask: Promise<void> = Promise.resolve();
  localId: string = createComposerAttachmentLocalId();
  uri: string = '';
  pickerUri: string = '';
  name: string = '';
  size: number = 0;
  mimeType: string = '';
  status: string = 'uploading';
  errorText: string = '';
  ref: RemoteSerializedAttachment | null = null;
  removed: boolean = false;
  uploadRevision: number = 0;
  uploadPercent: number = 0;
  onTransferredProgress?: () => void;
}

