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

export class UploadActivity {
  private timer: number = -1;
  private stalled: boolean = false;
  private notify: (stalled: boolean) => void;

  constructor(notify: (stalled: boolean) => void) {
    this.notify = notify;
  }

  progress(): void {
    this.finish();
    if (this.stalled) {
      this.stalled = false;
      this.notify(false);
    }
    this.timer = setTimeout((): void => {
      this.stalled = true;
      this.notify(true);
    }, 30000);
  }

  finish(): void {
    clearTimeout(this.timer);
  }
}

export class ComposerFile {
  hashPercent: number = -1;
  stalled: boolean = false;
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

