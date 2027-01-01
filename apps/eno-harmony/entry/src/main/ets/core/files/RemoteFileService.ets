import { util } from '@kit.ArkTS';
/** 远端生成文件的本机临时落盘与系统分享。 */

import { common, wantConstant } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { systemShare } from '@kit.ShareKit';
import { zlib } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { decodeInlineFile, exceedsAgentNetFileLimit } from './InlineFile';
import { FileDownloadSlot } from './WorkdirDownloadState';
import { WORKDIR_DOWNLOAD_MAX_BYTES } from './WorkdirDownload';
import { DeliveredFile, distinctShareNames, FILE_SHARE_BATCH_LIMIT } from '../messages/DeliveredFiles';

function safeFileName(value: string): string {
  const normalized = value.replace(/\\/g, '/');
  const slash = normalized.lastIndexOf('/');
  const base = (slash >= 0 ? normalized.slice(slash + 1) : normalized).trim();
  const safe = base.replace(/[^A-Za-z0-9._()\-\u4e00-\u9fff]/g, '_');
  return safe.length > 0 ? safe.slice(0, 120) : 'Cindy-File';
}

/** Only a local absolute path is meaningful in a generated sandbox link. */
export function generatedFileTarget(raw: string): string {
  if (!/^sandbox:/i.test(raw)) return raw;
  const path = raw.slice(8);
  if (!/^\/(?!\/)/.test(path)) return '';
  try {
    const decoded = decodeURIComponent(path);
    return decoded.startsWith('//') || /[\x00-\x1f\\]/.test(decoded) ? '' : decoded;
  } catch (_) { return ''; }
}

export function shareFailureKind(message: string): string {
  if (/PERMISSION_DENIED|ACCESS_REVOKED|EACCES|EPERM|敏感目录|已阻止远程取件|不在允许/.test(message)) return 'denied';
  if (exceedsAgentNetFileLimit(message)) return 'limit';
  if (/MEDIA_SOURCE_MISSING|ENOENT|文件不存在/.test(message)) return 'missing';
  return 'failed';
}

