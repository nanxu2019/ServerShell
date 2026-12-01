import { AppStore } from '../store/AppStore';
import { common } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import { ThemeTokens } from './ThemeTokens';

export class ThemeDef {
  id: string = '';
  name: string = '';
  seed: string = '#C2185B';
  scheme: string = 'default';
  custom: boolean = false;
  version: string = '1.0.0';
  sha256: string = '';
  size: number = 0;
  description: string = '';
  installed: boolean = false;
  tokensJson: string = '';
  variant: string = '';
}

export class IconDef {
  name: string = '';
  url: string = '';
  extensions: string[] = [];
}

export class IconPackDef {
  name: string = '';
  icons: IconDef[] = [];
  custom: boolean = false;
}

export class ThemeUtil {
  static async loadThemes(): Promise<ThemeDef[]> {
    const fallback: string = JSON.stringify(ThemeUtil.defaultThemes());
    const raw: string = await AppStore.getString('themeLibrary', fallback);
    try {
      const arr = JSON.parse(raw) as ThemeDef[];
      const defaults: ThemeDef[] = ThemeUtil.defaultThemes();
      if (!Array.isArray(arr) || arr.length === 0) {
        return defaults;
      }
      const deleted: string[] = await ThemeUtil.loadDeletedThemes();
      const result: ThemeDef[] = [];
      for (const t of arr) {
        if (deleted.indexOf(t.id) < 0 && deleted.indexOf(t.name) < 0) {
          result.push(t);
        }
      }
      for (const d of defaults) {
        let found = false;
        for (const t of result) {
          if (t.name === d.name) {
            found = true;
            break;
          }
        }
        if (!found && deleted.indexOf(d.id) < 0 && deleted.indexOf(d.name) < 0) {
          result.push(d);
        }
      }
      return result;
    } catch (err) {
      return ThemeUtil.defaultThemes();
    }
  }

  static async loadDeletedThemes(): Promise<string[]> {
    const raw: string = await AppStore.getString('deletedThemes', '[]');
    try {
      const arr = JSON.parse(raw) as string[];
      return Array.isArray(arr) ? arr : [];
    } catch (err) {
      return [];
    }
  }

  static async markThemeDeleted(id: string, name: string): Promise<void> {
    const arr: string[] = await ThemeUtil.loadDeletedThemes();
    if (id.length > 0 && arr.indexOf(id) < 0) {
      arr.push(id);
    }
    if (name.length > 0 && arr.indexOf(name) < 0) {
      arr.push(name);
    }
    await AppStore.putString('deletedThemes', JSON.stringify(arr));
  }

  static async markIconPackDeleted(name: string): Promise<void> {
    const arr: string[] = await ThemeUtil.loadDeletedThemes();
    const key = 'icon:' + name;
    if (arr.indexOf(key) < 0) {
      arr.push(key);
    }
    await AppStore.putString('deletedThemes', JSON.stringify(arr));
  }

  static defaultThemes(): ThemeDef[] {
    const out: ThemeDef[] = [];
    const a = new ThemeDef();
    a.name = '默认';
    a.seed = '#C2185B';
    a.scheme = 'default';
    out.push(a);
    const b = new ThemeDef();
    b.name = 'Rose';
    b.seed = '#C2185B';
    b.scheme = 'Rose';
    out.push(b);
    const c = new ThemeDef();
    c.name = 'Ocean';
    c.seed = '#1565C0';
    c.scheme = 'Ocean';
    out.push(c);
    const d = new ThemeDef();
    d.name = 'Sunset';
    d.seed = '#EF6C00';
    d.scheme = 'Sunset';
    out.push(d);
    const one = new ThemeDef();
    one.name = 'One Dark Pro';
    one.seed = '#61AFEF';
    one.scheme = 'One Dark Pro';
    out.push(one);
    const piggy = new ThemeDef();
    piggy.name = 'Piggy';
    piggy.seed = '#C43C69';
    piggy.scheme = 'Piggy';
    out.push(piggy);
    const pride = new ThemeDef();
    pride.name = 'Pride';
    pride.seed = '#E40303';
    pride.scheme = 'Pride';
    out.push(pride);
    return out;
  }

