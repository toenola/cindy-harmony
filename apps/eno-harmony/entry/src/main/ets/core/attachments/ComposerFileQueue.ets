import { RelayRoute } from '../device-link/RelayRoute';
import { BackgroundUpload } from './BackgroundUpload';
/** 普通文件附件：DocumentViewPicker → 校验 → OSS 上传 → 可重试/回收。 */
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { promptAction } from '@kit.ArkUI';
import { AppServices } from '../AppServices';
import {
  RemoteSerializedAttachment,
} from './AttachmentModels';
import { deleteUpload, uploadDocument, isUploadRevisionCurrent } from './AttachmentUpload';
import { ComposerFile, UploadActivity } from './ComposerAttachmentItems';
import { DRAFT_FILE_LIMIT } from '../messages/ComposerDraftSync';
import { parseAttachmentOssRef } from './AttachmentOssRef';
import { attachmentCategoryForName } from './AttachmentFileTypes';
import { COMPOSER_FILE_READ_FAILED, ComposerFileCandidate, composerFileCandidate, composerFileSizeError } from './ComposerFileCandidate';
export { ComposerFile } from './ComposerAttachmentItems';

export const MAX_COMPOSER_ATTACHMENTS = 20;

export class ComposerFileQueue {
  files: ComposerFile[] = [];
  picking: boolean = false;
  onChanged: (files: ComposerFile[]) => void = () => {};
  onPickingChanged: (picking: boolean) => void = () => {};
  allowDirect: boolean = false;
  targetDevice: () => string = () => '';
  isBusy: () => boolean = () => false;
  deferLargeUploads: () => boolean = (): boolean => false;
  /** 图片与文件共用每条消息 20 个的上限。 */
  occupiedByOtherAttachments: () => number = () => 0;

  /** 页面退场时使系统文件选择器的迟到回包失效；不能依赖系统 picker 可取消。 */
  private pickerGeneration: number = 0;

  private emit(): void { this.onChanged(this.files.slice()); }

  remainingSlots(): number {
    return Math.max(0, MAX_COMPOSER_ATTACHMENTS
      - this.occupiedByOtherAttachments() - this.files.length);
  }

  readyFiles(): RemoteSerializedAttachment[] {
    const out: RemoteSerializedAttachment[] = [];
    for (let i = 0; i < this.files.length; i++) {
      const ref = this.files[i].ref;
      if (this.files[i].status === 'ready' && ref !== null) out.push(ref);
    }
    return out;
  }

  /** 暂存/恢复托盘，不释放原托盘引用及其本地文件。 */
  swapTray(next: ComposerFile[]): ComposerFile[] {
    const previous = this.files;
    this.files = next;
    this.emit();
    return previous;
  }

  /** 创建失败时把已上传文件引用放回托盘；图片数量会通过共享容量回调计入上限。 */
  restoreReady(refs: RemoteSerializedAttachment[], preserveAll: boolean = false): number {
    if (refs.length === 0) return 0;
    const next = this.files.slice();
    let remaining = this.remainingSlots();
    let restored = 0;
    for (let i = 0; i < refs.length; i++) {
      const ref = refs[i];
      const duplicate = next.some((item: ComposerFile) => item.ref !== null && (
        (ref.id.length > 0 && item.ref?.id === ref.id)
        || (ref.sha256.length > 0 && item.ref?.sha256 === ref.sha256)
        || (ref.path.length > 0 && item.ref?.path === ref.path)
      ));
      if (!preserveAll && duplicate) {
        restored += 1;
        continue;
      }
      if (!preserveAll && remaining <= 0) continue;
      const file = new ComposerFile();
      file.uri = ref.path;
      file.name = ref.name.length > 0 ? ref.name : `attachment-${next.length + 1}`;
      file.size = ref.size;
      file.mimeType = ref.mimeType;
      file.status = ref.path.startsWith('file://') ? 'failed' : 'ready';
      if (file.status === 'ready') file.ref = ref;
      next.push(file);
      remaining -= 1;
      restored += 1;
    }
    this.files = next;
    this.emit();
    return restored;
  }

  canPrepareToSend(): boolean {
    return this.files.every((file: ComposerFile): boolean =>
      file.status === 'local' || (file.status === 'ready' && file.ref !== null));
  }

  async uploadDeferredFiles(): Promise<boolean> {
    const rows = this.files.filter((file: ComposerFile): boolean => file.status === 'local');
    for (const file of rows) this.startUpload(file);
    await Promise.allSettled(rows.map((file: ComposerFile): Promise<void> => file.uploadTask));
    return rows.every((file: ComposerFile): boolean => file.status === 'ready');
  }