async function shareBytes(url: string): Promise<ArrayBuffer> {
  if (/^https?:\/\//i.test(url)) return new HarmonyHttp().downloadBytes(url, undefined, WORKDIR_DOWNLOAD_MAX_BYTES);
  const inline = decodeInlineFile(url);
  if (inline === null) throw new Error('INVALID_MEDIA_RESPONSE');
  return inline;
}

const DELIVERY_CACHE_PREFIX = 'cindy-delivery-';
const DELIVERY_CACHE_AGE_MS = 86_400_000;

function removeDeliveryCache(path: string): void {
  try {
    fileIo.rmdirSync(path);
  } catch (_error) {
    hilog.warn(0x0000, 'CindyFile', 'Delivery cache cleanup failed');
  }
}

export async function shareDeliveredFiles(
  context: common.UIAbilityContext,
  files: DeliveredFile[],
  resolve: (file: DeliveredFile) => Promise<string>,
  current: () => boolean,
  onProgress: (index: number) => void,
): Promise<void> {
  const check = (): void => {
    if (!current()) throw new Error('OWNER_CHANGED');
  };
  check();
  const names = distinctShareNames(files);
  const now = Date.now();
  for (const name of fileIo.listFileSync(context.cacheDir)) {
    const match = /^cindy-delivery-(\d+)-[a-f0-9-]{36}$/i.exec(name);
    if (match && now - Number(match[1]) > DELIVERY_CACHE_AGE_MS) {
      removeDeliveryCache(context.cacheDir + '/' + name);
    }
  }
  const directory = `${context.cacheDir}/${DELIVERY_CACHE_PREFIX}${now}-${util.generateRandomUUID()}`;
  fileIo.mkdirSync(directory);
  let handedOff = false;
  try {
    const paths: string[] = [];
    const staging = directory + '/files';
    fileIo.mkdirSync(staging);
    for (let index = 0; index < files.length; index++) {
      check();
      onProgress(index);
      const release = await FileDownloadSlot.take();
      let bytes: ArrayBuffer;
      try {
        check();
        const url = await resolve(files[index]);
        check();
        bytes = await shareBytes(url);
      } finally { release(); }
      check();
      if (bytes.byteLength === 0) throw new Error('FILE_TRUNCATED');
      const path = staging + '/' + names[index];
      const output = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
      try {
        if (fileIo.writeSync(output.fd, bytes) !== bytes.byteLength) throw new Error('FILE_TRUNCATED');
      } finally {
        fileIo.closeSync(output);
      }
      paths.push(path);
    }
    const records: systemShare.SharedRecord[] = [];
    if (files.length > FILE_SHARE_BATCH_LIMIT) {
      const name = `Cindy-${now}.zip`;
      const zipPath = directory + '/' + name;
      await zlib.compressFiles(paths, zipPath, {});
      records.push({
        utd: uniformTypeDescriptor.UniformDataType.FILE,
        uri: fileUri.getUriFromPath(zipPath),
        title: name,
      });
    } else {
      for (let index = 0; index < paths.length; index++) {
        records.push({
          utd: uniformTypeDescriptor.UniformDataType.FILE,
          uri: fileUri.getUriFromPath(paths[index]),
          title: names[index],
        });
      }
    }
    check();
    const data = new systemShare.SharedData(records[0]);
    for (let index = 1; index < records.length; index++) data.addRecord(records[index]);
    const controller = new systemShare.ShareController(data);
    await controller.show(context, {
      previewMode: systemShare.SharePreviewMode.DETAIL,
      selectionMode: records.length > 1 ? systemShare.SelectionMode.BATCH : systemShare.SelectionMode.SINGLE,
    });
    handedOff = true;
  } finally {
    if (!handedOff) removeDeliveryCache(directory);
  }
}

export class RemoteFileService {
  private controller: systemShare.ShareController | undefined = undefined;
  private paths: string[] = [];

  /** 下载到应用缓存后交给系统阅读器；切走页面时保留文件，避免阅读器尚未读取就被清理。 */
  async openPdfUrl(context: common.UIAbilityContext, url: string, name: string): Promise<void> {
    const bytes = await shareBytes(url);
    if (bytes.byteLength === 0) throw new Error('PDF 文件为空');
    const base = safeFileName(name);
    const path = `${context.cacheDir}/cindy-pdf-${Date.now()}-${base.toLowerCase().endsWith('.pdf') ? base : base + '.pdf'}`;
    const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try { fileIo.writeSync(file.fd, bytes); } finally { fileIo.closeSync(file); }
    await context.startAbility({
      action: 'ohos.want.action.viewData',
      uri: fileUri.getUriFromPath(path),
      type: 'com.adobe.pdf',
      flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION,
    });
  }

  async shareUrl(context: common.UIAbilityContext, url: string, name: string,
    current: () => boolean = (): boolean => true): Promise<void> {
    if (!current()) throw new Error('OWNER_CHANGED');
    const bytes = await shareBytes(url);
    if (!current()) throw new Error('OWNER_CHANGED');
    const path = `${context.cacheDir}/cindy-file-${Date.now()}-${safeFileName(name)}`;
    const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
    try {
      fileIo.writeSync(file.fd, bytes);
    } catch (e) {
      try {
        fileIo.closeSync(file);
      } catch (_) {
      }
      try {
        fileIo.unlinkSync(path);
      } catch (_) {
      }
      throw (e instanceof Error ? e : new Error('write-share-file-failed'));
    }
    fileIo.closeSync(file);
    this.paths.push(path);

    const data = new systemShare.SharedData({
      utd: uniformTypeDescriptor.UniformDataType.FILE,
      uri: fileUri.getUriFromPath(path),
      title: safeFileName(name),
    });
    const controller = new systemShare.ShareController(data);
    this.controller = controller;
    const settle = (): void => this.release();
    controller.on('shareCompleted', settle);
    controller.on('dismiss', settle);
    try {
      await controller.show(context, {
        previewMode: systemShare.SharePreviewMode.DETAIL,
        selectionMode: systemShare.SelectionMode.SINGLE,
      });
    } catch (e) {
      this.release();
      throw (e instanceof Error ? e : new Error('share-panel-failed'));
    }
  }

  release(): void {
    if (this.controller !== undefined) {
      this.controller = undefined;
    }
    const paths = this.paths;
    this.paths = [];
    for (let i = 0; i < paths.length; i++) {
      try {
        fileIo.unlinkSync(paths[i]);
      } catch (_) {
      }
    }
  }
}
