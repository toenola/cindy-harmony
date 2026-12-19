import { AppServices } from '../AppServices';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackgroundUpload } from './BackgroundUpload';
import { scopedAttachments, rememberScopedUpload, deleteScopedUpload } from './ScopedAttachmentRoutes';
import { requiresScopedMediaCleanup } from '../shared-tasks/SharedTaskMediaKey';
import { RelayRoute } from '../device-link/RelayRoute';
/**
 * 附件上传（ArkTS 移植 mobileAttachmentUpload.ts 语义）。
 *
 * 链路：SHA-256 → presign（POST /api/device-link/media/presign-put）→
 * PUT OSS（presign URL 自带签名，无需 token）→ 生成 OSS 引用串 → RemoteImageRef。
 * 上传失败时 best-effort 删除中转对象（避免 OSS 孤儿）。
 */

import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import {
  AttachmentPresignResult, ImageAttachmentCandidate, RemoteImageRef,
  RemoteSerializedAttachment, MAX_ATTACHMENT_BYTES,
} from './AttachmentModels';
import { AttachmentOssRef, buildAttachmentOssRef, parseAttachmentOssRef } from './AttachmentOssRef';
import { preprocessImage, readFileBytes } from './ImagePreprocess';

export class AttachmentUploadError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'AttachmentUploadError';
  }
}

export function isRetryablePresignStatus(statusCode: number): boolean {
  return statusCode === 408 || statusCode === 429
    || (statusCode >= 500 && statusCode <= 599);
}

export function isUploadRevisionCurrent(
  currentRevision: number,
  capturedRevision: number,
  removed: boolean,
  present: boolean,
): boolean {
  return !removed && present && currentRevision === capturedRevision;
}

/** SHA-256（小写 hex）。 */
export async function sha256Hex(bytes: ArrayBuffer): Promise<string> {
  try {
    const md = cryptoFramework.createMd('SHA256');
    await md.update({ data: new Uint8Array(bytes) });
    const out = await md.digest();
    let hex = '';
    for (let i = 0; i < out.data.length; i++) {
      hex += out.data[i].toString(16).padStart(2, '0');
    }
    return hex;
  } catch (e) {
    if (e instanceof Error) throw e;
    throw new AttachmentUploadError('sha256 failed');
  }
}

/** presign：向 relay 申请 OSS 预签名上传。 */
export async function presignUpload(
  size: number,
  contentType: string,
  ext: string,
  token: string,
): Promise<AttachmentPresignResult> {
  const route = RelayRoute.instance;
  const generation = route.generation;
  const baseUrl = route.apiBase;
  const privateEndpoint = route.legacy !== undefined;
  const http = new HarmonyHttp();
  const headers: Record<string, string> = {};
  headers['Authorization'] = RelayRoute.instance.authorization(token);
  const body = JSON.stringify({
    size: size,
    contentType: contentType,
    ext: ext,
  });
  for (let attempt = 0; attempt < 2; attempt++) {
    let receivedResponse = false;
    try {
      route.assertGeneration(generation);
      const res = await http.requestJson(
        `${baseUrl}/api/device-link/media/presign-put`,
        'POST',
        headers,
        body, 15000, privateEndpoint,
      );
      route.assertGeneration(generation);
      receivedResponse = true;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        if (attempt === 0 && isRetryablePresignStatus(res.statusCode)) continue;
        throw new AttachmentUploadError(`presign failed: ${res.statusCode}`);
      }
      let obj: Record<string, Object>;
      try {
        obj = JSON.parse(res.body) as Record<string, Object>;
      } catch (e) {
        throw new AttachmentUploadError('presign: invalid response');
      }
      const putUrl = obj['putUrl'];
      const key = obj['key'];
      if (typeof putUrl !== 'string' || putUrl.length === 0 ||
        typeof key !== 'string' || key.length === 0) {
        throw new AttachmentUploadError('presign: missing putUrl/key');
      }
      const out = new AttachmentPresignResult();
      out.putUrl = putUrl;
      out.key = key;
      const expiresAt = obj['expiresAt'];
      out.expiresAt = typeof expiresAt === 'string' ? expiresAt : '';
      return out;
    } catch (e) {
      // 只有 transport rejection 自动重试；已收到的无效 2xx 不可重放。
      route.assertGeneration(generation);
      if (!receivedResponse && attempt === 0) continue;
      if (e instanceof Error) throw e;
      throw new AttachmentUploadError('presign failed');
    }
  }
  throw new AttachmentUploadError('presign failed');
}