  hasDeferredFiles(): boolean {
    return this.files.some((file: ComposerFile): boolean => file.status === 'local');
  }

  allSettled(): boolean {
    for (let i = 0; i < this.files.length; i++) {
      if (this.files[i].status !== 'ready' || this.files[i].ref === null) return false;
    }
    return true;
  }

  hasUploading(): boolean {
    return this.files.some((item: ComposerFile) => item.status === 'uploading');
  }

  hasFailed(): boolean {
    return this.files.some((item: ComposerFile) => item.status === 'failed');
  }

  pick(context: common.UIAbilityContext, onImages: (images: string[]) => void): void {
    if (this.picking || this.isBusy()) return;
    const remaining = this.remainingSlots();
    if (remaining <= 0) {
      promptAction.showToast({ message: `每条消息最多添加 ${MAX_COMPOSER_ATTACHMENTS} 个附件` });
      return;
    }
    const generation = ++this.pickerGeneration;
    this.picking = true;
    this.onPickingChanged(true);
    setTimeout(() => {
      if (generation !== this.pickerGeneration || this.isBusy()) {
        if (generation === this.pickerGeneration) {
          this.picking = false;
          this.onPickingChanged(false);
        }
        return;
      }
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = remaining;
      options.selectMode = picker.DocumentSelectMode.FILE;
      documentPicker.select(options).then((uris: string[]) => {
        if (generation !== this.pickerGeneration) return;
        this.picking = false;
        this.onPickingChanged(false);
        if (!this.isBusy()) {
          const candidates = uris.map((uri: string): ComposerFileCandidate => composerFileCandidate(uri));
          const images = candidates.filter((file: ComposerFileCandidate): boolean => attachmentCategoryForName(file.name) === 'image');
          onImages(images.map((file: ComposerFileCandidate): string => file.uri));
          this.enqueueFiles(candidates.filter((file: ComposerFileCandidate): boolean => attachmentCategoryForName(file.name) !== 'image'));
        }
      }).catch(() => {
        if (generation !== this.pickerGeneration) return;
        this.picking = false;
        this.onPickingChanged(false);
      });
    }, 160);
  }

  cancelPicking(): void {
    this.pickerGeneration += 1;
    if (!this.picking) return;
    this.picking = false;
    this.onPickingChanged(false);
  }

  enqueueFiles(candidates: ComposerFileCandidate[]): void {
    if (this.isBusy()) return;
    const max = this.remainingSlots();
    let accepted = 0;
    for (let i = 0; i < candidates.length && accepted < max; i++) {
      const candidate = candidates[i];
      if (this.files.some((item: ComposerFile) => item.uri === candidate.uri)) continue;
      this.upload(candidate);
      accepted += 1;
    }
    if (candidates.length > accepted && accepted >= max) {
      promptAction.showToast({ message: `每条消息最多添加 ${MAX_COMPOSER_ATTACHMENTS} 个附件` });
    }
  }

  private upload(candidate: ComposerFileCandidate): void {
    const file = new ComposerFile();
    file.uri = candidate.uri;
    file.pickerUri = candidate.uri;
    file.name = candidate.name;
    file.mimeType = candidate.mimeType;
    this.files = this.files.concat([file]);
    try {
      const opened = fileIo.openSync(file.uri, fileIo.OpenMode.READ_ONLY);
      try { file.size = fileIo.statSync(opened.fd).size; } finally { fileIo.closeSync(opened.fd); }
      const error = composerFileSizeError(file.size);
      if (error) {
        file.status = 'failed';
        file.errorText = error;
        this.emit();
        return;
      }
      if (this.deferLargeUploads() && file.size > DRAFT_FILE_LIMIT) {
        file.status = 'local';
        this.emit();
        return;
      }
    } catch (_) {
      file.status = 'failed';
      file.errorText = COMPOSER_FILE_READ_FAILED;
      this.emit();
      return;
    }
    this.startUpload(file);
  }

  private isCurrentUpload(file: ComposerFile, revision: number): boolean {
    return isUploadRevisionCurrent(
      file.uploadRevision, revision, file.removed, file.creationOwned || this.files.indexOf(file) >= 0);
  }

