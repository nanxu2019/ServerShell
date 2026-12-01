import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import fs from '@ohos.file.fs';
import { AppStore } from '../store/AppStore';
import { I18n } from './I18n';

export class ThemeCloudSync {
  private static readonly base: string =
    'https://raw.githubusercontent.com/lollipopkit/flutter_server_box/main/store';

  private static readonly files: string[] = [
    'themes/serverbox.one-dark-pro.toml',
    'themes/serverbox.piggy.toml',
    'themes/serverbox.pride.toml',
    'icons/serverbox.devicons.toml'
  ];

  private static async download(url: string): Promise<string> {
    const req = http.createHttp();
    try {
      const res: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 15000
      });
      const text: string = typeof res.result === 'string' ? res.result as string : '';
      if (res.responseCode < 200 || res.responseCode >= 300 || text.length === 0) {
        return '';
      }
      return text;
    } catch (err) {
      return '';
    } finally {
      req.destroy();
    }
  }

  private static write(context: common.UIAbilityContext, rel: string, text: string): void {
    const dir: string = context.filesDir + '/store_cloud';
    fs.mkdirSync(dir, true);
    const path: string = dir + '/' + rel;
    const parent: string = path.substring(0, path.lastIndexOf('/'));
    fs.mkdirSync(parent, true);
    const file = fs.openSync(path,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
    fs.writeSync(file.fd, text);
    fs.closeSync(file);
  }

  static cachedPath(context: common.UIAbilityContext, rel: string): string {
    return context.filesDir + '/store_cloud/' + rel;
  }

  static hasCache(context: common.UIAbilityContext, rel: string): boolean {
    return fs.accessSync(ThemeCloudSync.cachedPath(context, rel));
  }

  static async sync(context: common.UIAbilityContext): Promise<number> {
    let count = 0;
    for (const rel of ThemeCloudSync.files) {
      const text: string = await ThemeCloudSync.download(ThemeCloudSync.base + '/' + rel);
      if (text.length === 0) {
        continue;
      }
      try {
        ThemeCloudSync.write(context, rel, text);
        count++;
      } catch (err) {
      }
    }
    if (count > 0) {
      await AppStore.putString('themeSyncTime', Date.now().toString());
    }
    return count;
  }

  static async syncTimeText(): Promise<string> {
    const raw: string = await AppStore.getString('themeSyncTime', '');
    if (raw.length === 0) {
      return I18n.t('notSynced');
    }
    const t: number = Number.parseInt(raw);
    if (Number.isNaN(t)) {
      return I18n.t('notSynced');
    }
    const minutes: number = Math.floor((Date.now() - t) / 60000);
    if (minutes < 1) {
      return I18n.t('justUpdated');
    }
    if (minutes < 60) {
      return I18n.t('minutesAgoUpdated').replace('{0}', minutes.toString());
    }
    const hours: number = Math.floor(minutes / 60);
    if (hours < 24) {
      return I18n.t('hoursAgoUpdated').replace('{0}', hours.toString());
    }
    return I18n.t('daysAgoUpdated').replace('{0}', Math.floor(hours / 24).toString());
  }
}