/** The exact signed PUT may retry once only while its original route is still current. */
export async function putAttachmentWithRetry(send: () => Promise<number>, assertCurrent: () => void): Promise<void> {
  for (let attempt = 0; attempt < 2; attempt++) {
    assertCurrent();
    let status: number;
    try {
      status = await send();
    } catch (e) {
      if (attempt === 0) continue;
      throw e instanceof Error ? e : new AttachmentUploadError('upload failed');
    }
    assertCurrent();
    if (status < 200 || status >= 300) throw new AttachmentUploadError('upload failed: ' + status);
    return;
  }
}

/** PUT 字节到 presign URL，不让切换前的旧地址在新会话下补发。 */
async function putUpload(presigned: AttachmentPresignResult, bytes: ArrayBuffer, mimeType: string,
  generation: number, transferId: string, digest: string): Promise<void> {
  const putUrl = presigned.putUrl;
  const http = new HarmonyHttp();
  const headers: Record<string, string> = {};
  headers['Content-Type'] = mimeType.length > 0 ? mimeType : 'application/octet-stream';
  headers['x-oss-object-acl'] = 'private';
  if (BackgroundUpload.verifiedRawPut && transferId && BackgroundUpload.context && !RelayRoute.instance.legacy) {
    const status = await BackgroundUpload.put(transferId, putUrl, headers, bytes, presigned.key, digest,
      (): void => RelayRoute.instance.assertGeneration(generation));
    if (status < 200 || status >= 300) throw new AttachmentUploadError('upload failed: ' + status);
    return;
  }
  return putAttachmentWithRetry((): Promise<number> => http.uploadBytes(putUrl, 'PUT', headers, bytes),
    (): void => RelayRoute.instance.assertGeneration(generation));
}

/** 获取 OSS 下载 URL（历史图片加载用；cindy-oss-attach 引用 → presign-get → OSS GET URL）。 */
export async function presignGet(key: string, token: string): Promise<string> {
  if (key.startsWith('agent-net-v3/')) {
    const socket = RelayRoute.instance.socket;
    if (!socket) throw new AttachmentUploadError('AGENT_NET_NOT_CONNECTED');
    return socket.download(key);
  }
  const route = RelayRoute.instance;
  const generation = route.generation;
  const baseUrl = route.apiBase;
  const privateEndpoint = route.legacy !== undefined;
  const http = new HarmonyHttp();
  const headers: Record<string, string> = {};
  headers['Authorization'] = RelayRoute.instance.authorization(token);
  const body = JSON.stringify({ key: key });
  const res = await http.requestJson(
    `${baseUrl}/api/device-link/media/presign-get`,
    'POST',
    headers,
    body, 15000, privateEndpoint,
  );
  route.assertGeneration(generation);
  if (res.statusCode >= 300) {
    throw new AttachmentUploadError(`presign-get failed: ${res.statusCode}`);
  }
  let obj: Record<string, Object>;
  try {
    obj = JSON.parse(res.body) as Record<string, Object>;
  } catch (e) {
    throw new AttachmentUploadError('presign-get: invalid response');
  }
  const getUrl = obj['getUrl'];
  if (typeof getUrl !== 'string' || getUrl.length === 0) {
    throw new AttachmentUploadError('presign-get: missing getUrl');
  }
  return getUrl;
}

/** 删除中转对象（上传失败/移除附件时回收，best-effort）。 */
export async function deleteUpload(
  ossKey: string,
  token: string,
): Promise<void> {
  if (requiresScopedMediaCleanup(ossKey)) return deleteScopedUpload(ossKey);
  if (ossKey.startsWith('agent-net-v3/')) {
    const socket = RelayRoute.instance.socket;
    if (!socket) throw new AttachmentUploadError('AGENT_NET_NOT_CONNECTED');
    return socket.deleteMedia(ossKey);
  }
  const route = RelayRoute.instance;
  const generation = route.generation;
  const baseUrl = route.apiBase;
  const privateEndpoint = route.legacy !== undefined;
  const http = new HarmonyHttp();
  const headers: Record<string, string> = {};
  headers['Authorization'] = RelayRoute.instance.authorization(token);
  const body = JSON.stringify({ key: ossKey });
  const res = await http.requestJson(
    `${baseUrl}/api/device-link/media`,
    'DELETE',
    headers,
    body, 15000, privateEndpoint,
  );
  route.assertGeneration(generation);
  if (res.statusCode >= 300) {
    throw new AttachmentUploadError(`delete failed: ${res.statusCode}`);
  }
}

