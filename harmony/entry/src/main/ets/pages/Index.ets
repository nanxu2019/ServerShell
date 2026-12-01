import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { AppStore, Snippet } from '../store/AppStore';
import { ServerEditPage as ServerEditOverlayPage } from './ServerEditPage';
import { SnippetEditPage } from '../view/SnippetEditPage';
import { TerminalPage } from '../view/TerminalPage';
import { ServerListPage } from '../view/ServerListPage';
import { ServerDetailPage } from '../view/ServerDetailPage';
import { AboutPage } from '../view/AboutPage';
import { SettingsHomePage, SettingsAppPage, SettingsServerPage, SettingsTerminalPage,
  SettingsFilePage, SettingsContainerPage } from '../view/SettingsPages';
import { FileTab } from '../view/FileTab';
import { ThemeStorePage } from '../view/ThemeStorePage';
import { AppFont } from '../service/AppFont';
import { ThemeTokens } from '../service/ThemeTokens';
import { ThemeIconAsset } from '../service/ThemeIconAsset';
import { ThemeIcon } from '../view/ThemeIcon';
import { ThemeUtil, IconPackDef } from '../service/ThemeUtil';
import { ThemeColor } from '../service/ThemeColor';
import { I18n } from '../service/I18n';
import { ThemeBackdrop } from '../view/ThemeBackdrop';
import { BackIntercept } from '../service/BackIntercept';
import { KeyBindings, KbCommandDef, KB_COMMANDS } from '../service/KeyBindings';

const CANON_TABS: string[] = ['server', 'terminal', 'file', 'snippet', 'settings'];
const DEFAULT_BAR_TABS: string[] = ['server', 'terminal', 'file'];

@Entry
@Component
struct Index {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @State snippets: Snippet[] = [];
  @State @Watch('onFsOrientation') currentTab: number = 0;
  @State tabKeys: string[] = ['server', 'terminal', 'file'];
  @State moreSheetOpen: boolean = false;
  @StorageProp('serverConnStats') serverConnStats: string = '';
  @StorageProp('serverConnBadge') serverConnBadge: boolean = false;
  @StorageProp('homeTabsEpoch') @Watch('onHomeTabsEpoch') homeTabsEpoch: number = 0;
  @StorageProp('themeAccent') themeAccent: string = ThemeColor.token('primary');
  @StorageProp('themeEpoch') @Watch('onThemeEpoch') themeEpoch: number = 0;
  @StorageProp('langEpoch') @Watch('onLangEpoch') langEpoch: number = 0;
  @StorageProp('themeTokens') themeTokensJson: string = '';
  @StorageProp('themeMode') themeMode: string = 'auto';
  @StorageProp('uiFont') uiFont: string = '系统';
  @State rootTick: number = 0;
  @State showSplash: boolean = false;
  @State splashImage: string = '';
  @State splashColorValue: string = '';
  @State @Watch('onFsOrientation') settingsRoute: string = '';
  @State keepAliveEnabled: boolean = true;
  @StorageProp('snippetListDirty') @Watch('onDirty') snippetListDirty: number = 0;
  @StorageProp('pendingUri') @Watch('onPendingUri') pendingUri: string = '';
  @StorageProp('switchTabRequest') @Watch('onSwitchTab') switchTabRequest: number = -1;
  @StorageProp('editServerRequest') @Watch('onEditRequest') editServerRequest: number = -1;
  @StorageProp('editWindowOpen') editWindowOpen: boolean = false;
  @StorageProp('popRequest') @Watch('onPopRequest') popRequest: number = 0;
  @StorageProp('kbAction') @Watch('onKbAction') kbAction: string = '';
  @StorageLink('fullScreen') @Watch('onFsOrientation') fullScreenOn: boolean = false;
  @StorageLink('fsManual') @Watch('onFsOrientation') fsManual: boolean = false;
  @Provide('navStack') navStack: NavPathStack = new NavPathStack();
  private tabsController: TabsController = new TabsController();

  onPageShow(): void {
    this.handlePendingUri();
    this.loadSnippets();
    this.requestRootFocus();
  }

