import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import fs from '@ohos.file.fs';
import { AppStore } from '../store/AppStore';
import { ThemeDef } from './ThemeUtil';
import { TomlDoc, TomlParser } from './ThemeParser';
import { ThemeTokens, ThemeVariant } from './ThemeTokens';
import { StoreThemeItem, ThemeStore } from './ThemeStore';

export class ThemeInstaller {
  private static safe(id: string): string {
    return id.replace(/\./g, '_').replace(/-/g, '_');
  }

  private static async rawText(context: common.UIAbilityContext, path: string): Promise<string> {
    const data: Uint8Array = context.resourceManager.getRawFileContentSync(path);
    try {
      return util.TextDecoder.create('utf-8').decodeToString(data);
    } catch (err) {
      let text = '';
      for (let i = 0; i < data.length; i++) {
        text += String.fromCharCode(data[i]);
      }
      return text;
    }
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

  private static ensureParent(path: string): void {
    const idx = path.lastIndexOf('/');
    if (idx > 0) {
      try {
        fs.mkdirSync(path.substring(0, idx), true);
      } catch (err) {
      }
    }
  }

  private static async copyRaw(context: common.UIAbilityContext, rel: string, dest: string): Promise<boolean> {
    try {
      let data: Uint8Array;
      try {
        data = context.resourceManager.getRawFileContentSync(rel);
      } catch (err) {
        data = await context.resourceManager.getRawFileContent(rel);
      }
      ThemeInstaller.ensureParent(dest);
      try {
        if (fs.accessSync(dest)) {
          fs.unlinkSync(dest);
        }
      } catch (err) {
      }
      const file = fs.openSync(dest,
        fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
      fs.writeSync(file.fd, data.buffer);
      fs.closeSync(file);
      return true;
    } catch (err) {
      console.error('ThemeInstaller copyRaw failed ' + rel + ' -> ' + dest + ': ' +
        ((err as Error).message !== undefined ? (err as Error).message : 'unknown'));
      return false;
    }
  }

  static async ensureThemes(context: common.UIAbilityContext): Promise<ThemeDef[]> {
    const version = await AppStore.getString('themeCatalogVersion', '');
    if (version === '8') {
      const existing = await AppStore.getString('themeLibrary', '[]');
      try {
        const list = JSON.parse(existing) as ThemeDef[];
        if (Array.isArray(list) && list.length > 0) {
          return list;
        }
      } catch (err) {
      }
    }

    const catalog: StoreThemeItem[] = await ThemeStore.load(context);
    const installed: ThemeDef[] = [];
    for (const item of catalog) {
      try {
        const safeId = ThemeInstaller.safe(item.id);
        const manifestRel = 'store/packages/' + safeId + '/manifest.txt';
        console.info('ThemeStage raw ' + item.id + ' path=' + manifestRel);
        const manifest = await ThemeInstaller.rawText(context, manifestRel);
        console.info('ThemeStage parse ' + item.id + ' len=' + manifest.length.toString());
        const doc: TomlDoc = TomlParser.parse(manifest);
        const hash = item.sha256.length > 0 ? item.sha256 : ThemeInstaller.contentHash(manifest);
        const destDir = context.filesDir + '/themes/' + item.id + '/' + hash;
        try {
          fs.mkdirSync(destDir, true);
        } catch (err) {
        }
        console.info('ThemeStage dir ' + item.id);

        const manifestPath = destDir + '/manifest.toml';
        const mf = fs.openSync(manifestPath,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(mf.fd, manifest);
        fs.closeSync(mf);

        const iconTable = doc.sections.get('icons.images');
        if (iconTable !== undefined) {
          iconTable.values.forEach((value, key: string) => {
            const rel = TomlParser.unquote(value);
            ThemeInstaller.copyRaw(context, 'store/packages/' + safeId + '/' + rel, destDir + '/' + rel);
          });
        }
        const bg = TomlParser.unquote(doc.get('background', 'image', ''));
        if (bg.length > 0) {
          ThemeInstaller.copyRaw(context, 'store/packages/' + safeId + '/' + bg, destDir + '/' + bg);
        }
        const splash = TomlParser.unquote(doc.get('splash', 'logo', ''));
        if (splash.length > 0) {
          ThemeInstaller.copyRaw(context, 'store/packages/' + safeId + '/' + splash, destDir + '/' + splash);
        }

        const tokens = ThemeTokens.parse(doc, item.id, item.name, item.version, destDir);
        console.info('ThemeStage tokens ' + item.id + ' light=' + tokens.light.size.toString());
        for (const v of tokens.variants) {
          const bgRel = 'store/packages/' + safeId + '/variants/' + v.key + '/background.png';
          const splashRel = 'store/packages/' + safeId + '/variants/' + v.key + '/splash_logo.svg';
          const bgOk = await ThemeInstaller.copyRaw(context, bgRel, v.background);
          const splashOk = await ThemeInstaller.copyRaw(context, splashRel, v.splashLogo);
          console.info('ThemeStage variant ' + v.key + ' bg=' + bgOk.toString() +
            ' splash=' + splashOk.toString());
        }

        if (tokens.light.size > 0 || tokens.dark.size > 0) {
          installed.push(ThemeInstaller.toDef(tokens, item, false));
        }
        for (const v of tokens.variants) {
          const variantTokens = ThemeTokens.withVariant(tokens, v);
          installed.push(ThemeInstaller.toDef(variantTokens, item, true));
        }
      } catch (err) {
        console.error('ThemeInstaller failed ' + item.id + ': ' +
          ((err as Error).message !== undefined ? (err as Error).message : 'unknown'));
      }
    }

    console.info('ThemeInstaller installed=' + installed.length.toString());
    if (installed.length > 0) {
      await AppStore.putString('themeLibrary', JSON.stringify(installed));
      await AppStore.putString('themeCatalogVersion', '8');
      return installed;
    }
    return [];
  }

  private static toDef(tokens: ThemeTokens, item: StoreThemeItem, variant: boolean): ThemeDef {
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
}
