import fs from '@ohos.file.fs';
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore } from '../store/AppStore';

const FONT_LIB_TAG: string = 'FontLibrary';

function fontLog(msg: string): void {
  hilog.error(0x0000, FONT_LIB_TAG, '%{public}s', msg);
}

export class ImportedFont {
  family: string = '';
  path: string = '';
  source: string = 'file';
  size: number = 0;
  url: string = '';
  etag: string = '';
  lastModified: string = '';
}

export class FontLibrary {
  static async list(): Promise<ImportedFont[]> {
    const fonts: ImportedFont[] = [];
    const raw: string = await AppStore.getString('importedFonts', '[]');
    try {
      const parsed = JSON.parse(raw) as ImportedFont[];
      if (Array.isArray(parsed)) {
        for (const f of parsed) {
          if (f.family !== undefined && f.path !== undefined && FontLibrary.fileExists(f.path)) {
            const item = new ImportedFont();
            item.family = f.family;
            item.path = f.path;
            item.source = f.source !== undefined ? f.source : 'file';
            item.size = f.size !== undefined ? f.size : 0;
            item.url = f.url !== undefined ? f.url : '';
            item.etag = f.etag !== undefined ? f.etag : '';
            item.lastModified = f.lastModified !== undefined ? f.lastModified : '';
            fonts.push(item);
          }
        }
      }
    } catch (err) {
    }
    if (fonts.length === 0) {
      const legacyPath: string = await AppStore.getString('appImportedFontPath', '');
      const legacyFamily: string = await AppStore.getString('appImportedFontFamily', '');
      if (legacyPath.length > 0 && legacyFamily.length > 0 && FontLibrary.fileExists(legacyPath)) {
        const f = new ImportedFont();
        f.family = legacyFamily;
        f.path = legacyPath;
        f.source = 'file';
        f.size = FontLibrary.fileSize(legacyPath);
        fonts.push(f);
        await FontLibrary.saveAll(fonts);
        await AppStore.removeKey('appImportedFontPath');
        await AppStore.removeKey('appImportedFontFamily');
      }
    }
    return fonts;
  }

  static async saveAll(fonts: ImportedFont[]): Promise<void> {
    await AppStore.putString('importedFonts', JSON.stringify(fonts));
  }

  static async add(font: ImportedFont): Promise<ImportedFont[]> {
    const fonts: ImportedFont[] = await FontLibrary.list();
    const next: ImportedFont[] = [];
    let replaced: boolean = false;
    for (const f of fonts) {
      if (f.family === font.family) {
        next.push(font);
        replaced = true;
      } else {
        next.push(f);
      }
    }
    if (!replaced) {
      next.push(font);
    }
    await FontLibrary.saveAll(next);
    return next;
  }

  static async remove(family: string): Promise<ImportedFont[]> {
    const fonts: ImportedFont[] = await FontLibrary.list();
    const next: ImportedFont[] = [];
    for (const f of fonts) {
      if (f.family === family) {
        try {
          fs.unlinkSync(f.path);
        } catch (err) {
        }
      } else {
        next.push(f);
      }
    }
    await FontLibrary.saveAll(next);
    return next;
  }

  static isValidFontBuffer(buf: ArrayBuffer): boolean {
    if (buf.byteLength < 8) {
      return false;
    }
    const b: Uint8Array = new Uint8Array(buf);
    if (b[0] === 0x00 && b[1] === 0x01 && b[2] === 0x00 && b[3] === 0x00) {
      return true;
    }
    if (b[0] === 0x4F && b[1] === 0x54 && b[2] === 0x54 && b[3] === 0x4F) {
      return true;
    }
    if (b[0] === 0x77 && b[1] === 0x4F && b[2] === 0x46 && b[3] === 0x46) {
      return true;
    }
    if (b[0] === 0x77 && b[1] === 0x4F && b[2] === 0x46 && b[3] === 0x32) {
      return true;
    }
    if (b[0] === 0x74 && b[1] === 0x74 && b[2] === 0x63 && b[3] === 0x66) {
      return true;
    }
    return false;
  }

  static familyFromFileName(name: string): string {
    const noQuery: string = name.split('?')[0];
    const base: string = noQuery.substring(noQuery.lastIndexOf('/') + 1);
    const dot: number = base.lastIndexOf('.');
    const stem: string = dot > 0 ? base.substring(0, dot) : base;
    return stem.length > 0 ? stem : 'ImportedFont';
  }