  onBackPress(): boolean {
    if (BackIntercept.popTop()) {
      return true;
    }
    if (this.settingsRoute.length > 0) {
      this.settingsRoute = this.settingsRoute === 'themeStore' ? 'app' : '';
      return true;
    }
    return false;
  }

  private onThemeEpoch(): void {
    this.rootTick++;
    this.requestRootFocus();
  }

  private onLangEpoch(): void {
    this.rootTick++;
    this.requestRootFocus();
  }

  private rootKey(): string {
    return 'root_' + this.rootTick.toString() + '_' + this.themeEpoch.toString() +
      '_' + this.langEpoch.toString() + '_' + this.uiFont;
  }

  private requestRootFocus(): void {
    setTimeout(() => {
      try {
        this.getUIContext().getFocusController().requestFocus(this.rootKey());
      } catch (err) {
      }
    }, 80);
  }

  private onRootKey(event: KeyEvent): void {
    if (event.type === KeyType.Up) {
      KeyBindings.trackKey(event.keyCode, false);
      return;
    }
    KeyBindings.trackKey(event.keyCode, true);
    const digit: number = KeyBindings.homeTabDigit(event.keyCode);
    if (digit >= 1 && digit <= this.tabKeys.length) {
      this.currentTab = this.allTabKeys().indexOf(this.tabKeys[digit - 1]);
      return;
    }
    const chord: string = KeyBindings.chordFromEvent(event.keyCode);
    if (chord.length === 0) {
      return;
    }
    for (const cmd of KB_COMMANDS) {
      if (cmd.fixed || cmd.unavailable) {
        continue;
      }
      if (KeyBindings.chordOf(cmd) !== chord) {
        continue;
      }
      if (!this.kbScopeActive(cmd)) {
        continue;
      }
      AppStorage.setOrCreate('kbAction', cmd.id + ':0:' + Date.now().toString());
      return;
    }
  }

  private kbScopeActive(cmd: KbCommandDef): boolean {
    if (cmd.scope === 'global') {
      return true;
    }
    if (cmd.scope === 'settings') {
      return this.settingsRoute.length > 0 || this.currentTabKey() === 'settings';
    }
    if (cmd.scope === 'serverTab') {
      return this.settingsRoute.length === 0 && this.currentTabKey() === 'server';
    }
    return false;
  }

  private onKbAction(): void {
    const parts: string[] = this.kbAction.split(':');
    if (parts.length < 3) {
      return;
    }
    const id: string = parts[0];
    const param: number = Number(parts[1]);
    if (id === 'home.tab') {
      if (param >= 1 && param <= this.tabKeys.length) {
        this.currentTab = this.allTabKeys().indexOf(this.tabKeys[param - 1]);
        this.requestRootFocus();
      }
      return;
    }
    if (id === 'app.settings') {
      const idx: number = this.allTabKeys().indexOf('settings');
      if (idx < 0) {
        return;
      }
      if (this.settingsRoute.length > 0 && this.settingsRoute !== 'app' && this.settingsRoute !== 'themeStore') {
        return;
      }
      this.currentTab = idx;
      this.settingsRoute = 'app';
      this.requestRootFocus();
      return;
    }
    if (id === 'settings.search') {
      const idx: number = this.allTabKeys().indexOf('settings');
      if (idx < 0) {
        return;
      }
      this.settingsRoute = '';
      this.currentTab = idx;
      AppStorage.setOrCreate('kbFocusSearch', Date.now());
      return;
    }
    if (id === 'server.list') {
      const idx: number = this.allTabKeys().indexOf('server');
      if (idx >= 0) {
        this.currentTab = idx;
        this.requestRootFocus();
      }
      return;
    }
    if (id === 'server.prev' || id === 'server.next') {
      AppStorage.setOrCreate('kbServerCycle', id + ':' + Date.now().toString());
      return;
    }
    if (id === 'server.close') {
      AppStorage.setOrCreate('kbServerClose', Date.now());
      return;
    }
  }

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  private setupSplash(json: string): void {
    const tokens: ThemeTokens | null = ThemeTokens.fromJson(json);
    if (tokens === null || tokens.splashDuration <= 0) {
      return;
    }
    this.splashImage = ThemeIconAsset.exists(tokens.splashLogo)
      ? ThemeIconAsset.displayUrl(tokens.splashLogo) : '';
    this.splashColorValue = ThemeColor.token(tokens.splashColor.length > 0 ? tokens.splashColor : 'surface');
    this.showSplash = true;
    const ms: number = Math.min(2000, Math.max(300, tokens.splashDuration));
    setTimeout(() => { this.showSplash = false; }, ms);
  }

