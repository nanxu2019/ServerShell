import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import fs from '@ohos.file.fs';
import { AppStore } from '../store/AppStore';
import { ThemeDef, IconDef, IconPackDef, ThemeUtil } from './ThemeUtil';
import { ThemeTokens } from './ThemeTokens';
import { TomlDoc, TomlParser } from './ThemeParser';
import { StoreThemeItem, ThemeStore } from './ThemeStore';
import { I18n } from './I18n';

export class StoreItem {
  id: string = '';
  name: string = '';
  description: string = '';
  version: string = '1.0.0';
  sha256: string = '';
  size: number = 0;
  installed: boolean = false;
  scheme: string = '';
  seed: string = '#C2185B';
  tokensJson: string = '';
  variant: string = '';
}

export class ThemeOnlineStore {
  private static readonly fileHosts: string[] = [
    'https://cdn.jsdelivr.net/gh/lollipopkit/flutter_server_box@main/store',
    'https://raw.githubusercontent.com/lollipopkit/flutter_server_box/main/store'
  ];
  private static readonly rawHost: string =
    'https://raw.githubusercontent.com/lollipopkit/flutter_server_box/main/store';
  private static readonly apiBase: string =
    'https://api.github.com/repos/lollipopkit/flutter_server_box/contents/store';
  static readonly presetMirrors: string[] = [
    'https://ghproxy.net',
    'https://gh-proxy.com',
    'https://ghfast.top',
    'https://github.moeyy.xyz'
  ];
  private static readonly themeIds: string[] = [
    'serverbox.one-dark-pro', 'serverbox.piggy', 'serverbox.pride'
  ];
  private static readonly deviconFiles: string[] = [
    'file_c.svg', 'file_conf.svg', 'file_cpp.svg', 'file_css.svg',
    'file_dart.svg', 'file_default.svg', 'file_dir.svg', 'file_dockerfile.svg',
    'file_erl.svg', 'file_ex.svg', 'file_gitignore.svg', 'file_go.svg',
    'file_graphql.svg', 'file_html.svg', 'file_java.svg', 'file_js.svg',
    'file_json.svg', 'file_jsx.svg', 'file_kt.svg', 'file_link.svg',
    'file_lua.svg', 'file_md.svg', 'file_php.svg', 'file_pl.svg',
    'file_py.svg', 'file_rb.svg', 'file_rs.svg', 'file_sass.svg',
    'file_scss.svg', 'file_sh.svg', 'file_swift.svg', 'file_ts.svg',
    'file_tsx.svg', 'file_vue.svg', 'file_xml.svg', 'file_yml.svg'
  ];