  private startUpload(file: ComposerFile): void {
    file.removed = false;
    file.status = 'uploading';
    file.errorText = '';
    file.ref = null;
    file.uploadRevision += 1;
    const revision = file.uploadRevision;
    this.emit();
    const device = this.targetDevice();
    file.stalled = false;
    file.hashPercent = -1;
    file.uploadPercent = 0;
    const epoch = AppServices.instance.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    const current = (): boolean => epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation
      && this.isCurrentUpload(file, revision) && (file.creationOwned || device === this.targetDevice());
    const notify = (): void => { file.onTransferredProgress?.(); this.emit(); };
    const activity = new UploadActivity((stalled: boolean): void => {
      if (current()) { file.stalled = stalled; notify(); }
    });
    const verified = (percent: number): void => {
      if (!current()) return;
      activity.progress();
      if (file.hashPercent === percent) return;
      file.hashPercent = percent;
      notify();
    };
    const progress = (percent: number): void => {
      if (current() && file.uploadPercent !== percent) { activity.progress(); file.uploadPercent = percent; notify(); }
    };
    const previous = RelayRoute.instance.agentNet && file.size > DRAFT_FILE_LIMIT
      ? this.files.filter((other: ComposerFile): boolean => other !== file && other.status === 'uploading'
        && other.size > DRAFT_FILE_LIMIT).map((other: ComposerFile): Promise<void> => other.uploadTask) : [];
    file.uploadTask = Promise.allSettled(previous).then((): Promise<string | null> => {
      if (!current()) throw new Error('stale file upload');
      activity.progress();
      return AppServices.instance.auth.getAccessToken();
    }).then((token: string | null) => {
      if (!current()) throw new Error('stale file upload');
      if (token === null || token.length === 0) throw new Error('未登录');
      return uploadDocument(file.uri, file.name, token, device, file.localId, current, progress, this.allowDirect, file.mimeType, verified);
    }).then((attachment: RemoteSerializedAttachment) => {
      if (!current()) {
        if (epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation) this.recycleAttachment(attachment);
        throw new Error('ACCESS_REVOKED');
      }
      file.uploadedHere = true;
      file.ref = attachment;
      file.size = attachment.size;
      file.status = 'ready';
      this.emit();
    }).catch((e: Error) => {
      if (epoch !== AppServices.instance.auth.sessionEpoch || !this.isCurrentUpload(file, revision)) return;
      file.status = 'failed';
      file.errorText = e.message;
      this.emit();
    }).finally((): void => activity.finish());
  }

  remove(localId: string): void {
    if (this.isBusy()) return;
    const index = this.files.findIndex((item: ComposerFile) => item.localId === localId);
    if (index < 0) return;
    const file = this.files[index];
    file.uploadRevision += 1;
    BackgroundUpload.cancel(file.localId); file.removed = true;
    this.files = this.files.filter((item: ComposerFile) => item.localId !== localId);
    this.emit();
    this.recycle(file);
  }

  retry(localId: string): void {
    if (this.isBusy()) return;
    const file = this.files.find((item: ComposerFile) => item.localId === localId);
    if (file === undefined || file.removed || file.status !== 'failed') return;
    this.startUpload(file);
  }

  /**
   * 从发送成功的文件 ID 集合中移除已发送项。
   *
   * 附件会经过 @Prop 镜像和异步上传，不能用对象引用判断“这一批”是否仍在
   * 队列中；父页面传回稳定 localId 后再由队列定位真实对象。
   */
  removeSent(sentLocalIds: string[]): void {
    const sent = new Set<string>();
    for (let i = 0; i < sentLocalIds.length; i++) {
      if (sentLocalIds[i].length > 0) sent.add(sentLocalIds[i]);
    }
    const remaining: ComposerFile[] = [];
    for (let i = 0; i < this.files.length; i++) {
      if (!sent.has(this.files[i].localId)) {
        remaining.push(this.files[i]);
      } else {
        BackgroundUpload.cancel(this.files[i].localId); this.files[i].removed = true;
        this.files[i].uploadRevision += 1;
      }
    }
    this.files = remaining;
    this.emit();
  }

  private recycle(file: ComposerFile): void {
    if (file.ref !== null) this.recycleAttachment(file.ref);
  }

  private recycleAttachment(ref: RemoteSerializedAttachment): void {
    const parsed = parseAttachmentOssRef(ref.path);
    if (parsed === null || parsed.ossKey.length === 0) return;
    const epoch = AppServices.instance.auth.sessionEpoch, route = RelayRoute.instance.generation;
    void AppServices.instance.auth.getAccessToken().then((token: string | null) => {
      if (epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation && token) return deleteUpload(parsed.ossKey, token);
      return Promise.resolve();
    }).catch(() => {});
  }
}