  aboutToAppear(): void {
    AppStorage.setOrCreate('activeSessionCount', 0);
    const hostCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    AppFont.initialize(hostCtx, this.getUIContext());
    ThemeIconAsset.ensureBuiltinUiIcons(hostCtx);
    AppStore.getThemeSeed().then((v: string) => {
      AppStorage.setOrCreate('themeAccent', v);
    });
    AppStore.getString('themeTokens', '').then((v: string) => {
      if (v.length > 0) {
        AppStorage.setOrCreate('themeTokens', v);
        this.setupSplash(v);
      }
      AppStore.getBool('themeSeedFollowSystem', true).then((follow: boolean) => {
        if (follow) {
          const raw: string = ThemeColor.token('primary');
          const seed: string = raw.length === 9 ? '#' + raw.substring(3) : raw;
          AppStorage.setOrCreate('themeSeed', seed);
          AppStorage.setOrCreate('themeAccent', seed);
          AppStore.setThemeSeed(seed);
        } else {
          AppStore.getThemeSeed().then((s: string) => {
            AppStorage.setOrCreate('themeSeed', s);
            AppStorage.setOrCreate('themeAccent', s);
          });
        }
      });
    });
    AppStore.getThemeMode().then((v: string) => {
      AppStorage.setOrCreate('themeMode', v);
    });
    AppStore.getString('customBackground', '').then((v: string) => {
      AppStorage.setOrCreate('customBackground', v);
    });
    AppStore.getString('uiIconPack', '').then((v: string) => {
      AppStorage.setOrCreate('uiIconPack', v);
    });
    const cachedLang: string = AppStorage.get<string>('appLanguage') ?? '';
    AppStore.getLanguage().then((v: string) => {
      AppStorage.setOrCreate('appLanguage', v);
      if (v !== cachedLang) {
        AppStorage.setOrCreate('langEpoch', Date.now());
      }
    });
    AppStore.getUiFont().then((v: string) => {
      AppStorage.setOrCreate('uiFont', v);
      AppFont.restore(this.getUIContext());
    });
    AppStore.getString('activeIconMap', '').then((v: string) => {
      if (v.length > 0) {
        AppStorage.setOrCreate('iconMap', v);
        return;
      }
      ThemeUtil.installBuiltinDevicons(hostCtx)
        .then((pack: IconPackDef | null) => {
          if (pack !== null) {
            ThemeUtil.applyIconPack(pack);
          }
        });
    });
    AppStore.getKeepAliveInBackground().then((v: boolean) => {
      this.keepAliveEnabled = v;
    });
    this.loadHomeTabs();
    this.loadSnippets();
    this.syncWindowOrientation();
    KeyBindings.load();
  }

