import { MAX_ATTACHMENT_BYTES } from './AttachmentModels';

export interface ComposerFileCandidate {
  uri: string;
  name: string;
  mimeType: string;
}

export interface ComposerMediaAsset extends ComposerFileCandidate {
  isVideo: boolean;
}

export interface ComposerMediaSelection {
  images: string[];
  files: ComposerFileCandidate[];
}

export function composerMediaSelection(assets: ComposerMediaAsset[]): ComposerMediaSelection {
  const selection: ComposerMediaSelection = { images: [], files: [] };
  for (const asset of assets) {
    if (asset.isVideo) selection.files.push(asset);
    else selection.images.push(asset.uri);
  }
  return selection;
}

export const COMPOSER_FILE_TOO_LARGE = 'ATTACHMENT_TOO_LARGE';

export function composerFileSizeError(size: number): string {
  if (size <= 0) return '不能添加空文件';
  if (size > MAX_ATTACHMENT_BYTES) return COMPOSER_FILE_TOO_LARGE;
  return '';
}

export function attachmentSizeLabel(bytes: number): string {
  if (bytes < 1024) return `${Math.round(bytes)} B`;
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

export function composerFileCandidate(uri: string): ComposerFileCandidate {
  const raw = uri.slice(uri.lastIndexOf('/') + 1);
  let name = raw;
  try { name = decodeURIComponent(raw); } catch (_) {}
  return { uri, name: name || 'attachment', mimeType: '' };
}
