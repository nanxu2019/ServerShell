import { AppFont } from '../service/AppFont';
import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { picker } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import fs from '@ohos.file.fs';
import { AppStore } from '../store/AppStore';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';

import { IconPackDef, IconDef, ThemeDef, ThemeUtil } from '../service/ThemeUtil';
import { StoreItem, ThemeOnlineStore } from '../service/ThemeOnlineStore';
import { ThemeTokens, ThemeVariant } from '../service/ThemeTokens';
import { ThemeIconAsset } from '../service/ThemeIconAsset';
import { ThemeCloudSync } from '../service/ThemeCloudSync';
import { AppIconInfo, AppIconService } from '../service/AppIconService';
import { I18n } from '../service/I18n';
import { FontLibrary, ImportedFont } from '../service/FontLibrary';
import { AssetLibrary, ImportedAsset, KeyIconEntry } from '../service/AssetLibrary';
import { ThemeBackdrop } from './ThemeBackdrop';

const SHORTCUT_KEYS: string[] = ['terminal', 'file', 'docker', 'process', 'snippet',
  'services', 'ports', 'power', 'users', 'cron', 'desktop', 'firewall', 'storage', 'share'];

class UiPackInfo {
  id: string = '';
  label: string = '';
}

class UiIconGroup {
  name: string = '';
  icons: string[] = [];
  kind: string = 'icon';
}

const UI_PACKS: UiPackInfo[] = [
  { id: 'serverbox_one_dark_pro', label: 'One Dark Pro' },
  { id: 'serverbox_piggy', label: 'Piggy' },
  { id: 'serverbox_pride', label: 'Pride' },
  { id: 'serverbox_android', label: 'ServerBox 安卓版' }
];

function buildUiIconGroups(): UiIconGroup[] {
  const groups: UiIconGroup[] = [];
  const g1 = new UiIconGroup();
  g1.name = '主页标签';
  g1.icons = ['tab.server', 'tab.ssh', 'tab.file', 'tab.snippet', 'tab.agent',
    'tab.benchmark', 'tab.remoteDesktop', 'tab.virt'];
  groups.push(g1);
  const g2 = new UiIconGroup();
  g2.name = '导航操作';
  g2.icons = ['nav.back', 'nav.close', 'nav.add', 'nav.check', 'nav.more', 'nav.chevronRight',
    'nav.expand', 'nav.collapse', 'nav.up', 'nav.down', 'nav.swap', 'nav.search',
    'nav.sort', 'nav.refresh'];
  groups.push(g2);
  const g3 = new UiIconGroup();
  g3.name = '服务器与终端';
  g3.icons = ['nav.server', 'nav.terminal', 'nav.process', 'nav.users', 'nav.schedule',
    'nav.power', 'nav.play', 'nav.reboot', 'nav.desktop', 'nav.key', 'nav.share'];
  groups.push(g3);
  const g4 = new UiIconGroup();
  g4.name = '文件与编辑';
  g4.icons = ['nav.folder', 'nav.edit', 'nav.copy', 'nav.save', 'nav.delete', 'nav.download',
    'nav.snippet', 'nav.inbox', 'nav.cloud', 'nav.disk'];
  groups.push(g4);
  const g5 = new UiIconGroup();
  g5.name = '应用与设置';
  g5.icons = ['nav.settings', 'nav.tune', 'nav.app', 'nav.store', 'nav.info', 'nav.privacy',
    'nav.fullscreen', 'nav.tabs', 'nav.home'];
  groups.push(g5);
  const g6 = new UiIconGroup();
  g6.name = '主题外观';
  g6.icons = ['nav.palette', 'nav.wallpaper', 'nav.scheme', 'nav.iconPack', 'nav.font', 'nav.themeMode',
    'nav.light', 'nav.dark', 'nav.motion', 'nav.blur', 'nav.eyeOff', 'nav.lineHeight'];
  groups.push(g6);
  const g7 = new UiIconGroup();
  g7.name = '网络与监控';
  g7.icons = ['nav.net', 'nav.traffic', 'nav.agent'];
  groups.push(g7);
  const g8 = new UiIconGroup();
  g8.name = '快捷键图标';
  g8.kind = 'key';
  g8.icons = SHORTCUT_KEYS;
  groups.push(g8);
  return groups;
}

const UI_ICON_GROUPS: UiIconGroup[] = buildUiIconGroups();