/** 从文件名提取扩展名（不带点，小写；无则 'bin'）。 */
export function uploadExtForName(name: string): string {
  const dotIdx = name.lastIndexOf('.');
  if (dotIdx >= 0 && dotIdx < name.length - 1) {
    const ext = name.slice(dotIdx + 1).toLowerCase();
    if (ext.length > 0 && ext.length <= 10) return ext;
  }
  return 'bin';
}

async function waitForUploadConnection(): Promise<void> {
  const app = AppServices.instance;
  const route = RelayRoute.instance;
  let timer = -1;
  const subscriptions: Array<() => void> = [];
  hilog.info(0, 'CindyUpload', 'attachment wait foreground=%{public}s', String(app.appInForeground));
  await new Promise<void>((resolve) => {
    const wake = (): void => {
      if (app.client.canStartUpload() || app.client.getStatus() === 'stopped' || route.rejection) resolve();
    };
    const syncDeadline = (): void => {
      clearTimeout(timer);
      timer = app.appInForeground ? setTimeout((): void => resolve(), 5000) : -1;
      wake();
    };
    subscriptions.push(app.onStatus(wake));
    subscriptions.push(app.onModulePush((_device: string, channel: string): void => {
      if (channel === 'app-foreground') syncDeadline();
    }));
    subscriptions.push(route.onRejectionChanged(wake));
    syncDeadline();
  });
  clearTimeout(timer);
  subscriptions.forEach((off: () => void): void => off());
}

async function encryptedAttachment(device: string, bytes: ArrayBuffer, name: string, mime: string,
  sha: string, generation: number, current: () => boolean, progress: (percent: number) => void, allowDirect: boolean): Promise<string> {
  const route = RelayRoute.instance;
  const check = (): void => {
    route.assertGeneration(generation);
    if (!current() || !device || !route.agentNet || route.rejection) {
      throw new AttachmentUploadError('ACCESS_REVOKED');
    }
  };
  const client = AppServices.instance.client;
  let revision = client.backgroundPauseRevision;
  const send = async (): Promise<string> => {
    check();
    if (!client.canStartUpload()) {
      await waitForUploadConnection();
      check();
      if (!client.canStartUpload()) throw new AttachmentUploadError('AGENT_NET_NOT_CONNECTED');
    }
    revision = client.backgroundPauseRevision;
    const socket = route.socket;
    if (!socket) throw new AttachmentUploadError('AGENT_NET_MEDIA_PEER_REQUIRED');
    let last = 0;
    const report = (loaded: number, total: number): void => {
      check();
      const percent = Math.min(99, Math.floor(loaded * 100 / total));
      if (percent > last) { last = percent; progress(last); }
    };
    const direct = allowDirect ? await socket.direct(device, bytes, name, mime, sha, check, report) : null;
    check();
    if (direct) return direct;
    if (revision !== client.backgroundPauseRevision) throw new AttachmentUploadError('AGENT_NET_CONNECTION_CLOSED');
    const fallback = route.socket;
    if (!fallback) throw new AttachmentUploadError('AGENT_NET_MEDIA_PEER_REQUIRED');
    if (last > 0) { last = 0; progress(0); }
    const key = await fallback.upload(device, bytes, mime, sha, check, report);
    check();
    const oss = new AttachmentOssRef();
    oss.ossKey = key; oss.mimeType = mime; oss.originalName = name; oss.size = bytes.byteLength; oss.sha256 = sha;
    return buildAttachmentOssRef(oss);
  };
  try {
    return await send();
  } catch (error) {
    check();
    const code = (error as Error).message;
    if (revision === client.backgroundPauseRevision || (code !== 'AGENT_NET_CONNECTION_CLOSED'
      && code !== 'AGENT_NET_CLOSED' && code !== 'AGENT_NET_ROUTE_CHANGED')) throw error as Error;
    hilog.info(0, 'CindyUpload', 'attachment resume after background');
    progress(0);
    return send();
  }
}