  static async save(context: common.UIAbilityContext, buf: ArrayBuffer,
    fileName: string, source: string): Promise<ImportedFont | null> {
    if (!FontLibrary.isValidFontBuffer(buf)) {
      fontLog('save rejected: invalid font buffer ' + buf.byteLength);
      return null;
    }
    const family: string = FontLibrary.familyFromFileName(fileName);
    const dir: string = context.filesDir + '/fonts';
    try {
      fs.mkdirSync(dir, true);
    } catch (err) {
    }
    const safeName: string = FontLibrary.safeFileName(fileName);
    const dest: string = dir + '/' + safeName;
    try {
      const out = fs.openSync(dest, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
      fs.writeSync(out.fd, buf);
      fs.closeSync(out);
    } catch (err) {
      fontLog('write failed: ' + JSON.stringify(err));
      return null;
    }
    const f = new ImportedFont();
    f.family = family;
    f.path = dest;
    f.source = source;
    f.size = buf.byteLength;
    await FontLibrary.add(f);
    return f;
  }

  static async importFromUri(context: common.UIAbilityContext, uri: string): Promise<ImportedFont | null> {
    try {
      const src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const stat = fs.statSync(src.fd);
      const buf = new ArrayBuffer(stat.size);
      const n: number = fs.readSync(src.fd, buf);
      fs.closeSync(src);
      const used: ArrayBuffer = buf.slice(0, n);
      let name: string = uri.substring(uri.lastIndexOf('/') + 1);
      try {
        name = decodeURIComponent(name);
      } catch (err) {
      }
      return await FontLibrary.save(context, used, name, 'file');
    } catch (err) {
      return null;
    }
  }

  static async importFromUrl(context: common.UIAbilityContext, url: string): Promise<ImportedFont | null> {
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
        fontLog('importFromUrl rejected: code=' + res.responseCode
          + ' resultType=' + typeof res.result);
        return null;
      }
      const buf: ArrayBuffer = res.result as ArrayBuffer;
      const name: string = FontLibrary.fileNameFromUrl(url);
      const saved: ImportedFont | null = await FontLibrary.save(context, buf, name, 'url');
      if (saved === null) {
        return null;
      }
      const headers: Record<string, string> = FontLibrary.resHeaders(res);
      saved.url = url;
      saved.etag = FontLibrary.headerValue(headers, 'etag');
      saved.lastModified = FontLibrary.headerValue(headers, 'last-modified');
      await FontLibrary.add(saved);
      return saved;
    } catch (err) {
      fontLog('importFromUrl error: ' + JSON.stringify(err));
      return null;
    } finally {
      req.destroy();
    }
  }

  static async checkUpdates(context: common.UIAbilityContext): Promise<string[]> {
    const fonts: ImportedFont[] = await FontLibrary.list();
    const updated: string[] = [];
    for (const f of fonts) {
      if (f.source !== 'url' || f.url.length === 0) {
        continue;
      }
      const state: string = await FontLibrary.probeUpdate(f);
      if (state === 'changed') {
        const fresh: ImportedFont | null = await FontLibrary.importFromUrl(context, f.url);
        if (fresh !== null) {
          updated.push(fresh.family);
        }
      }
    }
    return updated;
  }

  private static async probeUpdate(f: ImportedFont): Promise<string> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await req.request(f.url, {
        method: http.RequestMethod.HEAD,
        connectTimeout: 8000,
        readTimeout: 8000
      });
      if (res.responseCode !== 200) {
        return 'unknown';
      }
      const headers: Record<string, string> = FontLibrary.resHeaders(res);
      const etag: string = FontLibrary.headerValue(headers, 'etag');
      const lastMod: string = FontLibrary.headerValue(headers, 'last-modified');
      const lenStr: string = FontLibrary.headerValue(headers, 'content-length');
      if (etag.length > 0 && f.etag.length > 0) {
        return etag === f.etag ? 'same' : 'changed';
      }
      if (lastMod.length > 0 && f.lastModified.length > 0) {
        return lastMod === f.lastModified ? 'same' : 'changed';
      }
      if (lenStr.length > 0) {
        const len: number = Number(lenStr);
        if (len > 0) {
          return len === f.size ? 'same' : 'changed';
        }
      }
      return 'unknown';
    } catch (err) {
      return 'unknown';
    } finally {
      req.destroy();
    }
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

  private static fileNameFromUrl(url: string): string {
    const noQuery: string = url.split('?')[0];
    const base: string = noQuery.substring(noQuery.lastIndexOf('/') + 1);
    if (base.length > 0 && base.indexOf('.') > 0) {
      try {
        return decodeURIComponent(base);
      } catch (err) {
        return base;
      }
    }
    return 'font.ttf';
  }

  private static safeFileName(name: string): string {
    const base: string = name.substring(name.lastIndexOf('/') + 1);
    let out: string = '';
    for (let i = 0; i < base.length; i++) {
      const c: string = base[i];
      const ok: boolean = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
        || (c >= '0' && c <= '9') || c === '.' || c === '_' || c === '-';
      out += ok ? c : '_';
    }
    return out.length > 0 ? out : 'font.ttf';
  }

  private static fileExists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (err) {
      return false;
    }
  }

  private static fileSize(path: string): number {
    try {
      return fs.statSync(path).size;
    } catch (err) {
      return 0;
    }
  }
}
