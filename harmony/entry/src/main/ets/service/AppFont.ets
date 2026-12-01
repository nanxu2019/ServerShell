import { AppStore } from '../store/AppStore';
import { FontLibrary, ImportedFont } from './FontLibrary';
import type { UIContext } from '@ohos.arkui.UIContext';
import { common } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';

export class AppFont {
  private static serifReady: boolean = false;

  static initialize(context: common.UIAbilityContext, uiContext: UIContext): void {
    try {
      const dir: string = context.filesDir + '/fonts/builtin';
      const path: string = dir + '/NotoSerifSC-Regular.ttf';
      if (!fs.accessSync(path)) {
        fs.mkdirSync(dir, true);
        const data: Uint8Array = context.resourceManager.getRawFileContentSync('fonts/NotoSerifSC-Regular.ttf');
        const file = fs.openSync(path,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(file.fd, data.buffer);
        fs.closeSync(file);
      }
      if (fs.accessSync(path)) {
        uiContext.getFont().registerFont({
          familyName: 'SB_Serif',
          familySrc: 'file://' + path
        });
        AppFont.serifReady = true;
      }
    } catch (err) {
      AppFont.serifReady = false;
    }
  }
  static async restore(uiContext: UIContext): Promise<void> {
    const fonts: ImportedFont[] = await FontLibrary.list();
    const families: string[] = [];
    for (const f of fonts) {
      try {
        uiContext.getFont().registerFont({
          familyName: f.family,
          familySrc: 'file://' + f.path
        });
        families.push(f.family);
      } catch (err) {
      }
    }
    const cur: string = await AppStore.getUiFont();
    const ok: boolean = cur === '系统' || cur === '宋体' || families.indexOf(cur) >= 0;
    if (!ok) {
      await AppStore.setUiFont('系统');
    }
    AppStorage.setOrCreate('uiFont', ok ? cur : '系统');
  }

  static familyName(uiFont: string): string {
    if (uiFont === '系统' || uiFont.length === 0) {
      return 'HarmonyOS Sans';
    }
    if (uiFont === '宋体') {
      return AppFont.serifReady ? 'SB_Serif' : 'serif';
    }
    return uiFont;
  }
}
