import fs from '@ohos.file.fs';
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { fileUri } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore } from '../store/AppStore';

const ASSET_LIB_TAG: string = 'AssetLibrary';

function assetLog(msg: string): void {
  hilog.error(0x0000, ASSET_LIB_TAG, '%{public}s', msg);
}

export class ImportedAsset {
  name: string = '';
  path: string = '';
  source: string = 'file';
  size: number = 0;
  url: string = '';
  etag: string = '';
  lastModified: string = '';
}

export class KeyIconEntry {
  key: string = '';
  asset: ImportedAsset = new ImportedAsset();
}

export class AssetLibrary {

  static isValidImageBuffer(buf: ArrayBuffer): boolean {
    if (buf.byteLength < 12) {
      return false;
    }
    const b: Uint8Array = new Uint8Array(buf);
    if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4E && b[3] === 0x47) {
      return true;
    }
    if (b[0] === 0xFF && b[1] === 0xD8 && b[2] === 0xFF) {
      return true;
    }
    if (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x38) {
      return true;
    }
    if (b[0] === 0x42 && b[1] === 0x4D) {
      return true;
    }
    if (b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46
      && b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50) {
      return true;
    }
    return false;
  }

  private static imageExtOf(buf: ArrayBuffer): string {
    const b: Uint8Array = new Uint8Array(buf);
    if (b[0] === 0x89 && b[1] === 0x50) {
      return 'png';
    }
    if (b[0] === 0xFF && b[1] === 0xD8) {
      return 'jpg';
    }
    if (b[0] === 0x47 && b[1] === 0x49) {
      return 'gif';
    }
    if (b[0] === 0x42 && b[1] === 0x4D) {
      return 'bmp';
    }
    return 'webp';
  }

  static displayUrl(path: string): string {
    if (path.startsWith('file://') || !path.startsWith('/data/storage/')) {
      return path;
    }
    try {
      return fileUri.getUriFromPath(path);
    } catch (err) {
      return path;
    }
  }

  static async listBackgrounds(): Promise<ImportedAsset[]> {
    const raw: string = await AppStore.getString('importedBackgrounds', '[]');
    const list: ImportedAsset[] = [];
    try {
      const parsed = JSON.parse(raw) as ImportedAsset[];
      if (Array.isArray(parsed)) {
        for (const a of parsed) {
          if (a.name !== undefined && a.path !== undefined && AssetLibrary.fileExists(a.path)) {
            list.push(AssetLibrary.normalize(a));
          }
        }
      }
    } catch (err) {
    }
    return list;
  }

  private static async saveBackgrounds(list: ImportedAsset[]): Promise<void> {
    await AppStore.putString('importedBackgrounds', JSON.stringify(list));
  }

  private static async addBackground(asset: ImportedAsset): Promise<void> {
    const list: ImportedAsset[] = await AssetLibrary.listBackgrounds();
    const next: ImportedAsset[] = [];
    let replaced: boolean = false;
    for (const a of list) {
      if (a.name === asset.name) {
        next.push(asset);
        replaced = true;
      } else {
        next.push(a);
      }
    }
    if (!replaced) {
      next.push(asset);
    }
    await AssetLibrary.saveBackgrounds(next);
  }

  static async removeBackground(name: string): Promise<ImportedAsset[]> {
    const list: ImportedAsset[] = await AssetLibrary.listBackgrounds();
    let removedPath: string = '';
    const next: ImportedAsset[] = [];
    for (const a of list) {
      if (a.name === name) {
        removedPath = a.path;
        try {
          fs.unlinkSync(a.path);
        } catch (err) {
        }
      } else {
        next.push(a);
      }
    }
    await AssetLibrary.saveBackgrounds(next);
    if (removedPath.length > 0) {
      const cur: string = await AppStore.getString('customBackground', '');
      if (cur === removedPath) {
        await AssetLibrary.clearBackground();
      }
    }
    return next;
  }

  static async applyBackground(asset: ImportedAsset): Promise<void> {
    await AppStore.putString('customBackground', asset.path);
    AppStorage.setOrCreate('customBackground', asset.path);
  }

  static async clearBackground(): Promise<void> {
    await AppStore.removeKey('customBackground');
    AppStorage.setOrCreate('customBackground', '');
  }

  static async getAppliedBackgroundPath(): Promise<string> {
    return await AppStore.getString('customBackground', '');
  }

  static async importBackgroundFromUri(context: common.UIAbilityContext,
    uri: string): Promise<ImportedAsset | null> {
    const buf: ArrayBuffer | null = await AssetLibrary.readUriToBuffer(uri);
    if (buf === null) {
      return null;
    }
    let name: string = uri.substring(uri.lastIndexOf('/') + 1);
    try {
      name = decodeURIComponent(name);
    } catch (err) {
    }
    const asset: ImportedAsset | null =
      await AssetLibrary.importBuffer(context, buf, name, 'file', 'background', '');
    if (asset !== null) {
      await AssetLibrary.addBackground(asset);
    }
    return asset;
  }

  static async importBackgroundFromUrl(context: common.UIAbilityContext,
    url: string): Promise<ImportedAsset | null> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 30000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      if (res.responseCode !== 200 || typeof res.result === 'string'
        || res.result === undefined || res.result === null) {
        assetLog('background url rejected: code=' + res.responseCode);
        return null;
      }
      const buf: ArrayBuffer = res.result as ArrayBuffer;
      const name: string = AssetLibrary.fileNameFromUrl(url, 'background.jpg');
      const asset: ImportedAsset | null =
        await AssetLibrary.importBuffer(context, buf, name, 'url', 'background', '');
      if (asset === null) {
        return null;
      }
      const headers: Record<string, string> = AssetLibrary.resHeaders(res);
      asset.url = url;
      asset.etag = AssetLibrary.headerValue(headers, 'etag');
      asset.lastModified = AssetLibrary.headerValue(headers, 'last-modified');
      await AssetLibrary.addBackground(asset);
      return asset;
    } catch (err) {
      assetLog('background url error: ' + JSON.stringify(err));
      return null;
    } finally {
      req.destroy();
    }
  }

  static async listKeyIcons(): Promise<KeyIconEntry[]> {
    const raw: string = await AppStore.getString('keyIcons', '[]');
    const list: KeyIconEntry[] = [];
    try {
      const parsed = JSON.parse(raw) as KeyIconEntry[];
      if (Array.isArray(parsed)) {
        for (const e of parsed) {
          if (e.key !== undefined && e.asset !== undefined && e.asset.path !== undefined
            && AssetLibrary.fileExists(e.asset.path)) {
            const item = new KeyIconEntry();
            item.key = e.key;
            item.asset = AssetLibrary.normalize(e.asset);
            list.push(item);
          }
        }
      }
    } catch (err) {
    }
    return list;
  }

  private static async saveKeyIcons(list: KeyIconEntry[]): Promise<void> {
    await AppStore.putString('keyIcons', JSON.stringify(list));
    AppStorage.setOrCreate('keyIconsJson', JSON.stringify(list));
    AppStorage.setOrCreate('keyIconEpoch', Date.now());
  }

  static async setKeyIcon(key: string, asset: ImportedAsset): Promise<void> {
    const list: KeyIconEntry[] = await AssetLibrary.listKeyIcons();
    const next: KeyIconEntry[] = [];
    let replaced: boolean = false;
    for (const e of list) {
      if (e.key === key) {
        if (e.asset.path !== asset.path) {
          try {
            fs.unlinkSync(e.asset.path);
          } catch (err) {
          }
        }
        next.push(AssetLibrary.makeEntry(key, asset));
        replaced = true;
      } else {
        next.push(e);
      }
    }
    if (!replaced) {
      next.push(AssetLibrary.makeEntry(key, asset));
    }
    await AssetLibrary.saveKeyIcons(next);
  }

  static async resetKeyIcon(key: string): Promise<void> {
    const list: KeyIconEntry[] = await AssetLibrary.listKeyIcons();
    const next: KeyIconEntry[] = [];
    for (const e of list) {
      if (e.key === key) {
        try {
          fs.unlinkSync(e.asset.path);
        } catch (err) {
        }
      } else {
        next.push(e);
      }
    }
    await AssetLibrary.saveKeyIcons(next);
  }

  static async resetAllKeyIcons(): Promise<void> {
    const list: KeyIconEntry[] = await AssetLibrary.listKeyIcons();
    for (const e of list) {
      try {
        fs.unlinkSync(e.asset.path);
      } catch (err) {
      }
    }
    await AssetLibrary.saveKeyIcons([]);
  }

  static keyIconPathFor(list: KeyIconEntry[], key: string): string {
    for (const e of list) {
      if (e.key === key) {
        return e.asset.path;
      }
    }
    return '';
  }

  static async importKeyIconFromUri(context: common.UIAbilityContext, key: string,
    uri: string): Promise<ImportedAsset | null> {
    const buf: ArrayBuffer | null = await AssetLibrary.readUriToBuffer(uri);
    if (buf === null) {
      return null;
    }
    const asset: ImportedAsset | null =
      await AssetLibrary.importBuffer(context, buf, key, 'file', 'keyicon', key);
    if (asset !== null) {
      await AssetLibrary.setKeyIcon(key, asset);
    }
    return asset;
  }

  static async importKeyIconFromUrl(context: common.UIAbilityContext, key: string,
    url: string): Promise<ImportedAsset | null> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 30000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      if (res.responseCode !== 200 || typeof res.result === 'string'
        || res.result === undefined || res.result === null) {
        assetLog('keyicon url rejected: code=' + res.responseCode);
        return null;
      }
      const buf: ArrayBuffer = res.result as ArrayBuffer;
      const asset: ImportedAsset | null =
        await AssetLibrary.importBuffer(context, buf, key, 'url', 'keyicon', key);
      if (asset === null) {
        return null;
      }
      const headers: Record<string, string> = AssetLibrary.resHeaders(res);
      asset.url = url;
      asset.etag = AssetLibrary.headerValue(headers, 'etag');
      asset.lastModified = AssetLibrary.headerValue(headers, 'last-modified');
      await AssetLibrary.setKeyIcon(key, asset);
      return asset;
    } catch (err) {
      assetLog('keyicon url error: ' + JSON.stringify(err));
      return null;
    } finally {
      req.destroy();
    }
  }

  static async importKeyIconFromUriMulti(context: common.UIAbilityContext, keys: string[],
    uris: string[]): Promise<number> {
    if (keys.length === 0 || uris.length === 0) {
      return 0;
    }
    let count: number = 0;
    const bufs: ArrayBuffer[] = [];
    for (const uri of uris) {
      const buf: ArrayBuffer | null = await AssetLibrary.readUriToBuffer(uri);
      if (buf !== null) {
        bufs.push(buf);
      }
    }
    if (bufs.length === 0) {
      return 0;
    }
    for (let i: number = 0; i < keys.length; i++) {
      if (bufs.length > 1 && i >= bufs.length) {
        break;
      }
      const buf: ArrayBuffer = bufs.length === 1 ? bufs[0] : bufs[i];
      const asset: ImportedAsset | null =
        await AssetLibrary.importBuffer(context, buf, keys[i], 'file', 'keyicon', keys[i]);
      if (asset !== null) {
        await AssetLibrary.setKeyIcon(keys[i], asset);
        count++;
      }
    }
    return count;
  }

  static async importKeyIconFromUrlMulti(context: common.UIAbilityContext, keys: string[],
    url: string): Promise<number> {
    if (keys.length === 0) {
      return 0;
    }
    const req: http.HttpRequest = http.createHttp();
    let buf: ArrayBuffer | null = null;
    let etag: string = '';
    let lastModified: string = '';
    try {
      const res: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 30000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      if (res.responseCode !== 200 || typeof res.result === 'string'
        || res.result === undefined || res.result === null) {
        assetLog('keyicon url multi rejected: code=' + res.responseCode);
        return 0;
      }
      buf = res.result as ArrayBuffer;
      const headers: Record<string, string> = AssetLibrary.resHeaders(res);
      etag = AssetLibrary.headerValue(headers, 'etag');
      lastModified = AssetLibrary.headerValue(headers, 'last-modified');
    } catch (err) {
      assetLog('keyicon url multi error: ' + JSON.stringify(err));
      return 0;
    } finally {
      req.destroy();
    }
    let count: number = 0;
    for (const key of keys) {
      const asset: ImportedAsset | null =
        await AssetLibrary.importBuffer(context, buf, key, 'url', 'keyicon', key);
      if (asset === null) {
        continue;
      }
      asset.url = url;
      asset.etag = etag;
      asset.lastModified = lastModified;
      await AssetLibrary.setKeyIcon(key, asset);
      count++;
    }
    return count;
  }

  static async checkUpdates(context: common.UIAbilityContext): Promise<number> {
    let count: number = 0;
    const backgrounds: ImportedAsset[] = await AssetLibrary.listBackgrounds();
    for (const a of backgrounds) {
      if (a.source !== 'url' || a.url.length === 0) {
        continue;
      }
      if (await AssetLibrary.probeUpdate(a) === 'changed') {
        const fresh: ImportedAsset | null = await AssetLibrary.importBackgroundFromUrl(context, a.url);
        if (fresh !== null) {
          count++;
        }
      }
    }
    const keyIcons: KeyIconEntry[] = await AssetLibrary.listKeyIcons();
    for (const e of keyIcons) {
      if (e.asset.source !== 'url' || e.asset.url.length === 0) {
        continue;
      }
      if (await AssetLibrary.probeUpdate(e.asset) === 'changed') {
        const fresh: ImportedAsset | null =
          await AssetLibrary.importKeyIconFromUrl(context, e.key, e.asset.url);
        if (fresh !== null) {
          count++;
        }
      }
    }
    return count;
  }

  private static async probeUpdate(a: ImportedAsset): Promise<string> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await req.request(a.url, {
        method: http.RequestMethod.HEAD,
        connectTimeout: 8000,
        readTimeout: 8000
      });
      if (res.responseCode !== 200) {
        return 'unknown';
      }
      const headers: Record<string, string> = AssetLibrary.resHeaders(res);
      const etag: string = AssetLibrary.headerValue(headers, 'etag');
      const lastMod: string = AssetLibrary.headerValue(headers, 'last-modified');
      const lenStr: string = AssetLibrary.headerValue(headers, 'content-length');
      if (etag.length > 0 && a.etag.length > 0) {
        return etag === a.etag ? 'same' : 'changed';
      }
      if (lastMod.length > 0 && a.lastModified.length > 0) {
        return lastMod === a.lastModified ? 'same' : 'changed';
      }
      if (lenStr.length > 0) {
        const len: number = Number(lenStr);
        if (len > 0) {
          return len === a.size ? 'same' : 'changed';
        }
      }
      return 'unknown';
    } catch (err) {
      return 'unknown';
    } finally {
      req.destroy();
    }
  }

  private static normalize(a: ImportedAsset): ImportedAsset {
    const item = new ImportedAsset();
    item.name = a.name !== undefined ? a.name : '';
    item.path = a.path !== undefined ? a.path : '';
    item.source = a.source !== undefined ? a.source : 'file';
    item.size = a.size !== undefined ? a.size : 0;
    item.url = a.url !== undefined ? a.url : '';
    item.etag = a.etag !== undefined ? a.etag : '';
    item.lastModified = a.lastModified !== undefined ? a.lastModified : '';
    return item;
  }

  private static makeEntry(key: string, asset: ImportedAsset): KeyIconEntry {
    const entry = new KeyIconEntry();
    entry.key = key;
    entry.asset = asset;
    return entry;
  }

  private static async importBuffer(context: common.UIAbilityContext, buf: ArrayBuffer,
    fileName: string, source: string, kind: string, key: string): Promise<ImportedAsset | null> {
    if (!AssetLibrary.isValidImageBuffer(buf)) {
      assetLog('import rejected: invalid image buffer ' + buf.byteLength);
      return null;
    }
    const ext: string = AssetLibrary.imageExtOf(buf);
    const dir: string = context.filesDir + (kind === 'background' ? '/backgrounds' : '/keyicons');
    try {
      fs.mkdirSync(dir, true);
    } catch (err) {
    }
    let base: string;
    if (kind === 'keyicon') {
      base = AssetLibrary.safeToken(key) + '.' + ext;
    } else {
      base = AssetLibrary.ensureImageExt(AssetLibrary.safeToken(fileName), ext);
    }
    const dest: string = dir + '/' + base;
    try {
      const out = fs.openSync(dest, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
      fs.writeSync(out.fd, buf);
      fs.closeSync(out);
    } catch (err) {
      assetLog('write failed: ' + JSON.stringify(err));
      return null;
    }
    const asset = new ImportedAsset();
    asset.name = AssetLibrary.stemOf(base);
    asset.path = dest;
    asset.source = source;
    asset.size = buf.byteLength;
    return asset;
  }

  private static async readUriToBuffer(uri: string): Promise<ArrayBuffer | null> {
    try {
      const src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const stat = fs.statSync(src.fd);
      const buf = new ArrayBuffer(stat.size);
      const n: number = fs.readSync(src.fd, buf);
      fs.closeSync(src);
      return buf.slice(0, n);
    } catch (err) {
      assetLog('readUri failed: ' + JSON.stringify(err));
      return null;
    }
  }

  private static fileNameFromUrl(url: string, fallback: string): string {
    const noQuery: string = url.split('?')[0];
    const base: string = noQuery.substring(noQuery.lastIndexOf('/') + 1);
    if (base.length > 0 && base.indexOf('.') > 0) {
      try {
        return decodeURIComponent(base);
      } catch (err) {
        return base;
      }
    }
    return fallback;
  }

  private static safeToken(name: string): string {
    const base: string = name.substring(name.lastIndexOf('/') + 1);
    let out: string = '';
    for (let i = 0; i < base.length; i++) {
      const c: string = base[i];
      const ok: boolean = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
        || (c >= '0' && c <= '9') || c === '.' || c === '_' || c === '-';
      out += ok ? c : '_';
    }
    return out.length > 0 ? out : 'asset';
  }

  private static ensureImageExt(name: string, ext: string): string {
    const lower: string = name.toLowerCase();
    if (lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg')
      || lower.endsWith('.gif') || lower.endsWith('.webp') || lower.endsWith('.bmp')) {
      return name;
    }
    return name + '.' + ext;
  }

  private static stemOf(base: string): string {
    const dot: number = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }

  private static resHeaders(res: http.HttpResponse): Record<string, string> {
    if (res.header === undefined || res.header === null) {
      return {};
    }
    return res.header as Record<string, string>;
  }

  private static headerValue(headers: Record<string, string>, name: string): string {
    const lower: string = name.toLowerCase();
    const v1: string | undefined = headers[lower];
    if (v1 !== undefined && v1 !== null && String(v1).length > 0) {
      return String(v1);
    }
    const v2: string | undefined = headers[name];
    if (v2 !== undefined && v2 !== null && String(v2).length > 0) {
      return String(v2);
    }
    return '';
  }

  private static fileExists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (err) {
      return false;
    }
  }
}
