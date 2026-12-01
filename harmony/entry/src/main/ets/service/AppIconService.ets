import { appInfoManager } from '@kit.AppGalleryKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { I18n } from './I18n';

export class AppIconInfo {
  iconId: string = '';
  iconUrl: string = '';
  enabled: boolean = false;
}

export class AppIconService {
  static async query(): Promise<AppIconInfo[]> {
    const out: AppIconInfo[] = [];
    try {
      const list = await appInfoManager.queryDynamicIcons();
      for (const item of list) {
        const info = new AppIconInfo();
        info.iconId = item.iconId;
        info.iconUrl = item.iconUrl;
        info.enabled = item.enabled;
        out.push(info);
      }
    } catch (err) {
      const e = err as BusinessError;
      return out;
    }
    return out;
  }

  static async select(iconId: string): Promise<string> {
    try {
      await appInfoManager.selectDynamicIcon(iconId);
      return '';
    } catch (err) {
      const e = err as BusinessError;
      return e.message.length > 0 ? e.message : I18n.t('switchFailed');
    }
  }

  static async reset(): Promise<string> {
    try {
      await appInfoManager.disableDynamicIcon();
      return '';
    } catch (err) {
      const e = err as BusinessError;
      return e.message.length > 0 ? e.message : I18n.t('restoreIconFailed');
    }
  }
}