  static parseTheme(text: string): ThemeDef[] {
    const out: ThemeDef[] = [];
    try {
      const obj = JSON.parse(text) as Record<string, Object>;
      const name = obj['name'] !== undefined ? obj['name'] as string : '';
      if (name.length > 0) {
        const t = new ThemeDef();
        t.name = name;
        t.seed = obj['seed'] !== undefined ? obj['seed'] as string : '#C2185B';
        t.scheme = obj['scheme'] !== undefined ? obj['scheme'] as string : name;
        t.custom = true;
        out.push(t);
      }
      const list = obj['themes'];
      if (list !== undefined && Array.isArray(list)) {
        for (const raw of list as Record<string, Object>[]) {
          const t = new ThemeDef();
          t.name = raw['name'] !== undefined ? raw['name'] as string : 'Imported';
          t.seed = raw['seed'] !== undefined ? raw['seed'] as string : '#C2185B';
          t.scheme = raw['scheme'] !== undefined ? raw['scheme'] as string : t.name;
          t.custom = true;
          out.push(t);
        }
      }
    } catch (err) {
    }
    return out;
  }

  static parseIconPack(text: string): IconPackDef | null {
    try {
      const obj = JSON.parse(text) as Record<string, Object>;
      const pack = new IconPackDef();
      pack.name = obj['name'] !== undefined ? obj['name'] as string : 'Imported Icons';
      pack.custom = true;
      const filter = obj['filter'];
      if (filter !== undefined) {
        if (Array.isArray(filter)) {
          for (const raw of filter as Record<string, Object>[]) {
            const icon = new IconDef();
            icon.name = raw['name'] !== undefined ? raw['name'] as string : (raw['ext'] as string);
            icon.url = raw['icon'] !== undefined ? raw['icon'] as string : (raw['url'] as string);
            const ext = raw['ext'] !== undefined ? raw['ext'] as string : '';
            if (ext.length > 0) {
              icon.extensions.push(ext.startsWith('.') ? ext.substring(1) : ext);
            }
            if (icon.url.length > 0) {
              pack.icons.push(icon);
            }
          }
        } else {
          const map = filter as Record<string, Object>;
          const keys = Object.keys(map);
          for (const key of keys) {
            const icon = new IconDef();
            const ext = key.startsWith('.') ? key.substring(1) : key;
            icon.name = ext;
            icon.url = map[key] as string;
            icon.extensions.push(ext);
            if (icon.url.length > 0) {
              pack.icons.push(icon);
            }
          }
        }
      }
      const icons = obj['icons'];
      if (icons !== undefined && Array.isArray(icons)) {
        for (const raw of icons as Record<string, Object>[]) {
          const icon = new IconDef();
          icon.name = raw['name'] !== undefined ? raw['name'] as string : '';
          icon.url = raw['url'] !== undefined ? raw['url'] as string : (raw['icon'] as string);
          const exts = raw['extensions'];
          if (exts !== undefined && Array.isArray(exts)) {
            for (const e of exts as string[]) {
              icon.extensions.push(e.startsWith('.') ? e.substring(1) : e);
            }
          }
          if (icon.extensions.length === 0 && icon.name.length > 0) {
            icon.extensions.push(icon.name.startsWith('.') ? icon.name.substring(1) : icon.name);
          }
          if (icon.url.length > 0) {
            pack.icons.push(icon);
          }
        }
      }
      return pack.icons.length > 0 ? pack : null;
    } catch (err) {
      return null;
    }
  }