  private static async httpText(url: string, header: Record<string, string>): Promise<string> {
    const req = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 20000,
        usingCache: false,
        header: header
      };
      const res: http.HttpResponse = await req.request(url, options);
      if (res.responseCode < 200 || res.responseCode >= 300) {
        return '';
      }
      const result: Object = res.result;
      if (typeof result === 'string') {
        return result as string;
      }
      if (result instanceof ArrayBuffer) {
        return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(result));
      }
      return '';
    } catch (err) {
      return '';
    } finally {
      req.destroy();
    }
  }

  private static async httpBytes(url: string, header: Record<string, string>): Promise<Uint8Array | null> {
    const req = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 30000,
        usingCache: false,
        header: header
      };
      const res: http.HttpResponse = await req.request(url, options);
      if (res.responseCode < 200 || res.responseCode >= 300) {
        return null;
      }
      const result: Object = res.result;
      if (result instanceof ArrayBuffer) {
        return new Uint8Array(result);
      }
      return null;
    } catch (err) {
      return null;
    } finally {
      req.destroy();
    }
  }

  static normalizeMirror(url: string): string {
    let u: string = url.trim();
    if (u.length === 0) {
      return '';
    }
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://' + u;
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  static async getMirrorBase(): Promise<string> {
    const enabled: boolean = await AppStore.getBool('githubMirrorEnabled', false);
    if (!enabled) {
      return '';
    }
    return ThemeOnlineStore.normalizeMirror(await AppStore.getString('githubMirrorUrl', ''));
  }

  static async getToken(): Promise<string> {
    return (await AppStore.getString('githubToken', '')).trim();
  }

  private static async apiHeader(acceptRaw: boolean): Promise<Record<string, string>> {
    const header: Record<string, string> = {};
    if (acceptRaw) {
      header['Accept'] = 'application/vnd.github.raw';
    }
    const token: string = await ThemeOnlineStore.getToken();
    if (token.length > 0) {
      header['Authorization'] = 'Bearer ' + token;
    }
    return header;
  }

  static async testMirror(mirror: string): Promise<boolean> {
    const base: string = ThemeOnlineStore.normalizeMirror(mirror);
    if (base.length === 0) {
      return false;
    }
    const text: string = await ThemeOnlineStore.httpText(
      base + '/' + ThemeOnlineStore.rawHost + '/themes/serverbox.piggy.toml', {});
    return text.length > 0;
  }

  private static async fetchText(rel: string): Promise<string> {
    const mirror: string = await ThemeOnlineStore.getMirrorBase();
    if (mirror.length > 0) {
      const viaMirror: string = await ThemeOnlineStore.httpText(
        mirror + '/' + ThemeOnlineStore.rawHost + '/' + rel, {});
      if (viaMirror.length > 0) {
        return viaMirror;
      }
    }
    for (const host of ThemeOnlineStore.fileHosts) {
      const text: string = await ThemeOnlineStore.httpText(host + '/' + rel, {});
      if (text.length > 0) {
        return text;
      }
    }
    const viaApi: string = await ThemeOnlineStore.httpText(
      ThemeOnlineStore.apiBase + '/' + rel, await ThemeOnlineStore.apiHeader(true));
    return viaApi.length > 0 ? viaApi : '';
  }

  private static async fetchBytes(rel: string): Promise<Uint8Array | null> {
    const mirror: string = await ThemeOnlineStore.getMirrorBase();
    if (mirror.length > 0) {
      const viaMirror = await ThemeOnlineStore.httpBytes(
        mirror + '/' + ThemeOnlineStore.rawHost + '/' + rel, {});
      if (viaMirror !== null) {
        return viaMirror;
      }
    }
    for (const host of ThemeOnlineStore.fileHosts) {
      const data = await ThemeOnlineStore.httpBytes(host + '/' + rel, {});
      if (data !== null) {
        return data;
      }
    }
    return ThemeOnlineStore.httpBytes(ThemeOnlineStore.apiBase + '/' + rel,
      await ThemeOnlineStore.apiHeader(true));
  }

  private static async githubList(url: string, suffix: string): Promise<string[]> {
    const text: string = await ThemeOnlineStore.httpText(url, await ThemeOnlineStore.apiHeader(false));
    if (text.length === 0) {
      return [];
    }
    try {
      const arr = JSON.parse(text) as Record<string, Object>[];
      const out: string[] = [];
      if (!Array.isArray(arr)) {
        return [];
      }
      for (const entry of arr) {
        const name: string = entry['name'] !== undefined ? entry['name'] as string : '';
        const type: string = entry['type'] !== undefined ? entry['type'] as string : '';
        if (type === 'file' && name.endsWith(suffix)) {
          out.push(name.substring(0, name.length - suffix.length));
        }
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  private static rawfileBytes(context: common.UIAbilityContext, rel: string): Uint8Array | null {
    try {
      return context.resourceManager.getRawFileContentSync('store/themes/' + rel);
    } catch (err) {
      return null;
    }
  }

  private static isPngBytes(data: Uint8Array): boolean {
    return data.length > 8 && data[0] === 0x89 && data[1] === 0x50 &&
      data[2] === 0x4E && data[3] === 0x47 &&
      data[4] === 0x0D && data[5] === 0x0A && data[6] === 0x1A && data[7] === 0x0A;
  }

  private static rawfileText(context: common.UIAbilityContext, rel: string): string {
    const data = ThemeOnlineStore.rawfileBytes(context, rel);
    if (data === null) {
      return '';
    }
    return util.TextDecoder.create('utf-8').decodeToString(data);
  }

  private static mkdirp(path: string): void {
    try {
      fs.mkdirSync(path, true);
    } catch (err) {
    }
  }

  private static writeText(path: string, text: string): void {
    ThemeOnlineStore.mkdirp(path.substring(0, path.lastIndexOf('/')));
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (err) {
    }
    const file = fs.openSync(path,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
    fs.writeSync(file.fd, text);
    fs.closeSync(file);
  }

  private static writeBytes(path: string, data: Uint8Array): void {
    ThemeOnlineStore.mkdirp(path.substring(0, path.lastIndexOf('/')));
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (err) {
    }
    const file = fs.openSync(path,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
    fs.writeSync(file.fd, data.buffer);
    fs.closeSync(file);
  }

  private static contentHash(text: string): string {
    let h1 = 0x811c9dc5;
    let h2 = 0x1000193;
    for (let i = 0; i < text.length; i++) {
      const c = text.charCodeAt(i);
      h1 = ((h1 ^ c) * 16777619) >>> 0;
      h2 = ((h2 + c) * 2654435761) >>> 0;
    }
    return (h1.toString(16).padStart(8, '0') + h2.toString(16).padStart(8, '0')).toLowerCase();
  }

  private static rmRecursive(path: string): void {
    try {
      if (!fs.accessSync(path)) {
        return;
      }
    } catch (err) {
      return;
    }
    try {
      const stat: fs.Stat = fs.statSync(path);
      if (stat.isDirectory()) {
        const subs: string[] = fs.listFileSync(path);
        for (const sub of subs) {
          ThemeOnlineStore.rmRecursive(path + '/' + sub);
        }
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
    } catch (err) {
    }
  }

  private static async loadLibrary(): Promise<ThemeDef[]> {
    const raw: string = await AppStore.getString('themeLibrary', '[]');
    try {
      const arr = JSON.parse(raw) as ThemeDef[];
      return Array.isArray(arr) ? arr : [];
    } catch (err) {
      return [];
    }
  }

  private static async saveLibrary(list: ThemeDef[]): Promise<void> {
    await AppStore.putString('themeLibrary', JSON.stringify(list));
  }

  private static cloudCachePath(context: common.UIAbilityContext, rel: string): string {
    return context.filesDir + '/store_cloud/' + rel;
  }

  private static readCloudCache(context: common.UIAbilityContext, rel: string): string {
    try {
      const path: string = ThemeOnlineStore.cloudCachePath(context, rel);
      if (!fs.accessSync(path)) {
        return '';
      }
      return fs.readTextSync(path);
    } catch (err) {
      return '';
    }
  }

  private static writeCloudCache(context: common.UIAbilityContext, rel: string, text: string): void {
    try {
      ThemeOnlineStore.writeText(ThemeOnlineStore.cloudCachePath(context, rel), text);
    } catch (err) {
    }
  }

  private static localManifestText(context: common.UIAbilityContext, id: string): string {
    const dir: string = ThemeOnlineStore.themeDir(context, id);
    try {
      if (fs.accessSync(dir)) {
        const subs: string[] = fs.listFileSync(dir);
        for (const sub of subs) {
          const p: string = dir + '/' + sub + '/manifest.toml';
          try {
            if (fs.accessSync(p)) {
              return fs.readTextSync(p);
            }
          } catch (err) {
          }
        }
      }
    } catch (err) {
    }
    const cached: string = ThemeOnlineStore.readCloudCache(context, 'themes/' + id + '/manifest.toml');
    if (cached.length > 0) {
      return cached;
    }
    return ThemeOnlineStore.rawfileText(context, id + '/manifest.toml');
  }

  private static parseListingItem(text: string, id: string): StoreItem {
    const doc: TomlDoc = TomlParser.parse(text);
    const item = new StoreItem();
    item.id = TomlParser.unquote(doc.get('', 'id', id));
    item.name = TomlParser.unquote(doc.get('', 'name', id));
    item.description = TomlParser.unquote(doc.get('description', 'zh', ''));
    const versions = doc.arrays.get('version');
    if (versions !== undefined && versions.length > 0) {
      const latest = versions[versions.length - 1];
      item.version = TomlParser.unquote(latest.get('version', '1.0.0'));
      item.sha256 = TomlParser.unquote(latest.get('sha256', ''));
      item.size = TomlParser.number(latest.get('size', '0'), 0);
    }
    return item;
  }

  private static fromBuiltin(b: StoreThemeItem): StoreItem {
    const item = new StoreItem();
    item.id = b.id;
    item.name = b.name;
    item.description = b.description;
    item.version = b.version;
    item.sha256 = b.sha256;
    item.size = b.size;
    return item;
  }

  static themeDir(context: common.UIAbilityContext, id: string): string {
    return context.filesDir + '/themes/' + id;
  }

  static isThemeInstalled(context: common.UIAbilityContext, id: string): boolean {
    const dir: string = ThemeOnlineStore.themeDir(context, id);
    try {
      if (!fs.accessSync(dir)) {
        return false;
      }
      const subs: string[] = fs.listFileSync(dir);
      for (const sub of subs) {
        if (fs.accessSync(dir + '/' + sub + '/manifest.toml')) {
          return true;
        }
      }
    } catch (err) {
      return false;
    }
    return false;
  }

  private static fillTokensFromManifest(item: StoreItem, manifest: string): void {
    const doc: TomlDoc = TomlParser.parse(manifest);
    const manifestName: string = TomlParser.unquote(doc.get('', 'name', item.name));
    const tokens: ThemeTokens = ThemeTokens.parse(doc, item.id, manifestName,
      item.version, '');
    if (tokens.light.size > 0 || tokens.dark.size > 0 || tokens.variants.length > 0) {
      item.tokensJson = tokens.toJson();
      item.scheme = tokens.name;
      item.seed = tokens.seed;
      if (manifestName.length > 0) {
        item.name = manifestName;
      }
    }
  }

  private static fillLocalTokens(context: common.UIAbilityContext, item: StoreItem): void {
    if (item.tokensJson.length > 0) {
      return;
    }
    const manifest: string = ThemeOnlineStore.localManifestText(context, item.id);
    if (manifest.length > 0) {
      ThemeOnlineStore.fillTokensFromManifest(item, manifest);
    }
  }

  private static pushWithVariants(out: StoreItem[], item: StoreItem,
    library: ThemeDef[]): void {
    out.push(item);
    if (item.installed) {
      for (const v of ThemeOnlineStore.variantItems(item, library)) {
        out.push(v);
      }
    }
  }

  static async loadLocalCatalog(context: common.UIAbilityContext): Promise<StoreItem[]> {
    const library: ThemeDef[] = await ThemeOnlineStore.loadLibrary();
    const out: StoreItem[] = [];
    const seen: string[] = [];
    const cacheDir: string = ThemeOnlineStore.cloudCachePath(context, 'themes');
    try {
      if (fs.accessSync(cacheDir)) {
        const subs: string[] = fs.listFileSync(cacheDir);
        for (const sub of subs) {
          if (!sub.endsWith('.toml')) {
            continue;
          }
          const id: string = sub.substring(0, sub.length - 5);
          if (id.length === 0 || seen.indexOf(id) >= 0) {
            continue;
          }
          const listing: string = ThemeOnlineStore.readCloudCache(context, 'themes/' + sub);
          if (listing.length === 0) {
            continue;
          }
          const item: StoreItem = ThemeOnlineStore.parseListingItem(listing, id);
          if (seen.indexOf(item.id) >= 0) {
            continue;
          }
          ThemeOnlineStore.decorate(context, item, library);
          ThemeOnlineStore.fillLocalTokens(context, item);
          ThemeOnlineStore.pushWithVariants(out, item, library);
          seen.push(item.id);
        }
      }
    } catch (err) {
    }
    const builtin: StoreThemeItem[] = await ThemeStore.load(context);
    for (const b of builtin) {
      if (b.id.length === 0 || seen.indexOf(b.id) >= 0) {
        continue;
      }
      const item = ThemeOnlineStore.fromBuiltin(b);
      ThemeOnlineStore.decorate(context, item, library);
      ThemeOnlineStore.fillLocalTokens(context, item);
      ThemeOnlineStore.pushWithVariants(out, item, library);
      seen.push(item.id);
    }
    for (const d of library) {
      if (d.id.length === 0 || d.variant.length > 0 || seen.indexOf(d.id) >= 0) {
        continue;
      }
      const item = new StoreItem();
      item.id = d.id;
      item.name = d.name.length > 0 ? d.name : d.id;
      item.description = d.description;
      item.version = d.version;
      item.scheme = d.scheme.length > 0 ? d.scheme : item.name;
      item.seed = d.seed;
      item.tokensJson = d.tokensJson;
      item.installed = true;
      ThemeOnlineStore.pushWithVariants(out, item, library);
      seen.push(item.id);
    }
    return out;
  }

  static async loadThemeCatalog(context: common.UIAbilityContext): Promise<StoreItem[]> {
    let ids: string[] = await ThemeOnlineStore.githubList(
      ThemeOnlineStore.apiBase + '/themes', '.toml');
    if (ids.length === 0) {
      ids = ThemeOnlineStore.themeIds;
    }
    const library: ThemeDef[] = await ThemeOnlineStore.loadLibrary();
    const out: StoreItem[] = [];
    const seen: string[] = [];
    let onlineCount = 0;
    for (const id of ids) {
      if (id.length === 0 || seen.indexOf(id) >= 0) {
        continue;
      }
      let item: StoreItem | null = null;
      const listing: string = await ThemeOnlineStore.fetchText('themes/' + id + '.toml');
      if (listing.length > 0) {
        onlineCount++;
        ThemeOnlineStore.writeCloudCache(context, 'themes/' + id + '.toml', listing);
        item = ThemeOnlineStore.parseListingItem(listing, id);
      } else {
        const cached: string = ThemeOnlineStore.readCloudCache(context, 'themes/' + id + '.toml');
        if (cached.length > 0) {
          item = ThemeOnlineStore.parseListingItem(cached, id);
        }
      }
      if (item === null) {
        continue;
      }
      seen.push(item.id);
      ThemeOnlineStore.decorate(context, item, library);
      if (item.tokensJson.length === 0) {
        let manifest: string = await ThemeOnlineStore.fetchText(
          'themes/' + item.id + '/manifest.toml');
        if (manifest.length > 0) {
          ThemeOnlineStore.writeCloudCache(context,
            'themes/' + item.id + '/manifest.toml', manifest);
        } else {
          manifest = ThemeOnlineStore.readCloudCache(context,
            'themes/' + item.id + '/manifest.toml');
        }
        if (manifest.length === 0) {
          manifest = ThemeOnlineStore.rawfileText(context, item.id + '/manifest.toml');
        }
        if (manifest.length > 0) {
          ThemeOnlineStore.fillTokensFromManifest(item, manifest);
        }
      }
      ThemeOnlineStore.pushWithVariants(out, item, library);
    }
    if (out.length === 0) {
      return ThemeOnlineStore.loadLocalCatalog(context);
    }
    if (onlineCount > 0) {
      await AppStore.putString('themeSyncTime', Date.now().toString());
    }
    return out;
  }

  private static decorate(context: common.UIAbilityContext, item: StoreItem,
    library: ThemeDef[]): void {
    if (!ThemeOnlineStore.isThemeInstalled(context, item.id)) {
      return;
    }
    item.installed = true;
    for (const d of library) {
      if (d.id === item.id && d.tokensJson.length > 0) {
        if (d.name.length > 0) {
          item.name = d.name;
        }
        item.scheme = d.scheme.length > 0 ? d.scheme : item.name;
        item.seed = d.seed.length > 0 ? d.seed : item.seed;
        item.tokensJson = d.tokensJson;
        return;
      }
    }
  }

  private static variantItems(base: StoreItem, library: ThemeDef[]): StoreItem[] {
    const out: StoreItem[] = [];
    for (const d of library) {
      if (d.id.length > base.id.length + 1 && d.id.startsWith(base.id + '.') &&
        d.tokensJson.length > 0) {
        const v = new StoreItem();
        v.id = d.id;
        v.name = d.name.length > 0 ? d.name : d.id;
        v.description = base.description;
        v.version = d.version.length > 0 ? d.version : base.version;
        v.sha256 = base.sha256;
        v.size = base.size;
        v.installed = true;
        v.scheme = d.scheme.length > 0 ? d.scheme : v.name;
        v.seed = d.seed;
        v.tokensJson = d.tokensJson;
        v.variant = d.id.substring(base.id.length + 1);
        out.push(v);
      }
    }
    return out;
  }

  private static toDef(tokens: ThemeTokens, item: StoreItem, variant: boolean): ThemeDef {
    const def = new ThemeDef();
    def.id = tokens.id;
    def.name = tokens.name;
    def.version = item.version;
    def.sha256 = item.sha256;
    def.size = item.size;
    def.description = item.description;
    def.seed = tokens.seed;
    def.scheme = tokens.name;
    def.installed = true;
    def.custom = false;
    def.tokensJson = tokens.toJson();
    def.variant = variant ? tokens.id.substring(tokens.id.lastIndexOf('.') + 1) : '';
    return def;
  }

  private static defsFromManifest(manifest: string, item: StoreItem,
    destDir: string): ThemeDef[] {
    const doc: TomlDoc = TomlParser.parse(manifest);
    const name: string = TomlParser.unquote(doc.get('', 'name', item.name));
    const tokens: ThemeTokens = ThemeTokens.parse(doc, item.id, name, item.version, destDir);
    const out: ThemeDef[] = [];
    if (tokens.light.size > 0 || tokens.dark.size > 0) {
      out.push(ThemeOnlineStore.toDef(tokens, item, false));
    }
    for (const v of tokens.variants) {
      const vt: ThemeTokens = ThemeTokens.withVariant(tokens, v);
      out.push(ThemeOnlineStore.toDef(vt, item, true));
    }
    return out;
  }

  static async downloadTheme(context: common.UIAbilityContext,
    item: StoreItem): Promise<string> {
    let manifest: string = await ThemeOnlineStore.fetchText('themes/' + item.id + '/manifest.toml');
    if (manifest.length === 0) {
      manifest = ThemeOnlineStore.rawfileText(context, item.id + '/manifest.toml');
    }
    if (manifest.length === 0) {
      return I18n.t('downloadManifestFailed');
    }
    const hash: string = item.sha256.length > 0 ? item.sha256.substring(0, 16)
      : ThemeOnlineStore.contentHash(manifest);
    const destDir: string = ThemeOnlineStore.themeDir(context, item.id) + '/' + hash;
    ThemeOnlineStore.mkdirp(destDir);
    ThemeOnlineStore.writeText(destDir + '/manifest.toml', manifest);

    const doc: TomlDoc = TomlParser.parse(manifest);
    const rels: string[] = [];
    const iconTable = doc.sections.get('icons.images');
    if (iconTable !== undefined) {
      iconTable.values.forEach((value, key: string) => {
        const rel: string = TomlParser.unquote(value);
        if (rel.length > 0) {
          rels.push(rel);
        }
      });
    }
    const variantKeys: string[] = [];
    doc.sections.forEach((table, section: string) => {
      if (section.startsWith('variants.')) {
        const parts: string[] = section.split('.');
        if (parts.length >= 2 && variantKeys.indexOf(parts[1]) < 0) {
          variantKeys.push(parts[1]);
        }
      }
    });
    const hasVariants: boolean = variantKeys.length > 0;
    if (!hasVariants) {
      const bg: string = TomlParser.unquote(doc.get('background', 'image', ''));
      if (bg.length > 0) {
        rels.push(bg);
      }
      const splash: string = TomlParser.unquote(doc.get('splash', 'logo', ''));
      if (splash.length > 0) {
        rels.push(splash);
      }
    }
    for (const key of variantKeys) {
      rels.push('variants/' + key + '/background.png');
      rels.push('variants/' + key + '/splash_logo.svg');
    }

    const done: string[] = [];
    let failedCount = 0;
    for (const rel of rels) {
      if (done.indexOf(rel) >= 0) {
        continue;
      }
      done.push(rel);
      const dest: string = destDir + '/' + rel;
      try {
        if (fs.accessSync(dest)) {
          continue;
        }
      } catch (err) {
      }
      let data = await ThemeOnlineStore.fetchBytes('themes/' + item.id + '/' + rel);
      if (data !== null && rel.endsWith('.png') && !ThemeOnlineStore.isPngBytes(data)) {
        data = null;
      }
      if (data === null) {
        const builtin = ThemeOnlineStore.rawfileBytes(context, item.id + '/' + rel);
        if (builtin === null) {
          failedCount++;
          continue;
        }
        ThemeOnlineStore.writeBytes(dest, builtin);
        continue;
      }
      ThemeOnlineStore.writeBytes(dest, data);
    }

    const defs: ThemeDef[] = ThemeOnlineStore.defsFromManifest(manifest, item, destDir);
    if (defs.length === 0) {
      return I18n.t('downloadParseFailed');
    }
    const existing: ThemeDef[] = await ThemeOnlineStore.loadLibrary();
    const next: ThemeDef[] = [];
    for (const d of existing) {
      if (d.id === item.id || d.id.startsWith(item.id + '.')) {
        continue;
      }
      next.push(d);
    }
    for (const d of defs) {
      next.push(d);
    }
    await ThemeOnlineStore.saveLibrary(next);
    if (failedCount > 0) {
      return ThemeOnlineStore.partialFailHint(failedCount);
    }
    return '';
  }

  private static partialFailHint(count: number): string {
    return I18n.t('partialFailHint').replace('{0}', count.toString());
  }

  static async repairAssets(context: common.UIAbilityContext, item: StoreItem): Promise<boolean> {
    const library: ThemeDef[] = await ThemeOnlineStore.loadLibrary();
    let repaired: boolean = false;
    for (const d of library) {
      const isBase: boolean = d.id === item.id;
      const isVariant: boolean = d.id.length > item.id.length + 1 &&
        d.id.startsWith(item.id + '.');
      if (!isBase && !isVariant) {
        continue;
      }
      if (d.tokensJson.length === 0) {
        continue;
      }
      const tokens: ThemeTokens | null = ThemeTokens.fromJson(d.tokensJson);
      if (tokens === null) {
        continue;
      }
      const targets: string[] = [];
      if (tokens.backgroundImage.length > 0) {
        targets.push(tokens.backgroundImage);
      }
      if (tokens.splashLogo.length > 0) {
        targets.push(tokens.splashLogo);
      }
      for (const abs of targets) {
        let exists: boolean = false;
        try {
          exists = fs.accessSync(abs);
        } catch (err) {
          exists = false;
        }
        if (exists) {
          continue;
        }
        const marker: string = '/themes/' + item.id + '/';
        const idx: number = abs.indexOf(marker);
        if (idx < 0) {
          continue;
        }
        const rest: string = abs.substring(idx + marker.length);
        const firstSlash: number = rest.indexOf('/');
        if (firstSlash < 0) {
          continue;
        }
        const assetRel: string = rest.substring(firstSlash + 1);
        const builtin = ThemeOnlineStore.rawfileBytes(context, item.id + '/' + assetRel);
        if (builtin === null) {
          continue;
        }
        ThemeOnlineStore.writeBytes(abs, builtin);
        repaired = true;
      }
    }
    return repaired;
  }

  static async deleteTheme(context: common.UIAbilityContext, item: StoreItem): Promise<void> {
    const dir: string = ThemeOnlineStore.themeDir(context, item.id);
    ThemeOnlineStore.rmRecursive(dir);
    const existing: ThemeDef[] = await ThemeOnlineStore.loadLibrary();
    const next: ThemeDef[] = [];
    let wasActive = false;
    const active: string = await AppStore.getThemeScheme();
    for (const d of existing) {
      if (d.id === item.id || d.id.startsWith(item.id + '.')) {
        if (active === d.scheme || active === d.name) {
          wasActive = true;
        }
        continue;
      }
      next.push(d);
    }
    await ThemeOnlineStore.saveLibrary(next);
    if (wasActive) {
      ThemeOnlineStore.resetToDefaultTheme();
    }
  }

  static resetToDefaultTheme(): void {
    AppStorage.setOrCreate('themeTokens', '');
    AppStorage.setOrCreate('themeTokensActive', '');
    AppStorage.setOrCreate('themeSeed', '#C2185B');
    AppStorage.setOrCreate('themeAccent', '#C2185B');
    AppStorage.setOrCreate('themeScheme', 'default');
    AppStorage.setOrCreate('themeMode', 'auto');
    AppStorage.setOrCreate('themeEpoch', Date.now());
    AppStore.putString('themeTokens', '');
    AppStore.setThemeSeed('#C2185B');
    AppStore.setThemeScheme('default');
    AppStore.setThemeMode('auto');
  }

  static iconPackRootDir(context: common.UIAbilityContext, name: string): string {
    const id = name === 'Material' ? 'serverbox.material' : 'serverbox.devicons';
    return context.filesDir + '/store_icons/' + id;
  }

  static async downloadIconPack(context: common.UIAbilityContext): Promise<string> {
    let names: string[] = await ThemeOnlineStore.githubList(
      ThemeOnlineStore.apiBase + '/icons/serverbox.devicons/icons', '.svg');
    if (names.length === 0) {
      names = [];
      for (const f of ThemeOnlineStore.deviconFiles) {
        names.push(f.substring(0, f.length - 4));
      }
    }
    const dir: string = ThemeOnlineStore.iconPackRootDir(context, 'Devicons') + '/icons';
    ThemeOnlineStore.mkdirp(dir);
    let okCount = 0;
    for (const name of names) {
      const file: string = name + '.svg';
      const data = await ThemeOnlineStore.fetchBytes('icons/serverbox.devicons/icons/' + file);
      if (data === null) {
        continue;
      }
      ThemeOnlineStore.writeBytes(dir + '/' + file, data);
      okCount++;
    }
    if (okCount === 0) {
      return I18n.t('iconRepoUnreachable');
    }
    const icons: IconDef[] = [];
    for (const name of names) {
      const icon = new IconDef();
      icon.name = name.startsWith('file_') ? name.substring(5) : name;
      icon.url = dir + '/' + name + '.svg';
      icon.extensions.push(icon.name);
      icons.push(icon);
    }
    const pack = new IconPackDef();
    pack.name = 'Devicons';
    pack.icons = icons;
    pack.custom = false;
    const raw: string = await AppStore.getString('iconPackLibrary', '[]');
    let existing: IconPackDef[] = [];
    try {
      const arr = JSON.parse(raw) as IconPackDef[];
      if (Array.isArray(arr)) {
        existing = arr;
      }
    } catch (err) {
      existing = [];
    }
    const next: IconPackDef[] = [];
    for (const p of existing) {
      if (p.name !== 'Devicons') {
        next.push(p);
      }
    }
    next.push(pack);
    await ThemeUtil.saveIconPacks(next);
    const active: string = await AppStore.getIconPack();
    if (active === 'Devicons') {
      ThemeUtil.applyIconPack(pack);
    }
    return '';
  }

  static async deleteIconPack(context: common.UIAbilityContext, name: string): Promise<void> {
    ThemeOnlineStore.rmRecursive(ThemeOnlineStore.iconPackRootDir(context, name));
    const raw: string = await AppStore.getString('iconPackLibrary', '[]');
    let existing: IconPackDef[] = [];
    try {
      const arr = JSON.parse(raw) as IconPackDef[];
      if (Array.isArray(arr)) {
        existing = arr;
      }
    } catch (err) {
      existing = [];
    }
    const next: IconPackDef[] = [];
    for (const p of existing) {
      if (p.name !== name) {
        next.push(p);
      }
    }
    await ThemeUtil.saveIconPacks(next);
    const active: string = await AppStore.getIconPack();
    if (active === name) {
      AppStorage.setOrCreate('iconPack', '');
      AppStorage.setOrCreate('iconMap', '');
      AppStore.setIconPack('');
      AppStore.putString('activeIconMap', '');
    }
  }
}