export async function uploadImage(
  candidate: ImageAttachmentCandidate,
  token: string,
  deviceId: string = '',
  transferId: string = '',
  current: () => boolean = (): boolean => true,
  progress: (percent: number) => void = (): void => {},
  allowDirect: boolean = false,
): Promise<RemoteImageRef> {
  const scoped = scopedAttachments(deviceId);
  if (scoped !== null) {
    const value = await scoped.upload(candidate.uri, candidate.name, candidate.mimeType);
    if (!scoped.current()) throw new AttachmentUploadError('ACCESS_REVOKED');
    const parsed = parseAttachmentOssRef(value);
    if (!parsed) throw new AttachmentUploadError('SHARED_TASK_MEDIA_INVALID');
    rememberScopedUpload(deviceId, parsed.ossKey);
    const ref = new RemoteImageRef(); ref.url = value; ref.originalName = parsed.originalName;
    ref.mimeType = parsed.mimeType; ref.size = parsed.size; ref.sha256 = parsed.sha256; return ref;
  }
  const generation = RelayRoute.instance.generation;
  if (candidate.size > MAX_ATTACHMENT_BYTES) {
    throw new AttachmentUploadError('图片超过大小限制');
  }
  const processed = await preprocessImage(
    candidate.uri,
    candidate.name,
    candidate.mimeType,
    candidate.size,
    candidate.width,
    candidate.height,
  );
  const sha = await sha256Hex(processed.bytes);
  RelayRoute.instance.assertGeneration(generation);
  if (RelayRoute.instance.agentNet) {
    if (processed.size !== processed.bytes.byteLength) throw new AttachmentUploadError('INVALID_MEDIA_SIZE');
    const ref = new RemoteImageRef();
    ref.url = await encryptedAttachment(deviceId, processed.bytes, processed.name, processed.mimeType, sha, generation, current, progress, allowDirect);
    ref.originalName = processed.name;
    ref.mimeType = processed.mimeType; ref.size = processed.size; ref.sha256 = sha;
    return ref;
  }
  const recovered = RelayRoute.instance.legacy ? '' : await BackgroundUpload.recover(transferId, sha,
    (): void => RelayRoute.instance.assertGeneration(generation));
  RelayRoute.instance.assertGeneration(generation);
  const presigned = recovered ? new AttachmentPresignResult() : await presignUpload(
    processed.size,
    processed.mimeType,
    uploadExtForName(processed.name),
    token,
  );
  try {
    RelayRoute.instance.assertGeneration(generation);
    if (recovered) presigned.key = recovered;
    else await putUpload(presigned, processed.bytes, processed.mimeType, generation, transferId, sha);
  } catch (e) {
    // 上传失败：回收中转对象（best-effort）。
    try {
      RelayRoute.instance.assertGeneration(generation);
      await deleteUpload(presigned.key, token);
    } catch (e2) {
      // 忽略回收失败
    }
    if (e instanceof Error) {
      throw e;
    }
    throw new AttachmentUploadError('upload failed');
  }
  RelayRoute.instance.assertGeneration(generation);
  const ref = new AttachmentOssRef();
  ref.ossKey = presigned.key;
  ref.mimeType = processed.mimeType;
  ref.originalName = processed.name;
  ref.size = processed.size;
  ref.sha256 = sha;
  const refStr = buildAttachmentOssRef(ref);

  const imageRef = new RemoteImageRef();
  imageRef.url = refStr;
  imageRef.originalName = processed.name;
  imageRef.mimeType = processed.mimeType;
  imageRef.size = processed.size;
  imageRef.sha256 = sha;
  return imageRef;
}

const OFFICE_EXTENSIONS: string[] = ['doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx'];
const TEXT_EXTENSIONS: string[] = [
  'txt', 'text', 'md', 'markdown', 'mdx', 'rst', 'log', 'csv', 'tsv', 'json', 'json5',
  'jsonc', 'jsonl', 'yaml', 'yml', 'xml', 'toml', 'ini', 'conf', 'cfg', 'properties',
  'js', 'ts', 'tsx', 'jsx', 'mjs', 'cjs', 'py', 'go', 'rs', 'java', 'c', 'cpp', 'cc',
  'h', 'hpp', 'cs', 'rb', 'php', 'swift', 'kt', 'kts', 'sh', 'bash', 'zsh', 'fish',
  'html', 'htm', 'css', 'scss', 'less', 'vue', 'svelte', 'sql', 'graphql', 'proto',
  'diff', 'patch', 'tex', 'bib', 'srt', 'vtt', 'env', 'lock',
];

export function attachmentCategoryForName(name: string): string {
  const ext = uploadExtForName(name);
  if (ext === 'pdf') return 'pdf';
  if (OFFICE_EXTENSIONS.indexOf(ext) >= 0) return 'office';
  if (TEXT_EXTENSIONS.indexOf(ext) >= 0) return 'text';
  const lower = name.toLowerCase();
  if (lower === 'dockerfile' || lower === 'makefile' || lower === 'gemfile'
    || lower === 'rakefile' || lower === 'jenkinsfile' || lower.startsWith('.')) return 'text';
  return '';
}

export function attachmentMimeType(name: string, category: string): string {
  const ext = uploadExtForName(name);
  if (category === 'pdf') return 'application/pdf';
  if (category === 'text') return 'text/plain';
  if (ext === 'docx') return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  if (ext === 'xlsx') return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  if (ext === 'pptx') return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
  if (ext === 'doc') return 'application/msword';
  if (ext === 'xls') return 'application/vnd.ms-excel';
  if (ext === 'ppt') return 'application/vnd.ms-powerpoint';
  return 'application/octet-stream';
}