@Component
export struct ThemeStorePage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  onBack: () => void = () => {
  };
  @State tab: string = 'theme';
  @State query: string = '';
  @State showSearch: boolean = false;
  @State sortMode: string = 'active';
  @State themes: StoreItem[] = [];
  @State iconPacks: IconPackDef[] = [];
  @State appIcons: AppIconInfo[] = [];
  @State selectedTheme: string = '';
  @State selectedIconPack: string = '';
  @State expandedTheme: string = '';
  @State previewVariant: string = '';
  @State previewModeOverride: string = '';
  @State previewBgHeight: number = 0;
  @State expandedIconPack: string = '';
  @State expandedFont: string = '';
  @State expandedAppIcon: string = '';
  @State updatedText: string = I18n.t('notSynced');
  @State appIconMessage: string = '';
  @State iconDownloading: boolean = false;
  @State downloadingThemeId: string = '';
  @State onlineRefreshing: boolean = false;
  @State importedFonts: ImportedFont[] = [];
  @State backgrounds: ImportedAsset[] = [];
  @State appliedBackgroundPath: string = '';
  @State expandedBackground: string = '';
  @State uiIconPack: string = '';
  @State expandedUiPack: string = '';
  @State expandedUiGroup: string = '';
  @State iconEditMode: boolean = false;
  @State keyIcons: KeyIconEntry[] = [];
  @StorageProp('keyIconEpoch') keyIconEpoch: number = 0;
  @State urlKind: string = '';
  @State urlKey: string = '';
  @State urlText: string = '';
  @State urlBusy: boolean = false;
  @StorageProp('themeTokens') tokensJson: string = '';
  private checkingUpdates: boolean = false;
  private fontUpdatesChecked: boolean = false;
  private assetUpdatesChecked: boolean = false;

  aboutToAppear(): void {
    const tab = AppStorage.get<string>('themeStoreTab') ?? 'theme';
    this.tab = tab === 'keyicon' ? 'theme' : tab;
    this.load();
    this.onTabEntered();
  }

  private async load(): Promise<void> {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.themes = await ThemeOnlineStore.loadLocalCatalog(ctx);
    await this.postCatalog(ctx);
    this.refreshOnline();
  }

  private async postCatalog(ctx: common.UIAbilityContext): Promise<void> {
    for (const item of this.themes) {
      if (item.installed && item.variant.length === 0) {
        await ThemeOnlineStore.repairAssets(ctx, item);
      }
    }
    this.iconPacks = await ThemeUtil.loadIconPacks();
    this.selectedTheme = await AppStore.getThemeScheme();
    this.selectedIconPack = await AppStore.getIconPack();
    this.uiIconPack = AppStorage.get<string>('uiIconPack') ?? '';
    this.iconEditMode = (await AppStore.getString('iconEditMode', '0')) === '1';
    this.importedFonts = await FontLibrary.list();
    this.updatedText = await ThemeCloudSync.syncTimeText();
    if (this.tab === 'appicon') {
      await this.loadAppIcons();
    }
  }

  private async refreshOnline(): Promise<void> {
    if (this.onlineRefreshing) {
      return;
    }
    this.onlineRefreshing = true;
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      const online: StoreItem[] = await ThemeOnlineStore.loadThemeCatalog(ctx);
      this.themes = online;
      await this.postCatalog(ctx);
    } finally {
      this.onlineRefreshing = false;
    }
  }

  private async loadAppIcons(): Promise<void> {
    this.appIcons = await AppIconService.query();
    this.appIconMessage = this.appIcons.length === 0
      ? this.t('dynamicIconUnavailable')
      : '';
  }

  private async loadBackgrounds(): Promise<void> {
    this.backgrounds = await AssetLibrary.listBackgrounds();
    this.appliedBackgroundPath = await AssetLibrary.getAppliedBackgroundPath();
  }

  private async loadKeyIcons(): Promise<void> {
    this.keyIcons = await AssetLibrary.listKeyIcons();
  }

  private onTabEntered(): void {
    if (this.tab === 'appicon') {
      this.loadAppIcons();
    } else if (this.tab === 'fonts') {
      FontLibrary.list().then((v: ImportedFont[]) => { this.importedFonts = v; });
      this.maybeCheckUpdates();
    } else if (this.tab === 'background') {
      this.loadBackgrounds();
      this.maybeCheckUpdates();
    } else if (this.tab === 'icon') {
      this.loadKeyIcons();
      this.maybeCheckUpdates();
    }
  }

  private maybeCheckUpdates(): void {
    if (this.checkingUpdates) {
      return;
    }
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (this.tab === 'fonts') {
      if (this.fontUpdatesChecked) {
        return;
      }
      this.fontUpdatesChecked = true;
      this.checkingUpdates = true;
      FontLibrary.checkUpdates(ctx).then((updated: string[]) => {
        if (updated.length > 0) {
          FontLibrary.list().then((v: ImportedFont[]) => { this.importedFonts = v; });
          AppStorage.setOrCreate('themeEpoch', Date.now());
          this.getUIContext().getPromptAction().showToast({
            message: this.t('resourcesUpdatedFmt').replace('{0}', updated.length.toString())
          });
          AppFont.restore(this.getUIContext());
        }
      }).catch((err: BusinessError) => {
        hilog.error(0x0000, 'ThemeStorePage', 'font checkUpdates failed: %{public}s',
          JSON.stringify(err));
      }).finally(() => {
        this.checkingUpdates = false;
      });
      return;
    }
    if (this.tab === 'background' || this.tab === 'icon') {
      if (this.assetUpdatesChecked) {
        return;
      }
      this.assetUpdatesChecked = true;
      this.checkingUpdates = true;
      AssetLibrary.checkUpdates(ctx).then((count: number) => {
        if (count > 0) {
          this.getUIContext().getPromptAction().showToast({
            message: this.t('resourcesUpdatedFmt').replace('{0}', count.toString())
          });
          this.loadBackgrounds();
          this.loadKeyIcons();
        }
      }).catch(() => {
      }).finally(() => {
        this.checkingUpdates = false;
      });
    }
  }

  private openImportMenu(): void {
    const title: string = this.tab === 'theme' ? this.t('installTheme')
      : (this.tab === 'fonts' ? this.t('installFont') : this.t('backgrounds'));
    this.getUIContext().getPromptAction().showActionMenu({
      title: title,
      buttons: [
        { text: this.t('importFromFile'), color: ThemeColor.menuColor() },
        { text: this.t('importFromUrl'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.pickImportFileForTab();
      } else {
        this.urlKind = this.tab;
        this.urlKey = '';
        this.urlText = '';
      }
    });
  }

  private async pickImportFileForTab(): Promise<void> {
    if (this.tab === 'fonts') {
      await this.pickFontFile();
      return;
    }
    if (this.tab === 'background') {
      await this.pickBackgroundFile();
      return;
    }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const pickerInst = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await pickerInst.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      const file: fs.File = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = fs.statSync(file.fd);
      const buf = new ArrayBuffer(stat.size);
      const n: number = fs.readSync(file.fd, buf);
      fs.closeSync(file);
      const text: string = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buf.slice(0, n)));
      await this.importThemeText(text);
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('readFileFailed') });
    }
  }

  private async importThemeText(text: string): Promise<void> {
    const imported: ThemeDef[] = ThemeUtil.parseTheme(text);
    if (imported.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('themeJsonInvalid') });
      return;
    }
    const cur: ThemeDef[] = await ThemeUtil.loadThemes();
    const next: ThemeDef[] = [];
    for (const t of cur) {
      next.push(t);
    }
    for (const t of imported) {
      let idx: number = -1;
      for (let i = 0; i < next.length; i++) {
        if (next[i].name === t.name) {
          idx = i;
          break;
        }
      }
      if (idx >= 0) {
        next[idx] = t;
      } else {
        next.push(t);
      }
    }
    await ThemeUtil.saveThemes(next);
    this.getUIContext().getPromptAction().showToast({ message: this.t('themeImportedOk') });
    await this.load();
  }

  private async importThemeFromUrl(url: string): Promise<boolean> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 15000
      });
      const text: string = typeof res.result === 'string' ? res.result as string : '';
      if (text.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('urlInvalidOrDead') });
        return false;
      }
      await this.importThemeText(text);
      return true;
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('urlInvalidOrDead') });
      return false;
    } finally {
      req.destroy();
    }
  }

  private isValidUrl(url: string): boolean {
    return (url.startsWith('http://') || url.startsWith('https://')) && url.indexOf(' ') < 0;
  }

  private urlPlaceholder(): string {
    if (this.urlKind === 'theme') {
      return this.t('themeUrlHint');
    }
    if (this.urlKind === 'fonts') {
      return this.t('fontUrlHint');
    }
    return this.t('imageUrlHint');
  }

  private async runUrlImport(): Promise<void> {
    if (this.urlBusy) {
      return;
    }
    const url: string = this.urlText.trim();
    if (url.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('enterUrlFirst') });
      return;
    }
    if (!this.isValidUrl(url)) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('urlInvalidOrDead') });
      return;
    }
    this.urlBusy = true;
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      if (this.urlKind === 'theme') {
        const ok: boolean = await this.importThemeFromUrl(url);
        if (ok) {
          this.clearUrlInput();
        }
      } else if (this.urlKind === 'fonts') {
        const font: ImportedFont | null = await FontLibrary.importFromUrl(ctx, url);
        if (font === null) {
          this.getUIContext().getPromptAction().showToast({ message: this.t('fontDownloadFailed') });
        } else {
          this.importedFonts = await FontLibrary.list();
          this.clearUrlInput();
          this.applyImportedFont(font);
        }
      } else if (this.urlKind === 'background') {
        const a: ImportedAsset | null = await AssetLibrary.importBackgroundFromUrl(ctx, url);
        if (a === null) {
          this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
        } else {
          await this.loadBackgrounds();
          this.clearUrlInput();
          this.getUIContext().getPromptAction().showToast({ message: this.t('backgroundImportedOk') });
        }
      } else if (this.urlKind === 'keyicon') {
        const keys: string[] = this.keysOfScope(this.urlKey);
        if (keys.length === 1) {
          const a: ImportedAsset | null = await AssetLibrary.importKeyIconFromUrl(ctx, this.urlKey, url);
          if (a === null) {
            this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
          } else {
            await this.loadKeyIcons();
            this.clearUrlInput();
            this.getUIContext().getPromptAction().showToast({ message: this.t('keyIconImportedOk') });
          }
        } else {
          const count: number = await AssetLibrary.importKeyIconFromUrlMulti(ctx, keys, url);
          if (count === 0) {
            this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
          } else {
            await this.loadKeyIcons();
            this.clearUrlInput();
            this.getUIContext().getPromptAction().showToast({ message: '已导入 ' + count.toString() + ' 个图标' });
          }
        }
      }
    } finally {
      this.urlBusy = false;
    }
  }

  private clearUrlInput(): void {
    this.urlKind = '';
    this.urlKey = '';
    this.urlText = '';
  }

  private async pickBackgroundFile(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const pickerInst = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await pickerInst.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      const a: ImportedAsset | null = await AssetLibrary.importBackgroundFromUri(ctx, uris[0]);
      if (a === null) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
        return;
      }
      await this.loadBackgrounds();
      this.getUIContext().getPromptAction().showToast({ message: this.t('backgroundImportedOk') });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
    }
  }

  private async applyBackground(a: ImportedAsset): Promise<void> {
    await AssetLibrary.applyBackground(a);
    this.appliedBackgroundPath = a.path;
    this.getUIContext().getPromptAction().showToast({ message: this.t('backgroundApplied') });
  }

  private async restoreThemeBackground(): Promise<void> {
    await AssetLibrary.clearBackground();
    this.appliedBackgroundPath = '';
    this.getUIContext().getPromptAction().showToast({ message: this.t('backgroundCleared') });
  }

  private async deleteBackground(a: ImportedAsset): Promise<void> {
    this.backgrounds = await AssetLibrary.removeBackground(a.name);
    this.appliedBackgroundPath = await AssetLibrary.getAppliedBackgroundPath();
    this.getUIContext().getPromptAction().showToast({ message: this.t('backgroundDeletedPrefix') + a.name });
  }

  private keyIconDefaultIcon(key: string): string {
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
    if (key === 'desktop') return 'nav.desktop';
    if (key === 'firewall') return 'nav.privacy';
    if (key === 'storage') return 'key.storage';
    return 'key.share';
  }

  private keyIconLabel(key: string): string {
    if (key === 'terminal') return this.t('terminal');
    if (key === 'file') return this.t('files');
    if (key === 'docker') return this.t('containers');
    if (key === 'process') return this.t('process');
    if (key === 'snippet') return this.t('snippets');
    if (key === 'services') return this.t('services');
    if (key === 'ports') return this.t('portForward');
    if (key === 'power') return this.t('power');
    if (key === 'users') return this.t('systemUsers');
    if (key === 'cron') return this.t('scheduledTasks');
    if (key === 'desktop') return this.t('remoteDesktop');
    if (key === 'firewall') return this.t('firewall');
    if (key === 'storage') return this.t('storage');
    return this.t('share');
  }

  private keyIconUrlFor(key: string): string {
    const path: string = AssetLibrary.keyIconPathFor(this.keyIcons, key);
    return path.length > 0 ? AssetLibrary.displayUrl(path) : '';
  }

  private customIconPathFor(key: string): string {
    return AssetLibrary.keyIconPathFor(this.keyIcons, key);
  }

  private toggleIconEditMode(): void {
    this.iconEditMode = !this.iconEditMode;
    AppStore.putString('iconEditMode', this.iconEditMode ? '1' : '0');
    if (this.iconEditMode) {
      this.loadKeyIcons();
    }
    this.getUIContext().getPromptAction().showToast({
      message: this.iconEditMode ? '已开启图标个性化编辑' : '已关闭图标个性化编辑'
    });
  }

  private keysOfScope(scope: string): string[] {
    const keys: string[] = [];
    if (scope === '@all') {
      for (const g of UI_ICON_GROUPS) {
        for (const k of g.icons) {
          keys.push(k);
        }
      }
      return keys;
    }
    if (scope.indexOf('group:') === 0) {
      const name: string = scope.substring('group:'.length);
      for (const g of UI_ICON_GROUPS) {
        if (g.name === name) {
          for (const k of g.icons) {
            keys.push(k);
          }
          return keys;
        }
      }
      return keys;
    }
    keys.push(scope);
    return keys;
  }

  private openIconImport(key: string, title: string): void {
    const hasCustom: boolean = this.customIconPathFor(key).length > 0;
    const onMenu = (res: promptAction.ActionMenuSuccessResponse): void => {
      if (res.index === 0) {
        this.pickKeyIconFile(key);
      } else if (res.index === 1) {
        this.urlKind = 'keyicon';
        this.urlKey = key;
        this.urlText = '';
      } else if (res.index === 2 && hasCustom) {
        this.resetKeyIconFor(key);
      }
    };
    if (hasCustom) {
      this.getUIContext().getPromptAction().showActionMenu({
        title: title,
        buttons: [
          { text: this.t('importFromFile'), color: ThemeColor.menuColor() },
          { text: this.t('importFromUrl'), color: ThemeColor.menuColor() },
          { text: this.t('restoreDefaultIcon'), color: ThemeColor.menuColor() }
        ]
      }).then(onMenu);
    } else {
      this.getUIContext().getPromptAction().showActionMenu({
        title: title,
        buttons: [
          { text: this.t('importFromFile'), color: ThemeColor.menuColor() },
          { text: this.t('importFromUrl'), color: ThemeColor.menuColor() }
        ]
      }).then(onMenu);
    }
  }

  private openGroupImport(g: UiIconGroup): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: g.name,
      buttons: [
        { text: this.t('importFromFile'), color: ThemeColor.menuColor() },
        { text: this.t('importFromUrl'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.pickIconFilesMulti(g.icons);
      } else {
        this.urlKind = 'keyicon';
        this.urlKey = 'group:' + g.name;
        this.urlText = '';
      }
    });
  }

  private openGlobalImport(): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: '全局导入图标',
      buttons: [
        { text: this.t('importFromFile'), color: ThemeColor.menuColor() },
        { text: this.t('importFromUrl'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.pickIconFilesMulti(this.keysOfScope('@all'));
      } else {
        this.urlKind = 'keyicon';
        this.urlKey = '@all';
        this.urlText = '';
      }
    });
  }

  private async pickIconFilesMulti(keys: string[]): Promise<void> {
    if (keys.length === 0) {
      return;
    }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const pickerInst = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await pickerInst.select({ maxSelectNumber: keys.length });
      if (uris.length === 0) {
        return;
      }
      const count: number = await AssetLibrary.importKeyIconFromUriMulti(ctx, keys, uris);
      if (count === 0) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
        return;
      }
      await this.loadKeyIcons();
      this.getUIContext().getPromptAction().showToast({ message: '已导入 ' + count.toString() + ' 个图标' });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
    }
  }

  private async pickKeyIconFile(key: string): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const pickerInst = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await pickerInst.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      const a: ImportedAsset | null = await AssetLibrary.importKeyIconFromUri(ctx, key, uris[0]);
      if (a === null) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
        return;
      }
      await this.loadKeyIcons();
      this.getUIContext().getPromptAction().showToast({ message: this.t('keyIconImportedOk') });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('imageInvalid') });
    }
  }

  private async resetKeyIconFor(key: string): Promise<void> {
    await AssetLibrary.resetKeyIcon(key);
    await this.loadKeyIcons();
    this.getUIContext().getPromptAction().showToast({ message: this.t('defaultIconRestored') });
  }

  private async pickFontFile(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const pickerInst = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await pickerInst.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      const font: ImportedFont | null = await FontLibrary.importFromUri(ctx, uris[0]);
      if (font === null) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('fontInvalidOrUnsupported') });
        return;
      }
      this.importedFonts = await FontLibrary.list();
      this.applyImportedFont(font);
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('importFontFailed') });
    }
  }

  private async applyImportedFont(f: ImportedFont): Promise<void> {
    try {
      this.getUIContext().getFont().registerFont({
        familyName: f.family,
        familySrc: 'file://' + f.path
      });
    } catch (err) {
    }
    await AppStore.setUiFont(f.family);
    AppStorage.setOrCreate('uiFont', f.family);
    AppStorage.setOrCreate('themeEpoch', Date.now());
    this.getUIContext().getPromptAction().showToast({ message: this.t('fontImported') });
  }

  private confirmDeleteFont(f: ImportedFont): void {
    this.getUIContext().showAlertDialog({
      message: this.t('deleteFontDesc'),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('delete'),
        fontColor: ThemeColor.token('error'),
        action: () => { this.deleteFont(f); }
      }
    });
  }

  private async deleteFont(f: ImportedFont): Promise<void> {
    this.importedFonts = await FontLibrary.remove(f.family);
    if (this.uiFontGlobal === f.family) {
      await AppStore.setUiFont('系统');
      AppStorage.setOrCreate('uiFont', '系统');
      AppStorage.setOrCreate('themeEpoch', Date.now());
    }
    this.getUIContext().getPromptAction().showToast({ message: this.t('fontDeletedPrefix') + f.family });
  }

  private async refresh(): Promise<void> {
    this.getUIContext().getPromptAction().showToast({ message: this.t('syncingCatalog') });
    await this.refreshOnline();
    this.getUIContext().getPromptAction().showToast({
      message: this.t('catalogUpdated')
    });
  }

  private chooseSort(): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: this.t('sort'),
      buttons: [
        { text: this.t('sortActiveFirst'), color: ThemeColor.menuColor() },
        { text: this.t('sortNameAsc'), color: ThemeColor.menuColor() },
        { text: this.t('sortNameDesc'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      this.sortMode = res.index === 1 ? 'az' : (res.index === 2 ? 'za' : 'active');
    });
  }

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  private isThemeActive(t: StoreItem): boolean {
    if (this.selectedTheme === t.scheme || this.selectedTheme === t.name) {
      return true;
    }
    for (const item of this.themes) {
      if (item.variant.length > 0 && this.baseThemeId(item.id) === this.baseThemeId(t.id) &&
        (this.selectedTheme === item.scheme || this.selectedTheme === item.name)) {
        return true;
      }
    }
    return false;
  }

  private isIconActive(p: IconPackDef): boolean {
    return this.selectedIconPack === p.name;
  }

  private packInstalled(p: IconPackDef): boolean {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    return ThemeUtil.isIconPackInstalled(ctx, p.name);
  }

  private packIconUri(icon: IconDef): string {
    return ThemeIconAsset.displayUrl(icon.url);
  }

  private themeTitle(t: StoreItem): string {
    if (t.variant.length === 0 || t.name.toLowerCase().indexOf(t.variant.toLowerCase()) >= 0) {
      return t.name;
    }
    return t.name + ' · ' + t.variant;
  }

  private hasBaseCard(id: string): boolean {
    const base: string = this.baseThemeId(id);
    if (base === id) {
      return false;
    }
    for (const item of this.themes) {
      if (item.id === base) {
        return true;
      }
    }
    return false;
  }

  private themeList(): StoreItem[] {
    const out: StoreItem[] = [];
    const q: string = this.query.trim().toLowerCase();
    for (const t of this.themes) {
      if (t.variant.length > 0 || this.hasBaseCard(t.id)) {
        continue;
      }
      if (q.length > 0 && t.name.toLowerCase().indexOf(q) < 0 &&
        t.description.toLowerCase().indexOf(q) < 0) {
        continue;
      }
      out.push(t);
    }
    if (this.sortMode === 'az') {
      out.sort((a: StoreItem, b: StoreItem) => a.name.localeCompare(b.name));
    } else if (this.sortMode === 'za') {
      out.sort((a: StoreItem, b: StoreItem) => b.name.localeCompare(a.name));
    } else {
      out.sort((a: StoreItem, b: StoreItem) => {
        const av: number = this.isThemeActive(a) ? 0 : 1;
        const bv: number = this.isThemeActive(b) ? 0 : 1;
        return av - bv;
      });
    }
    return out;
  }

  private iconPackList(): IconPackDef[] {
    const out: IconPackDef[] = [];
    const q: string = this.query.trim().toLowerCase();
    for (const p of this.iconPacks) {
      if (q.length > 0 && p.name.toLowerCase().indexOf(q) < 0) {
        continue;
      }
      out.push(p);
    }
    if (this.sortMode === 'az') {
      out.sort((a: IconPackDef, b: IconPackDef) => a.name.localeCompare(b.name));
    } else if (this.sortMode === 'za') {
      out.sort((a: IconPackDef, b: IconPackDef) => b.name.localeCompare(a.name));
    } else {
      out.sort((a: IconPackDef, b: IconPackDef) => {
        const av: number = this.isIconActive(a) ? 0 : 1;
        const bv: number = this.isIconActive(b) ? 0 : 1;
        return av - bv;
      });
    }
    return out;
  }

  private applyTheme(t: StoreItem): void {
    if (this.previewVariant.length === 0) {
      const base = this.baseTokensOf(t);
      if (base !== null && base.light.size === 0 && base.dark.size === 0 &&
        base.variants.length > 0) {
        this.previewVariant = base.variants[0].key;
      }
    }
    const target = this.previewTheme(t);
    const def = new ThemeDef();
    def.id = target.id;
    def.name = target.name;
    def.scheme = target.scheme.length > 0 ? target.scheme : target.name;
    def.seed = target.seed;
    def.tokensJson = target.tokensJson;
    def.version = target.version;
    ThemeUtil.applyTheme(def);
    this.selectedTheme = def.scheme;
    if (target.tokensJson.length > 0) {
      const tokens: ThemeTokens | null = ThemeTokens.fromJson(target.tokensJson);
      if (tokens !== null) {
        AppStore.setThemeMode(tokens.mode);
      }
    }
    if (this.previewModeOverride.length > 0 && this.modeAvailable(t, this.previewModeOverride)) {
      AppStore.setThemeMode(this.previewModeOverride);
    }
    this.getUIContext().getPromptAction().showToast({
      message: this.t('themeAppliedPrefix') + target.name
    });
  }

  private findThemeById(id: string): StoreItem | null {
    for (const item of this.themes) {
      if (item.id === id) {
        return item;
      }
    }
    return null;
  }

  private async downloadTheme(t: StoreItem): Promise<void> {
    if (this.downloadingThemeId.length > 0) {
      return;
    }
    this.downloadingThemeId = t.id;
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const err: string = await ThemeOnlineStore.downloadTheme(ctx, t);
    this.downloadingThemeId = '';
    await this.load();
    if (err.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: err });
    } else {
      const fresh = this.findThemeById(t.id);
      if (fresh !== null) {
        this.applyTheme(fresh);
      } else {
        this.getUIContext().getPromptAction().showToast({
          message: this.t('downloadedPrefix') + t.name
        });
      }
    }
  }

  private async installIconPack(p: IconPackDef): Promise<void> {
    if (this.iconDownloading) {
      return;
    }
    this.iconDownloading = true;
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    let err: string = '';
    if (p.name === 'Material') {
      const pack = await ThemeUtil.installBuiltinMaterialIcons(ctx);
      if (pack === null) {
        err = this.t('iconPackInstallFailed');
      }
    } else {
      err = await ThemeOnlineStore.downloadIconPack(ctx);
    }
    this.iconDownloading = false;
    if (err.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: err });
    } else {
      this.getUIContext().getPromptAction().showToast({
        message: this.t(p.name === 'Material' ? 'iconPackInstalled' : 'iconPackDownloaded')
      });
    }
    await this.load();
  }

  private applyIconPack(p: IconPackDef): void {
    ThemeUtil.applyIconPack(p);
    this.selectedIconPack = p.name;
    this.getUIContext().getPromptAction().showToast({
      message: this.t('iconPackAppliedPrefix') + p.name
    });
  }

  private async deleteTheme(t: StoreItem): Promise<void> {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (this.expandedTheme === t.name) {
      this.expandedTheme = '';
    }
    this.previewVariant = '';
    await ThemeOnlineStore.deleteTheme(ctx, t);
    await this.load();
    this.getUIContext().getPromptAction().showToast({
      message: this.t('themeDeletedPrefix') + t.name
    });
  }

  private async deleteIconPack(p: IconPackDef): Promise<void> {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await ThemeOnlineStore.deleteIconPack(ctx, p.name);
    await this.load();
    this.getUIContext().getPromptAction().showToast({
      message: this.t('iconPackDeletedPrefix') + p.name
    });
  }

  private async selectAppIcon(info: AppIconInfo): Promise<void> {
    const error: string = await AppIconService.select(info.iconId);
    if (error.length === 0) {
      await this.loadAppIcons();
      this.getUIContext().getPromptAction().showToast({ message: this.t('appIconSwitched') });
    } else {
      this.getUIContext().getPromptAction().showToast({ message: error });
    }
  }

  private async resetAppIcon(): Promise<void> {
    const error: string = await AppIconService.reset();
    if (error.length === 0) {
      await this.loadAppIcons();
      this.getUIContext().getPromptAction().showToast({
        message: this.t('defaultIconRestored')
      });
    } else {
      this.getUIContext().getPromptAction().showToast({ message: error });
    }
  }

  private previewImage(t: StoreItem): string {
    const tokens = this.previewTokens(t);
    if (tokens === null || tokens.backgroundImage.length === 0 ||
      !ThemeIconAsset.exists(tokens.backgroundImage)) {
      return '';
    }
    return ThemeIconAsset.displayUrl(tokens.backgroundImage);
  }

  private baseTokensOf(t: StoreItem): ThemeTokens | null {
    return t.tokensJson.length > 0 ? ThemeTokens.fromJson(t.tokensJson) : null;
  }

  private previewTokens(t: StoreItem): ThemeTokens | null {
    const base = this.baseTokensOf(t);
    if (base === null) {
      return null;
    }
    if (this.previewVariant.length === 0) {
      return base;
    }
    const target: string = this.baseThemeId(t.id) + '.' + this.previewVariant;
    for (const item of this.themes) {
      if (item.id === target && item.tokensJson.length > 0) {
        const variantTokens = this.baseTokensOf(item);
        if (variantTokens !== null) {
          return variantTokens;
        }
      }
    }
    for (const v of base.variants) {
      if (v.key === this.previewVariant) {
        return ThemeTokens.withVariant(base, v);
      }
    }
    return base;
  }

  private baseThemeId(id: string): string {
    const lastDot: number = id.lastIndexOf('.');
    const tail: string = lastDot >= 0 ? id.substring(lastDot + 1) : '';
    if (tail === 'trans' || tail === 'nonbinary' || tail === 'rainbow') {
      return id.substring(0, lastDot);
    }
    return id;
  }

  private previewTheme(t: StoreItem): StoreItem {
    if (this.previewVariant.length === 0) {
      return t;
    }
    const base: string = this.baseThemeId(t.id);
    const target: string = base + '.' + this.previewVariant;
    for (const item of this.themes) {
      if (item.id === target) {
        return item;
      }
    }
    return t;
  }

  private previewMode(t: StoreItem): string {
    const tokens = this.previewTokens(t);
    if (tokens !== null && tokens.modes.length === 1) {
      return tokens.modes[0];
    }
    if (this.previewModeOverride.length > 0) {
      return this.previewModeOverride;
    }
    if (tokens === null) {
      return 'light';
    }
    const mode: string = AppStorage.get<string>('themeMode') ?? 'auto';
    const effective: string = mode === 'auto'
      ? (AppStorage.get<string>('systemColorMode') ?? 'light') : mode;
    return effective === 'dark' ? 'dark' : 'light';
  }

  private previewColor(t: StoreItem, key: string, fallback: string): string {
    const tokens = this.previewTokens(t);
    if (tokens === null) {
      return fallback;
    }
    return tokens.palette(key, this.previewMode(t));
  }

  private modeAvailable(t: StoreItem, mode: string): boolean {
    const tokens = this.previewTokens(t);
    if (tokens === null || tokens.modes.length !== 1) {
      return true;
    }
    return tokens.modes[0] === mode;
  }

  private previewVariants(t: StoreItem): ThemeVariant[] {
    const tokens = this.baseTokensOf(t);
    return tokens === null ? [] : tokens.variants;
  }

  private activeVariantKey(t: StoreItem): string {
    for (const item of this.themes) {
      if (item.variant.length > 0 && this.baseThemeId(item.id) === this.baseThemeId(t.id) &&
        (this.selectedTheme === item.scheme || this.selectedTheme === item.name)) {
        return item.variant;
      }
    }
    return '';
  }

  @Builder
  tabChip(label: string, key: string) {
    Text(this.t(label))
      .fontSize(12)
      .fontColor(this.tab === key ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(this.tab === key ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .borderRadius(14)
      .onClick(() => {
        if (this.tab !== key) {
          this.tab = key;
          AppStorage.setOrCreate('themeStoreTab', key);
          this.clearUrlInput();
          this.onTabEntered();
        }
      })
  }

  private previewOpacity(t: StoreItem): number {
    const tokens = this.previewTokens(t);
    return tokens === null ? 0 : Math.min(0.6, Math.max(0, tokens.backgroundOpacity));
  }

  private previewBlur(t: StoreItem): number {
    const tokens = this.previewTokens(t);
    return tokens === null ? 0 : Math.min(30, Math.max(0, tokens.backgroundBlur));
  }

  private previewRadius(t: StoreItem): number {
    const tokens = this.previewTokens(t);
    return tokens === null ? 10 : tokens.radiusCard;
  }

  @Builder
  fontCard(f: ImportedFont) {
    Column() {
      Row() {
        Column() {
          Text(f.family).fontFamily(AppFont.familyName(f.family)).fontSize(14)
          Text((f.source === 'url' ? this.t('importFromUrl') : this.t('importFromFile'))
            + ' · ' + (f.size / 1024).toFixed(1) + ' KB')
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        ThemeIcon({ iconKey: this.expandedFont === f.family ? 'nav.collapse' : 'nav.expand', iconSize: 18 })
          .margin({ right: 10 })
          .onClick(() => {
            this.expandedFont = this.expandedFont === f.family ? '' : f.family;
          })
        Text(this.t('delete')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12).fontColor(ThemeColor.token('error'))
          .onClick(() => { this.confirmDeleteFont(f); })
      }
      .width('100%')
      if (this.expandedFont === f.family) {
        Column({ space: 6 }) {
          Text('ServerBox 服务器 Aa 123')
            .fontFamily(AppFont.familyName(f.family))
            .fontSize(22)
          Text('ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz 0123456789')
            .fontFamily(AppFont.familyName(f.family))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(10)
        .margin({ top: 10 })
        .borderRadius(8)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
      }
    }
    .padding(12).borderRadius(12).width('100%')
    .backgroundColor(this.uiFontGlobal === f.family
      ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainerLow'))
    .onClick(() => { this.applyImportedFont(f); })
  }

  @Builder
  mockServerCard(t: StoreItem, name: string, cpu: string, mem: string) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        ThemeIcon({
          iconKey: 'nav.server',
          iconSize: 12,
          iconColor: this.previewColor(t, 'onSurfaceVariant', '#8C6B6B')
        })
        Text(name)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.previewColor(t, 'onSurface', '#2D2D2D'))
          .layoutWeight(1)
        Row().width(5).height(5).borderRadius(3)
          .backgroundColor(this.previewColor(t, 'tertiary', '#C2185B'))
      }
      .width('100%')
      Row() {
        Row().width(cpu).height(3).borderRadius(2)
          .backgroundColor(this.previewColor(t, 'primary', '#C2185B'))
      }
      .width('100%')
      .height(3)
      .borderRadius(2)
      .backgroundColor(this.previewColor(t, 'surfaceContainerHighest', '#F7DDE6'))
      Row() {
        Row().width(mem).height(3).borderRadius(2)
          .backgroundColor(this.previewColor(t, 'secondary', '#C2185B'))
      }
      .width('100%')
      .height(3)
      .borderRadius(2)
      .backgroundColor(this.previewColor(t, 'surfaceContainerHighest', '#F7DDE6'))
    }
    .padding({ left: 10, right: 10, top: 8, bottom: 10 })
    .borderRadius(this.previewRadius(t))
    .backgroundColor(this.previewColor(t, 'surfaceContainer', '#F7DDE6'))
    .width('100%')
  }

  @Builder
  mockTabIcon(t: StoreItem, key: string, active: boolean) {
    Column() {
      ThemeIcon({
        iconKey: key,
        iconSize: 13,
        iconColor: active
          ? this.previewColor(t, 'primary', '#C2185B')
          : this.previewColor(t, 'onSurfaceVariant', '#8C6B6B')
      })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  themePreview(t: StoreItem) {
    Column({ space: 8 }) {
      if (this.previewVariants(t).length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.previewVariants(t), (v: ThemeVariant, i: number) => {
            Text(v.name)
              .fontSize(11)
              .fontColor(this.previewVariant === v.key
                ? this.previewColor(t, 'onPrimary', '#FFFFFF')
                : this.previewColor(t, 'onSurfaceVariant', '#8C6B6B'))
              .backgroundColor(this.previewVariant === v.key
                ? this.previewColor(t, 'primary', '#C2185B')
                : this.previewColor(t, 'surfaceContainerHigh', '#F7DDE6'))
              .padding({ left: 12, right: 12, top: 5, bottom: 5 })
              .borderRadius(14)
              .margin({ right: 6, bottom: 6 })
              .onClick(() => { this.previewVariant = v.key; })
          }, (v: ThemeVariant, i: number) => v.key + i.toString())
        }
        .width('100%')
      }
      Row({ space: 8 }) {
        if (this.modeAvailable(t, 'light')) {
          Row({ space: 4 }) {
            ThemeIcon({ iconKey: 'nav.light', iconSize: 14 })
            Text(this.t('light')).fontSize(11)
              .fontColor(this.previewMode(t) === 'light'
                ? this.previewColor(t, 'onPrimary', '#FFFFFF')
                : this.previewColor(t, 'onSurfaceVariant', '#8C6B6B'))
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(12)
          .backgroundColor(this.previewMode(t) === 'light'
            ? this.previewColor(t, 'primary', '#C2185B')
            : this.previewColor(t, 'surfaceContainerHigh', '#F7DDE6'))
          .onClick(() => { this.previewModeOverride = 'light'; })
        }
        if (this.modeAvailable(t, 'dark')) {
          Row({ space: 4 }) {
            ThemeIcon({ iconKey: 'nav.dark', iconSize: 14 })
            Text(this.t('dark')).fontSize(11)
              .fontColor(this.previewMode(t) === 'dark'
                ? this.previewColor(t, 'onPrimary', '#FFFFFF')
                : this.previewColor(t, 'onSurfaceVariant', '#8C6B6B'))
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(12)
          .backgroundColor(this.previewMode(t) === 'dark'
            ? this.previewColor(t, 'primary', '#C2185B')
            : this.previewColor(t, 'surfaceContainerHigh', '#F7DDE6'))
          .onClick(() => { this.previewModeOverride = 'dark'; })
        }
      }
      .width('100%')
      Stack() {
        if (this.previewImage(t).length > 0) {
          Image(this.previewImage(t))
            .width('100%')
            .height(this.previewBgHeight)
            .objectFit(ImageFit.Cover)
            .opacity(this.previewOpacity(t))
            .blur(this.previewBlur(t))
        }
        Column({ space: 6 }) {
          Row({ space: 12 }) {
            Blank()
            ThemeIcon({
              iconKey: 'nav.sort',
              iconSize: 12,
              iconColor: this.previewColor(t, 'onSurfaceVariant', '#8C6B6B')
            })
            ThemeIcon({
              iconKey: 'nav.settings',
              iconSize: 12,
              iconColor: this.previewColor(t, 'onSurfaceVariant', '#8C6B6B')
            })
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8 })
          this.mockServerCard(t, 'web-01', '42%', '68%')
          this.mockServerCard(t, 'db-primary', '18%', '81%')
          Row({ space: 8 }) {
            ThemeIcon({
              iconKey: 'nav.terminal',
              iconSize: 12,
              iconColor: this.previewColor(t, 'onPrimaryContainer', '#FFFFFF')
            })
            Text('ssh web-01')
              .fontSize(11)
              .fontColor(this.previewColor(t, 'onPrimaryContainer', '#FFFFFF'))
          }
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .borderRadius(this.previewRadius(t))
          .backgroundColor(this.previewColor(t, 'primaryContainer', '#F7DDE6'))
          .width('100%')
          Row() {
            this.mockTabIcon(t, 'tab.server', true)
            this.mockTabIcon(t, 'tab.ssh', false)
            this.mockTabIcon(t, 'tab.file', false)
            this.mockTabIcon(t, 'tab.agent', false)
          }
          .width('100%')
          .padding({ top: 7, bottom: 7 })
          .backgroundColor(this.previewColor(t, 'surfaceContainer', '#FFF7F7'))
        }
        .width('100%')
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          const h: Length = newArea.height;
          if (typeof h === 'number') {
            this.previewBgHeight = h;
          }
        })
      }
      .width('100%')
      .backgroundColor(this.previewColor(t, 'surface', '#FFFFFF'))
      .borderRadius(12)
      .clip(true)
    }
    .padding(10)
    .backgroundColor(this.previewColor(t, 'surfaceContainerLow', '#FFF7F7'))
    .borderRadius(12)
    .width('100%')
  }

  @Builder
  themeCard(t: StoreItem) {
    Column() {
      Row() {
        Column() {
          Text(this.themeTitle(t))
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
          if (t.description.length > 0) {
            Text(t.description)
              .fontSize(10)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 4 })
          }
          Text(t.version + (t.size > 0 ? '  ·  ' + (t.size / 1024).toFixed(1) + ' KB' : ''))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick(() => {
          if (t.installed) {
            this.applyTheme(t);
          } else {
            this.downloadTheme(t);
          }
        })

        if (t.installed) {
          ThemeIcon({
            iconKey: 'nav.check',
            iconSize: 18,
            iconColor: this.isThemeActive(t) ? ThemeColor.token('primary') : ''
          })
            .margin({ right: 10 })
            .onClick(() => { this.applyTheme(t); })
        }
        if (t.tokensJson.length > 0) {
          ThemeIcon({ iconKey: this.expandedTheme === t.name ? 'nav.collapse' : 'nav.expand', iconSize: 18 })
            .margin({ right: 10 })
            .onClick(() => {
              const opening: boolean = this.expandedTheme !== t.name;
              this.expandedTheme = opening ? t.name : '';
              if (opening) {
                this.previewVariant = '';
                for (const item of this.themes) {
                  if (item.variant.length > 0 && this.baseThemeId(item.id) === this.baseThemeId(t.id) &&
                    (this.selectedTheme === item.scheme || this.selectedTheme === item.name)) {
                    this.previewVariant = item.variant;
                  }
                }
                if (this.previewVariant.length === 0) {
                  const tokens = this.previewTokens(t);
                  if (tokens !== null && tokens.variants.length > 0) {
                    this.previewVariant = tokens.variants[0].key;
                  }
                }
                this.previewModeOverride = '';
              }
            })
        }
        if (t.installed) {
          ThemeIcon({ iconKey: 'nav.delete', iconSize: 18 })
            .onClick(() => { this.deleteTheme(t); })
        } else if (this.downloadingThemeId === t.id) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(ThemeColor.token('primary'))
        } else {
          ThemeIcon({ iconKey: 'nav.download', iconSize: 18 })
            .onClick(() => { this.downloadTheme(t); })
        }
      }
      .width('100%')

      if (t.installed && this.previewVariants(t).length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.previewVariants(t), (v: ThemeVariant, i: number) => {
            Text(v.name)
              .fontSize(11)
              .fontColor(this.activeVariantKey(t) === v.key
                ? ThemeColor.token('onPrimary')
                : ThemeColor.token('onSurfaceVariant'))
              .backgroundColor(this.activeVariantKey(t) === v.key
                ? ThemeColor.token('primary')
                : ThemeColor.token('surfaceContainerHigh'))
              .padding({ left: 12, right: 12, top: 5, bottom: 5 })
              .borderRadius(14)
              .margin({ right: 6, bottom: 6 })
              .onClick(() => {
                this.previewVariant = v.key;
                if (this.activeVariantKey(t) !== v.key) {
                  this.applyTheme(t);
                }
              })
          }, (v: ThemeVariant, i: number) => v.key + i.toString())
        }
        .width('100%')
        .margin({ top: 8 })
      }

      if (this.expandedTheme === t.name && t.tokensJson.length > 0) {
        this.themePreview(t)
      }
    }
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.isThemeActive(t)
      ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainerLow'))
    .border({ width: this.isThemeActive(t) ? 1 : 0, color: ThemeColor.token('primary') })
    .width('100%')
  }

  private uiIconTotal(): number {
    let n: number = 0;
    for (const g of UI_ICON_GROUPS) {
      n += g.icons.length;
    }
    return n;
  }

  private uiPackActive(p: UiPackInfo): boolean {
    return this.uiIconPack === p.id;
  }

  private applyUiPack(p: UiPackInfo): void {
    if (this.uiPackActive(p)) {
      AppStore.putString('uiIconPack', '');
      AppStorage.setOrCreate('uiIconPack', '');
      this.uiIconPack = '';
      AppStorage.setOrCreate('themeEpoch', Date.now());
      this.getUIContext().getPromptAction().showToast({ message: '已恢复跟随主题图标' });
      return;
    }
    AppStore.putString('uiIconPack', p.id);
    AppStorage.setOrCreate('uiIconPack', p.id);
    this.uiIconPack = p.id;
    AppStorage.setOrCreate('themeEpoch', Date.now());
    this.getUIContext().getPromptAction().showToast({ message: '图标包已应用：' + p.label });
  }

  @Builder
  uiPackCard(p: UiPackInfo) {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.iconPack', iconSize: 20 })
          .margin({ right: 10 })
        Column() {
          Text(p.label + ' UI')
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
          Text((this.uiPackActive(p) ? '使用中 · ' : '') + this.uiIconTotal().toString() + ' 枚图标')
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick(() => { this.applyUiPack(p); })
        ThemeIcon({
          iconKey: this.iconEditMode ? 'nav.unlock' : 'nav.lock',
          iconSize: 18,
          iconColor: this.iconEditMode
            ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant')
        })
          .margin({ right: 10 })
          .onClick(() => { this.toggleIconEditMode(); })
        ThemeIcon({ iconKey: this.expandedUiPack === p.id ? 'nav.collapse' : 'nav.expand', iconSize: 18 })
          .margin({ right: 10 })
          .onClick(() => {
            if (this.expandedUiPack === p.id) {
              this.expandedUiPack = '';
              this.expandedUiGroup = '';
            } else {
              this.expandedUiPack = p.id;
              this.expandedUiGroup = '';
            }
          })
        Text(this.uiPackActive(p) ? '恢复' : '使用')
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('primary'))
          .onClick(() => { this.applyUiPack(p); })
      }
      .width('100%')
      if (this.expandedUiPack === p.id) {
        Column({ space: 8 }) {
          Row() {
            Text(this.iconEditMode
              ? '编辑模式：点击任意图标单独设置，或按分类 / 全部批量导入'
              : '预览模式：点击右上角锁开启图标个性化')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .layoutWeight(1)
            if (this.iconEditMode) {
              Text('全局导入')
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('primary'))
                .backgroundColor(ThemeColor.token('primaryContainer'))
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .borderRadius(12)
                .onClick(() => { this.openGlobalImport(); })
            }
          }
          .width('100%')
          ForEach(UI_ICON_GROUPS, (g: UiIconGroup, gi: number) => {
            Column() {
              Row() {
                Text(g.name)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.token('onSurface'))
                  .layoutWeight(1)
                if (this.iconEditMode) {
                  Text(this.t('importAction'))
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(11)
                    .fontColor(ThemeColor.token('primary'))
                    .padding({ left: 6, right: 6 })
                    .margin({ right: 8 })
                    .onClick(() => { this.openGroupImport(g); })
                }
                Text(g.icons.length.toString() + ' 枚')
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .margin({ right: 8 })
                ThemeIcon({ iconKey: this.expandedUiGroup === g.name ? 'nav.collapse' : 'nav.expand', iconSize: 16 })
              }
              .width('100%')
              .onClick(() => {
                this.expandedUiGroup = this.expandedUiGroup === g.name ? '' : g.name;
              })
              if (this.expandedUiGroup === g.name) {
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(g.icons, (key: string, ii: number) => {
                    Column({ space: 4 }) {
                      Stack({ alignContent: Alignment.TopEnd }) {
                        if (g.kind === 'key' && this.keyIconUrlFor(key).length > 0) {
                          Image(this.keyIconUrlFor(key))
                            .width(22)
                            .height(22)
                            .objectFit(ImageFit.Contain)
                        } else if (g.kind === 'key') {
                          ThemeIcon({
                            iconKey: this.keyIconDefaultIcon(key),
                            iconSize: 22,
                            packOverride: p.id
                          })
                        } else {
                          ThemeIcon({ iconKey: key, iconSize: 22, packOverride: p.id })
                        }
                        if (this.customIconPathFor(key).length > 0) {
                          Column()
                            .width(5)
                            .height(5)
                            .borderRadius(2.5)
                            .backgroundColor(ThemeColor.token('primary'))
                        }
                      }
                      .width(22)
                      .height(22)
                      Text(g.kind === 'key' ? this.keyIconLabel(key) : key)
                        .fontSize(8)
                        .fontColor(ThemeColor.token('onSurfaceVariant'))
                        .maxLines(1)
                    }
                    .width('25%')
                    .padding(6)
                    .onClick(() => {
                      if (!this.iconEditMode) {
                        return;
                      }
                      if (g.kind === 'key') {
                        this.openIconImport(key, this.keyIconLabel(key));
                      } else {
                        this.openIconImport(key, key);
                      }
                    })
                  }, (key: string, ii: number) => key + ii.toString() +
                    (this.iconEditMode ? 'E' : 'V') +
                    (this.customIconPathFor(key).length > 0 ? 'C' : 'D') +
                    this.keyIconEpoch.toString())
                }
                .width('100%')
                .margin({ top: 8 })
              }
            }
            .width('100%')
            .padding(10)
            .borderRadius(10)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          }, (g: UiIconGroup, gi: number) => g.name + gi.toString() + (this.iconEditMode ? 'E' : 'V'))
        }
        .width('100%')
        .margin({ top: 10 })
      }
    }
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.uiPackActive(p)
      ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainerLow'))
    .border({ width: this.uiPackActive(p) ? 1 : 0, color: ThemeColor.token('primary') })
    .width('100%')
  }

  @Builder
  iconPreview(p: IconPackDef) {
    Column() {
      if (p.icons.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(p.icons, (icon: IconDef, index: number) => {
            Column({ space: 4 }) {
              Image(this.packIconUri(icon))
                .width(32)
                .height(32)
                .objectFit(ImageFit.Contain)
              Text(icon.name)
                .fontSize(9)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .maxLines(1)
            }
            .width('25%')
            .padding(6)
          }, (icon: IconDef, index: number) => icon.name + index.toString())
        }
        .width('100%')
      }
    }
    .padding(8)
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
  }

  @Builder
  iconCard(p: IconPackDef) {
    Column() {
      Row() {
        Column() {
          Text(p.name)
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
          Text(this.packInstalled(p)
            ? this.t('iconCount').replace('{0}', p.icons.length.toString())
            : this.t('notDownloadedHint'))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick(() => {
          if (this.packInstalled(p)) {
            this.applyIconPack(p);
          } else {
            this.installIconPack(p);
          }
        })
        if (this.packInstalled(p) && p.icons.length > 0) {
          ThemeIcon({ iconKey: this.expandedIconPack === p.name ? 'nav.collapse' : 'nav.expand', iconSize: 18 })
            .margin({ right: 10 })
            .onClick(() => {
              this.expandedIconPack = this.expandedIconPack === p.name ? '' : p.name;
            })
        }
        if (this.packInstalled(p)) {
          ThemeIcon({ iconKey: 'nav.delete', iconSize: 18 })
            .onClick(() => { this.deleteIconPack(p); })
        } else if (this.iconDownloading) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(ThemeColor.token('primary'))
        } else {
          ThemeIcon({ iconKey: 'nav.download', iconSize: 18 })
            .onClick(() => { this.installIconPack(p); })
        }
      }
      .width('100%')
      if (this.packInstalled(p) && this.expandedIconPack === p.name && p.icons.length > 0) {
        this.iconPreview(p)
      }
    }
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.packInstalled(p) && this.isIconActive(p)
      ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainerLow'))
    .border({
      width: this.packInstalled(p) && this.isIconActive(p) ? 1 : 0,
      color: ThemeColor.token('primary')
    })
    .width('100%')
  }

  @Builder
  appIconCard(info: AppIconInfo) {
    Column() {
      Row() {
        Image(ThemeIconAsset.displayUrl(info.iconUrl))
          .width(44)
          .height(44)
          .objectFit(ImageFit.Contain)
          .margin({ right: 12 })
          .onClick(() => {
            this.expandedAppIcon = this.expandedAppIcon === info.iconId ? '' : info.iconId;
          })
        Column() {
          Text(info.iconId)
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurface'))
          Text(info.enabled ? this.t('inUse') : this.t('tapToSwitch'))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .onClick(() => {
          this.expandedAppIcon = this.expandedAppIcon === info.iconId ? '' : info.iconId;
        })
        if (!info.enabled) {
          ThemeIcon({ iconKey: 'nav.check', iconSize: 18 })
            .onClick(() => { this.selectAppIcon(info); })
        }
      }
      .width('100%')
      if (this.expandedAppIcon === info.iconId) {
        Column() {
          Image(ThemeIconAsset.displayUrl(info.iconUrl))
            .width(120)
            .height(120)
            .objectFit(ImageFit.Contain)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .margin({ top: 10 })
      }
    }
    .padding(12)
    .borderRadius(12)
    .backgroundColor(info.enabled
      ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainerLow'))
    .width('100%')
  }

  @Builder
  mockBgServerCard(name: string, cpu: string, mem: string) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        ThemeIcon({ iconKey: 'nav.server', iconSize: 12, iconColor: ThemeColor.token('onSurfaceVariant') })
        Text(name)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
        Row().width(5).height(5).borderRadius(3)
          .backgroundColor(ThemeColor.token('tertiary'))
      }
      .width('100%')
      Row() {
        Row().width(cpu).height(3).borderRadius(2)
          .backgroundColor(ThemeColor.token('primary'))
      }
      .width('100%')
      .height(3)
      .borderRadius(2)
      .backgroundColor(ThemeColor.token('surfaceContainerHighest'))
      Row() {
        Row().width(mem).height(3).borderRadius(2)
          .backgroundColor(ThemeColor.token('secondary'))
      }
      .width('100%')
      .height(3)
      .borderRadius(2)
      .backgroundColor(ThemeColor.token('surfaceContainerHighest'))
    }
    .padding({ left: 10, right: 10, top: 8, bottom: 10 })
    .borderRadius(10)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .width('100%')
  }

  @Builder
  backgroundPreview(a: ImportedAsset) {
    Stack() {
      Image(AssetLibrary.displayUrl(a.path))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .opacity(0.35)
      Column({ space: 6 }) {
        Row({ space: 12 }) {
          Blank()
          ThemeIcon({ iconKey: 'nav.sort', iconSize: 12, iconColor: ThemeColor.token('onSurfaceVariant') })
          ThemeIcon({ iconKey: 'nav.settings', iconSize: 12, iconColor: ThemeColor.token('onSurfaceVariant') })
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8 })
        this.mockBgServerCard('web-01', '42%', '68%')
        this.mockBgServerCard('db-primary', '18%', '81%')
        Row({ space: 8 }) {
          ThemeIcon({ iconKey: 'nav.terminal', iconSize: 12, iconColor: ThemeColor.token('onPrimaryContainer') })
          Text('ssh web-01')
            .fontSize(11)
            .fontColor(ThemeColor.token('onPrimaryContainer'))
        }
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(10)
        .backgroundColor(ThemeColor.token('primaryContainer'))
        .width('100%')
        Row() {
          ThemeIcon({ iconKey: 'tab.server', iconSize: 13, iconColor: ThemeColor.token('primary') })
            .layoutWeight(1)
          ThemeIcon({ iconKey: 'tab.ssh', iconSize: 13, iconColor: ThemeColor.token('onSurfaceVariant') })
            .layoutWeight(1)
          ThemeIcon({ iconKey: 'tab.file', iconSize: 13, iconColor: ThemeColor.token('onSurfaceVariant') })
            .layoutWeight(1)
          ThemeIcon({ iconKey: 'tab.agent', iconSize: 13, iconColor: ThemeColor.token('onSurfaceVariant') })
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ top: 7, bottom: 7 })
        .backgroundColor(ThemeColor.token('surfaceContainer'))
      }
      .width('100%')
    }
    .width('100%')
    .height(190)
    .backgroundColor(ThemeColor.token('surface'))
    .borderRadius(12)
    .clip(true)
    .margin({ top: 10 })
  }

  @Builder
  backgroundCard(a: ImportedAsset) {
    Column() {
      Row() {
        Image(AssetLibrary.displayUrl(a.path))
          .width(56)
          .height(56)
          .objectFit(ImageFit.Cover)
          .borderRadius(8)
          .onClick(() => { this.applyBackground(a); })
        Column() {
          Text(a.name).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
          Text((a.source === 'url' ? this.t('importFromUrl') : this.t('importFromFile'))
            + ' · ' + (a.size / 1024).toFixed(1) + ' KB')
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 12 })
        .onClick(() => { this.applyBackground(a); })
        ThemeIcon({ iconKey: this.expandedBackground === a.name ? 'nav.collapse' : 'nav.expand', iconSize: 18 })
          .margin({ right: 10 })
          .onClick(() => {
            this.expandedBackground = this.expandedBackground === a.name ? '' : a.name;
          })
        ThemeIcon({ iconKey: 'nav.delete', iconSize: 18 })
          .onClick(() => { this.deleteBackground(a); })
      }
      .width('100%')
      if (this.expandedBackground === a.name) {
        this.backgroundPreview(a)
      }
    }
    .padding(12).borderRadius(12).width('100%')
    .backgroundColor(this.appliedBackgroundPath === a.path
      ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainerLow'))
  }

  build() {
    Stack() {
    ThemeBackdrop()
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22 })
          .onClick(() => { this.onBack(); })
        Text(this.t('themeStore'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
          .margin({ left: 12 })
        if (this.tab === 'theme' || this.tab === 'fonts' || this.tab === 'background') {
          ThemeIcon({ iconKey: 'nav.add', iconSize: 20 })
            .margin({ right: 14 })
            .onClick(() => { this.openImportMenu(); })
        }
        if (this.tab === 'background') {
          ThemeIcon({ iconKey: 'nav.wallpaper', iconSize: 20 })
            .margin({ right: 14 })
            .onClick(() => { this.restoreThemeBackground(); })
        }
        ThemeIcon({ iconKey: 'nav.search', iconSize: 20 })
          .margin({ right: 14 })
          .onClick(() => { this.showSearch = !this.showSearch; })
        ThemeIcon({ iconKey: 'nav.sort', iconSize: 20 })
          .margin({ right: 14 })
          .onClick(() => { this.chooseSort(); })
        ThemeIcon({ iconKey: 'nav.refresh', iconSize: 20 })
          .onClick(() => { this.refresh(); })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      Row({ space: 8 }) {
      this.tabChip('theme', 'theme')
      this.tabChip('iconPack', 'icon')
      this.tabChip('appIcon', 'appicon')
      this.tabChip('font', 'fonts')
      this.tabChip('backgrounds', 'background')
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      if (this.urlKind.length > 0) {
        Row() {
          TextInput({ text: this.urlText, placeholder: this.urlPlaceholder() })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(36)
            .fontSize(12)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.urlText = v; })
          if (this.urlBusy) {
            LoadingProgress()
              .width(20)
              .height(20)
              .margin({ left: 10 })
          } else {
            Text(this.t('importAction')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13).fontColor(ThemeColor.token('primary'))
              .margin({ left: 10 })
              .onClick(() => { this.runUrlImport(); })
          }
          ThemeIcon({ iconKey: 'nav.close', iconSize: 18 })
            .margin({ left: 10 })
            .onClick(() => { this.clearUrlInput(); })
        }
        .width('calc(100% - 32vp)')
        .margin({ left: 16, top: 8 })
      }

      Text(this.updatedText)
        .fontSize(10)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .textAlign(TextAlign.End)
        .padding({ right: 16, top: 8 })

      if (this.showSearch) {
        TextInput({
          placeholder: this.t('searchThemeOrIcon')
        }).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(36)
          .fontSize(13)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .onChange((v: string) => { this.query = v; })
          .width('calc(100% - 32vp)')
          .margin({ left: 16, right: 16, top: 8 })
      }

      List({ space: 10 }) {
        if (this.tab === 'theme') {
          ForEach(this.themeList(), (t: StoreItem, index: number) => {
            ListItem() { this.themeCard(t) }
          }, (t: StoreItem, index: number) => t.id + '|' + t.name + '|' + t.variant + '|' +
            (t.installed ? '1' : '0') + '|' + t.tokensJson.length + '|' + t.version + '|' + index.toString())
        } else if (this.tab === 'icon') {
          ListItem() {
            Text('UI 图标包（导航图标）')
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
              .padding({ top: 4, bottom: 2 })
          }
          ForEach(UI_PACKS, (p: UiPackInfo, index: number) => {
            ListItem() { this.uiPackCard(p) }
          }, (p: UiPackInfo, index: number) => p.id + index.toString() + '|' + this.uiIconPack +
            '|' + this.expandedUiPack + '|' + this.expandedUiGroup + '|' +
            (this.iconEditMode ? 'E' : 'V') + '|' + this.keyIconEpoch.toString())
          ListItem() {
            Text('文件图标包')
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
              .padding({ top: 6, bottom: 2 })
          }
          ForEach(this.iconPackList(), (p: IconPackDef, index: number) => {
            ListItem() { this.iconCard(p) }
          }, (p: IconPackDef, index: number) => p.name + index.toString())
        } else if (this.tab === 'fonts') {
          ListItem() {
            Column() {
              if (this.importedFonts.length === 0) {
                Text(this.t('noImportedFonts')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant'))
                  .width('100%').margin({ top: 16 })
              }
            }
            .width('100%').padding({ top: 4, bottom: 8 })
          }
          ForEach(this.importedFonts, (f: ImportedFont) => {
            ListItem() { this.fontCard(f) }
          }, (f: ImportedFont) => f.family + '|' + f.path + '|' + f.size.toString() + '|' +
            (this.expandedFont === f.family ? 'e' : '0'))
        } else if (this.tab === 'background') {
          if (this.backgrounds.length === 0) {
            ListItem() {
              Text(this.t('noImportedBackgrounds')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12).fontColor(ThemeColor.token('onSurfaceVariant'))
                .width('100%').margin({ top: 16 })
            }
          }
          ForEach(this.backgrounds, (a: ImportedAsset) => {
            ListItem() { this.backgroundCard(a) }
          }, (a: ImportedAsset) => a.name + '|' + a.path + '|' + a.size.toString() + '|' +
            (this.appliedBackgroundPath === a.path ? '1' : '0') + '|' +
            (this.expandedBackground === a.name ? 'e' : '0'))
         } else {
          ListItem() {
            Column() {
              if (this.appIconMessage.length > 0) {
                Text(this.appIconMessage).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(11)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .width('100%')
                  .padding(12)
              }
              Text(this.t('restoreDefaultIcon')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontColor(ThemeColor.token('primary'))
                .onClick(() => { this.resetAppIcon(); })
                .padding(12)
            }
          }
          ForEach(this.appIcons, (info: AppIconInfo, index: number) => {
            ListItem() { this.appIconCard(info) }
          }, (info: AppIconInfo, index: number) => info.iconId + index.toString() + '|' +
            (this.expandedAppIcon === info.iconId ? 'e' : '0'))
        }
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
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