  static async loadIconPacks(): Promise<IconPackDef[]> {
    const fallback: string = JSON.stringify(ThemeUtil.defaultIconPacks());
    const raw: string = await AppStore.getString('iconPackLibrary', fallback);
    try {
      const arr = JSON.parse(raw) as IconPackDef[];
      const deleted: string[] = await ThemeUtil.loadDeletedThemes();
      const result: IconPackDef[] = [];
      if (Array.isArray(arr) && arr.length > 0) {
        for (const p of arr) {
          if (deleted.indexOf(p.name) < 0 && deleted.indexOf('icon:' + p.name) < 0) {
            result.push(p);
          }
        }
      }
      if (result.length > 0) {
        const names: string[] = [];
        for (const p of result) {
          names.push(p.name);
        }
        for (const d of ThemeUtil.defaultIconPacks()) {
          if (names.indexOf(d.name) < 0) {
            result.push(d);
          }
        }
        return result;
      }
      return ThemeUtil.defaultIconPacks();
    } catch (err) {
      return ThemeUtil.defaultIconPacks();
    }
  }

  static defaultIconPacks(): IconPackDef[] {
    const out: IconPackDef[] = [];
    const p = new IconPackDef();
    p.name = 'Devicons';
    p.icons = [];
    out.push(p);
    const m = new IconPackDef();
    m.name = 'Material';
    m.icons = [];
    out.push(m);
    return out;
  }

  static iconPackIconsDir(context: common.UIAbilityContext, name: string): string {
    const id = name === 'Material' ? 'serverbox.material' : 'serverbox.devicons';
    return context.filesDir + '/store_icons/' + id + '/icons';
  }

  static isIconPackInstalled(context: common.UIAbilityContext, name: string): boolean {
    try {
      return fs.accessSync(ThemeUtil.iconPackIconsDir(context, name));
    } catch (err) {
      return false;
    }
  }

  static async installBuiltinMaterialIcons(context: common.UIAbilityContext): Promise<IconPackDef | null> {
    try {
      const exts: string[] = ['c', 'conf', 'cpp', 'css', 'dart', 'default', 'dir', 'dockerfile',
        'erl', 'ex', 'gitignore', 'go', 'graphql', 'html', 'java', 'js', 'json', 'jsx', 'kt',
        'link', 'lua', 'md', 'php', 'pl', 'py', 'rb', 'rs', 'sass', 'scss', 'sh', 'swift',
        'ts', 'tsx', 'vue', 'xml', 'yml'];
      const dir: string = ThemeUtil.iconPackIconsDir(context, 'Material');
      fs.mkdirSync(dir, true);
      const icons: IconDef[] = [];
      for (const ext of exts) {
        const file = 'file_' + ext + '.svg';
        const data: Uint8Array = await context.resourceManager.getRawFileContent(
          'store/icons/serverbox.material/icons/' + file);
        const path: string = dir + '/' + file;
        const f = fs.openSync(path,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(f.fd, data.buffer);
        fs.closeSync(f);
        const icon = new IconDef();
        icon.name = ext;
        icon.url = 'file://' + path;
        icon.extensions.push(ext);
        if (ext === 'yml') {
          icon.extensions.push('yaml');
        } else if (ext === 'c') {
          icon.extensions.push('h');
        } else if (ext === 'cpp') {
          icon.extensions.push('hpp');
        } else if (ext === 'default') {
          icon.extensions.push('sql');
        }
        icons.push(icon);
      }
      const pack = new IconPackDef();
      pack.name = 'Material';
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
        if (p.name !== 'Material') {
          next.push(p);
        }
      }
      next.push(pack);
      await ThemeUtil.saveIconPacks(next);
      return pack;
    } catch (err) {
      return null;
    }
  }