  private loadHomeTabs(): void {
    AppStore.getString('homeTabs', '').then((v: string) => {
      let keys: string[] = [];
      let stored: boolean = false;
      if (v.length > 0) {
        try {
          const parsed = JSON.parse(v) as string[];
          if (Array.isArray(parsed)) {
            keys = parsed;
            stored = true;
          }
        } catch (err) {
          keys = [];
        }
      }
      if (stored && keys.length === CANON_TABS.length) {
        let legacy: boolean = true;
        for (const k of CANON_TABS) {
          if (keys.indexOf(k) < 0) {
            legacy = false;
            break;
          }
        }
        if (legacy) {
          keys = [];
        }
      }
      if (keys.length === 0) {
        keys = DEFAULT_BAR_TABS.slice();
      }
      const valid: string[] = [];
      for (const k of keys) {
        if (CANON_TABS.indexOf(k) >= 0 && valid.indexOf(k) < 0) {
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
      const prevKey: string = this.currentTabKey();
      this.tabKeys = valid;
      let nextIdx: number = prevKey.length > 0 ? this.allTabKeys().indexOf(prevKey) : -1;
      if (nextIdx < 0) {
        nextIdx = 0;
      }
      this.currentTab = nextIdx;
    });
  }

  private allTabKeys(): string[] {
    const out: string[] = this.tabKeys.slice();
    for (const k of CANON_TABS) {
      if (out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    return out;
  }

  private hiddenTabKeys(): string[] {
    const out: string[] = [];
    for (const k of CANON_TABS) {
      if (this.tabKeys.indexOf(k) < 0) {
        out.push(k);
      }
    }
    return out;
  }

  private currentTabKey(): string {
    const all: string[] = this.allTabKeys();
    return this.currentTab >= 0 && this.currentTab < all.length ? all[this.currentTab] : 'server';
  }

  private onHomeTabsEpoch(): void {
    this.loadHomeTabs();
  }

  private onDirty(): void {
    this.loadSnippets();
  }

  private onSwitchTab(): void {
    if (this.switchTabRequest >= 0 && this.switchTabRequest < CANON_TABS.length) {
      const key: string = CANON_TABS[this.switchTabRequest];
      const idx: number = this.allTabKeys().indexOf(key);
      if (idx >= 0) {
        this.currentTab = idx;
      }
    }
  }

  private onEditRequest(): void {
    if (this.editServerRequest >= 0) {
      this.navStack.pop();
    }
  }

  private onPopRequest(): void {
    if (this.popRequest > 0) {
      this.navStack.pop();
    }
  }

  private onPendingUri(): void {
    this.handlePendingUri();
  }

  private onFsOrientation(): void {
    this.syncWindowOrientation();
  }

  private syncWindowOrientation(): void {
    if (deviceInfo.deviceType !== 'phone') {
      return;
    }
    const serverIdx: number = this.allTabKeys().indexOf('server');
    const active: boolean = this.settingsRoute.length === 0 &&
      this.currentTab === serverIdx &&
      (this.fullScreenOn || this.fsManual);
    const hostCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    window.getLastWindow(hostCtx)
      .then((win: window.Window) => {
        return win.setPreferredOrientation(
          active ? window.Orientation.AUTO_ROTATION_RESTRICTED : window.Orientation.PORTRAIT);
      })
      .catch(() => {
      });
  }

  private handlePendingUri(): void {
    const uri: string = AppStorage.get<string>('pendingUri') ?? '';
    if (uri.length === 0) {
      return;
    }
    AppStorage.setOrCreate('pendingUri', '');
    if (uri.indexOf('/server') >= 0) {
      this.currentTab = this.allTabKeys().indexOf('server');
    } else if (uri.indexOf('/ssh') >= 0) {
      this.currentTab = this.allTabKeys().indexOf('terminal');
    } else if (uri.indexOf('/snippet') >= 0) {
      this.currentTab = this.allTabKeys().indexOf('snippet');
    }
  }

  private tk(key: string, fallback: string): string {
    if (this.themeTokensJson.length === 0) {
      return fallback;
    }
    const tokens = ThemeTokens.fromJson(this.themeTokensJson);
    if (tokens === null) {
      return fallback;
    }
    return tokens.palette(key, this.themeMode === 'dark' ? 'dark' : 'light');
  }

  private async loadSnippets(): Promise<void> {
    this.snippets = await AppStore.getSnippets();
  }

  build() {
    Stack() {
    ThemeBackdrop()
    Navigation(this.navStack) {
      Column() {
        Tabs({ barPosition: BarPosition.End, index: this.currentTab, controller: this.tabsController }) {
          ForEach(this.allTabKeys(), (key: string) => {
            TabContent() {
              this.tabPage(key)
            }
          }, (key: string) => key)
        }
        .barHeight(0)
        .scrollable(false)
        .onChange((index: number) => {
          this.currentTab = index;
          this.requestRootFocus();
        })
        .key('tabs_' + this.langEpoch.toString() + '_' + this.uiFont + '_' + this.tabKeys.join(','))
        .layoutWeight(1)
        .width('100%')

        Row() {
          ForEach(this.tabKeys, (key: string) => {
            Column() {
              this.barItemBody(key)
            }
            .layoutWeight(1)
            .height(54)
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              this.currentTab = this.allTabKeys().indexOf(key);
              this.requestRootFocus();
            })
          }, (key: string) => key + '_' + this.currentTab.toString())
          if (this.hiddenTabKeys().length > 0) {
            Column() {
              this.moreItemBody()
            }
            .layoutWeight(1)
            .height(54)
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              this.moreSheetOpen = true;
            })
          }
        }
        .width('100%')
        .height(56)
        .backgroundColor(this.tk('surfaceContainer', ThemeColor.token('surfaceContainer')))
        .bindSheet($$this.moreSheetOpen, this.moreSheetContent(), {
          detents: [SheetSize.FIT_CONTENT],
          dragBar: true
        })
      }
      .width('100%')
      .height('100%')
    }
    .navDestination(this.pageMap)
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .backgroundColor(Color.Transparent)

    if (this.settingsRoute === 'app') {
      SettingsAppPage({
        onBack: () => { this.settingsRoute = ''; },
        onOpenStore: () => { this.settingsRoute = 'themeStore'; }
      })
    }
    if (this.settingsRoute === 'themeStore') {
      ThemeStorePage({ onBack: () => { this.settingsRoute = 'app'; } })
    }
    if (this.settingsRoute === 'server') {
      SettingsServerPage({ onBack: () => { this.settingsRoute = ''; } })
    }
    if (this.settingsRoute === 'terminal') {
      SettingsTerminalPage({ onBack: () => { this.settingsRoute = ''; } })
    }
    if (this.settingsRoute === 'file') {
      SettingsFilePage({ onBack: () => { this.settingsRoute = ''; } })
    }
    if (this.settingsRoute === 'container') {
      SettingsContainerPage({ onBack: () => { this.settingsRoute = ''; } })
    }
    if (this.settingsRoute === 'about') {
      AboutPage({ onBack: () => { this.settingsRoute = ''; } })
    }
    if (this.editWindowOpen) {
      ServerEditOverlayPage()
    }
    if (this.showSplash) {
      Column() {
        if (this.splashImage.length > 0) {
          Image(this.splashImage)
            .width(160)
            .height(160)
            .objectFit(ImageFit.Contain)
        }
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.splashColorValue)
    }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tk('surface', ThemeColor.token('surface')))
    .key(this.rootKey())
    .focusable(true)
    .onKeyEvent((event: KeyEvent) => { this.onRootKey(event); })
  }

