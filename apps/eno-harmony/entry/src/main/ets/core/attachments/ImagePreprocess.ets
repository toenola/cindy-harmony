/**
 * 图片上传前压缩（ArkTS 移植 mobileImagePreprocess.ts 语义）。
 *
 * - gif 跳过（重编码毁动画）；
 * - png/webp 只在长边 > 2048 时缩尺寸，输出 PNG（保透明）；
 * - 其他输出 JPEG quality 80；文件 < 400KB 且不长边 → 原样；
 * - 处理失败或产物反而更大 → 回退原图字节。
 *
 * 压缩产物为内存 ArrayBuffer（上传 PUT 直接复用，无需落盘）。
 */

import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { COMPOSER_FILE_READ_FAILED } from './ComposerFileCandidate';
import { readExactFileBytes } from './ReadExactFileBytes';

export class PreprocessPlan {
  resize: boolean = false;
  format: string = 'jpeg'; // 'jpeg' | 'png'
  quality: number = 80;
}

/** 长边超过此值才缩尺寸（对齐 mobile：2048 > Anthropic 上限 ~1568）。 */
export const MAX_LONG_EDGE = 2048;
export const JPEG_QUALITY = 80;
/** 小于此值不值得重编码。 */
export const SKIP_BYTES = 400 * 1024;

/** 决定要不要 / 怎么压缩。返回 null = 原样上传。 */
export function planImagePreprocess(
  mimeType: string,
  size: number,
  width: number,
  height: number,
): PreprocessPlan | null {
  const mime = mimeType.trim().toLowerCase();
  if (mime === 'image/gif') {
    return null;
  }
  const longEdge = Math.max(width, height);
  const needsResize = longEdge > MAX_LONG_EDGE;
  const isBig = size > SKIP_BYTES;
  if (mime === 'image/png' || mime === 'image/webp') {
    // 可能带透明，只缩尺寸不重编码格式（输出 PNG 保 alpha）。
    if (!needsResize) return null;
    const plan = new PreprocessPlan();
    plan.resize = true;
    plan.format = 'png';
    plan.quality = 100;
    return plan;
  }
  if (!needsResize && !isBig) {
    return null;
  }
  const plan = new PreprocessPlan();
  plan.resize = needsResize;
  plan.format = 'jpeg';
  plan.quality = JPEG_QUALITY;
  return plan;
}

/** 读取本地文件字节。 */
export async function readFileBytes(uri: string, sizeError?: (size: number) => string): Promise<ArrayBuffer> {
  let error = '';
  try {
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = fileIo.statSync(file.fd);
      error = sizeError?.(stat.size) ?? '';
      if (error) throw new Error(error);
      return readExactFileBytes(stat.size, (buffer: ArrayBuffer, length: number): number =>
        fileIo.readSync(file.fd, buffer, { length }));
    } finally {
      fileIo.closeSync(file);
    }
  } catch (_) {
    throw new Error(error || COMPOSER_FILE_READ_FAILED);
  }
}

export class PreprocessResult {
  bytes: ArrayBuffer = new ArrayBuffer(0);
  /** 与重编码产物一致的文件名；PNG/JPEG 产物不能继续沿用 .webp 等旧扩展名。 */
  name: string = '';
  mimeType: string = '';
  size: number = 0;
}

export function renameForImagePreprocess(name: string, format: string): string {
  const extension = format === 'png' ? 'png' : 'jpg';
  const slash = Math.max(name.lastIndexOf('/'), name.lastIndexOf('\\'));
  const dot = name.lastIndexOf('.');
  const stem = dot > slash ? name.slice(0, dot) : name;
  return `${stem.length > 0 ? stem : 'image'}.${extension}`;
}

async function releaseImageResources(
  packer: image.ImagePacker | null,
  pixelMap: image.PixelMap | null,
  source: image.ImageSource | null,
): Promise<void> {
  if (packer !== null) {
    try {
      await packer.release();
    } catch (e) {
      // 清理失败不改变已经完成的压缩结果，继续释放其它资源。
    }
  }
  if (pixelMap !== null) {
    try {
      await pixelMap.release();
    } catch (e) {
      // 清理失败不改变已经完成的压缩结果，继续释放其它资源。
    }
  }
  if (source !== null) {
    try {
      await source.release();
    } catch (e) {
      // 清理失败不改变已经完成的压缩结果。
    }
  }
}

async function originalImageResult(
  uri: string,
  name: string,
  mimeType: string,
): Promise<PreprocessResult> {
  const bytes = await readFileBytes(uri);
  const out = new PreprocessResult();
  out.bytes = bytes;
  out.name = name;
  out.mimeType = mimeType;
  out.size = bytes.byteLength;
  return out;
}

/**
 * 压缩入口：plan 为 null 或执行失败或产物更大 → 返回原图字节。
 */
export async function preprocessImage(
  uri: string,
  name: string,
  mimeType: string,
  size: number,
  width: number,
  height: number,
): Promise<PreprocessResult> {
  const plan = planImagePreprocess(mimeType, size, width, height);
  if (plan === null) {
    return originalImageResult(uri, name, mimeType);
  }
  try {
    let source: image.ImageSource | null = null;
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      source = image.createImageSource(uri);
      const info = await source.getImageInfo();
      pixelMap = await source.createPixelMap();
      if (plan.resize) {
        // 等比缩放（长边压到 2048）——PackingOption 无缩尺寸字段，走 PixelMap.scale。
        const w = info.size.width;
        const h = info.size.height;
        const longEdge = Math.max(w, h);
        if (longEdge > MAX_LONG_EDGE) {
          const scale = MAX_LONG_EDGE / longEdge;
          await pixelMap.scale(scale, scale);
        }
      }
      packer = image.createImagePacker();
      const packingOptions: image.PackingOption = {
        format: plan.format === 'png' ? 'image/png' : 'image/jpeg',
        quality: plan.quality,
      };
      const buffer = await packer.packToData(pixelMap, packingOptions);
      // 产物没变小 → 白做，回退原图。
      if (buffer.byteLength >= size) {
        return originalImageResult(uri, name, mimeType);
      }
      const out = new PreprocessResult();
      out.bytes = buffer;
      out.name = renameForImagePreprocess(name, plan.format);
      out.mimeType = plan.format === 'png' ? 'image/png' : 'image/jpeg';
      out.size = buffer.byteLength;
      return out;
    } finally {
      await releaseImageResources(packer, pixelMap, source);
    }
  } catch (e) {
    // 压缩失败不能挡发图，回退原图。
    return originalImageResult(uri, name, mimeType);
  }
}