  static async installBuiltinDevicons(context: common.UIAbilityContext): Promise<IconPackDef | null> {
    try {
      const exts: string[] = ['c', 'cpp', 'css', 'dart', 'dockerfile', 'erl', 'ex', 'gitignore',
        'go', 'graphql', 'html', 'java', 'js', 'json', 'jsx', 'kt', 'lua', 'md', 'php', 'pl',
        'py', 'rb', 'rs', 'sass', 'scss', 'sh', 'swift', 'ts', 'tsx', 'vue', 'xml', 'yml'];
      const files: string[] = ['file_c.svg', 'file_cpp.svg', 'file_css.svg', 'file_dart.svg',
        'file_dockerfile.svg', 'file_erl.svg', 'file_ex.svg', 'file_gitignore.svg', 'file_go.svg',
        'file_graphql.svg', 'file_html.svg', 'file_java.svg', 'file_js.svg', 'file_json.svg',
        'file_jsx.svg', 'file_kt.svg', 'file_lua.svg', 'file_md.svg', 'file_php.svg', 'file_pl.svg',
        'file_py.svg', 'file_rb.svg', 'file_rs.svg', 'file_sass.svg', 'file_scss.svg', 'file_sh.svg',
        'file_swift.svg', 'file_ts.svg', 'file_tsx.svg', 'file_vue.svg', 'file_xml.svg', 'file_yml.svg'];
      const dir: string = context.filesDir + '/store_icons';
      fs.mkdirSync(dir, true);
      const icons: IconDef[] = [];
      for (let i = 0; i < exts.length; i++) {
        const data: Uint8Array = await context.resourceManager.getRawFileContent(
          'store/icons/serverbox.devicons/icons/' + files[i]);
        const path: string = dir + '/' + files[i];
        const file = fs.openSync(path,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(file.fd, data.buffer);
        fs.closeSync(file);
        const icon = new IconDef();
        icon.name = exts[i];
        icon.url = 'file://' + path;
        icon.extensions.push(exts[i]);
        icons.push(icon);
      }
      const pack = new IconPackDef();
      pack.name = 'Devicons';
      pack.icons = icons;
      return pack;
    } catch (err) {
      return null;
    }
  }

  static async saveIconPacks(packs: IconPackDef[]): Promise<void> {
    await AppStore.putString('iconPackLibrary', JSON.stringify(packs));
  }

  static async saveThemes(themes: ThemeDef[]): Promise<void> {
    await AppStore.putString('themeLibrary', JSON.stringify(themes));
  }

  static applyTheme(t: ThemeDef): void {
    let accent = t.seed;
    let mode = 'auto';
    if (t.tokensJson.length > 0) {
      const tokens = ThemeTokens.fromJson(t.tokensJson);
      if (tokens !== null) {
        AppStorage.setOrCreate('themeTokens', t.tokensJson);
        AppStorage.setOrCreate('themeTokensActive', tokens.name);
        AppStore.putString('themeTokens', t.tokensJson);
        mode = tokens.mode;
        accent = tokens.seed;
      }
    } else {
      AppStorage.setOrCreate('themeTokens', '');
      AppStorage.setOrCreate('themeTokensActive', '');
      AppStore.putString('themeTokens', '');
    }
    AppStorage.setOrCreate('themeSeed', accent);
    AppStorage.setOrCreate('themeAccent', accent);
    AppStorage.setOrCreate('themeScheme', t.scheme);
    AppStorage.setOrCreate('themeMode', mode);
    AppStorage.setOrCreate('themeEpoch', Date.now());
    AppStore.setThemeSeed(accent);
    AppStore.setThemeScheme(t.scheme);
    AppStore.setThemeMode(mode);
  }

  static applyIconPack(pack: IconPackDef): void {
    AppStorage.setOrCreate('iconPack', pack.name);
    AppStorage.setOrCreate('iconMap', JSON.stringify(pack.icons));
    AppStore.setIconPack(pack.name);
    AppStore.putString('activeIconMap', JSON.stringify(pack.icons));
  }

  static iconFor(fileName: string, iconMapJson: string): string {
    if (iconMapJson.length === 0) {
      return '';
    }
    try {
      const icons = JSON.parse(iconMapJson) as IconDef[];
      const dot = fileName.lastIndexOf('.');
      const ext = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : '';
      for (const icon of icons) {
        for (const e of icon.extensions) {
          if (e.toLowerCase() === ext) {
            return icon.url;
          }
        }
      }
    } catch (err) {
    }
    return '';
  }
}
