import { media } from '@kit.MediaKit';
import { image } from '@kit.ImageKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { util } from '@kit.ArkTS';

export const scenes: string[] = ['whisper', 'night-glance', 'scarlet-stroll', 'neon', 'prism'];

export function wallpaperKey(bot: string, device: string = '', cloud: boolean = false): string {
  const key = device && !cloud ? 'remote:' + device + ':' + bot : bot;
  return bot && /^[A-Za-z0-9._:-]{1,256}$/.test(key) && !['__proto__', 'constructor', 'prototype'].includes(key) ? key : '';
}

export class Wall {
  selected: string = 'none';
  custom: string = '';
  video: boolean = false;
  motion: boolean = false;
  light: number = -1;
  blur: number = 0;
}

export function parseWall(raw: string, buddy: boolean): Wall {
  try {
    const item = JSON.parse(raw) as Wall;
    if (item && [...scenes, 'none', 'custom', 'follow'].includes(item.selected) &&
      typeof item.custom === 'string' && (!item.custom || /^wall-[a-f0-9-]+\.[a-z0-9]+$/.test(item.custom)) &&
      (item.selected !== 'custom' || item.custom) && typeof item.motion === 'boolean' && typeof item.video === 'boolean' &&
      item.light >= -1 && item.light <= 100 && item.blur >= 0 && item.blur <= 20) return item;
  } catch {}
  const result = new Wall();
  if (buddy) result.selected = 'follow';
  return result;
}

export class WallpaperStore {
  private static tail: Promise<void> = Promise.resolve();
  private db: preferences.Preferences;
  private dir: string;
  constructor(context: common.Context) {
    this.db = preferences.getPreferencesSync(context, { name: 'wallpapers' });
    this.dir = context.filesDir;
  }
  read(key: string): Wall {
    const wall = parseWall(this.db.getSync('w/' + key, '{}') as string, !!key);
    if (wall.custom && !fs.accessSync(this.dir + '/' + wall.custom)) {
      wall.custom = '';
      if (wall.selected === 'custom') wall.selected = key ? 'follow' : 'none';
    }
    return wall;
  }
  effective(key: string): Wall {
    const choice = this.read(key);
    return choice.selected === 'follow' ? this.read('') : choice;
  }
  save(key: string, wall: Wall): Promise<void> {
    const run = WallpaperStore.tail.then(async (): Promise<void> => {
      const id = 'w/' + key;
      const previous = this.read(key);
      const raw = this.db.getSync(id, '') as string;
      if (wall.selected === 'follow' && !wall.custom) this.db.deleteSync(id);
      else {
        if (key && !raw && Object.keys(this.db.getAllSync()).filter((k: string) => k !== 'w/').length >= 256) throw new Error('limit');
        this.db.putSync(id, JSON.stringify(wall));
      }
      try { await this.db.flush(); } catch (err) {
        if (raw) this.db.putSync(id, raw);
        else this.db.deleteSync(id);
        throw new Error('save');
      }
      AppStorage.setOrCreate('wallRevision', Date.now());
      if (previous.custom && previous.custom !== wall.custom) this.discard(previous.custom);
    });
    WallpaperStore.tail = run.catch((): void => {});
    return run;
  }
  discard(file: string): void {
    if (!file) return;
    fs.unlink(this.dir + '/' + file).catch((): void => {});
    if (/\.(mp4|mov|m4v)$/.test(file)) fs.unlink(this.dir + '/' + file + '.jpg').catch((): void => {});
  }
  private async poster(fd: number, size: number, path: string): Promise<void> {
    const generator = await media.createAVImageGenerator();
    try {
      generator.fdSrc = { fd: fd, offset: 0, length: size };
      const frame = await generator.fetchFrameByTime(0, media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST_SYNC, {});
      const packer = image.createImagePacker();
      try {
        const out = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
        try { await packer.packToFile(frame, out.fd, { format: 'image/jpeg', quality: 90 }); }
        finally { await fs.close(out); }
      } finally {
        await frame.release();
        await packer.release();
      }
    } finally { await generator.release(); }
  }
  async pick(): Promise<Wall | null> {
    const result = await new photoAccessHelper.PhotoViewPicker().select({
      MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_VIDEO_TYPE, maxSelectNumber: 1
    });
    const uri = result.photoUris[0];
    if (!uri) return null;
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
    const choice = new Wall();
    try {
      const path = uri.split(/[?#]/)[0];
      let ext = /\.([a-z0-9]+)$/i.exec(path)?.[1].toLowerCase() ?? '';
      if (!['jpg','jpeg','png','webp','gif','heic','heif','bmp','avif','mp4','mov','m4v'].includes(ext)) {
        const source = image.createImageSource(file.fd);
        try { ext = (await source.getImageInfo()).mimeType.split('/')[1]; }
        finally { await source.release(); }
        if (!/^[a-z0-9]+$/.test(ext)) throw new Error('media');
      }
      choice.video = ['mp4','mov','m4v'].includes(ext);
      const size = (await fs.stat(file.fd)).size;
      if (size > (choice.video ? 100 : 20) * 1048576) throw new Error('large');
      choice.custom = 'wall-' + util.generateRandomUUID() + '.' + ext;
      await fs.copyFile(file.fd, this.dir + '/' + choice.custom);
      if (choice.video) await this.poster(file.fd, size, this.dir + '/' + choice.custom + '.jpg');
      choice.selected = 'custom';
      choice.motion = choice.video;
      return choice;
    } catch (e) {
      this.discard(choice.custom);
      throw e as Error;
    } finally { await fs.close(file); }
  }
}
