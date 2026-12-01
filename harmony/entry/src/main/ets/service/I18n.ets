import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'I18n';
const DOMAIN: number = 0x0000;

export class I18n {
  private static packs: Record<string, Record<string, string>> = {};
  private static loaded: boolean = false;

  static readonly LOCALES: string[] = ['de', 'en', 'es', 'fr', 'id', 'it', 'ja', 'ko',
    'nl', 'pt', 'ru', 'tr', 'uk', 'zh-CN', 'zh-TW'];

  static readonly LOCALE_LABELS: string[] = ['Deutsch', 'English', 'Español', 'Français',
    'Bahasa Indonesia', 'Italiano', '日本語', '한국어', 'Nederlands', 'Português', 'Русский',
    'Türkçe', 'Українська', '简体中文', '繁體中文'];

  static init(context: common.UIAbilityContext): void {
    if (I18n.loaded) {
      return;
    }
    for (const locale of I18n.LOCALES) {
      try {
        const data: Uint8Array = context.resourceManager.getRawFileContentSync('i18n/' + locale + '.json');
        const text: string = util.TextDecoder.create('utf-8').decodeToString(data);
        const parsed = JSON.parse(text) as Record<string, string>;
        I18n.packs[locale] = parsed;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'load pack %{public}s failed', locale);
      }
    }
    I18n.loaded = true;
  }

  static normalize(lang: string): string {
    if (lang === 'system') {
      return 'system';
    }
    if (lang === 'zh') {
      return 'zh-CN';
    }
    return I18n.LOCALES.indexOf(lang) >= 0 ? lang : 'en';
  }

  static systemLocale(): string {
    const lang: string = (AppStorage.get<string>('systemLanguage') ?? '').toLowerCase();
    const region: string = (AppStorage.get<string>('systemRegion') ?? '').toUpperCase();
    if (lang === 'zh' || lang.startsWith('zh-')) {
      const traditional: boolean = lang.indexOf('hant') >= 0 ||
        lang.indexOf('-tw') >= 0 || lang.indexOf('-hk') >= 0 || lang.indexOf('-mo') >= 0 ||
        region === 'TW' || region === 'HK' || region === 'MO';
      return traditional ? 'zh-TW' : 'zh-CN';
    }
    if (I18n.LOCALES.indexOf(lang) >= 0) {
      return lang;
    }
    const base: string = lang.split('-')[0];
    if (I18n.LOCALES.indexOf(base) >= 0) {
      return base;
    }
    return region === 'CN' ? 'zh-CN' : 'en';
  }

  static lang(): string {
    const v: string = AppStorage.get<string>('appLanguage') ?? 'system';
    if (v === 'system') {
      return I18n.systemLocale();
    }
    return I18n.normalize(v);
  }

  static t(key: string): string {
    const active: Record<string, string> | undefined = I18n.packs[I18n.lang()];
    if (active !== undefined && active[key] !== undefined) {
      return active[key];
    }
    const en: Record<string, string> | undefined = I18n.packs['en'];
    if (en !== undefined && en[key] !== undefined) {
      return en[key];
    }
    const zhCn: Record<string, string> | undefined = I18n.packs['zh-CN'];
    if (zhCn !== undefined && zhCn[key] !== undefined) {
      return zhCn[key];
    }
    return key;
  }

  static apply(lang: string): void {
    const v: string = I18n.normalize(lang);
    AppStorage.setOrCreate('appLanguage', v);
    AppStorage.setOrCreate('langEpoch', Date.now());
  }
}
