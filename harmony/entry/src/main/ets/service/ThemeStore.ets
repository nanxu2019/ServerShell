import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import fs from '@ohos.file.fs';
import { TomlDoc, TomlParser } from './ThemeParser';
import { ThemeCloudSync } from './ThemeCloudSync';

export class StoreThemeItem {
  id: string = '';
  name: string = '';
  description: string = '';
  version: string = '';
  sha256: string = '';
  size: number = 0;
  schemaMin: number = 3;
  schemaMax: number = 3;
}

export class ThemeStore {
  private static ids: string[] = ['serverbox.one-dark-pro', 'serverbox.piggy', 'serverbox.pride'];

  private static fallback(): StoreThemeItem[] {
    const out: StoreThemeItem[] = [];
    const one = new StoreThemeItem();
    one.id = 'serverbox.one-dark-pro';
    one.name = 'One Dark Pro';
    one.description = 'Atom 的 One Dark，简约暗色主题。';
    one.version = '1.1.0';
    out.push(one);
    const piggy = new StoreThemeItem();
    piggy.id = 'serverbox.piggy';
    piggy.name = 'Piggy';
    piggy.description = '柔和的粉色与线条小猪背景。';
    piggy.version = '1.0.0';
    out.push(piggy);
    const pride = new StoreThemeItem();
    pride.id = 'serverbox.pride';
    pride.name = 'Pride';
    pride.description = '三种旗帜变体与斜向条纹背景。';
    pride.version = '1.0.0';
    out.push(pride);
    return out;
  }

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

  private static parseListing(text: string, id: string): StoreThemeItem {
    const doc: TomlDoc = TomlParser.parse(text);
    const item = new StoreThemeItem();
    item.id = TomlParser.unquote(doc.get('', 'id', id));
    item.name = TomlParser.unquote(doc.get('', 'name', id));
    item.description = TomlParser.unquote(doc.get('description', 'zh', ''));
    const versions = doc.arrays.get('version');
    if (versions !== undefined && versions.length > 0) {
      const latest = versions[versions.length - 1];
      item.version = TomlParser.unquote(latest.get('version', '1.0.0'));
      item.sha256 = TomlParser.unquote(latest.get('sha256', ''));
      item.size = TomlParser.number(latest.get('size', '0'), 0);
      item.schemaMin = TomlParser.number(latest.get('schema_min', '3'), 3);
      item.schemaMax = TomlParser.number(latest.get('schema_max', '3'), 3);
    }
    return item;
  }

  static async load(context: common.UIAbilityContext): Promise<StoreThemeItem[]> {
    const out: StoreThemeItem[] = [];
    for (const id of ThemeStore.ids) {
      const rel = 'themes/' + id + '.toml';
      try {
        if (ThemeCloudSync.hasCache(context, rel)) {
          const cached = ThemeCloudSync.cachedPath(context, rel);
          const file = fs.openSync(cached, fs.OpenMode.READ_ONLY);
          const stat = fs.statSync(file.fd);
          const buf = new ArrayBuffer(stat.size);
          const n = fs.readSync(file.fd, buf);
          fs.closeSync(file);
          out.push(ThemeStore.parseListing(
            util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buf.slice(0, n))), id));
          continue;
        }
      } catch (err) {
      }
      try {
        const text = await ThemeStore.rawText(context,
          'store/packages/' + ThemeStore.safe(id) + '.listing.txt');
        out.push(ThemeStore.parseListing(text, id));
      } catch (err) {
      }
    }
    if (out.length === 0) {
      return ThemeStore.fallback();
    }
    return out;
  }
}
