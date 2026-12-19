export const USER_IMAGE_TILE_HEIGHT_ONE = 176;
export const USER_IMAGE_TILE_HEIGHT_TWO = 132;
export const USER_IMAGE_TILE_HEIGHT_MANY = 104;
export const USER_IMAGE_TILE_MIN_RATIO = 0.7;
export const USER_IMAGE_TILE_MAX_RATIO = 2.4;
export const USER_IMAGE_TILE_DEFAULT_RATIO = 4 / 3;
export const USER_IMAGE_TILE_GAP = 6;
const USER_IMAGE_MAX_UPSCALE = 1.5;

export class UserImageNaturalSize {
  width: number = 0;
  height: number = 0;
}

export class UserImageTileGeometry {
  width: number = 0;
  height: number = 0;
  fit: string = 'cover';
  anchor: string = 'center';
  imageWidth: number = 0;
  imageHeight: number = 0;
  contentWidth: number = 0;
  contentHeight: number = 0;
}

export function userImageTileHeight(count: number): number {
  if (count <= 1) return USER_IMAGE_TILE_HEIGHT_ONE;
  if (count === 2) return USER_IMAGE_TILE_HEIGHT_TWO;
  return USER_IMAGE_TILE_HEIGHT_MANY;
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

function validSize(size: UserImageNaturalSize | undefined): boolean {
  return size !== undefined && Number.isFinite(size.width) && Number.isFinite(size.height)
    && size.width > 0 && size.height > 0;
}

function tile(width: number, height: number, fit: string, anchor: string, imageWidth: number,
  imageHeight: number): UserImageTileGeometry {
  const geometry = new UserImageTileGeometry();
  geometry.width = width;
  geometry.height = height;
  geometry.fit = fit;
  geometry.anchor = anchor;
  geometry.imageWidth = imageWidth;
  geometry.imageHeight = imageHeight;
  geometry.contentWidth = imageWidth;
  geometry.contentHeight = imageHeight;
  return geometry;
}

export function resolveUserImageTileGeometry(size: UserImageNaturalSize | undefined,
  tileHeight: number): UserImageTileGeometry {
  const height = tileHeight > 0 && Number.isFinite(tileHeight) ? tileHeight : USER_IMAGE_TILE_HEIGHT_MANY;
  if (size === undefined || !validSize(size)) {
    const width = Math.round(height * USER_IMAGE_TILE_DEFAULT_RATIO);
    return tile(width, height, 'cover', 'center', width, height);
  }
  const aspect = size.width / size.height;
  const ratio = clamp(aspect, USER_IMAGE_TILE_MIN_RATIO, USER_IMAGE_TILE_MAX_RATIO);
  const coverWidth = ratio * height;
  const upscale = Math.max(coverWidth / size.width, height / size.height);
  const small = Math.max(size.width, size.height) <= Math.max(coverWidth, height) * USER_IMAGE_MAX_UPSCALE;
  if (small && upscale > USER_IMAGE_MAX_UPSCALE) {
    const width = Math.round(clamp(aspect, 1, USER_IMAGE_TILE_MAX_RATIO) * height);
    const scale = Math.min(1, width / size.width, height / size.height);
    return tile(width, height, 'natural', 'center', Math.max(1, Math.round(size.width * scale)),
      Math.max(1, Math.round(size.height * scale)));
  }
  const width = Math.round(coverWidth);
  const top = aspect < USER_IMAGE_TILE_MIN_RATIO;
  const geometry = tile(width, height, 'cover', top ? 'top' : 'center', width, height);
  if (top) geometry.contentHeight = Math.round(width / aspect);
  return geometry;
}

export function galleryDrag(distance: number, index: number, count: number, width: number): number {
  if (distance > 0 && index === 0 || distance < 0 && index === count - 1) {
    return distance / (3 + Math.abs(distance) / width);
  }
  return Math.max(-width, Math.min(width, distance));
}

export function galleryDestination(distance: number, index: number, count: number, width: number): number {
  if (distance < -width / 2 && index < count - 1) return index + 1;
  if (distance > width / 2 && index > 0) return index - 1;
  return index;
}