  @Builder
  tabPage(key: string) {
    if (key === 'server') {
      ServerListPage()
    } else if (key === 'terminal') {
      TerminalPage()
    } else if (key === 'file') {
      FileTab()
    } else if (key === 'snippet') {
      this.snippetPage()
    } else if (key === 'settings') {
      this.settingsPage()
    }
  }

  private tabIconOf(key: string): string {
    if (key === 'server') {
      return 'tab.server';
    }
    if (key === 'terminal') {
      return 'nav.terminal';
    }
    if (key === 'file') {
      return 'tab.file';
    }
    if (key === 'snippet') {
      return 'tab.snippet';
    }
    return 'nav.settings';
  }

  private tabTextOf(key: string): string {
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

  @Builder
  barItemBody(key: string) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        ThemeIcon({ iconKey: this.tabIconOf(key), iconSize: 22,
          iconColor: this.currentTabKey() === key ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant') })
        if (key === 'server' && this.serverConnBadge && this.serverConnStats.length > 0) {
          Text(this.serverConnStats)
            .fontSize(8)
            .fontColor(ThemeColor.token('onPrimary'))
            .backgroundColor(ThemeColor.token('primary'))
            .borderRadius(8)
            .padding({ left: 4, right: 4, top: 1, bottom: 1 })
            .constraintSize({ minWidth: 14 })
            .maxLines(1)
        }
      }
      .height(24)
      Text(this.t(this.tabTextOf(key))).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(this.currentTabKey() === key ? ThemeColor.token('primary') : ThemeColor.fg(ThemeColor.token('onSurface')))
        .fontFamily(AppFont.familyName(this.uiFont))
        .margin({ top: 2 })
    }
    .width('100%')
    .height(52)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  moreItemBody() {
    Column() {
      ThemeIcon({ iconKey: 'nav.more', iconSize: 22, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(this.t('more')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.fg(ThemeColor.token('onSurface')))
        .fontFamily(AppFont.familyName(this.uiFont))
        .margin({ top: 2 })
    }
    .width('100%')
    .height(52)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  moreSheetContent() {
    Column() {
      ForEach(this.hiddenTabKeys(), (key: string) => {
        Row() {
          ThemeIcon({ iconKey: this.tabIconOf(key), iconSize: 20, iconColor: ThemeColor.token('onSurfaceVariant') })
          Text(this.t(this.tabTextOf(key)))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontColor(ThemeColor.token('onSurface'))
            .margin({ left: 14 })
            .layoutWeight(1)
        }
        .width('100%')
        .height(48)
        .padding({ left: 18, right: 18 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.moreSheetOpen = false;
          this.currentTab = this.allTabKeys().indexOf(key);
          this.requestRootFocus();
        })
      }, (key: string) => key)

      Divider()
        .color(ThemeColor.token('outlineVariant'))
        .margin({ left: 18, right: 18, top: 4, bottom: 4 })

      Row() {
        ThemeIcon({ iconKey: 'nav.tabs', iconSize: 20, iconColor: ThemeColor.token('onSurfaceVariant') })
        Text(this.t('homeTabs'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontColor(ThemeColor.token('onSurface'))
          .margin({ left: 14 })
          .layoutWeight(1)
      }
      .width('100%')
      .height(48)
      .padding({ left: 18, right: 18 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.moreSheetOpen = false;
        this.settingsRoute = 'app';
      })
    }
    .width('100%')
    .padding({ top: 6, bottom: 12 })
  }

  @Builder
  pageMap(name: string) {
    if (name === 'SnippetEdit') {
      SnippetEditPage()
    }
    if (name === 'ServerDetail') {
      ServerDetailPage()
    }

  }

  @Builder
  filePage() {
    Column() {
      Text('文件 (SFTP)').fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .padding(16)
      Column() {
        Text('SFTP 占位页').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
        Text('原端 SFTP 基于 dartssh2 的 sftp 通道；当前 SSH 内核已具备会话通道，\n后续可在 Rust 内核中增加 sftp 子系统并对 ArkTS 暴露文件接口。').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ top: 10 })
      }
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  snippetPage() {
    Column() {
      Row() {
        Text('脚本片段').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .layoutWeight(1)
        Text('+').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(22)
          .fontColor(ThemeColor.token('primary'))
          .onClick(() => { this.navStack.pushPathByName('SnippetEdit', -1); })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      if (this.snippets.length === 0) {
        Column() {
          Text('暂无脚本片段').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(16)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .width('100%')
      } else {
        List({ space: 10 }) {
          ForEach(this.snippets, (sn: Snippet) => {
            ListItem() {
              Row() {
                Column() {
                  Text(sn.name).fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                  Text(sn.script).fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(12)
                    .fontColor(ThemeColor.token('onSurfaceVariant'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .margin({ top: 3 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .padding(14)
              .borderRadius(12)
              .backgroundColor(ThemeColor.token('surfaceContainer'))
              .width('100%')
              .onClick(() => { this.navStack.pushPathByName('SnippetEdit', sn.id); })
            }
          }, (sn: Snippet) => sn.id.toString() + '_' + sn.name)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  settingsPage() {
    SettingsHomePage({
      onSelect: (route: string) => {
        if (route === 'ai' || route === 'backup' || route === 'privatekey' || route === 'bmc') {
          this.getUIContext().getPromptAction().showToast({ message: '该分类将在后续版本开放' });
          return;
        }
        this.settingsRoute = route;
      }
    })
  }
}