/** 普通文档上传：不做图片重编码，保留原文件 SHA 与体积。 */
export async function uploadDocument(
  uri: string,
  name: string,
  token: string,
  deviceId: string = '',
  transferId: string = '',
  current: () => boolean = (): boolean => true,
  progress: (percent: number) => void = (): void => {},
  allowDirect: boolean = false,
): Promise<RemoteSerializedAttachment> {
  const scoped = scopedAttachments(deviceId);
  if (scoped !== null) {
    const value = await scoped.upload(uri, name, attachmentMimeType(name, attachmentCategoryForName(name)));
    if (!scoped.current()) throw new AttachmentUploadError('ACCESS_REVOKED');
    const parsed = parseAttachmentOssRef(value);
    if (!parsed) throw new AttachmentUploadError('SHARED_TASK_MEDIA_INVALID');
    const ref = new RemoteSerializedAttachment(); ref.id = 'shared-upload:' + parsed.ossKey;
    rememberScopedUpload(deviceId, parsed.ossKey);
    ref.path = value; ref.name = name; ref.originalName = name; ref.mimeType = parsed.mimeType;
    ref.ext = uploadExtForName(name); ref.category = attachmentCategoryForName(name);
    ref.size = parsed.size; ref.sha256 = parsed.sha256; return ref;
  }
  const generation = RelayRoute.instance.generation;
  const category = attachmentCategoryForName(name);
  if (category.length === 0) throw new AttachmentUploadError('不支持这种文件类型');
  const bytes = await readFileBytes(uri);
  if (bytes.byteLength <= 0) throw new AttachmentUploadError('不能添加空文件');
  if (bytes.byteLength > MAX_ATTACHMENT_BYTES) throw new AttachmentUploadError('文件超过 30MB');
  const mimeType = attachmentMimeType(name, category);
  const sha = await sha256Hex(bytes);
  RelayRoute.instance.assertGeneration(generation);
  if (RelayRoute.instance.agentNet) {
    const attachment = new RemoteSerializedAttachment();
    attachment.path = await encryptedAttachment(deviceId, bytes, name, mimeType, sha, generation, current, progress, allowDirect);
    let id = parseAttachmentOssRef(attachment.path)?.ossKey ?? transferId;
    if (!id) {
      const prefix = 'cindy-peer-attach://';
      if (!attachment.path.startsWith(prefix)) throw new AttachmentUploadError('INVALID_ATTACHMENT');
      const peer = JSON.parse(decodeURIComponent(attachment.path.slice(prefix.length))) as Record<string, Object>;
      id = peer['ticket'] as string;
    }
    attachment.id = 'harmony-upload:' + id;
    attachment.name = name; attachment.originalName = name; attachment.ext = uploadExtForName(name);
    attachment.size = bytes.byteLength; attachment.sha256 = sha; attachment.category = category; attachment.mimeType = mimeType;
    return attachment;
  }
  const recovered = RelayRoute.instance.legacy ? '' : await BackgroundUpload.recover(transferId, sha,
    (): void => RelayRoute.instance.assertGeneration(generation));
  RelayRoute.instance.assertGeneration(generation);
  const presigned = recovered ? new AttachmentPresignResult() : await presignUpload(bytes.byteLength, mimeType, uploadExtForName(name), token);
  try {
    RelayRoute.instance.assertGeneration(generation);
    if (recovered) presigned.key = recovered;
    else await putUpload(presigned, bytes, mimeType, generation, transferId, sha);
  } catch (e) {
    try { RelayRoute.instance.assertGeneration(generation); await deleteUpload(presigned.key, token); } catch (e2) {}
    if (e instanceof Error) throw e;
    throw new AttachmentUploadError('upload failed');
  }
  RelayRoute.instance.assertGeneration(generation);
  const oss = new AttachmentOssRef();
  oss.ossKey = presigned.key;
  oss.mimeType = mimeType;
  oss.originalName = name;
  oss.size = bytes.byteLength;
  oss.sha256 = sha;
  const attachment = new RemoteSerializedAttachment();
  attachment.id = `harmony-upload:${presigned.key}`;
  attachment.name = name;
  attachment.originalName = name;
  attachment.path = buildAttachmentOssRef(oss);
  attachment.ext = uploadExtForName(name);
  attachment.size = bytes.byteLength;
  attachment.sha256 = sha;
  attachment.category = category;
  attachment.mimeType = mimeType;
  return attachment;
}
