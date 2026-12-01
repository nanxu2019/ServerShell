import { promptAction } from '@kit.ArkUI';
import userAuth from '@ohos.userIAM.userAuth';
import { picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import fs from '@ohos.file.fs';
import { AppStore } from '../store/AppStore';
import { ThemeDef, IconPackDef, ThemeUtil } from '../service/ThemeUtil';
import { ThemeOnlineStore } from '../service/ThemeOnlineStore';
import { ThemeTokens } from '../service/ThemeTokens';
import { AppFont } from '../service/AppFont';
import { FontLibrary, ImportedFont } from '../service/FontLibrary';
import { I18n } from '../service/I18n';
import { ThemeIcon } from './ThemeIcon';
import { ThemeBackdrop } from './ThemeBackdrop';
import { ThemeColor } from '../service/ThemeColor';
import { TERM_KEY_KEYS } from './TerminalPage';
import { BackIntercept } from '../service/BackIntercept';
import { KeyBindings, KbCommandDef, KB_COMMANDS } from '../service/KeyBindings';

const SHORTCUT_KEYS: string[] = [
  'terminal', 'file', 'docker', 'process', 'snippet', 'services',
  'ports', 'power', 'users', 'cron', 'desktop', 'firewall', 'storage', 'share'
];

const HOME_TAB_KEYS: string[] = ['server', 'terminal', 'file', 'snippet', 'settings'];
const DEFAULT_BAR_TABS: string[] = ['server', 'terminal', 'file'];

const SEP_KEY = '__sep__';

@Component
export struct SettingsHomePage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  onSelect: (route: string) => void = (route: string) => {
  };
  @State keyword: string = '';
  @State searchActive: boolean = false;
  @State language: string = 'zh';
  @StorageProp('kbFocusSearch') @Watch('onKbFocusSearch') kbFocusSearch: number = 0;

  private onKbFocusSearch(): void {
    if (this.kbFocusSearch <= 0) {
      return;
    }
    if (!this.searchActive) {
      this.searchActive = true;
    }
    setTimeout(() => {
      try {
        this.getUIContext().getFocusController().requestFocus('settings_search_input');
      } catch (err) {
      }
    }, 120);
  }

  aboutToAppear(): void {
    const cached: string = AppStorage.get<string>('appLanguage') ?? '';
    if (cached.length > 0) {
      this.language = cached;
    }
    AppStore.getLanguage().then((v: string) => {
      this.language = v;
      AppStorage.setOrCreate('appLanguage', v);
    });
  }

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  private category(key: string, icon: string, title: string): string {
    const label: string = this.t(title);
    if (this.keyword.trim().length === 0) return label;
    return label.toLowerCase().indexOf(this.keyword.trim().toLowerCase()) >= 0 ||
      key.toLowerCase().indexOf(this.keyword.trim().toLowerCase()) >= 0 ? label : '';
  }

  @Builder
  row(key: string, icon: string, title: string) {
    if (this.category(key, icon, title).length > 0) {
      Row() {
      ThemeIcon({ iconKey: icon, iconSize: 18 })
        .width(40)
      Text(this.t(title)).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(15)
        .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18 })
    }
    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .onClick(() => { this.onSelect(key); })
    }
  }

  build() {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36)
        Text(this.t('settings')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .layoutWeight(1)
        Text(this.t('logs')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('primary'))
      }
      .padding({ left: 12, right: 16, top: 10, bottom: 8 })
      .width('100%')

      TextInput({ text: this.keyword, placeholder: this.t('searchSettings') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .id('settings_search_input')
        .focusable(this.searchActive)
        .height(38)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .margin({ left: 16, right: 16, bottom: 10 })
        .onChange((v: string) => { this.keyword = v; })
        .onClick(() => {
          if (!this.searchActive) {
            this.searchActive = true;
            setTimeout(() => {
              try {
                this.getUIContext().getFocusController().requestFocus('settings_search_input');
              } catch (err) {
              }
            }, 50);
          }
        })
        .onBlur(() => {
          if (this.keyword.trim().length === 0) {
            this.searchActive = false;
          }
        })

      Scroll() {
        Column({ space: 8 }) {
          this.row('app', 'nav.settings', 'apps')
          this.row('ai', 'tab.snippet', 'ai')
          this.row('server', 'nav.folder', 'servers')
          this.row('terminal', 'nav.terminal', 'terminal')
          this.row('file', 'tab.file', 'files')
          this.row('container', 'tab.virt', 'containers')
          this.row('backup', 'nav.cloud', 'backup')
          this.row('privatekey', 'nav.key', 'privateKeys')
          this.row('bmc', 'nav.desktop', 'bmcAccount')
          this.row('about', 'nav.info', 'about')
        }
        .padding({ left: 16, right: 16, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}

@Component
export struct SettingsAppPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  onBack: () => void = () => {
  };
  onOpenStore: () => void = () => {
  };
  @State tab: string = 'general';
  @State language: string = 'zh';
  @State uiCollapse: boolean = true;
  @State checkUpdate: boolean = true;
  @State preRelease: boolean = false;
  @State biometric: boolean = false;
  @State delaySeconds: number = 0;
  @State keepAlive: boolean = true;
  @State backgroundRun: boolean = true;
  @State reduceAnimation: boolean = false;
  @State themeMode: string = 'auto';
  @State themeSeed: string = ThemeColor.token('primary');
  @State themeScheme: string = 'default';
  @State iconPack: string = 'Devicons';
  @State uiFont: string = '系统';
  @State showInstallTheme: boolean = false;
  @State installSource: string = '';
  @State installValue: string = '';
  @State shortcutSearch: string = '';
  @State shortcutGroupExpanded: boolean = false;
  @State serverOrder: string[] = SHORTCUT_KEYS;
  @State shortcutDisabled: string[] = [];
  @State termGroupExpanded: boolean = false;
  @State termKeyOrder: string[] = TERM_KEY_KEYS;
  @State termKeyDisabled: string[] = [];
  @State themes: ThemeDef[] = [];
  @State iconPacks: IconPackDef[] = [];
  @State showStore: boolean = false;
  @State storeTab: string = 'theme';
  @State showImport: boolean = false;
  @State importKind: string = 'theme';
  @State importSource: string = 'url';
  @State importText: string = '';
  @State showAppHelp: boolean = false;
  @State appHelpTitle: string = '';
  @State appHelpText: string = '';
  @State showSeedPicker: boolean = false;
  @State seedR: number = 194;
  @State seedG: number = 24;
  @State seedB: number = 91;
  @State seedFollowSystem: boolean = false;
  @State privacyHideNames: boolean = false;
  @State privacyBlur: boolean = false;
  @State homeDense: boolean = false;
  @State serverConnBadge: boolean = false;
  @State homeTabEnabled: string[] = ['server', 'terminal', 'file', 'snippet', 'settings'];
  @State homeTabDisabled: string[] = [];
  @State fullScreen: boolean = false;
  @State fullScreenJitter: boolean = true;
  @State mirrorEnabled: boolean = false;
  @State mirrorUrl: string = '';
  @State mirrorCustom: string = '';
  @State mirrorInput: string = '';
  @State mirrorTesting: boolean = false;
  @State mirrorCustomExpanded: boolean = false;
  @State mirrorPickerExpanded: boolean = false;
  @State githubTokenSet: boolean = false;
  @State tokenInput: string = '';
  @State showTokenDialog: boolean = false;
  @State importedFonts: ImportedFont[] = [];
  @State showSheet: boolean = false;
  @State sheetKind: string = '';
  @StorageProp('kbEpoch') kbEpoch: number = 0;
  @State kbOnlyModified: boolean = false;
  @State kbRecorderCmd: string = '';
  @State kbRecorderChord: string = '';
  @State showKbRecorder: boolean = false;
  @State kbRecorderFocused: boolean = false;
  @StorageProp('themeTokens') themeTokensJson: string = '';
  @StorageProp('themeMode') themeModeToken: string = 'auto';
  @StorageProp('uiFont') uiFontToken: string = '系统';

  aboutToAppear(): void {
    AppStore.getLanguage().then((v: string) => { this.language = v; });
    AppStore.getUiCollapse().then((v: boolean) => { this.uiCollapse = v; });
    AppStore.getBiometricEnabled().then((v: boolean) => { this.biometric = v; });
    AppStore.getDelaySeconds().then((v: number) => { this.delaySeconds = v; });
    AppStore.getKeepAliveInBackground().then((v: boolean) => { this.keepAlive = v; });
    AppStore.getBackgroundRun().then((v: boolean) => { this.backgroundRun = v; });
    AppStore.getReduceAnimation().then((v: boolean) => { this.reduceAnimation = v; });
    AppStore.getThemeMode().then((v: string) => { this.themeMode = v; });
    AppStore.getThemeSeed().then((v: string) => { this.themeSeed = v; });
    AppStore.getThemeScheme().then((v: string) => { this.themeScheme = v; });
    AppStore.getIconPack().then((v: string) => { this.iconPack = v; });
    this.uiFont = AppStorage.get<string>('uiFont') ?? '系统';
    AppStore.getUiFont().then((v: string) => { this.uiFont = v; });
    FontLibrary.list().then((v: ImportedFont[]) => { this.importedFonts = v; });
    ThemeUtil.loadThemes().then((v: ThemeDef[]) => {
      this.themes = v;
    });
    ThemeUtil.loadIconPacks().then((v: IconPackDef[]) => {
      const installed: IconPackDef[] = [];
      for (const p of v) {
        if (p.icons.length > 0) {
          installed.push(p);
        }
      }
      this.iconPacks = installed;
    });
    AppStore.getBool('privacyHideNames', false).then((v: boolean) => { this.privacyHideNames = v; });
    AppStore.getBool('privacyBlur', false).then((v: boolean) => { this.privacyBlur = v; });
    AppStore.getBool('homeDense', false).then((v: boolean) => { this.homeDense = v; });
    AppStore.getBool('serverConnBadge', false).then((v: boolean) => { this.serverConnBadge = v; });
    AppStore.getBool('fullScreen', false).then((v: boolean) => {
      this.fullScreen = v;
      AppStorage.setOrCreate('fullScreen', v);
    });
    AppStore.getBool('fullScreenJitter', true).then((v: boolean) => { this.fullScreenJitter = v; });
    this.loadHomeTabs();
    AppStore.getBool('githubMirrorEnabled', false).then((v: boolean) => { this.mirrorEnabled = v; });
    AppStore.getString('githubMirrorUrl', '').then((v: string) => { this.mirrorUrl = v; });
    AppStore.getString('githubMirrorCustom', '').then((v: string) => {
      this.mirrorCustom = v;
      this.mirrorInput = v;
    });
    AppStore.getString('githubToken', '').then((v: string) => { this.githubTokenSet = v.trim().length > 0; });
    this.loadServerOrder();
    this.loadTermKeyOrder();
    KeyBindings.load();
    BackIntercept.register('settingsApp', (): boolean => { return this.handleBack(); });
  }

  private handleBack(): boolean {
    if (this.showKbRecorder) {
      this.showKbRecorder = false;
      return true;
    }
    if (this.showSeedPicker) {
      this.showSeedPicker = false;
      return true;
    }
    if (this.showAppHelp) {
      this.showAppHelp = false;
      return true;
    }
    if (this.showStore) {
      this.showStore = false;
      return true;
    }
    if (this.showTokenDialog) {
      this.showTokenDialog = false;
      return true;
    }
    if (this.showImport) {
      this.showImport = false;
      return true;
    }
    if (this.showSheet) {
      this.showSheet = false;
      return true;
    }
    return false;
  }

  aboutToDisappear(): void {
    BackIntercept.unregister('settingsApp');
  }

  private openImport(kind: string): void {
    this.importKind = kind;
    const title: string = kind === 'theme' ? this.t('installTheme')
      : (kind === 'icon' ? this.t('installIconPack') : this.t('installFont'));
    this.getUIContext().getPromptAction().showActionMenu({
      title: title,
      buttons: [
        { text: this.t('importFromFile'), color: ThemeColor.menuColor() },
        { text: this.t('importFromUrl'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.pickImportFile(kind);
      } else {
        this.importSource = 'url';
        this.importText = '';
        this.showImport = true;
      }
    });
  }

  private async pickImportFile(kind: string): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const pickerInst = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await pickerInst.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      if (kind === 'font') {
        const font: ImportedFont | null = await FontLibrary.importFromUri(ctx, uris[0]);
        if (font === null) {
          this.getUIContext().getPromptAction().showToast({ message: this.t('fontInvalidOrUnsupported') });
          return;
        }
        this.importedFonts = await FontLibrary.list();
        this.useImportedFont(font);
        return;
      }
      const file: fs.File = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = fs.statSync(file.fd);
      const buf = new ArrayBuffer(stat.size);
      const n = fs.readSync(file.fd, buf);
      fs.closeSync(file);
      const text = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buf.slice(0, n)));
      this.applyImport(kind, text);
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('readFileFailed') });
    }
  }

  private applyImport(kind: string, text: string): void {
    if (kind === 'theme') {
      const imported = ThemeUtil.parseTheme(text);
      if (imported.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('themeJsonInvalid') });
        return;
      }
      const next: ThemeDef[] = [];
      for (const t of this.themes) {
        next.push(t);
      }
      for (const t of imported) {
        next.push(t);
      }
      this.themes = next;
      ThemeUtil.saveThemes(next);
      this.getUIContext().getPromptAction().showToast({ message: this.t('themeImportedOk') });
    } else {
      const pack = ThemeUtil.parseIconPack(text);
      if (pack === null) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('iconPackJsonInvalid') });
        return;
      }
      const next: IconPackDef[] = [];
      for (const p of this.iconPacks) {
        next.push(p);
      }
      next.push(pack);
      this.iconPacks = next;
      ThemeUtil.saveIconPacks(next);
      ThemeUtil.applyIconPack(pack);
      this.getUIContext().getPromptAction().showToast({ message: this.t('iconPackImportedOk') });
    }
  }

  private applyUrlImport(): void {
    const url = this.importText.trim();
    if (url.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('enterUrlFirst') });
      return;
    }
    const kind = this.importKind;
    if (kind === 'font') {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      FontLibrary.importFromUrl(ctx, url).then((font: ImportedFont | null) => {
        if (font === null) {
          this.getUIContext().getPromptAction().showToast({ message: this.t('fontDownloadFailed') });
          return;
        }
        this.showImport = false;
        this.useImportedFont(font);
      });
      return;
    }
    const req = http.createHttp();
    req.request(url, {
      method: http.RequestMethod.GET,
      connectTimeout: 10000,
      readTimeout: 15000
    }).then((res: http.HttpResponse) => {
      const text: string = typeof res.result === 'string' ? res.result as string : '';
      req.destroy();
      if (text.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('downloadFailed') });
        return;
      }
      this.applyImport(kind, text);
      this.showImport = false;
    }).catch(() => {
      req.destroy();
      this.getUIContext().getPromptAction().showToast({ message: this.t('downloadFailed') });
    });
  }

  private applyThemeDef(t: ThemeDef): void {
    ThemeUtil.applyTheme(t);
    this.themeSeed = t.seed;
    this.themeScheme = t.scheme;
    this.showStore = false;
    if (t.tokensJson.length > 0) {
      const tokens = ThemeTokens.fromJson(t.tokensJson);
      if (tokens !== null) {
        this.themeMode = tokens.mode;
      }
    }
  }

  private deleteTheme(index: number): void {
    const next: ThemeDef[] = [];
    for (let i = 0; i < this.themes.length; i++) {
      if (i !== index) {
        next.push(this.themes[i]);
      }
    }
    this.themes = next;
    ThemeUtil.saveThemes(next);
  }

  private deleteIconPack(index: number): void {
    const next: IconPackDef[] = [];
    for (let i = 0; i < this.iconPacks.length; i++) {
      if (i !== index) {
        next.push(this.iconPacks[i]);
      }
    }
    this.iconPacks = next;
    ThemeUtil.saveIconPacks(next);
  }

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  private loadServerOrder(): void {
    AppStore.getString('serverShortcutOrder', JSON.stringify(SHORTCUT_KEYS)).then((v: string) => {
      let enabled: string[] = [];
      let ok: boolean = false;
      try {
        const parsed = JSON.parse(v) as string[];
        if (Array.isArray(parsed)) {
          enabled = parsed;
          ok = true;
        }
      } catch (err) {
        ok = false;
      }
      if (!ok) {
        return;
      }
      const valid: string[] = [];
      for (const k of enabled) {
        if (SHORTCUT_KEYS.indexOf(k) >= 0 && valid.indexOf(k) < 0) {
          valid.push(k);
        }
      }
      const disabled: string[] = [];
      for (const k of SHORTCUT_KEYS) {
        if (valid.indexOf(k) < 0) {
          disabled.push(k);
        }
      }
      this.serverOrder = valid;
      this.shortcutDisabled = disabled;
    });
  }

  private saveServerOrder(): void {
    AppStore.putString('serverShortcutOrder', JSON.stringify(this.serverOrder));
  }

  private shortcutItems(): string[] {
    const out: string[] = [];
    for (const k of this.serverOrder) {
      if (SHORTCUT_KEYS.indexOf(k) >= 0) {
        out.push(k);
      }
    }
    for (const k of this.shortcutDisabled) {
      if (SHORTCUT_KEYS.indexOf(k) >= 0 && out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    for (const k of SHORTCUT_KEYS) {
      if (out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    if (this.shortcutDisabled.length === 0 && out.length > 0) {
      out.push(SEP_KEY);
    }
    return out;
  }

  private moveServerShortcutTo(from: number, to: number): void {
    const items: string[] = this.shortcutItems();
    if (from < 0 || from >= items.length) {
      return;
    }
    const moved: string = items[from];
    if (moved === SEP_KEY) {
      return;
    }
    const enabledCount: number = this.serverOrder.length;
    items.splice(from, 1);
    const boundary: number = from < enabledCount ? enabledCount - 1 : enabledCount;
    let target: number = to;
    if (target < 0) {
      target = 0;
    }
    items.splice(target, 0, moved);
    const newBoundary: number = target <= boundary ? boundary + 1 : boundary;
    const nextEnabled: string[] = [];
    const nextDisabled: string[] = [];
    for (let i = 0; i < items.length; i++) {
      if (items[i] === SEP_KEY) {
        continue;
      }
      if (i < newBoundary) {
        nextEnabled.push(items[i]);
      } else {
        nextDisabled.push(items[i]);
      }
    }
    this.serverOrder = nextEnabled;
    this.shortcutDisabled = nextDisabled;
    this.saveServerOrder();
  }

  private resetServerOrder(): void {
    const next: string[] = [];
    for (const k of SHORTCUT_KEYS) {
      next.push(k);
    }
    this.serverOrder = next;
    this.shortcutDisabled = [];
    this.saveServerOrder();
  }

  private shortcutLabelOf(key: string): string {
    if (key === 'terminal') return '终端';
    if (key === 'file') return '文件';
    if (key === 'docker') return '容器';
    if (key === 'process') return '进程';
    if (key === 'snippet') return '代码片段';
    if (key === 'services') return '服务';
    if (key === 'ports') return '端口映射';
    if (key === 'power') return '电源';
    if (key === 'users') return '用户';
    if (key === 'cron') return '计划任务';
    if (key === 'desktop') return '远程桌面';
    if (key === 'firewall') return '防火墙';
    if (key === 'storage') return '存储';
    if (key === 'share') return '分享';
    return '';
  }

  private shortcutIconOf(key: string): string {
    if (key === 'terminal') return 'nav.terminal';
    if (key === 'file') return 'tab.file';
    if (key === 'docker') return 'key.docker';
    if (key === 'process') return 'nav.process';
    if (key === 'snippet') return 'tab.snippet';
    if (key === 'services') return 'key.services';
    if (key === 'ports') return 'key.ports';
    if (key === 'power') return 'nav.power';
    if (key === 'users') return 'nav.users';
    if (key === 'cron') return 'nav.schedule';
    if (key === 'desktop') return 'tab.remoteDesktop';
    if (key === 'firewall') return 'nav.privacy';
    if (key === 'storage') return 'key.storage';
    if (key === 'share') return 'key.share';
    return 'nav.more';
  }

  private filteredServerKeys(): string[] {
    const keyword = this.shortcutSearch.trim().toLowerCase();
    const out: string[] = [];
    for (const key of this.serverOrder) {
      if (SHORTCUT_KEYS.indexOf(key) < 0) {
        continue;
      }
      if (keyword.length === 0 || this.shortcutLabelOf(key).toLowerCase().indexOf(keyword) >= 0) {
        out.push(key);
      }
    }
    for (const key of SHORTCUT_KEYS) {
      if (this.serverOrder.indexOf(key) >= 0) {
        continue;
      }
      if (keyword.length === 0 || this.shortcutLabelOf(key).toLowerCase().indexOf(keyword) >= 0) {
        out.push(key);
      }
    }
    return out;
  }

  private loadTermKeyOrder(): void {
    AppStore.getString('terminalKeyOrder', JSON.stringify(TERM_KEY_KEYS)).then((v: string) => {
      let enabled: string[] = [];
      let ok: boolean = false;
      try {
        const parsed = JSON.parse(v) as string[];
        if (Array.isArray(parsed)) {
          enabled = parsed;
          ok = true;
        }
      } catch (err) {
        ok = false;
      }
      if (!ok) {
        return;
      }
      const valid: string[] = [];
      for (const k of enabled) {
        if (TERM_KEY_KEYS.indexOf(k) >= 0 && valid.indexOf(k) < 0) {
          valid.push(k);
        }
      }
      const disabled: string[] = [];
      for (const k of TERM_KEY_KEYS) {
        if (valid.indexOf(k) < 0) {
          disabled.push(k);
        }
      }
      this.termKeyOrder = valid;
      this.termKeyDisabled = disabled;
    });
  }

  private saveTermKeyOrder(): void {
    AppStore.putString('terminalKeyOrder', JSON.stringify(this.termKeyOrder));
    AppStorage.setOrCreate('termKeysEpoch', Date.now());
  }

  private termKeyItems(): string[] {
    const out: string[] = [];
    for (const k of this.termKeyOrder) {
      if (TERM_KEY_KEYS.indexOf(k) >= 0) {
        out.push(k);
      }
    }
    for (const k of this.termKeyDisabled) {
      if (TERM_KEY_KEYS.indexOf(k) >= 0 && out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    for (const k of TERM_KEY_KEYS) {
      if (out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    if (this.termKeyDisabled.length === 0 && out.length > 0) {
      out.push(SEP_KEY);
    }
    return out;
  }

  private moveTermKeyTo(from: number, to: number): void {
    const items: string[] = this.termKeyItems();
    if (from < 0 || from >= items.length) {
      return;
    }
    const moved: string = items[from];
    if (moved === SEP_KEY) {
      return;
    }
    const enabledCount: number = this.termKeyOrder.length;
    items.splice(from, 1);
    const boundary: number = from < enabledCount ? enabledCount - 1 : enabledCount;
    let target: number = to;
    if (target < 0) {
      target = 0;
    }
    items.splice(target, 0, moved);
    const newBoundary: number = target <= boundary ? boundary + 1 : boundary;
    const nextEnabled: string[] = [];
    const nextDisabled: string[] = [];
    for (let i = 0; i < items.length; i++) {
      if (items[i] === SEP_KEY) {
        continue;
      }
      if (i < newBoundary) {
        nextEnabled.push(items[i]);
      } else {
        nextDisabled.push(items[i]);
      }
    }
    this.termKeyOrder = nextEnabled;
    this.termKeyDisabled = nextDisabled;
    this.saveTermKeyOrder();
  }

  private resetTermKeyOrder(): void {
    const next: string[] = [];
    for (const k of TERM_KEY_KEYS) {
      next.push(k);
    }
    this.termKeyOrder = next;
    this.termKeyDisabled = [];
    this.saveTermKeyOrder();
  }

  private termKeyLabelOf(key: string): string {
    if (key === 'esc') return 'Esc';
    if (key === 'alt') return 'Alt';
    if (key === 'home') return 'Home';
    if (key === 'up') return '↑';
    if (key === 'end') return 'End';
    if (key === 'pgup') return 'PgUp';
    if (key === 'tab') return 'Tab';
    if (key === 'shift') return 'Shift';
    if (key === 'ctrl') return 'Ctrl';
    if (key === 'left') return '←';
    if (key === 'down') return '↓';
    if (key === 'right') return '→';
    if (key === 'pgdn') return 'PgDn';
    return '键盘';
  }

  private termKeyDescOf(key: string): string {
    if (key === 'esc') return '发送 ESC 序列';
    if (key === 'alt') return '开启或关闭 Alt 组合前缀';
    if (key === 'home') return '光标移到行首';
    if (key === 'up') return '发送上方向键';
    if (key === 'end') return '光标移到行尾';
    if (key === 'pgup') return '向上翻页';
    if (key === 'tab') return '发送制表符';
    if (key === 'shift') return '开启或关闭 Shift 组合';
    if (key === 'ctrl') return '开启或关闭 Ctrl 组合';
    if (key === 'left') return '发送左方向键';
    if (key === 'down') return '发送下方向键';
    if (key === 'right') return '发送右方向键';
    if (key === 'pgdn') return '向下翻页';
    return '显示或隐藏按键条';
  }

  private filteredTermKeys(): string[] {
    const keyword = this.shortcutSearch.trim().toLowerCase();
    const out: string[] = [];
    for (const key of this.termKeyOrder) {
      if (keyword.length === 0 || this.termKeyLabelOf(key).toLowerCase().indexOf(keyword) >= 0 ||
        this.termKeyDescOf(key).toLowerCase().indexOf(keyword) >= 0) {
        out.push(key);
      }
    }
    for (const key of TERM_KEY_KEYS) {
      if (this.termKeyOrder.indexOf(key) >= 0) {
        continue;
      }
      if (keyword.length === 0 || this.termKeyLabelOf(key).toLowerCase().indexOf(keyword) >= 0 ||
        this.termKeyDescOf(key).toLowerCase().indexOf(keyword) >= 0) {
        out.push(key);
      }
    }
    return out;
  }

  private async toggleBiometric(next: boolean): Promise<void> {
    if (!next) {
      this.biometric = false;
      await AppStore.setBiometricEnabled(false);
      this.getUIContext().getPromptAction().showToast({ message: this.t('biometricDisabled') });
      return;
    }
    try {
      userAuth.getAvailableStatus(userAuth.UserAuthType.FACE, userAuth.AuthTrustLevel.ATL1);
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('biometricUnsupported') });
      return;
    }
    const authParam: userAuth.AuthParam = {
      challenge: new Uint8Array(0),
      authType: [userAuth.UserAuthType.FACE],
      authTrustLevel: userAuth.AuthTrustLevel.ATL1
    };
    const widgetParam: userAuth.WidgetParam = {
      title: this.t('enableBiometric')
    };
    const instance = userAuth.getUserAuthInstance(authParam, widgetParam);
    instance.on('result', {
      onResult: (result: userAuth.UserAuthResult) => {
        if (result.result === 12500000) {
          this.biometric = true;
          AppStore.setBiometricEnabled(true);
          this.getUIContext().getPromptAction().showToast({ message: this.t('biometricEnabled') });
        } else {
          this.biometric = false;
          AppStore.setBiometricEnabled(false);
          this.getUIContext().getPromptAction().showToast({ message: this.t('biometricNotCompleted') });
        }
      }
    });
    instance.start();
  }

  private languageOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    options.push({ value: this.t('followSystem') });
    for (const label of I18n.LOCALE_LABELS) {
      options.push({ value: label });
    }
    return options;
  }

  private languageIndex(): number {
    if (this.language === 'system') {
      return 0;
    }
    const normalized: string = I18n.normalize(this.language);
    const idx: number = I18n.LOCALES.indexOf(normalized);
    return idx >= 0 ? idx + 1 : 0;
  }

  private languageLabel(): string {
    const idx: number = this.languageIndex();
    return idx === 0 ? this.t('followSystem') : I18n.LOCALE_LABELS[idx - 1];
  }

  private onLanguageSelect(index: number): void {
    const lang: string = index === 0 ? 'system' : I18n.LOCALES[index - 1];
    this.language = lang;
    AppStore.setLanguage(lang);
    I18n.apply(lang);
  }

  private async resetSettings(): Promise<void> {
    await AppStore.setLanguage('system');
    await AppStore.setUiCollapse(true);
    await AppStore.setBiometricEnabled(false);
    await AppStore.setDelaySeconds(0);
    await AppStore.setKeepAliveInBackground(true);
    await AppStore.setBackgroundRun(true);
    await AppStore.setReduceAnimation(false);
    await AppStore.setThemeMode('auto');
    await AppStore.setThemeSeed(ThemeColor.token('primary'));
    await AppStore.setThemeScheme('default');
    await AppStore.setIconPack('Devicons');
    await AppStore.setUiFont('系统');
    this.getUIContext().getPromptAction().showToast({ message: this.t('settingsReset') });
    this.aboutToAppear();
  }

  build() {
    Stack() {
    ThemeBackdrop()
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36)
          .onClick(() => { this.onBack(); })
        Text(this.tab === 'appearance' ? this.t('appearance') :
          (this.tab === 'privacy' ? this.t('privacy') :
            (this.tab === 'home' ? this.t('homeTags') :
              (this.tab === 'fullscreen' ? this.t('fullscreen') : this.t('apps'))))).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .layoutWeight(1)
        Text(this.t('logs')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('primary'))
      }
      .padding({ left: 12, right: 16, top: 10, bottom: 8 })
      .width('100%')

      Scroll() {
        Column() {
          if (this.tab === 'general') {
            this.generalPage()
          } else if (this.tab === 'appearance') {
            this.appearancePage()          } else if (this.tab === 'privacy') {
            this.privacyPage()
          } else if (this.tab === 'home') {
            this.homePage()
          } else if (this.tab === 'shortcut') {
            this.shortcutPage()
          } else if (this.tab === 'fullscreen') {
            this.fullscreenPage()
          } else {
            this.generalPage()
          }
        }
        .padding({ left: 16, right: 16, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
      .bindSheet($$this.showKbRecorder, this.kbRecorderSheet(), {
        detents: [SheetSize.MEDIUM],
        dragBar: true,
        onDisappear: () => {
          KeyBindings.clearModifiers();
        }
      })

      Row({ space: 1 }) {
        this.tabButton('nav.settings', 'general', 'general')
        this.tabButton('nav.tune', 'appearance', 'appearance')
        this.tabButton('nav.privacy', 'privacy', 'privacy')
        this.tabButton('nav.folder', 'homeTabs', 'home')
        this.tabButton('nav.terminal', 'shortcuts', 'shortcut')
        this.tabButton('nav.fullscreen', 'fullscreen', 'fullscreen')
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 6, bottom: 10 })
      .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.showSheet, this.sheetContent(), {
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      dragBar: true,
      onDisappear: () => {
      }
    })

    if (this.showImport) {
      Column() {
        Column() {
          Text(this.importKind === 'theme' ? this.t('installTheme')
            : (this.importKind === 'icon' ? this.t('installIconPack') : this.t('installFont')))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(20).fontWeight(FontWeight.Medium).width('100%')
          Text('URL').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 14 })
          TextInput({
            text: this.importText,
            placeholder: this.importKind === 'font' ? this.t('fontUrlHint') : 'https://…/theme.json'
          }).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(40).fontSize(13).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(10)
            .onChange((v: string) => { this.importText = v; })
          Row() {
            Button(this.t('cancel')).layoutWeight(1).height(36).backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.showImport = false; })
            Button(this.t('importAction')).layoutWeight(1).height(36).margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick(() => { this.applyUrlImport(); })
          }
          .width('100%').margin({ top: 16 })
        }
        .padding(20).width('84%').backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer'))).borderRadius(18)
      }
      .width('100%').height('100%').justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }

    if (this.showTokenDialog) {
      Column() {
        Column() {
          Text(this.t('githubToken'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(20).fontWeight(FontWeight.Medium).width('100%')
          Text(this.t('githubTokenDesc'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 10 })
          TextInput({ text: this.tokenInput, placeholder: 'ghp_… / github_pat_…' })
            .type(InputType.Password)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(40).fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10).margin({ top: 14 })
            .onChange((v: string) => { this.tokenInput = v; })
          Text(this.t('openGithubTokenPage'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12).fontColor(ThemeColor.token('primary')).margin({ top: 10 })
            .onClick(() => { this.openTokenPage(); })
          Row() {
            Button(this.t('cancel')).layoutWeight(1).height(36)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.showTokenDialog = false; })
            Button(this.t('save')).layoutWeight(1).height(36).margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick(() => { this.saveToken(); })
          }
          .width('100%').margin({ top: 16 })
        }
        .padding(20).width('84%')
        .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
        .borderRadius(18)
      }
      .width('100%').height('100%').justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }

    if (this.showStore) {
      Column() {
        Column() {
          Row() {
            Text('主题商店').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
              .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
            Text('关闭').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('primary'))
              .onClick(() => { this.showStore = false; })
          }
          .width('100%')
          Row({ space: 8 }) {
            Text('主题').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(this.storeTab === 'theme' ? ThemeColor.token('surface') : ThemeColor.token('primary'))
              .backgroundColor(this.storeTab === 'theme' ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
              .padding({ left: 12, right: 12, top: 5, bottom: 5 }).borderRadius(14)
              .onClick(() => { this.storeTab = 'theme'; })
            Text('图标包').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(this.storeTab === 'icon' ? ThemeColor.token('surface') : ThemeColor.token('primary'))
              .backgroundColor(this.storeTab === 'icon' ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
              .padding({ left: 12, right: 12, top: 5, bottom: 5 }).borderRadius(14)
              .onClick(() => { this.storeTab = 'icon'; })
          }
          .width('100%').margin({ top: 12, bottom: 10 })

          if (this.storeTab === 'theme') {
            List({ space: 8 }) {
              ForEach(this.themes, (t: ThemeDef, i: number) => {
                ListItem() {
                  Row() {
                    Column() {
                      Text(t.name).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
                      if (t.description.length > 0) {
                        Text(t.description).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10)
                          .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
                          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 2 })
                      }
                      Text(t.version + ' · ' + (t.size > 0 ? (t.size / 1024).toFixed(1) + ' KB' : t.scheme)).fontFamily(AppFont.familyName(this.uiFontGlobal))
                        .fontSize(9).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
                    }
                    .alignItems(HorizontalAlign.Start).layoutWeight(1)
                    Text('应用').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('primary'))
                      .onClick(() => { this.applyThemeDef(t); })
                    if (t.custom) {
                      ThemeIcon({ iconKey: 'nav.more', iconSize: 18 }).margin({ left: 14 })
                        .onClick(() => { this.deleteTheme(i); })
                    }
                  }
                  .padding(12).backgroundColor(this.tk('surfaceContainer', ThemeColor.token('surfaceContainerLow'))).borderRadius(12).width('100%')
                }
              }, (t: ThemeDef, i: number) => i.toString() + t.name)
            }.layoutWeight(1).width('100%')
          } else {
            List({ space: 8 }) {
              ForEach(this.iconPacks, (p: IconPackDef, i: number) => {
                ListItem() {
                  Row() {
                    Column() {
                      Text(p.name).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
                      Text(p.icons.length.toString() + ' 个图标').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
                    }
                    .alignItems(HorizontalAlign.Start).layoutWeight(1)
                    Text('应用').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('primary'))
                      .onClick(() => { ThemeUtil.applyIconPack(p); this.iconPack = p.name; })
                    if (p.custom) {
                      ThemeIcon({ iconKey: 'nav.more', iconSize: 18 }).margin({ left: 14 })
                        .onClick(() => { this.deleteIconPack(i); })
                    }
                  }
                  .padding(12).backgroundColor(this.tk('surfaceContainer', ThemeColor.token('surfaceContainerLow'))).borderRadius(12).width('100%')
                }
              }, (p: IconPackDef, i: number) => i.toString() + p.name)
            }.layoutWeight(1).width('100%')
          }
        }
        .padding(16).width('94%').height('82%')
        .backgroundColor(this.tk('surface', ThemeColor.token('surface'))).borderRadius(18)
      }
      .width('100%').height('100%').justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }

    if (this.showAppHelp) {
      Column() {
        Column() {
          Text(this.appHelpTitle).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontWeight(FontWeight.Medium).width('100%')
          Text(this.appHelpText).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 12 })
          Text('好').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).fontColor(ThemeColor.token('primary')).width('100%').textAlign(TextAlign.End)
            .margin({ top: 18 })
            .onClick(() => { this.showAppHelp = false; })
        }
        .padding(20).width('84%').backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer'))).borderRadius(18)
      }
      .width('100%').height('100%').justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }

    if (this.showSeedPicker) {
      Column() {
        Column() {
          Text(this.t('themeSeed'))
            .fontSize(20).fontWeight(FontWeight.Medium)
            .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
            .width('100%')
          Row() {
            Text(this.t('followSystem'))
              .fontSize(13)
              .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.seedFollowSystem })
              .onChange((v: boolean) => { this.seedFollowSystem = v; })
          }
          .width('100%').margin({ top: 18 })
          Row()
            .width(86).height(44)
            .borderRadius(10)
            .backgroundColor(this.seedFollowSystem
              ? ThemeColor.token('primary') : this.seedHex())
            .margin({ top: 16, bottom: 16 })
          Row() {
            ThemeIcon({ iconKey: 'nav.tune', iconSize: 14 })
              .margin({ right: 8 })
            Text(this.seedHex())
              .fontSize(14)
              .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
          }
          .width('100%').height(38).padding({ left: 12, right: 12 })
          .backgroundColor(this.tk('surfaceContainer', ThemeColor.token('surfaceContainer')))
          .borderRadius(8)
          .opacity(this.seedFollowSystem ? 0.4 : 1)
          this.seedSlider('R', this.seedR, (v: number) => { this.seedR = v; })
          this.seedSlider('G', this.seedG, (v: number) => { this.seedG = v; })
          this.seedSlider('B', this.seedB, (v: number) => { this.seedB = v; })
          Row() {
            Text(this.t('cancel'))
              .fontSize(14).fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
              .layoutWeight(1).textAlign(TextAlign.Center)
              .onClick(() => { this.showSeedPicker = false; })
            Text(this.t('ok'))
              .fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.tk('primary', ThemeColor.token('primary')))
              .layoutWeight(1).textAlign(TextAlign.Center)
              .onClick(() => { this.applySeed(); })
          }
          .width('100%').margin({ top: 10 })
        }
        .padding(22).width('86%')
        .backgroundColor(this.tk('surfaceContainerHigh', ThemeColor.token('surfaceContainer')))
        .borderRadius(18)
      }
      .width('100%').height('100%').justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tk('surface', ThemeColor.token('surface')))
  }

  @Builder
  seedSlider(label: string, value: number, onChange: (v: number) => void) {
    Row() {
      Text(label).fontSize(14).width(24)
        .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
      Slider({ value: value, min: 0, max: 255, step: 1 })
        .selectedColor(this.tk('primary', ThemeColor.token('primary')))
        .trackColor(this.tk('surfaceContainerHighest', ThemeColor.token('surfaceContainer')))
        .layoutWeight(1)
        .onChange((v: number) => { onChange(v); })
    }
    .width('100%').height(44)
  }

  @Builder
  tabButton(icon: string, label: string, key: string) {
    Column() {
      ThemeIcon({ iconKey: icon, iconSize: 18 })
      Text(this.t(label)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10)
        .fontColor(this.tab === key ? this.tk('primary', ThemeColor.token('primary')) : this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
        .fontFamily(AppFont.familyName(this.uiFontToken))
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .height(48)
    .justifyContent(FlexAlign.Center)
    .borderRadius(12)
    .backgroundColor(this.tab === key ? this.tk('primaryContainer', ThemeColor.token('primaryContainer')) : 'transparent')
    .onClick(() => { this.tab = key; })
  }

  @Builder
  section(title: string) {
    Text(this.t(title)).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(12)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width('100%')
      .margin({ top: 16, bottom: 8 })
  }

  @Builder
  toggleRow(icon: string, title: string, subtitle: string, value: boolean, action: (v: boolean) => void) {
    Row() {
      ThemeIcon({ iconKey: icon, iconSize: 18 }).width(36)
      Column() {
        Text(this.t(title)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
        if (subtitle.length > 0) {
          Text(this.t(subtitle)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: value })
        .onChange(action)
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
  }

  @Builder
  generalPage() {
    Column() {
      this.section('general')
      Column() {
        Row() {
          ThemeIcon({ iconKey: 'nav.translate', iconSize: 18 }).width(36)
          Text(this.t('language')).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        }
        .width('100%')
        Select(this.languageOptions())
          .selected(this.languageIndex())
          .value(this.languageLabel())
          .onSelect((index: number) => { this.onLanguageSelect(index); })
          .font({ size: 13 })
          .fontColor(ThemeColor.token('onSurface'))
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .height(40)
          .width('100%')
          .margin({ top: 6 })
      }
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 8 })

      this.section('system')
      this.toggleRow('nav.privacy', 'keepAwake', '', this.keepAlive,
        (v: boolean) => {
          this.keepAlive = v;
          AppStore.setKeepAliveInBackground(v);
        })
      this.toggleRow('nav.power', 'runInBackground', '',
        this.backgroundRun, (v: boolean) => {
          this.backgroundRun = v;
          AppStore.setBackgroundRun(v);
        })
      this.valueRow('nav.motion', 'reduceMotion',
        this.reduceAnimation ? 'enabled' : 'disabled')

      this.section('github')
      this.toggleRow('nav.cloud', 'githubMirror', 'mirrorToggleDesc',
        this.mirrorEnabled, (v: boolean) => {
          this.mirrorEnabled = v;
          AppStore.putBool('githubMirrorEnabled', v);
        })
      if (this.mirrorEnabled) {
        this.mirrorPicker()
      }
      Row() {
        ThemeIcon({ iconKey: 'nav.key', iconSize: 18 }).width(36)
        Column() {
          Text(this.t('githubToken'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
          Text(this.t('raiseApiRateLimit'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text(this.githubTokenSet ? this.t('configured') : this.t('notSet'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 8 })
      .onClick(() => {
        this.tokenInput = '';
        this.showTokenDialog = true;
      })

      this.section('reset')
      Row() {
        ThemeIcon({ iconKey: 'nav.discard', iconSize: 18 }).width(36)
        Column() {
          Text(this.t('clearAllPersonalization'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
          Text(this.t('resetPersonalizationDesc'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text(this.t('clear'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor('#F44336')
      }
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 8, bottom: 20 })
      .onClick(() => { this.confirmResetAll(); })
    }
    .width('100%')
  }

  @Builder
  mirrorPicker() {
    Column() {
      Row() {
        Column() {
          Text(this.t('proxyMirror'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13)
          Text(this.mirrorUrl.length > 0
            ? this.mirrorUrl.substring(this.mirrorUrl.indexOf('//') + 2)
            : this.t('noMirrorSelected'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        ThemeIcon({
          iconKey: this.mirrorPickerExpanded ? 'nav.collapse' : 'nav.expand',
          iconSize: 18
        })
      }
      .width('100%')
      .onClick(() => { this.mirrorPickerExpanded = !this.mirrorPickerExpanded; })

      if (this.mirrorPickerExpanded) {
        if (this.mirrorTesting) {
          Row() {
            LoadingProgress().width(16).height(16)
            Text(this.t('testingMirror'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ left: 8 })
          }
          .width('100%')
          .margin({ top: 6, bottom: 6 })
        }
        ForEach(ThemeOnlineStore.presetMirrors, (m: string) => {
          Row() {
            Text(m.substring(m.indexOf('//') + 2))
              .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).layoutWeight(1)
              .fontColor(this.mirrorUrl === m ? ThemeColor.token('primary') : ThemeColor.token('onSurface'))
            if (this.mirrorUrl === m) {
              Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
            }
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
          .onClick(() => { this.selectMirror(m); })
        })
        Row() {
          Text(this.t('custom'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).layoutWeight(1)
            .fontColor(this.mirrorCustom.length > 0 && this.mirrorUrl === this.mirrorCustom ?
              ThemeColor.token('primary') : ThemeColor.token('onSurface'))
          if (this.mirrorCustom.length > 0 && this.mirrorUrl === this.mirrorCustom) {
            Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
          }
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .onClick(() => { this.mirrorCustomExpanded = !this.mirrorCustomExpanded; })
        if (this.mirrorCustomExpanded ||
          (this.mirrorCustom.length > 0 && this.mirrorUrl === this.mirrorCustom)) {
          TextInput({
            text: this.mirrorInput,
            placeholder: this.t('mirrorAddressHint')
          })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(38).fontSize(12)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .margin({ top: 4 })
            .onChange((v: string) => { this.mirrorInput = v; })
          Button(this.t('verifySave'))
            .height(32).fontSize(12).width('100%')
            .backgroundColor(ThemeColor.token('primary'))
            .margin({ top: 8 })
            .onClick(() => { this.saveCustomMirror(); })
        }
      }
    }
    .padding({ left: 12, right: 12, top: 8, bottom: 12 })
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .margin({ top: 8 })
  }

  private selectMirror(mirror: string): void {
    if (this.mirrorTesting) {
      return;
    }
    this.mirrorTesting = true;
    ThemeOnlineStore.testMirror(mirror).then((ok: boolean) => {
      this.mirrorTesting = false;
      if (ok) {
        this.mirrorUrl = mirror;
        this.mirrorCustomExpanded = false;
        AppStore.putString('githubMirrorUrl', mirror);
        this.getUIContext().getPromptAction().showToast({ message: this.t('mirrorAvailable') });
      } else {
        this.alertMirrorUnavailable();
      }
    });
  }

  private saveCustomMirror(): void {
    if (this.mirrorTesting) {
      return;
    }
    const norm: string = ThemeOnlineStore.normalizeMirror(this.mirrorInput);
    if (norm.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('enterMirrorAddress') });
      return;
    }
    this.mirrorTesting = true;
    ThemeOnlineStore.testMirror(norm).then((ok: boolean) => {
      this.mirrorTesting = false;
      if (ok) {
        this.mirrorCustom = norm;
        this.mirrorUrl = norm;
        this.mirrorInput = norm;
        AppStore.putString('githubMirrorCustom', norm);
        AppStore.putString('githubMirrorUrl', norm);
        this.getUIContext().getPromptAction().showToast({ message: this.t('mirrorAvailable') });
      } else {
        this.alertMirrorUnavailable();
      }
    });
  }

  private alertMirrorUnavailable(): void {
    this.getUIContext().showAlertDialog({
      title: this.t('mirrorUnavailable'),
      message: this.t('mirrorAccessFailed'),
      confirm: {
        value: this.t('gotIt'),
        action: () => {
        }
      }
    });
  }

  private saveToken(): void {
    const token: string = this.tokenInput.trim();
    AppStore.putString('githubToken', token);
    this.githubTokenSet = token.length > 0;
    this.showTokenDialog = false;
    this.getUIContext().getPromptAction().showToast({
      message: token.length > 0 ? this.t('tokenSaved')
        : this.t('tokenCleared')
    });
  }

  private openTokenPage(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    ctx.openLink('https://github.com/settings/tokens/new?scopes=repo&description=ServerBox')
      .catch(() => {
        this.getUIContext().getPromptAction().showToast({ message: this.t('cannotOpenBrowser') });
      });
  }

  private openPrivacyPage(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    ctx.openLink('https://serverbox.lollipopkit.com/docs/privacy/')
      .catch(() => {
        this.getUIContext().getPromptAction().showToast({ message: this.t('cannotOpenBrowser') });
      });
  }

  private loadHomeTabs(): void {
    AppStore.getString('homeTabs', '').then((v: string) => {
      let enabled: string[] = [];
      if (v.length > 0) {
        try {
          const parsed = JSON.parse(v) as string[];
          if (Array.isArray(parsed)) {
            enabled = parsed;
          }
        } catch (err) {
          enabled = [];
        }
      }
      if (enabled.length === HOME_TAB_KEYS.length) {
        let legacy: boolean = true;
        for (const k of HOME_TAB_KEYS) {
          if (enabled.indexOf(k) < 0) {
            legacy = false;
            break;
          }
        }
        if (legacy) {
          enabled = [];
        }
      }
      if (enabled.length === 0 && v.length === 0) {
        enabled = DEFAULT_BAR_TABS.slice();
      }
      const valid: string[] = [];
      for (const k of enabled) {
        if (HOME_TAB_KEYS.indexOf(k) >= 0 && valid.indexOf(k) < 0) {
          valid.push(k);
        }
      }
      if (valid.length === 0) {
        for (const k of DEFAULT_BAR_TABS) {
          valid.push(k);
        }
      }
      if (valid.indexOf('server') < 0) {
        valid.unshift('server');
      }
      const disabled: string[] = [];
      for (const k of HOME_TAB_KEYS) {
        if (valid.indexOf(k) < 0) {
          disabled.push(k);
        }
      }
      this.homeTabEnabled = valid;
      this.homeTabDisabled = disabled;
    });
  }

  private homeTabItems(): string[] {
    const out: string[] = [];
    for (const k of this.homeTabEnabled) {
      if (HOME_TAB_KEYS.indexOf(k) >= 0) {
        out.push(k);
      }
    }
    for (const k of this.homeTabDisabled) {
      if (HOME_TAB_KEYS.indexOf(k) >= 0 && out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    for (const k of HOME_TAB_KEYS) {
      if (out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    if (this.homeTabDisabled.length === 0 && out.length > 0) {
      out.push(SEP_KEY);
    }
    return out;
  }

  private saveHomeTabs(): void {
    AppStore.putString('homeTabs', JSON.stringify(this.homeTabEnabled));
    AppStorage.setOrCreate('homeTabsEpoch', Date.now());
  }

  private resetHomeTabs(): void {
    const next: string[] = DEFAULT_BAR_TABS.slice();
    const disabled: string[] = [];
    for (const k of HOME_TAB_KEYS) {
      if (next.indexOf(k) < 0) {
        disabled.push(k);
      }
    }
    this.homeTabEnabled = next;
    this.homeTabDisabled = disabled;
    this.saveHomeTabs();
  }

  private moveHomeTabTo(from: number, to: number): void {
    const items: string[] = this.homeTabItems();
    if (from < 0 || from >= items.length) {
      return;
    }
    const moved: string = items[from];
    if (moved === SEP_KEY) {
      return;
    }
    const enabledCount: number = this.homeTabEnabled.length;
    items.splice(from, 1);
    const boundary: number = from < enabledCount ? enabledCount - 1 : enabledCount;
    let target: number = to;
    if (target < 0) {
      target = 0;
    }
    if (moved === 'server' && target > boundary) {
      target = boundary;
    }
    items.splice(target, 0, moved);
    const newBoundary: number = target <= boundary ? boundary + 1 : boundary;
    const nextEnabled: string[] = [];
    const nextDisabled: string[] = [];
    for (let i = 0; i < items.length; i++) {
      if (items[i] === SEP_KEY) {
        continue;
      }
      if (i < newBoundary) {
        nextEnabled.push(items[i]);
      } else {
        nextDisabled.push(items[i]);
      }
    }
    if (nextEnabled.indexOf('server') < 0) {
      return;
    }
    const clamped: boolean = moved === 'server' && target === boundary && to > boundary;
    this.homeTabEnabled = nextEnabled;
    this.homeTabDisabled = nextDisabled;
    this.saveHomeTabs();
    if (clamped) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: this.t('homeTabServerLocked') });
      } catch (err) {
      }
    }
  }

  private homeTabLabelOf(key: string): string {
    if (key === 'server') {
      return 'servers';
    }
    if (key === 'terminal') {
      return 'terminal';
    }
    if (key === 'file') {
      return 'files';
    }
    if (key === 'snippet') {
      return 'snippets';
    }
    return 'settings';
  }

  private async localOverrides(kind: string): Promise<string[]> {
    const out: string[] = [];
    if (kind === 'theme') {
      const lt: string = await AppStore.getEditorLightTheme();
      const dt: string = await AppStore.getEditorDarkTheme();
      const tt: string = await AppStore.getTerminalTheme();
      if (lt !== 'a11y-light') {
        out.push(this.t('editorLightTheme') + ': ' + lt);
      }
      if (dt !== 'monokai') {
        out.push(this.t('editorDarkTheme') + ': ' + dt);
      }
      if (tt !== 'pink') {
        out.push(this.t('terminalTheme') + ': ' + tt);
      }
    } else if (kind === 'font') {
      const ef: string = await AppStore.getEditorFont();
      if (ef !== '自动') {
        out.push(this.t('editorFont') + ': ' + ef);
      }
    }
    return out;
  }

  private async resetLocalOverrides(kind: string): Promise<void> {
    if (kind === 'theme') {
      await AppStore.setEditorLightTheme('a11y-light');
      await AppStore.setEditorDarkTheme('monokai');
      await AppStore.setTerminalTheme('pink');
    } else if (kind === 'font') {
      await AppStore.setEditorFont('自动');
    }
  }

  private async confirmAndApply(kind: string, apply: () => void): Promise<void> {
    const overrides: string[] = await this.localOverrides(kind);
    if (overrides.length === 0) {
      apply();
      return;
    }
    this.getUIContext().showAlertDialog({
      title: this.t('overwriteLocalSettings'),
      message: this.t('localCustomizationDetected') + overrides.join('、') + this.t('overwriteGlobalSuffix'),
      primaryButton: {
        value: this.t('cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: this.t('overwrite'),
        action: () => {
          this.resetLocalOverrides(kind);
          apply();
        }
      }
    });
  }

  private openSheet(kind: string): void {
    this.sheetKind = kind;
    this.showSheet = true;
  }

  private isSchemeActive(d: ThemeDef): boolean {
    return this.themeScheme === d.scheme || this.themeScheme === d.name;
  }

  private pickScheme(d: ThemeDef): void {
    this.showSheet = false;
    this.confirmAndApply('theme', () => {
      ThemeUtil.applyTheme(d);
      this.themeScheme = d.scheme;
      this.themeSeed = d.seed;
      let mode: string = 'auto';
      if (d.tokensJson.length > 0) {
        const tokens: ThemeTokens | null = ThemeTokens.fromJson(d.tokensJson);
        if (tokens !== null) {
          mode = tokens.mode;
        }
      }
      this.themeMode = mode;
      this.getUIContext().getPromptAction().showToast({
        message: this.t('schemeAppliedPrefix') + d.name
      });
    });
  }

  private pickIconPack(p: IconPackDef): void {
    this.showSheet = false;
    ThemeUtil.applyIconPack(p);
    this.iconPack = p.name;
    this.getUIContext().getPromptAction().showToast({
      message: this.t('iconPackAppliedPrefix') + p.name
    });
  }

  private async resetIconPack(): Promise<void> {
    this.showSheet = false;
    await AppStore.removeKey('iconPack');
    await AppStore.removeKey('activeIconMap');
    AppStorage.setOrCreate('iconPack', '');
    AppStorage.setOrCreate('iconMap', '');
    AppStorage.setOrCreate('themeEpoch', Date.now());
    this.iconPack = '';
    this.getUIContext().getPromptAction().showToast({ message: this.t('defaultIconRestored') });
  }

  @Builder
  sheetContent() {
    Column() {
      Text(this.sheetKind === 'iconpack'
        ? this.t('chooseIconPack')
        : (this.sheetKind === 'fonts' ? this.t('uiFontList') : this.t('chooseThemeScheme')))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(17).fontWeight(FontWeight.Medium)
        .width('100%').margin({ top: 6, bottom: 10 })
      Scroll() {
        Column() {
          if (this.sheetKind === 'iconpack') {
            Row() {
              ThemeIcon({ iconKey: 'nav.discard', iconSize: 18 }).width(36)
              Text(this.t('defaultIconDevicons'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
              if (this.iconPack.length === 0) {
                Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
              }
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => { this.resetIconPack(); })
            if (this.iconPacks.length > 0) {
              Divider().strokeWidth(0.5).color(ThemeColor.token('outlineVariant'))
            }
            ForEach(this.iconPacks, (p: IconPackDef, index: number) => {
              Row() {
                ThemeIcon({ iconKey: 'nav.iconPack', iconSize: 18 }).width(36)
                Column() {
                  Text(p.name).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
                  Text(p.custom ? this.t('imported') : this.t('installedOnline'))
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (this.iconPack === p.name) {
                  Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
                }
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .onClick(() => { this.pickIconPack(p); })
            }, (p: IconPackDef, index: number) => p.name + '|' + p.custom + '|' + index.toString())
          } else if (this.sheetKind === 'fonts') {
            Row() {
              ThemeIcon({ iconKey: 'nav.font', iconSize: 18 }).width(36)
              Text(this.t('followSystem')).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
              if (this.uiFont === '系统') {
                Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
              }
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => { this.pickUiFont('系统'); })
            Divider().strokeWidth(0.5).color(ThemeColor.token('outlineVariant'))
            Row() {
              ThemeIcon({ iconKey: 'nav.font', iconSize: 18 }).width(36)
              Text('宋体').fontFamily(AppFont.familyName('宋体')).fontSize(14).layoutWeight(1)
              if (this.uiFont === '宋体') {
                Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
              }
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => { this.pickUiFont('宋体'); })
            if (this.importedFonts.length > 0) {
              Divider().strokeWidth(0.5).color(ThemeColor.token('outlineVariant'))
            }
            ForEach(this.importedFonts, (f: ImportedFont) => {
              Row() {
                ThemeIcon({ iconKey: 'nav.font', iconSize: 18 }).width(36)
                Column() {
                  Text(f.family).fontFamily(AppFont.familyName(f.family)).fontSize(14)
                  Text(f.source === 'url' ? this.t('importFromUrl') : this.t('importFromFile'))
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (this.uiFont === f.family) {
                  Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
                }
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .onClick(() => { this.pickUiFont(f.family); })
            }, (f: ImportedFont) => f.family + '|' + f.path)
          } else {
            ForEach(this.themes, (d: ThemeDef, index: number) => {
              Row() {
                Row()
                  .width(18).height(18).borderRadius(9)
                  .backgroundColor(d.seed)
                  .margin({ left: 9, right: 9 })
                Column() {
                  Text(d.name).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
                  Text(d.tokensJson.length > 0
                    ? this.t('tokenTheme')
                    : this.t('seedScheme'))
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (this.isSchemeActive(d)) {
                  Text('✓').fontSize(14).fontColor(ThemeColor.token('primary'))
                }
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .onClick(() => { this.pickScheme(d); })
            }, (d: ThemeDef, index: number) => d.name + '|' + d.scheme + '|' + d.tokensJson.length +
              '|' + index.toString())
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, bottom: 24 })
  }

  private confirmResetAll(): void {
    this.getUIContext().showAlertDialog({
      title: this.t('clearAllPersonalizationConfirm'),
      message: this.t('resetPersonalizationFullDesc'),
      primaryButton: {
        value: this.t('cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: this.t('clear'),
        action: () => {
          this.resetAllSettings();
        }
      }
    });
  }

  private async resetAllSettings(): Promise<void> {
    const keys: string[] = [
      'themeTokens', 'themeMode', 'themeSeed', 'themeScheme',
      'iconPack', 'activeIconMap', 'uiFont', 'appImportedFontPath', 'appImportedFontFamily',
      'importedFonts',
      'editorFont', 'editorLightTheme', 'editorDarkTheme', 'terminalTheme'
    ];
    for (const key of keys) {
      await AppStore.removeKey(key);
    }
    AppStorage.setOrCreate('iconPack', '');
    AppStorage.setOrCreate('iconMap', '');
    AppStorage.setOrCreate('uiFont', '系统');
    AppStorage.setOrCreate('editorFont', '自动');
    AppStorage.setOrCreate('editorLightTheme', 'a11y-light');
    AppStorage.setOrCreate('editorDarkTheme', 'monokai');
    AppStorage.setOrCreate('terminalTheme', 'pink');
    AppStorage.setOrCreate('themeTokens', '');
    AppStorage.setOrCreate('themeTokensActive', '');
    AppStorage.setOrCreate('themeScheme', 'default');
    AppStorage.setOrCreate('themeMode', 'auto');
    AppStorage.setOrCreate('themeSeed', '#C2185B');
    AppStorage.setOrCreate('themeAccent', '#C2185B');
    AppStorage.setOrCreate('themeEpoch', Date.now());
    this.themeMode = 'auto';
    this.themeSeed = '#C2185B';
    this.themeScheme = 'default';
    this.iconPack = '';
    this.uiFont = '系统';
    this.importedFonts = [];
    this.getUIContext().getPromptAction().showToast({
      message: this.t('defaultsRestored')
    });
  }

  @Builder
  valueRow(icon: string, title: string, value: string) {
    Row() {
      ThemeIcon({ iconKey: icon, iconSize: 18 }).width(36)
      Text(this.t(title)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
      Text(this.t(value)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .margin({ top: 8 })
    .onClick(() => {
      if (title === 'reduceMotion') {
        const next = !this.reduceAnimation;
        this.reduceAnimation = next;
        AppStore.setReduceAnimation(next);
      } else if (title === 'installTheme') {
        this.openImport('theme');
      } else if (title === 'installIconPack') {
        this.openImport('icon');
      } else if (title === 'themeStore') {
        AppStorage.setOrCreate('themeStoreTab', 'theme');
        this.onOpenStore();
      }
    })
  }

  private tk(key: string, fallback: string): string {
    if (this.themeTokensJson.length === 0) {
      return fallback;
    }
    const tokens = ThemeTokens.fromJson(this.themeTokensJson);
    if (tokens === null) {
      return fallback;
    }
    return tokens.palette(key, this.themeModeToken === 'dark' ? 'dark' : 'light');
  }

  private note(title: string, text: string): void {
    this.appHelpTitle = title;
    this.appHelpText = text;
    this.showAppHelp = true;
  }

  private modeKey(): string {
    if (this.themeMode === 'light') return 'lightMode';
    if (this.themeMode === 'dark') return 'darkMode';
    return 'auto';
  }

  private chooseMode(): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: this.t('themeMode'),
      buttons: [
        { text: this.t('auto'), color: ThemeColor.menuColor() },
        { text: this.t('lightMode'), color: ThemeColor.menuColor() },
        { text: this.t('darkMode'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      const mode = res.index === 1 ? 'light' : (res.index === 2 ? 'dark' : 'auto');
      this.themeMode = mode;
      AppStorage.setOrCreate('themeMode', mode);
      AppStore.setThemeMode(mode);
      AppStorage.setOrCreate('themeEpoch', Date.now());
    });
  }

  private chooseSeed(): void {
    const hex: string = this.themeSeed.replace('#', '').replace('#FF', '');
    if (hex.length >= 6) {
      this.seedR = parseInt(hex.substring(0, 2), 16);
      this.seedG = parseInt(hex.substring(2, 4), 16);
      this.seedB = parseInt(hex.substring(4, 6), 16);
    }
    this.seedFollowSystem = false;
    this.showSeedPicker = true;
  }

  private seedHex(): string {
    const r: string = Math.round(this.seedR).toString(16).padStart(2, '0');
    const g: string = Math.round(this.seedG).toString(16).padStart(2, '0');
    const b: string = Math.round(this.seedB).toString(16).padStart(2, '0');
    return '#' + r + g + b;
  }

  private applySeed(): void {
    if (this.seedFollowSystem) {
      this.themeSeed = ThemeColor.token('primary');
      AppStore.putBool('themeSeedFollowSystem', true);
    } else {
      this.themeSeed = this.seedHex();
      AppStore.putBool('themeSeedFollowSystem', false);
    }
    AppStorage.setOrCreate('themeSeed', this.themeSeed);
    AppStorage.setOrCreate('themeAccent', this.themeSeed);
    AppStore.setThemeSeed(this.themeSeed);
    AppStorage.setOrCreate('themeEpoch', Date.now());
    this.showSeedPicker = false;
  }

  private async applyUiFont(family: string): Promise<void> {
    this.uiFont = family;
    await AppStore.setUiFont(family);
    AppStorage.setOrCreate('uiFont', family);
    AppStorage.setOrCreate('themeEpoch', Date.now());
  }

  private useImportedFont(font: ImportedFont): void {
    try {
      this.getUIContext().getFont().registerFont({
        familyName: font.family,
        familySrc: 'file://' + font.path
      });
    } catch (err) {
    }
    this.confirmAndApply('font', () => {
      this.applyUiFont(font.family);
      this.getUIContext().getPromptAction().showToast({ message: this.t('fontImported') });
    });
  }

  private pickUiFont(family: string): void {
    this.showSheet = false;
    this.confirmAndApply('font', () => {
      this.applyUiFont(family);
    });
  }

  private chooseFont(): void {
    FontLibrary.list().then((fonts: ImportedFont[]) => {
      this.importedFonts = fonts;
      this.openSheet('fonts');
    });
  }

  @Builder
  appearanceSection(title: string) {
    Text(this.t(title)).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(12)
      .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
      .fontFamily(AppFont.familyName(this.uiFontToken))
      .width('100%')
      .margin({ top: 18, bottom: 8 })
  }

  @Builder
  appearanceRow(icon: string, title: string, value: string, help: string,
    chevron: boolean, action: () => void) {
    Row() {
      Row() {
        ThemeIcon({ iconKey: icon, iconSize: 18 })
          .width(32)
        Text(this.t(title)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
          .fontFamily(AppFont.familyName(this.uiFontToken))
      }
      .height('100%')
      .onClick(action)
      if (help.length > 0) {
        Text('?').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(10)
          .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
          .width(18)
          .height(18)
          .textAlign(TextAlign.Center)
          .borderRadius(9)
          .backgroundColor(this.tk('surfaceContainerHigh', ThemeColor.token('outlineVariant')))
          .margin({ left: 8, right: 8 })
          .onClick(() => { this.note(this.t(title), this.t(help)); })
      }
      Blank().layoutWeight(1).onClick(action)
      Text(this.t(value)).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurface')))
        .fontFamily(AppFont.familyName(this.uiFontToken))
        .maxLines(1)
        .onClick(action)
      if (chevron) {
        ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18 })
          .margin({ left: 8 })
          .onClick(action)
      }
    }
    .height(54)
    .padding({ left: 14, right: 14 })
    .width('100%')
  }

  @Builder
  appearanceFontRow() {
    Row() {
      Row() {
        ThemeIcon({ iconKey: 'nav.font', iconSize: 18 })
          .width(32)
        Text(this.t('uiFontList')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
          .fontFamily(AppFont.familyName(this.uiFontToken))
      }
      .height('100%')
      .onClick(() => { this.chooseFont(); })
      Text('?').fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
        .width(18)
        .height(18)
        .textAlign(TextAlign.Center)
        .borderRadius(9)
        .backgroundColor(this.tk('surfaceContainerHigh', ThemeColor.token('outlineVariant')))
        .margin({ left: 8, right: 8 })
        .onClick(() => { this.note(this.t('uiFontList'), this.t('chooseUiFontDesc')); })
      Blank().layoutWeight(1).onClick(() => { this.chooseFont(); })
      Text(this.uiFont === '系统' ? this.t('followSystem') : this.uiFont)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurface')))
        .fontFamily(AppFont.familyName(this.uiFontToken))
        .maxLines(1)
        .onClick(() => { this.chooseFont(); })
    }
    .height(54)
    .padding({ left: 14, right: 14 })
    .width('100%')
  }

  @Builder
  appearanceColorRow() {
    Row() {
      ThemeIcon({ iconKey: 'nav.palette', iconSize: 20 }).width(32)
      Text(this.t('themeSeed')).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(15)
        .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
        .fontFamily(AppFont.familyName(this.uiFontToken))
        .layoutWeight(1)
      Column().width(24).height(24).borderRadius(12).backgroundColor(this.themeSeed)
    }
    .height(54)
    .padding({ left: 14, right: 14 })
    .width('100%')
    .onClick(() => { this.chooseSeed(); })
  }

  @Builder
  appearancePage() {
    Column() {
      this.appearanceSection('theme')
      Column() {
        this.appearanceRow('nav.themeMode', 'themeMode',
          this.modeKey(), '', false, () => { this.chooseMode(); })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceColorRow()
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceRow('nav.scheme', 'themeScheme',
          this.themeScheme, '', true, () => {
            this.openSheet('scheme');
          })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceRow('nav.iconPack', 'iconPack',
          this.iconPack, '', true, () => {
            this.openSheet('iconpack');
          })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceRow('nav.download', 'installTheme',
          '', 'importThemeDesc',
          true, () => { this.openImport('theme'); })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceRow('nav.store', 'themeStore',
          '', '', true, () => {
            AppStorage.setOrCreate('themeStoreTab', 'theme');
            this.onOpenStore();
          })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceRow('nav.app', 'appIcon',
          '', 'dynamicIconRequirement', true, () => {
            AppStorage.setOrCreate('themeStoreTab', 'appicon');
            this.onOpenStore();
          })
      }
      .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
      .borderRadius(15)
      .width('100%')
      .clip(true)

      this.appearanceSection('font')
      Column() {
        this.appearanceFontRow()
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceRow('nav.download', 'importUiFont',
          '', '', true, () => { this.openImport('font'); })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.appearanceRow('nav.store', 'manageFonts',
          '', '', true, () => {
            AppStorage.setOrCreate('themeStoreTab', 'fonts');
            this.onOpenStore();
          })
      }
      .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
      .borderRadius(15)
      .width('100%')
      .clip(true)
      .margin({ bottom: 20 })
    }
    .width('100%')
  }

  @Builder
  privacyPage() {
    Column() {
      this.appearanceSection('privacy')
      Column() {
        this.toggleRow('nav.eyeOff', 'hideServerNames', '',
          this.privacyHideNames, (v: boolean) => {
            this.privacyHideNames = v;
            AppStore.putBool('privacyHideNames', v);
          })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.toggleRow('nav.blur', 'blurSensitive', '',
          this.privacyBlur, (v: boolean) => {
            this.privacyBlur = v;
            AppStore.putBool('privacyBlur', v);
          })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        Row() {
          ThemeIcon({ iconKey: 'nav.info', iconSize: 18 }).width(36)
          Text(this.t('privacyPolicy')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14).layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18 })
        }
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .width('100%')
        .onClick(() => { this.openPrivacyPage(); })
      }
      .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
      .borderRadius(15)
      .clip(true)
    }
    .width('100%')
  }

  private homeTabIconOf(key: string): string {
    if (key === 'server') return 'nav.server';
    if (key === 'terminal') return 'nav.terminal';
    if (key === 'file') return 'tab.file';
    if (key === 'snippet') return 'tab.snippet';
    return 'nav.settings';
  }

  @Builder
  homeTabRow(key: string) {
    Row() {
      ThemeIcon({ iconKey: this.homeTabIconOf(key), iconSize: 18 }).width(36)
      Column() {
        Text(this.t(this.homeTabLabelOf(key))).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
        if (key === 'server') {
          Text(this.t('homeTabServerLocked')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.drag', iconSize: 16, iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')) })
        .margin({ left: 6 })
    }
    .padding({ left: 14, right: 8, top: 10, bottom: 10 })
    .width('100%')
    .opacity(this.homeTabEnabled.indexOf(key) >= 0 ? 1 : 0.45)
  }

  @Builder
  homePage() {
    Column() {
      Row() {
        Text(this.t('homeTags')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')))
          .fontFamily(AppFont.familyName(this.uiFontToken))
          .layoutWeight(1)
        ThemeIcon({
          iconKey: 'nav.restartAlt',
          iconSize: 16,
          iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
        })
          .onClick(() => { this.resetHomeTabs(); })
      }
      .width('100%')
      .margin({ top: 18, bottom: 8 })
      List() {
        ForEach(this.homeTabItems(), (key: string, idx: number) => {
          ListItem() {
            if (key === SEP_KEY) {
              Text(this.t('availableTabs')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ top: 12, bottom: 4 })
            } else {
              Column() {
                if (idx === this.homeTabEnabled.length) {
                  Text(this.t('availableTabs')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(11)
                    .fontColor(ThemeColor.token('onSurfaceVariant'))
                    .margin({ top: 12, bottom: 4 })
                }
                this.homeTabRow(key)
              }
            }
          }
        }, (key: string, idx: number) => key + '_' + idx.toString())
          .onMove((from: number, to: number) => { this.moveHomeTabTo(from, to); })
      }
      .width('100%')
      .divider({
        strokeWidth: 0.5,
        color: this.tk('outlineVariant', ThemeColor.token('outlineVariant')),
        startMargin: 50
      })
      .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
      .borderRadius(15)
      .clip(true)

      Column() {
        this.toggleRow('nav.server', 'connBadge', 'connBadgeDesc',
          this.serverConnBadge, (v: boolean) => {
            this.serverConnBadge = v;
            AppStore.putBool('serverConnBadge', v);
            AppStorage.setOrCreate('serverConnBadge', v);
          })
        this.toggleRow('nav.folder', 'compactTabs', '',
          this.homeDense, (v: boolean) => {
            this.homeDense = v;
            AppStore.putBool('homeDense', v);
          })
      }
      .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
      .borderRadius(15)
      .clip(true)
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
  }

  @Builder
  fullscreenPage() {
    Column() {
      this.appearanceSection('fullscreen')
      Column() {
        this.toggleRow('nav.fullscreen', 'fullScreen', 'fullScreenTip',
          this.fullScreen, (v: boolean) => {
            this.fullScreen = v;
            AppStore.putBool('fullScreen', v);
            AppStorage.setOrCreate('fullScreen', v);
          })
        Divider().color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).strokeWidth(0.5).margin({ left: 46 })
        this.toggleRow('nav.motion', 'fullScreenJitter', 'fullScreenJitterTip',
          this.fullScreenJitter, (v: boolean) => {
            this.fullScreenJitter = v;
            AppStore.putBool('fullScreenJitter', v);
          })
      }
      .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
      .borderRadius(15)
      .clip(true)
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  shortcutRow(key: string) {
    Row() {
      ThemeIcon({ iconKey: this.shortcutIconOf(key), iconSize: 18 }).width(36)
      Text(this.shortcutLabelOf(key)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
        .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.drag', iconSize: 16, iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')) })
        .margin({ left: 6 })
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .opacity(this.serverOrder.indexOf(key) >= 0 ? 1 : 0.45)
  }

  @Builder
  shortcutSeparator() {
    Row() {
      Divider().strokeWidth(0.5)
        .color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).layoutWeight(1)
      Text(this.t('availableShortcuts')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ left: 12, right: 12 })
      Divider().strokeWidth(0.5)
        .color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  termKeyRow(key: string) {
    Row() {
      Text(this.termKeyLabelOf(key)).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('primary'))
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(ThemeColor.token('primaryContainer'))
        .borderRadius(10)
      Text(this.termKeyDescOf(key)).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(ThemeColor.token('onSurface'))
        .margin({ left: 12 })
        .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.drag', iconSize: 16, iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant')) })
        .margin({ left: 6 })
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .opacity(this.termKeyOrder.indexOf(key) >= 0 ? 1 : 0.45)
  }

  @Builder
  termKeySeparator() {
    Row() {
      Divider().strokeWidth(0.5)
        .color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).layoutWeight(1)
      Text('可用按键').fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ left: 12, right: 12 })
      Divider().strokeWidth(0.5)
        .color(this.tk('outlineVariant', ThemeColor.token('outlineVariant'))).layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  private kbSubtitleOf(cmd: KbCommandDef): string {
    const scope: string = KeyBindings.scopeLabel(cmd);
    let source: string = this.t('kbDefault');
    if (cmd.fixed) {
      source = this.t('kbFixed');
    } else if (cmd.unavailable) {
      source = this.t('kbNoWorkspace');
    } else if (KeyBindings.isModified(cmd)) {
      source = this.t('kbModified');
    }
    return scope + ' · ' + source;
  }

  private kbRows(): KbCommandDef[] {
    const needle: string = this.shortcutSearch.trim().toLowerCase();
    const out: KbCommandDef[] = [];
    const epoch: number = this.kbEpoch;
    for (const cmd of KB_COMMANDS) {
      if (this.kbOnlyModified && !KeyBindings.isModified(cmd)) {
        continue;
      }
      if (needle.length === 0) {
        out.push(cmd);
        continue;
      }
      const title: string = this.t(cmd.titleKey).toLowerCase();
      const label: string = KeyBindings.labelOf(KeyBindings.chordOf(cmd)).toLowerCase();
      const scope: string = KeyBindings.scopeLabel(cmd).toLowerCase();
      if (title.indexOf(needle) >= 0 || label.indexOf(needle) >= 0 || scope.indexOf(needle) >= 0) {
        out.push(cmd);
      }
    }
    return out;
  }

  private kbRecorderCmdDef(): KbCommandDef | null {
    return KeyBindings.commandById(this.kbRecorderCmd);
  }

  private kbRecorderConflicts(): KbCommandDef[] {
    const cmd: KbCommandDef | null = this.kbRecorderCmdDef();
    if (cmd === null) {
      return [];
    }
    return KeyBindings.conflictsOf(cmd, this.kbRecorderChord);
  }

  private openKbRecorder(cmd: KbCommandDef): void {
    if (cmd.fixed) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('kbFixedHint') });
      return;
    }
    if (cmd.unavailable) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('kbNoWorkspace') });
      return;
    }
    this.kbRecorderCmd = cmd.id;
    this.kbRecorderChord = '';
    this.showKbRecorder = true;
    setTimeout(() => {
      try {
        this.getUIContext().getFocusController().requestFocus('kb_recorder_box');
      } catch (err) {
      }
    }, 350);
  }

  private onKbRecorderKey(event: KeyEvent): void {
    if (event.type === KeyType.Up) {
      KeyBindings.trackKey(event.keyCode, false);
      return;
    }
    KeyBindings.trackKey(event.keyCode, true);
    const noMods: boolean = KeyBindings.noModifiersDown();
    if (event.keyCode === 2070 && noMods) {
      this.showKbRecorder = false;
      return;
    }
    if (event.keyCode === 2054 && noMods) {
      this.confirmKbRecorder();
      return;
    }
    const chord: string = KeyBindings.chordFromEvent(event.keyCode);
    if (chord.length > 0) {
      this.kbRecorderChord = chord;
    }
  }

  private confirmKbRecorder(): void {
    const cmd: KbCommandDef | null = this.kbRecorderCmdDef();
    if (cmd === null || this.kbRecorderChord.length === 0) {
      this.showKbRecorder = false;
      return;
    }
    KeyBindings.bind(cmd.id, this.kbRecorderChord);
    const msg: string = this.t('kbChanged').replace('{0}', this.t(cmd.titleKey))
      .replace('{1}', KeyBindings.labelOf(this.kbRecorderChord));
    this.showKbRecorder = false;
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private unbindKbRecorder(): void {
    const cmd: KbCommandDef | null = this.kbRecorderCmdDef();
    if (cmd !== null) {
      KeyBindings.bind(cmd.id, '');
      this.getUIContext().getPromptAction().showToast({ message: this.t('kbUnassigned') });
    }
    this.showKbRecorder = false;
  }

  private resetAllKb(): void {
    this.getUIContext().showAlertDialog({
      message: this.t('kbResetAllAsk'),
      autoCancel: true,
      primaryButton: {
        value: this.t('cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: this.t('confirm'),
        action: () => {
          KeyBindings.resetAll();
          this.getUIContext().getPromptAction().showToast({ message: this.t('kbResetDone') });
        }
      }
    });
  }

  @Builder
  kbCap(cap: string, big: boolean) {
    Text(cap)
      .fontFamily('monospace')
      .fontSize(big ? 15 : 12)
      .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .height(big ? 30 : 22)
      .constraintSize({ minWidth: big ? 30 : 22 })
      .padding({ left: 5, right: 5 })
      .backgroundColor(this.tk('surfaceContainerHighest', ThemeColor.token('surfaceContainerHighest')))
      .borderRadius(5)
  }

  @Builder
  kbCapsRow(chord: string, big: boolean) {
    if (chord.length === 0) {
      Text(this.t('kbUnassigned')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
    } else {
      Row({ space: 3 }) {
        ForEach(KeyBindings.capsOf(chord), (cap: string, idx: number) => {
          this.kbCap(cap, big)
        }, (cap: string, idx: number) => cap + '_' + idx.toString())
      }
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  kbRow(cmd: KbCommandDef) {
    Row() {
      Column() {
        Text(this.t(cmd.titleKey)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
        Text(this.kbSubtitleOf(cmd)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      this.kbCapsRow(KeyBindings.chordOf(cmd), false)
      if (KeyBindings.isModified(cmd)) {
        ThemeIcon({
          iconKey: 'nav.undo',
          iconSize: 18,
          iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
        })
          .margin({ left: 8 })
          .onClick(() => { KeyBindings.resetOne(cmd.id); })
      }
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
    .borderRadius(12)
    .width('100%')
    .onClick(() => { this.openKbRecorder(cmd); })
  }

  @Builder
  kbRecorderSheet() {
    Column() {
      if (this.kbRecorderCmdDef() !== null) {
        Text(this.kbRecorderTitle()).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
          .width('100%')
        Text(this.kbCurrentLine()).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 6 })

        Column() {
          if (this.kbRecorderChord.length === 0) {
            Text(this.t('kbPress')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
          } else {
            this.kbCapsRow(this.kbRecorderChord, true)
          }
        }
        .constraintSize({ minHeight: 64 })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width('100%')
        .margin({ top: 13 })
        .padding({ top: 10, bottom: 10 })
        .backgroundColor(this.tk('surfaceContainerHigh', ThemeColor.token('surfaceContainerHigh')))
        .borderRadius(13)
        .border({
          width: 2,
          color: this.showKbRecorder ? ThemeColor.token('primary') :
            this.tk('outlineVariant', ThemeColor.token('outlineVariant'))
        })
        .focusable(true)
        .focusOnTouch(true)
        .key('kb_recorder_box')
        .onClick(() => {
          try {
            this.getUIContext().getFocusController().requestFocus('kb_recorder_box');
          } catch (err) {
          }
        })
        .onFocus(() => { this.kbRecorderFocused = true; })
        .onBlur(() => { this.kbRecorderFocused = false; })

        Text(this.t('kbRecordHint')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 13 })

        if (this.kbRecorderChord.length > 0 && this.kbRecorderConflicts().length > 0) {
          Row() {
            ThemeIcon({ iconKey: 'nav.privacy', iconSize: 18, iconColor: ThemeColor.token('onErrorContainer') })
            Column() {
              ForEach(this.kbRecorderConflicts(), (other: KbCommandDef) => {
                Text(this.kbConflictLine(other)).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(13)
                  .fontColor(ThemeColor.token('onErrorContainer'))
              }, (other: KbCommandDef) => other.id)
              Text(this.t('kbConflictNote')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontColor(ThemeColor.token('onErrorContainer'))
                .margin({ top: 3 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 9 })
          }
          .alignItems(VerticalAlign.Top)
          .width('100%')
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .margin({ top: 13 })
          .backgroundColor(ThemeColor.token('errorContainer'))
          .borderRadius(11)
        }

        Row() {
          Text(this.t('kbRemove')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontColor(ThemeColor.token('error'))
            .padding({ top: 8, bottom: 8 })
            .onClick(() => { this.unbindKbRecorder(); })
          Blank()
          Text(this.t('cancel')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontColor(this.tk('onSurface', ThemeColor.token('onSurface')))
            .padding({ top: 8, bottom: 8 })
            .onClick(() => { this.showKbRecorder = false; })
          Text(this.t('confirm')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.kbRecorderChord.length > 0 ? ThemeColor.token('primary') :
              ThemeColor.token('onSurfaceVariant'))
            .padding({ left: 16, top: 8, bottom: 8 })
            .onClick(() => { this.confirmKbRecorder(); })
        }
        .width('100%')
        .margin({ top: 13 })
      }
    }
    .padding({ left: 20, right: 20, top: 18, bottom: 16 })
    .width('100%')
    .onKeyEvent((event: KeyEvent) => { this.onKbRecorderKey(event); })
  }

  private kbRecorderTitle(): string {
    const cmd: KbCommandDef | null = this.kbRecorderCmdDef();
    return cmd === null ? '' : this.t(cmd.titleKey);
  }

  private kbCurrentLine(): string {
    const cmd: KbCommandDef | null = this.kbRecorderCmdDef();
    if (cmd === null) {
      return '';
    }
    const chord: string = KeyBindings.chordOf(cmd);
    const label: string = chord.length === 0 ? this.t('kbUnassigned') : KeyBindings.labelOf(chord);
    return this.t('kbCurrent').replace('{0}', label).replace('{1}', KeyBindings.scopeLabel(cmd));
  }

  private kbConflictLine(other: KbCommandDef): string {
    return this.t('kbConflict').replace('{0}', this.t(other.titleKey))
      .replace('{1}', KeyBindings.scopeLabel(other));
  }

  @Builder
  shortcutPage() {
    Column() {
      Row() {
        ThemeIcon({
          iconKey: 'nav.search',
          iconSize: 16,
          iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
        })
        TextInput({ text: this.shortcutSearch,
          placeholder: this.t('kbSearchHint') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .backgroundColor(Color.Transparent)
          .padding({ left: 6, right: 6 })
          .onChange((v: string) => { this.shortcutSearch = v; })
        Column() {
          ThemeIcon({
            iconKey: 'nav.edit',
            iconSize: 16,
            iconColor: this.kbOnlyModified ? ThemeColor.token('primary') :
              this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
          })
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .height(38)
        .width(36)
        .onClick(() => { this.kbOnlyModified = !this.kbOnlyModified; })
        Column() {
          ThemeIcon({
            iconKey: 'nav.restartAlt',
            iconSize: 16,
            iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
          })
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .height(38)
        .width(34)
        .onClick(() => { this.resetAllKb(); })
      }
      .alignItems(VerticalAlign.Center)
      .padding({ left: 10, right: 4 })
      .backgroundColor(ThemeColor.token('surfaceContainer'))
      .borderRadius(12)
      .width('100%')

      if (this.kbRows().length === 0) {
        Column() {
          ThemeIcon({
            iconKey: 'nav.searchOff',
            iconSize: 40,
            iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
          })
          Text(this.shortcutSearch).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 8 })
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width('100%')
        .padding({ top: 24, bottom: 24 })
        .margin({ top: 12 })
      } else {
        Column({ space: 8 }) {
          ForEach(this.kbRows(), (cmd: KbCommandDef) => {
            this.kbRow(cmd)
          }, (cmd: KbCommandDef) => cmd.id + '_' + this.kbEpoch.toString() + '_' +
            KeyBindings.chordOf(cmd))
        }
        .width('100%')
        .margin({ top: 12 })
      }

      Text(this.t('kbNote')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ top: 13, bottom: 4 })

      Row() {
        ThemeIcon({ iconKey: 'nav.server', iconSize: 18 }).width(36)
        Text('服务器详情快捷键').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
        ThemeIcon({
          iconKey: 'nav.restartAlt',
          iconSize: 16,
          iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
        })
          .margin({ right: 10 })
          .onClick(() => { this.resetServerOrder(); })
        ThemeIcon({
          iconKey: this.shortcutGroupExpanded ? 'nav.collapse' : 'nav.expand',
          iconSize: 18
        })
      }
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 12 })
      .onClick(() => { this.shortcutGroupExpanded = !this.shortcutGroupExpanded; })

      if (this.shortcutGroupExpanded || this.shortcutSearch.trim().length > 0) {
        Text('控制服务器详情页底部快捷键的显示与顺序，配置自动保存。')
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 8, bottom: 8 })

        if (this.shortcutSearch.trim().length === 0) {
          List({ space: 8 }) {
            ForEach(this.shortcutItems(), (key: string, idx: number) => {
              ListItem() {
                if (key === SEP_KEY) {
                  this.shortcutSeparator()
                } else {
                  Column() {
                    if (idx === this.serverOrder.length) {
                      this.shortcutSeparator()
                    }
                    this.shortcutRow(key)
                  }
                }
              }
            }, (key: string, idx: number) => key + '_' + idx.toString())
              .onMove((from: number, to: number) => { this.moveServerShortcutTo(from, to); })
          }
          .width('100%')
        } else {
          List({ space: 8 }) {
            ForEach(this.filteredServerKeys(), (key: string) => {
              ListItem() {
                this.shortcutRow(key)
              }
            }, (key: string) => key)
          }
          .width('100%')
        }
      }

      Row() {
        ThemeIcon({ iconKey: 'nav.terminal', iconSize: 18 }).width(36)
        Text('终端按键').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
        ThemeIcon({
          iconKey: 'nav.restartAlt',
          iconSize: 16,
          iconColor: this.tk('onSurfaceVariant', ThemeColor.token('onSurfaceVariant'))
        })
          .margin({ right: 10 })
          .onClick(() => { this.resetTermKeyOrder(); })
        ThemeIcon({
          iconKey: this.termGroupExpanded ? 'nav.collapse' : 'nav.expand',
          iconSize: 18
        })
      }
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 12 })
      .onClick(() => { this.termGroupExpanded = !this.termGroupExpanded; })

      if (this.termGroupExpanded || this.shortcutSearch.trim().length > 0) {
        Text('控制终端底部按键条的显示与顺序，配置自动保存。')
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 8, bottom: 8 })

        if (this.shortcutSearch.trim().length === 0) {
          List({ space: 8 }) {
            ForEach(this.termKeyItems(), (key: string, idx: number) => {
              ListItem() {
                if (key === SEP_KEY) {
                  this.termKeySeparator()
                } else {
                  Column() {
                    if (idx === this.termKeyOrder.length) {
                      this.termKeySeparator()
                    }
                    this.termKeyRow(key)
                  }
                }
              }
            }, (key: string, idx: number) => key + '_' + idx.toString())
              .onMove((from: number, to: number) => { this.moveTermKeyTo(from, to); })
          }
          .width('100%')
        } else {
          List({ space: 8 }) {
            ForEach(this.filteredTermKeys(), (key: string) => {
              ListItem() {
                this.termKeyRow(key)
              }
            }, (key: string) => key)
          }
          .width('100%')
        }
      }
    }
    .width('100%')
  }
}

@Component
export struct SettingsServerPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  onBack: () => void = () => {
  };
  @State keyword: string = '';
  @State visibleOrder: string[] = SHORTCUT_KEYS;
  @State hiddenOrder: string[] = [];

  aboutToAppear(): void {
    this.load();
  }

  private load(): void {
    this.visibleOrder = SHORTCUT_KEYS;
    this.hiddenOrder = [];
    AppStore.getString('serverShortcutOrder', JSON.stringify(SHORTCUT_KEYS)).then((v: string) => {
      let enabled: string[] = [];
      let ok: boolean = false;
      try {
        const parsed = JSON.parse(v) as string[];
        if (Array.isArray(parsed)) {
          enabled = parsed;
          ok = true;
        }
      } catch (err) {
        ok = false;
      }
      if (!ok) {
        return;
      }
      const valid: string[] = [];
      for (const k of enabled) {
        if (SHORTCUT_KEYS.indexOf(k) >= 0 && valid.indexOf(k) < 0) {
          valid.push(k);
        }
      }
      const disabled: string[] = [];
      for (const k of SHORTCUT_KEYS) {
        if (valid.indexOf(k) < 0) {
          disabled.push(k);
        }
      }
      this.visibleOrder = valid;
      this.hiddenOrder = disabled;
    });
  }

  private icon(key: string): string {
    if (key === 'terminal') return 'nav.terminal';
    if (key === 'file') return 'tab.file';
    if (key === 'docker') return 'key.docker';
    if (key === 'process') return 'nav.process';
    if (key === 'snippet') return 'tab.snippet';
    if (key === 'services') return 'key.services';
    if (key === 'ports') return 'key.ports';
    if (key === 'power') return 'nav.power';
    if (key === 'users') return 'nav.users';
    if (key === 'cron') return 'nav.schedule';
    if (key === 'desktop') return 'tab.remoteDesktop';
    if (key === 'firewall') return 'nav.privacy';
    if (key === 'storage') return 'key.storage';
    if (key === 'share') return 'key.share';
    return 'nav.more';
  }

  private label(key: string): string {
    if (key === 'terminal') return '终端';
    if (key === 'file') return '文件';
    if (key === 'docker') return '容器';
    if (key === 'process') return '进程';
    if (key === 'snippet') return '代码片段';
    if (key === 'services') return '服务';
    if (key === 'ports') return '端口映射';
    if (key === 'power') return '电源';
    if (key === 'users') return '用户';
    if (key === 'cron') return '计划任务';
    if (key === 'desktop') return '远程桌面';
    if (key === 'firewall') return '防火墙';
    if (key === 'storage') return '存储';
    if (key === 'share') return '分享';
    return '';
  }

  private items(): string[] {
    const out: string[] = [];
    for (const k of this.visibleOrder) {
      if (SHORTCUT_KEYS.indexOf(k) >= 0) {
        out.push(k);
      }
    }
    for (const k of this.hiddenOrder) {
      if (SHORTCUT_KEYS.indexOf(k) >= 0 && out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    for (const k of SHORTCUT_KEYS) {
      if (out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    if (this.hiddenOrder.length === 0 && out.length > 0) {
      out.push(SEP_KEY);
    }
    return out;
  }

  private moveTo(from: number, to: number): void {
    const items: string[] = this.items();
    if (from < 0 || from >= items.length) {
      return;
    }
    const moved: string = items[from];
    if (moved === SEP_KEY) {
      return;
    }
    const enabledCount: number = this.visibleOrder.length;
    items.splice(from, 1);
    const boundary: number = from < enabledCount ? enabledCount - 1 : enabledCount;
    let target: number = to;
    if (target < 0) {
      target = 0;
    }
    items.splice(target, 0, moved);
    const newBoundary: number = target <= boundary ? boundary + 1 : boundary;
    const nextEnabled: string[] = [];
    const nextDisabled: string[] = [];
    for (let i = 0; i < items.length; i++) {
      if (items[i] === SEP_KEY) {
        continue;
      }
      if (i < newBoundary) {
        nextEnabled.push(items[i]);
      } else {
        nextDisabled.push(items[i]);
      }
    }
    this.visibleOrder = nextEnabled;
    this.hiddenOrder = nextDisabled;
    AppStore.putString('serverShortcutOrder', JSON.stringify(nextEnabled));
  }

  private resetOrder(): void {
    const next: string[] = [];
    for (const k of SHORTCUT_KEYS) {
      next.push(k);
    }
    this.visibleOrder = next;
    this.hiddenOrder = [];
    AppStore.putString('serverShortcutOrder', JSON.stringify(next));
  }

  private filteredKeys(): string[] {
    const keyword = this.keyword.trim().toLowerCase();
    const out: string[] = [];
    for (const key of this.visibleOrder) {
      if (SHORTCUT_KEYS.indexOf(key) < 0) {
        continue;
      }
      if (keyword.length === 0 || this.label(key).toLowerCase().indexOf(keyword) >= 0) {
        out.push(key);
      }
    }
    for (const key of SHORTCUT_KEYS) {
      if (this.visibleOrder.indexOf(key) >= 0) {
        continue;
      }
      if (keyword.length === 0 || this.label(key).toLowerCase().indexOf(keyword) >= 0) {
        out.push(key);
      }
    }
    return out;
  }

  @Builder
  funcRow(key: string) {
    Row() {
      ThemeIcon({ iconKey: this.icon(key), iconSize: 18 }).width(36)
      Text(this.label(key)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
        .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.drag', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
        .margin({ left: 6 })
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .opacity(this.visibleOrder.indexOf(key) >= 0 ? 1 : 0.45)
  }

  @Builder
  funcSeparator() {
    Row() {
      Divider().strokeWidth(0.5)
        .color(ThemeColor.token('outlineVariant')).layoutWeight(1)
      Text('可用快捷键').fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ left: 12, right: 12 })
      Divider().strokeWidth(0.5)
        .color(ThemeColor.token('outlineVariant')).layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack() {
    ThemeBackdrop()
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36).onClick(() => { this.onBack(); })
        Text('服务器').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
        Text('日志').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding({ left: 12, right: 16, top: 10, bottom: 8 })
      .width('100%')

      TextInput({ text: this.keyword, placeholder: '搜索快捷键' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(38)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .margin({ left: 16, right: 16, bottom: 8 })
        .onChange((v: string) => { this.keyword = v; })

      Scroll() {
        Column({ space: 8 }) {
          Row() {
            Text('控制服务器详情页底部快捷键的显示与顺序，配置自动保存。').fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .layoutWeight(1)
            ThemeIcon({
              iconKey: 'nav.restartAlt',
              iconSize: 16,
              iconColor: ThemeColor.token('onSurfaceVariant')
            })
              .margin({ left: 8 })
              .onClick(() => { this.resetOrder(); })
          }
          .width('100%')

          if (this.keyword.trim().length === 0) {
            List({ space: 8 }) {
              ForEach(this.items(), (key: string, idx: number) => {
                ListItem() {
                  if (key === SEP_KEY) {
                    this.funcSeparator()
                  } else {
                    Column() {
                      if (idx === this.visibleOrder.length) {
                        this.funcSeparator()
                      }
                      this.funcRow(key)
                    }
                  }
                }
              }, (key: string, idx: number) => key + '_' + idx.toString())
                .onMove((from: number, to: number) => { this.moveTo(from, to); })
            }
            .width('100%')
          } else {
            List({ space: 8 }) {
              ForEach(this.filteredKeys(), (key: string) => {
                ListItem() {
                  this.funcRow(key)
                }
              }, (key: string) => key)
            }
            .width('100%')
          }
        }
        .padding({ left: 16, right: 16, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('surface'))
  }
}

@Component
export struct SettingsTerminalPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  onBack: () => void = () => {
  };
  @State fontSize: number = 13;
  @State lineHeight: number = 1.2;
  @State theme: string = 'pink';
  @State softInput: boolean = true;
  @State renderMode: string = 'web';

  aboutToAppear(): void {
    AppStore.getTerminalRenderMode().then((v: string) => { this.renderMode = v; });
    AppStore.getTerminalFontSize().then((v: number) => { this.fontSize = v; });
    AppStore.getTerminalLineHeight().then((v: number) => { this.lineHeight = v; });
    AppStore.getTerminalTheme().then((v: string) => { this.theme = v; });
    AppStore.getTerminalSoftInput().then((v: boolean) => { this.softInput = v; });
  }

  build() {
    Stack() {
    ThemeBackdrop()
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36).onClick(() => { this.onBack(); })
        Text('终端').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
        Text('日志').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding({ left: 12, right: 16, top: 10, bottom: 8 })
      .width('100%')

      Scroll() {
        Column() {
          Text('通用').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ bottom: 8 })
          Row() {
            ThemeIcon({ iconKey: 'nav.desktop', iconSize: 18 }).width(36)
            Text('渲染方式').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
            Text(this.renderMode === 'web' ? 'WebView / xterm' : '原生 ArkUI').fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13).fontColor(ThemeColor.token('primary'))
          }
          .width('100%')
          Select([{ value: 'WebView / xterm' }, { value: '原生 ArkUI' }])
            .selected(this.renderMode === 'native' ? 1 : 0)
            .value(this.renderMode === 'web' ? 'WebView / xterm' : '原生 ArkUI')
            .onSelect((index: number) => {
              const mode = index === 1 ? 'native' : 'web';
              this.renderMode = mode;
              AppStore.setTerminalRenderMode(mode);
            })
            .width('100%')
            .margin({ top: 6, bottom: 8 })

          Row() {
            ThemeIcon({ iconKey: 'nav.desktop', iconSize: 18 }).width(36)
            Text('普通键盘输入').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.softInput })
              .onChange((v: boolean) => {
                this.softInput = v;
                AppStore.setTerminalSoftInput(v);
              })
          }
          .padding(14)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(12)
          .width('100%')

          Text('主题').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%')
            .margin({ top: 16, bottom: 8 })
          Row() {
            ThemeIcon({ iconKey: 'nav.tune', iconSize: 18 }).width(36)
            Text('终端主题').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
            Text(this.theme === 'dark' ? '暗色' : (this.theme === 'light' ? '亮色' : '粉色')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13).fontColor(ThemeColor.token('primary'))
          }
          .width('100%')
          Select([{ value: '粉色' }, { value: '暗色' }, { value: '亮色' }])
            .selected(this.theme === 'dark' ? 1 : (this.theme === 'light' ? 2 : 0))
            .value(this.theme === 'dark' ? '暗色' : (this.theme === 'light' ? '亮色' : '粉色'))
            .onSelect((index: number) => {
              const theme = index === 1 ? 'dark' : (index === 2 ? 'light' : 'pink');
              this.theme = theme;
              AppStore.setTerminalTheme(theme);
            })
            .width('100%')
            .margin({ top: 6 })

          Text('字体大小 ' + this.fontSize.toFixed(1)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%').margin({ top: 12 })
          Slider({ value: this.fontSize, min: 8, max: 24, step: 1 })
            .width('100%')
            .onChange((v: number) => {
              this.fontSize = v;
              AppStore.setTerminalFontSize(v);
            })

          Text('行高 ' + this.lineHeight.toFixed(2)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%').margin({ top: 8 })
          Slider({ value: this.lineHeight, min: 1, max: 2, step: 0.1 })
            .width('100%')
            .onChange((v: number) => {
              this.lineHeight = v;
              AppStore.setTerminalLineHeight(v);
            })
        }
        .padding({ left: 16, right: 16, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('surface'))
  }
}

@Component
export struct SettingsFilePage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  onBack: () => void = () => {
  };
  @State tab: string = 'sftp';
  @State showHidden: boolean = false;
  @State confirmDelete: boolean = true;
  @State editor: string = '内置';
  @State rmrf: boolean = false;
  @State rememberPath: boolean = true;
  @State foldersFirst: boolean = true;
  @State autoWrap: boolean = false;
  @State highlight: boolean = true;
  @State saveClose: boolean = false;
  @State editorFont: string = '自动';
  @State editorFontSize: number = 12.5;
  @State lightTheme: string = 'a11y-light';
  @State darkTheme: string = 'monokai';
  @State showEditorDialog: boolean = false;
  @State editorInput: string = '';
  @State editorHint: string = '内置编辑器';
  @State showHelp: boolean = false;
  @State helpTitle: string = '';
  @State helpText: string = '';
  @StorageProp('themeTokens') themeTokensJson: string = '';
  @StorageProp('themeMode') themeModeToken: string = 'auto';

  private tk(key: string, fallback: string): string {
    if (this.themeTokensJson.length === 0) {
      return fallback;
    }
    const tokens = ThemeTokens.fromJson(this.themeTokensJson);
    if (tokens === null) {
      return fallback;
    }
    return tokens.palette(key, this.themeModeToken === 'dark' ? 'dark' : 'light');
  }

  aboutToAppear(): void {
    AppStore.getFileShowHidden().then((v: boolean) => { this.showHidden = v; });
    AppStore.getFileConfirmDelete().then((v: boolean) => { this.confirmDelete = v; });
    AppStore.getFileEditor().then((v: string) => { this.editor = v; });
    AppStore.getFileRmRf().then((v: boolean) => { this.rmrf = v; });
    AppStore.getFileRememberPath().then((v: boolean) => { this.rememberPath = v; });
    AppStore.getFileFoldersFirst().then((v: boolean) => { this.foldersFirst = v; });
    AppStore.getEditorAutoWrap().then((v: boolean) => { this.autoWrap = v; });
    AppStore.getEditorHighlight().then((v: boolean) => { this.highlight = v; });
    AppStore.getEditorSaveClose().then((v: boolean) => { this.saveClose = v; });
    AppStore.getEditorFont().then((v: string) => { this.editorFont = v; });
    AppStore.getEditorFontSize().then((v: number) => { this.editorFontSize = v; });
    AppStore.getEditorLightTheme().then((v: string) => { this.lightTheme = v; });
    AppStore.getEditorDarkTheme().then((v: string) => { this.darkTheme = v; });
  }

  private showNote(title: string, text: string): void {
    this.helpTitle = title;
    this.helpText = text;
    this.showHelp = true;
  }

  private updateEditorHint(value: string): void {
    this.editorInput = value;
    const v = value.trim().toLowerCase();
    if (v.length === 0 || v === '内置' || v === '内置编辑器') {
      this.editorHint = '内置编辑器';
    } else if (v.indexOf('vim') >= 0) {
      this.editorHint = '外部编辑器：vim';
    } else if (v.indexOf('nano') >= 0) {
      this.editorHint = '外部编辑器：nano';
    } else if (v.indexOf('$editor') >= 0) {
      this.editorHint = '外部编辑器：$EDITOR';
    } else {
      this.editorHint = '外部编辑器：' + value.trim();
    }
  }

  private applyEditor(): void {
    const value = this.editorInput.trim();
    this.editor = value.length === 0 ? '内置' : value;
    AppStore.setFileEditor(this.editor);
    this.showEditorDialog = false;
  }

  private chooseTheme(dark: boolean): void {
    const themes: string[] = dark
      ? ['monokai', 'dracula', 'one-dark', 'github-dark', 'solarized-dark']
      : ['a11y-light', 'github-light', 'solarized-light', 'atom-light', 'vs'];
    this.getUIContext().getPromptAction().showActionMenu({
      title: dark ? '暗主题' : '亮主题',
      buttons: [
        { text: themes[0], color: ThemeColor.menuColor() },
        { text: themes[1], color: ThemeColor.menuColor() },
        { text: themes[2], color: ThemeColor.menuColor() },
        { text: themes[3], color: ThemeColor.menuColor() },
        { text: themes[4], color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (dark) {
        this.darkTheme = themes[res.index];
        AppStore.setEditorDarkTheme(this.darkTheme);
        AppStore.setThemeMode('dark');
        AppStorage.setOrCreate('editorBg', ThemeColor.token('surface'));
        AppStorage.setOrCreate('editorFg', ThemeColor.token('onSurface'));
      } else {
        this.lightTheme = themes[res.index];
        AppStore.setEditorLightTheme(this.lightTheme);
        AppStore.setThemeMode('light');
        AppStorage.setOrCreate('editorBg', ThemeColor.token('surface'));
        AppStorage.setOrCreate('editorFg', ThemeColor.token('onSurface'));
      }
    });
  }

  build() {
    Stack() {
    ThemeBackdrop()
      Column() {
        Row() {
          ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36).onClick(() => { this.onBack(); })
          Text(this.tab === 'sftp' ? 'SFTP' : '编辑器').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
          Text('日志').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
        }
        .padding({ left: 12, right: 16, top: 10, bottom: 8 })
        .width('100%')

        Scroll() {
          Column() {
            if (this.tab === 'sftp') {
              this.sftpSettings()
            } else {
              this.editorSettings()
            }
          }
          .padding({ left: 16, right: 16, bottom: 20 })
        }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)

        Row({ space: 6 }) {
          this.fileTab('nav.cloud', 'SFTP', 'sftp')
          this.fileTab('nav.tune', '编辑器', 'editor')
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 6, bottom: 10 })
        .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)

      if (this.showEditorDialog) {
        Column() {
          Column() {
            Text('选择').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(20).fontWeight(FontWeight.Medium).width('100%')
            Text('编辑器').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(11).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 14 })
            TextInput({ text: this.editorInput, placeholder: '$EDITOR / vim / nano…' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .height(42)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .borderRadius(10)
              .onChange((v: string) => { this.updateEditorHint(v); })
            Text(this.editorHint).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(11).fontColor(ThemeColor.token('primary')).width('100%').margin({ top: 6 })
            Row() {
              Button('取消').layoutWeight(1).height(36).backgroundColor(ThemeColor.token('outline'))
                .onClick(() => { this.showEditorDialog = false; })
              Button('好').layoutWeight(1).height(36).margin({ left: 10 })
                .backgroundColor(ThemeColor.token('primary'))
                .onClick(() => { this.applyEditor(); })
            }
            .width('100%')
            .margin({ top: 16 })
          }
          .padding(20)
          .width('84%')
          .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
          .borderRadius(18)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(ThemeColor.token('scrim'))
      }

      if (this.showHelp) {
        Column() {
          Column() {
            Text(this.helpTitle).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(20).fontWeight(FontWeight.Medium).width('100%')
            Text(this.helpText).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 18 })
            Text('好').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).fontColor(ThemeColor.token('primary')).width('100%').textAlign(TextAlign.End)
              .margin({ top: 22 })
              .onClick(() => { this.showHelp = false; })
          }
          .padding(22)
          .width('84%')
          .backgroundColor(this.tk('surfaceContainerLow', ThemeColor.token('surfaceContainer')))
          .borderRadius(18)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(ThemeColor.token('scrim'))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tk('surface', ThemeColor.token('surface')))
  }

  @Builder
  fileTab(icon: string, label: string, key: string) {
    Row() {
      ThemeIcon({ iconKey: icon, iconSize: 18 })
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(11).fontColor(this.tab === key ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant')).margin({ left: 5 })
    }
    .padding({ left: 22, right: 22, top: 8, bottom: 8 })
    .borderRadius(18)
    .backgroundColor(this.tab === key ? ThemeColor.token('primaryContainer') : 'transparent')
    .onClick(() => { this.tab = key; })
  }

  @Builder
  helpButton(title: string, text: string) {
    Text('?').fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width(24)
      .height(24)
      .textAlign(TextAlign.Center)
      .borderRadius(12)
      .backgroundColor(ThemeColor.token('outlineVariant'))
      .margin({ left: 4 })
      .onClick(() => { this.showNote(title, text); })
  }

  @Builder
  sftpSettings() {
    Column() {
      Text('通用').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ bottom: 8 })
      Row() {
        ThemeIcon({ iconKey: 'nav.tune', iconSize: 18 }).width(34)
        Text('编辑器').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Text(this.editor).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary')).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('45%').textAlign(TextAlign.End)
          .onClick(() => {
            this.editorInput = this.editor === '内置' ? '' : this.editor;
            this.updateEditorHint(this.editorInput);
            this.showEditorDialog = true;
          })
        this.helpButton('编辑器', '留空则使用 App 内置的文件编辑器。也可以指定编辑器，例如 `vim`（建议根据 `EDITOR` 环境变量自动设置）。')
      }
      .padding(14)
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')

      Row() {
        ThemeIcon({ iconKey: 'nav.more', iconSize: 18 }).width(34)
        Text('rm -rf').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        this.helpButton('rm -rf', '在 SFTP 中使用 `rm -rf` 来删除文件夹。')
        Toggle({ type: ToggleType.Switch, isOn: this.rmrf }).margin({ left: 8 })
          .onChange((v: boolean) => {
            this.rmrf = v;
            AppStore.setFileRmRf(v);
            AppStorage.setOrCreate('fileRmRf', v);
          })
      }
      .padding(14)
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 8 })

      Row() {
        ThemeIcon({ iconKey: 'nav.info', iconSize: 18 }).width(34)
        Text('打开上次的路径').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        this.helpButton('打开上次的路径', '将为每台服务器记录其最后访问路径。')
        Toggle({ type: ToggleType.Switch, isOn: this.rememberPath }).margin({ left: 8 })
          .onChange((v: boolean) => {
            this.rememberPath = v;
            AppStore.setFileRememberPath(v);
            AppStorage.setOrCreate('fileRememberPath', v);
          })
      }
      .padding(14)
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 8 })

      Row() {
        ThemeIcon({ iconKey: 'tab.file', iconSize: 18 }).width(34)
        Text('文件夹显示在前').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.foldersFirst })
          .onChange((v: boolean) => {
            this.foldersFirst = v;
            AppStore.setFileFoldersFirst(v);
            AppStorage.setOrCreate('fileFoldersFirst', v);
          })
      }
      .padding(14)
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 8 })

      Text('其他').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 18, bottom: 8 })
      Row() {
        ThemeIcon({ iconKey: 'nav.privacy', iconSize: 18 }).width(34)
        Text('默认显示隐藏文件').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.showHidden })
          .onChange((v: boolean) => {
            this.showHidden = v;
            AppStore.setFileShowHidden(v);
            AppStorage.setOrCreate('fileShowHidden', v);
          })
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%')

      Row() {
        ThemeIcon({ iconKey: 'nav.info', iconSize: 18 }).width(34)
        Text('删除前二次确认').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.confirmDelete })
          .onChange((v: boolean) => {
            this.confirmDelete = v;
            AppStore.setFileConfirmDelete(v);
            AppStorage.setOrCreate('fileConfirmDelete', v);
          })
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%').margin({ top: 8 })
    }
    .width('100%')
  }

  @Builder
  editorSettings() {
    Column() {
      Text('通用').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ bottom: 8 })
      Row() {
        ThemeIcon({ iconKey: 'nav.tabs', iconSize: 18 }).width(34)
        Text('自动换行').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.autoWrap })
          .onChange((v: boolean) => {
            this.autoWrap = v;
            AppStore.setEditorAutoWrap(v);
            AppStorage.setOrCreate('editorAutoWrap', v);
          })
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%')

      Row() {
        Text('</>').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(16).fontColor(ThemeColor.token('primary')).width(34)
        Text('代码高亮').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        this.helpButton('代码高亮', '按文件扩展名显示基础语法高亮。')
        Toggle({ type: ToggleType.Switch, isOn: this.highlight }).margin({ left: 8 })
          .onChange((v: boolean) => {
            this.highlight = v;
            AppStore.setEditorHighlight(v);
            AppStorage.setOrCreate('editorHighlight', v);
          })
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%').margin({ top: 8 })

      Row() {
        ThemeIcon({ iconKey: 'nav.check', iconSize: 18 }).width(34)
        Text('保存后关闭').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.saveClose })
          .onChange((v: boolean) => {
            this.saveClose = v;
            AppStore.setEditorSaveClose(v);
            AppStorage.setOrCreate('editorSaveClose', v);
          })
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%').margin({ top: 8 })

      Text('字体').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 18, bottom: 8 })
      Row() {
        Text('A').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontColor(ThemeColor.token('primary')).width(34)
        Text('字体').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Text(this.editorFont).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%')
      .onClick(() => {
        const fonts: string[] = ['自动', 'monospace', 'HarmonyOS Sans', 'Inter', 'JetBrains Mono'];
        this.getUIContext().getPromptAction().showActionMenu({
          title: '字体',
          buttons: [
            { text: fonts[0], color: ThemeColor.menuColor() },
            { text: fonts[1], color: ThemeColor.menuColor() },
            { text: fonts[2], color: ThemeColor.menuColor() },
            { text: fonts[3], color: ThemeColor.menuColor() },
            { text: fonts[4], color: ThemeColor.menuColor() }
          ]
        }).then((res: promptAction.ActionMenuSuccessResponse) => {
          this.editorFont = fonts[res.index];
          AppStore.setEditorFont(this.editorFont);
          AppStorage.setOrCreate('editorFont', this.editorFont);
        });
      })

      Row() {
        Text('Aa').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontColor(ThemeColor.token('primary')).width(34)
        Text('字体大小').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Text(this.editorFontSize.toFixed(1)).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%').margin({ top: 8 })
      Slider({ value: this.editorFontSize, min: 8, max: 28, step: 0.5 })
        .width('100%')
        .onChange((v: number) => {
          this.editorFontSize = v;
          AppStore.setEditorFontSize(v);
          AppStorage.setOrCreate('editorFontSize', v);
        })

      Text('主题').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 18, bottom: 8 })
      Row() {
        ThemeIcon({ iconKey: 'nav.settings', iconSize: 18 }).width(34)
        Text('亮主题').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Text(this.lightTheme).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%')
      .onClick(() => { this.chooseTheme(false); })

      Row() {
        ThemeIcon({ iconKey: 'nav.settings', iconSize: 18 }).width(34)
        Text('暗主题').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
        Text(this.darkTheme).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding(14).backgroundColor(ThemeColor.token('surfaceContainerLow')).borderRadius(12).width('100%').margin({ top: 8 })
      .onClick(() => { this.chooseTheme(true); })
    }
    .width('100%')
  }
}

@Component
export struct SettingsContainerPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  onBack: () => void = () => {
  };
  @State backend: string = 'docker';

  aboutToAppear(): void {
    AppStore.getContainerBackend().then((v: string) => { this.backend = v; });
  }

  build() {
    Stack() {
    ThemeBackdrop()
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36).onClick(() => { this.onBack(); })
        Text('容器').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
        Text('日志').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
      }
      .padding({ left: 12, right: 16, top: 10, bottom: 8 })
      .width('100%')

      Scroll() {
        Column() {
          Row() {
            ThemeIcon({ iconKey: 'nav.desktop', iconSize: 18 }).width(36)
            Text('默认容器引擎').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).layoutWeight(1)
            Text(this.backend === 'podman' ? 'Podman' : 'Docker').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
          }
          .width('100%')
          Select([{ value: 'Docker' }, { value: 'Podman' }])
            .selected(this.backend === 'podman' ? 1 : 0)
            .value(this.backend === 'podman' ? 'Podman' : 'Docker')
            .onSelect((index: number) => {
              const backend = index === 1 ? 'podman' : 'docker';
              this.backend = backend;
              AppStore.setContainerBackend(backend);
            })
            .width('100%')
            .margin({ top: 6 })

          Text('新打开的容器管理页默认使用该引擎；单个服务器仍可在容器设置中临时切换。').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 10 })
        }
        .padding({ left: 16, right: 16, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('surface'))
  }
}
