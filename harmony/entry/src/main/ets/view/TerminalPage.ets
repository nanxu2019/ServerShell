import { AppFont } from '../service/AppFont';
import { webview } from '@kit.ArkWeb';
import { util } from '@kit.ArkTS';
import { AppStore, ServerInfo } from '../store/AppStore';
import { ServerStatusService, ServerStatusSnapshot } from '../service/ServerStatusService';
import { SshSession, SshConnectResult, SshDest } from '../service/SshSession';
import { SshAuth } from '../service/SshAuth';
import { AnsiParser, TermSpan } from '../util/AnsiParser';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';
import { BackIntercept } from '../service/BackIntercept';
import { KeyBindings, KB_COMMANDS } from '../service/KeyBindings';

export const TERM_KEY_KEYS: string[] = [
  'esc', 'alt', 'home', 'up', 'end', 'pgup', 'tab',
  'shift', 'ctrl', 'left', 'down', 'right', 'pgdn', 'ime'
];

interface JsMessage {
  type?: string;
  data?: string;
  cols?: number;
  rows?: number;
  cmd?: string;
  digit?: number;
}

class TerminalBridge {
  onMessage: (msg: string) => void = (msg: string) => {
  };

  postMessage(msg: string): void {
    this.onMessage(msg);
  }
}

@Component
export struct TerminalPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @State servers: ServerInfo[] = [];
  @State serverIdx: number = 0;
  @State statusText: string = '未连接';
  @State connected: boolean = false;
  @State ctrlOn: boolean = false;
  @State altOn: boolean = false;
  @State shiftOn: boolean = false;
  @State showMonitor: boolean = true;
  @State hasMonitorData: boolean = false;
  @State monCpu: number = 0;
  @State monMem: number = 0;
  @State monDisk: number = 0;
  @State monNetIn: number = 0;
  @State monNetOut: number = 0;
  @State showShortcuts: boolean = true;
  @State keyBarKeys: string[] = TERM_KEY_KEYS.slice();
  @StorageProp('termKeysEpoch') @Watch('onTermKeysEpoch') termKeysEpoch: number = 0;
  @StorageProp('kbEpoch') @Watch('onKbEpoch') kbEpoch: number = 0;
  @State showTerminalSettings: boolean = false;
  @State terminalFontSize: number = 13;
  @State terminalLineHeight: number = 1.2;
  @State terminalTheme: string = 'pink';
  @State softInput: boolean = true;
  private monTimerId: number = -1;
  @State renderMode: string = 'native';
  @StorageProp('terminalRenderMode') @Watch('onModeChange') renderModeKey: string = 'web';
  @StorageProp('terminalFontSize') @Watch('onTerminalSetting') fontSizeKey: number = 13;
  @StorageProp('terminalLineHeight') @Watch('onTerminalSetting') lineHeightKey: number = 1.2;
  @StorageProp('terminalTheme') @Watch('onTerminalSetting') themeKey: string = 'pink';
  @StorageProp('terminalSoftInput') @Watch('onTerminalSetting') softInputKey: boolean = true;
  @State nativeLines: TermSpan[][] = [];
  @State nativePlainText: string = '';
  @State nativeInput: string = '';
  @State nativeVer: number = 0;
  private parser: AnsiParser = new AnsiParser();
  private parserVer: number = -1;
  private scroller: Scroller = new Scroller();

  private onModeChange(): void {
    this.renderMode = AppStorage.get<string>('terminalRenderMode') ?? 'web';
    this.pageReady = this.renderMode === 'native';
    if (this.renderMode === 'web') {
      this.proxyRegistered = false;
    }
  }

  private decodeChunk(b64: string): string {
    try {
      const bytes: Uint8Array = new util.Base64Helper().decodeSync(b64);
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    } catch (err) {
      return '';
    }
  }

  private scrollToBottom(): void {
    try {
      setTimeout(() => {
        this.scroller.scrollEdge(Edge.Bottom);
      }, 16);
    } catch (err) {
    }
  }
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: TerminalBridge = new TerminalBridge();
  private sessionId: number = -1;
  private pollTimer: number = -1;
  private lastState: number = -1;
  private triedAlt: boolean = false;
  private proxyRegistered: boolean = false;
  private pageReady: boolean = false;
  private sessionCounted: boolean = false;
  private cols: number = 80;
  private rows: number = 24;

  aboutToAppear(): void {
    BackIntercept.register('terminal', (): boolean => { return this.handleBack(); });
    try {
      this.getUIContext().setKeyboardAvoidMode(0);
    } catch (err) {
    }
    this.loadKeyBarKeys();
    AppStore.getServers().then((list: ServerInfo[]) => {
      this.servers = list;
      if (list.length > 0) {
        let idx: number = 0;
        for (let i = 0; i < list.length; i++) {
          if (list[i].autoConnect) {
            idx = i;
            break;
          }
        }
        this.serverIdx = idx;
        this.refreshMonitor();
        if (list[idx].autoConnect) {
          this.connect();
        }
      }
    });
    this.bridge.onMessage = (msg: string) => {
      this.onJsMessage(msg);
    };
    this.monTimerId = setInterval(() => {
      this.refreshMonitor();
    }, 30000);
    this.renderMode = AppStorage.get<string>('terminalRenderMode') ?? 'web';
    this.pageReady = this.renderMode === 'native';
    this.loadTerminalSettings();
  }

  private onTerminalSetting(): void {
    this.loadTerminalSettings();
  }

  private onKbEpoch(): void {
    this.injectKbChords();
  }

  private loadTerminalSettings(): void {
    this.terminalFontSize = AppStorage.get<number>('terminalFontSize') ?? 13;
    this.terminalLineHeight = AppStorage.get<number>('terminalLineHeight') ?? 1.2;
    this.terminalTheme = AppStorage.get<string>('terminalTheme') ?? 'pink';
    this.softInput = AppStorage.get<boolean>('terminalSoftInput') ?? true;
    AppStore.getTerminalFontSize().then((v: number) => { this.terminalFontSize = v; });
    AppStore.getTerminalLineHeight().then((v: number) => { this.terminalLineHeight = v; });
    AppStore.getTerminalTheme().then((v: string) => { this.terminalTheme = v; });
    AppStore.getTerminalSoftInput().then((v: boolean) => { this.softInput = v; });
  }

  private themeBackground(): string {
    if (this.terminalTheme === 'dark') {
      return ThemeColor.token('surface');
    }
    if (this.terminalTheme === 'light') {
      return ThemeColor.token('surface');
    }
    return ThemeColor.token('surfaceContainerLow');
  }

  private themeForeground(): string {
    if (this.terminalTheme === 'dark') {
      return ThemeColor.token('outlineVariant');
    }
    return ThemeColor.token('onSurface');
  }

  private themeKeyColor(): string {
    if (this.terminalTheme === 'dark') {
      return ThemeColor.token('primaryContainer');
    }
    return ThemeColor.token('primary');
  }

  aboutToDisappear(): void {
    BackIntercept.unregister('terminal');
    this.disconnect();
    if (this.monTimerId >= 0) {
      clearInterval(this.monTimerId);
      this.monTimerId = -1;
    }
  }

  private handleBack(): boolean {
    if (this.showTerminalSettings) {
      this.showTerminalSettings = false;
      return true;
    }
    return false;
  }

  private async refreshMonitor(): Promise<void> {
    if (!this.showMonitor) {
      return;
    }
    const server = this.currentServer();
    if (server === null) {
      return;
    }
    const st: ServerStatusSnapshot = await ServerStatusService.refresh(server);
    this.hasMonitorData = st.hasMetrics;
    if (st.hasMetrics) {
      this.monCpu = st.cpu;
      this.monMem = st.mem;
      this.monDisk = st.disk;
      this.monNetIn = st.netIn;
      this.monNetOut = st.netOut;
    }
  }

  private serverOptions(): SelectOption[] {
    const opts: SelectOption[] = [];
    for (const s of this.servers) {
      opts.push({ value: s.name.length > 0 ? s.name : s.ip });
    }
    return opts;
  }

  private currentServer(): ServerInfo | null {
    if (this.serverIdx < 0 || this.serverIdx >= this.servers.length) {
      return null;
    }
    return this.servers[this.serverIdx];
  }

  private bumpSessionCount(delta: number): void {
    const cur: number = AppStorage.get<number>('activeSessionCount') ?? 0;
    const next: number = cur + delta > 0 ? cur + delta : 0;
    AppStorage.setOrCreate('activeSessionCount', next);
  }

  private onJsMessage(msg: string): void {
    try {
      const m = JSON.parse(msg) as JsMessage;
      if (m.type === 'data' && m.data !== undefined) {
        if (this.sessionId >= 0) {
          SshSession.write(this.sessionId, m.data);
        }
        return;
      }
      if (m.type === 'kb' && m.cmd !== undefined) {
        const digit: number = m.digit !== undefined ? m.digit : 0;
        AppStorage.setOrCreate('kbAction', m.cmd + ':' + digit.toString() + ':' + Date.now().toString());
        return;
      }
      if (m.type === 'resize' && m.cols !== undefined && m.rows !== undefined) {
        this.cols = m.cols;
        this.rows = m.rows;
        if (this.sessionId >= 0) {
          SshSession.resize(this.sessionId, this.cols, this.rows);
        }
      }
    } catch (err) {
    }
  }

  private async connect(): Promise<void> {
    const server = this.currentServer();
    if (server === null) {
      this.getUIContext().getPromptAction().showToast({ message: '请先添加并选择服务器' });
      return;
    }
    const cred: string = await SshAuth.credential(server);
    this.triedAlt = false;
    const r: SshConnectResult = SshSession.connect(server, cred, this.cols, this.rows);
    if (!r.ok) {
      this.statusText = r.message;
      this.getUIContext().getPromptAction().showToast({ message: r.message });
      return;
    }
    this.sessionId = r.sessionId;
    this.connected = true;
    this.lastState = -1;
    this.statusText = '连接中…';
    this.parser.clear();
    this.parserVer = this.parser.getVersion();
    this.nativeLines = this.parser.snapshot();
    this.nativeVer++;
    this.injectJs('term.clear(); term.setStatus("连接中…")');
    this.startPolling();
  }

  private async retryWithAlt(): Promise<void> {
    const server = this.currentServer();
    if (server === null) {
      return;
    }
    const alt: SshDest | null = SshDest.parse(server.altUrl ?? '');
    if (alt === null) {
      return;
    }
    const cred: string = await SshAuth.credential(server);
    const fallback: ServerInfo = {
      id: server.id,
      name: server.name,
      ip: alt.host,
      port: alt.port,
      user: alt.user.length > 0 ? alt.user : server.user,
      authType: server.authType,
      password: server.password,
      keyId: server.keyId,
      tags: server.tags,
      autoConnect: server.autoConnect
    };
    const r: SshConnectResult = SshSession.connect(fallback, cred, this.cols, this.rows);
    if (!r.ok) {
      this.statusText = r.message;
      this.injectJs('term.setStatus("连接失败")');
      return;
    }
    this.sessionId = r.sessionId;
    this.connected = true;
    this.lastState = -1;
    this.statusText = '连接中（备选）…';
    this.startPolling();
  }

  private startPolling(): void {
    this.stopPolling();
    this.pollTimer = setInterval(() => {
      this.poll();
    }, 25);
  }

  private stopPolling(): void {
    if (this.pollTimer >= 0) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
  }

  private syncNativeLines(): void {
    const version: number = this.parser.getVersion();
    if (version !== this.parserVer) {
      this.parserVer = version;
      this.nativeLines = this.parser.snapshot();
      this.nativePlainText = this.nativeLines
        .map((line: TermSpan[]) => line.map((sp: TermSpan) => sp.text).join(''))
        .join('\n');
      this.nativeVer++;
      this.scrollToBottom();
    }
  }

  private poll(): void {
    if (this.sessionId < 0) {
      return;
    }
    if (!this.pageReady) {
      return;
    }
    let drained = 0;
    while (drained < 8) {
      const b64: string = SshSession.readBase64(this.sessionId, 65536);
      if (b64.length === 0) {
        break;
      }
      if (this.renderMode === 'native') {
        const text: string = this.decodeChunk(b64);
        if (text.length > 0) {
          this.parser.feed(text);
          this.syncNativeLines();
        }
      } else {
        this.injectJs('term.writeB64("' + b64 + '")');
      }
      drained++;
    }
    const st: number = SshSession.state(this.sessionId);
    if (st === this.lastState) {
      return;
    }
    this.lastState = st;
    this.statusText = SshSession.stateText(st);
    if (st === 4 && !this.sessionCounted) {
      this.sessionCounted = true;
      this.bumpSessionCount(1);
    }
    if (st === 5 || st === 6) {
      if (st === 6 && !this.triedAlt) {
        const server0 = this.currentServer();
        const alt0: SshDest | null = server0 !== null ? SshDest.parse(server0.altUrl ?? '') : null;
        if (alt0 !== null) {
          this.triedAlt = true;
          this.releaseSession(false);
          this.statusText = '尝试备选地址…';
          this.injectJs('term.setStatus("尝试备选地址…")');
          this.retryWithAlt();
          return;
        }
      }
      if (st === 6) {
        const reason: string = SshSession.lastError(this.sessionId);
        this.statusText = reason.length > 0 ? '失败：' + reason : '连接失败';
        this.injectJs('term.setStatus("连接失败")');
      } else {
        this.injectJs('term.setStatus("已断开")');
      }
      this.releaseSession(false);
    } else {
      this.injectJs('term.setStatus("' + this.statusText + '")');
    }
  }

  private releaseSession(closeKernel: boolean): void {
    this.stopPolling();
    if (this.sessionId >= 0) {
      if (closeKernel) {
        SshSession.close(this.sessionId);
      }
      this.sessionId = -1;
    }
    if (this.sessionCounted) {
      this.sessionCounted = false;
      this.bumpSessionCount(-1);
    }
    this.connected = false;
  }

  private disconnect(): void {
    this.releaseSession(true);
    this.statusText = '已断开';
    this.injectJs('term.setStatus("已断开")');
  }

  private injectJs(code: string): void {
    try {
      this.controller.runJavaScript(code);
    } catch (err) {
    }
  }

  private injectKbChords(): void {
    if (!this.pageReady || this.renderMode !== 'web') {
      return;
    }
    const map: Record<string, string> = {};
    for (const cmd of KB_COMMANDS) {
      if (cmd.fixed || cmd.unavailable || cmd.scope !== 'global') {
        continue;
      }
      map[KeyBindings.chordOf(cmd)] = cmd.id;
    }
    this.injectJs('term.setKbChords(' + JSON.stringify(map) + ')');
  }

  build() {
    Stack() {
      Column() {
        Row() {
        Select(this.serverOptions())
          .selected(this.serverIdx)
          .value(this.servers.length > 0 ? this.servers[this.serverIdx].name : '无服务器')
          .onSelect((index: number) => { this.serverIdx = index; })
          .width(170)
        Blank()
        Row() {
          ThemeIcon({ iconKey: 'tab.snippet', iconSize: 18 })
        }
        .margin({ left: 12 })
        .onClick(() => { AppStorage.setOrCreate('switchTabRequest', 3); })
        Row() {
          ThemeIcon({ iconKey: this.connected ? 'nav.cloud' : 'nav.terminal', iconSize: 18 })
        }
        .margin({ left: 14 })
          .onClick(() => {
            if (this.connected) {
              this.disconnect();
            } else {
              this.connect();
            }
          })
        ThemeIcon({ iconKey: 'nav.terminal', iconSize: 18 })
          .margin({ left: 14 })
          .onClick(() => { this.showShortcuts = !this.showShortcuts; })
        ThemeIcon({ iconKey: 'nav.settings', iconSize: 18 })
          .margin({ left: 14 })
          .onClick(() => { this.showTerminalSettings = true; })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 4 })

      Text(this.statusText)
        .fontSize(12)
        .fontColor(this.statusText === '已连接' ? ThemeColor.token('tertiary') :
          (this.statusText.indexOf('失败') >= 0 ? ThemeColor.token('error') : ThemeColor.token('onSurfaceVariant')))
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 4 })

      if (this.renderMode === 'web') {
        Web({ src: $rawfile('xterm/index.html'), controller: this.controller })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .layoutWeight(1)
          .width('100%')
          .onPageEnd(() => {
            if (!this.proxyRegistered) {
              this.proxyRegistered = true;
              this.controller.registerJavaScriptProxy(this.bridge, 'nativeBridge', ['postMessage']);
              this.controller.refresh();
              return;
            }
            this.pageReady = true;
            this.injectJs('term.clear(); term.setStatus("' + this.statusText + '")');
            this.injectKbChords();
          })
      } else {
        Scroll() {
          Text(this.nativePlainText.length > 0 ? this.nativePlainText : '连接中…')
            .fontSize(this.terminalFontSize)
            .lineHeight(this.terminalFontSize * this.terminalLineHeight)
            .fontFamily('monospace')
            .fontColor(this.themeForeground())
            .textAlign(TextAlign.Start)
            .width('100%')
            .padding(8)
        }
        .layoutWeight(1)
        .width('100%')
        .backgroundColor(this.themeBackground())
        .scrollBar(BarState.Auto)
        .align(Alignment.TopStart)
      }

      if (this.softInput && this.renderMode === 'native') {
        Row() {
          TextInput({ text: this.nativeInput, placeholder: '输入命令，Enter 发送' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(38)
            .fontSize(this.terminalFontSize)
            .fontFamily('monospace')
            .fontColor(this.themeForeground())
            .backgroundColor(this.themeBackground())
            .enterKeyType(EnterKeyType.Send)
            .focusable(true)
            .focusOnTouch(true)
            .onChange((v: string) => { this.nativeInput = v; })
            .onSubmit(() => {
              this.sendSeq(this.nativeInput + '\r\n');
              this.nativeInput = '';
            })
          Button('发送')
            .height(34)
            .margin({ left: 8 })
            .backgroundColor(this.themeKeyColor())
            .onClick(() => {
              this.sendSeq(this.nativeInput + '\r\n');
              this.nativeInput = '';
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 6 })
      }

      if (this.showMonitor) {
        Row() {
          this.monStat('nav.process', this.hasMonitorData ? this.monCpu.toFixed(1) + '%' : '--', 0)
          this.monStat('nav.tabs', this.hasMonitorData ? this.monMem.toFixed(1) + '%' : '--', 10)
          this.monStat('nav.up', this.hasMonitorData ? ServerStatusService.formatRate(this.monNetOut) : '--', 10)
          this.monStat('nav.down', this.hasMonitorData ? ServerStatusService.formatRate(this.monNetIn) : '--', 8)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 2, bottom: 4 })
      }

      if (this.showShortcuts) {
        this.shortcutBar()
      }
    }
    .width('100%')
    .height('100%')

    if (this.showTerminalSettings) {
      Column() {
        Column() {
          Row() {
            Text('终端设置').fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .layoutWeight(1)
            Text('关闭').fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(this.themeKeyColor())
              .onClick(() => { this.showTerminalSettings = false; })
          }
          .width('100%')
          .padding({ bottom: 8 })

          Text('字体大小 ' + this.terminalFontSize.toFixed(1)).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
          Slider({ value: this.terminalFontSize, min: 8, max: 24, step: 1 })
            .width('100%')
            .onChange((v: number) => {
              this.terminalFontSize = v;
              AppStore.setTerminalFontSize(v);
            })

          Text('行高 ' + this.terminalLineHeight.toFixed(2)).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 6 })
          Slider({ value: this.terminalLineHeight, min: 1, max: 2, step: 0.1 })
            .width('100%')
            .onChange((v: number) => {
              this.terminalLineHeight = v;
              AppStore.setTerminalLineHeight(v);
            })

          Text('主题').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 8 })
          Row({ space: 8 }) {
            this.themeButton('粉', 'pink')
            this.themeButton('暗', 'dark')
            this.themeButton('亮', 'light')
          }
          .width('100%')

          Row() {
            Text('普通键盘输入').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.softInput })
              .onChange((on: boolean) => {
                this.softInput = on;
                AppStore.setTerminalSoftInput(on);
              })
          }
          .width('100%')
          .margin({ top: 12 })
        }
        .padding(16)
        .width('90%')
        .backgroundColor(ThemeColor.token('surface'))
        .borderRadius(16)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }
    }
    .width('100%')
    .height('100%')
  }

  private sendSeq(seq: string): void {
    if (this.sessionId >= 0) {
      if (seq.endsWith('\r\n')) {
        SshSession.write(this.sessionId, seq.substring(0, seq.length - 2));
        SshSession.write(this.sessionId, '\n');
      } else {
        SshSession.write(this.sessionId, seq);
      }
    }
  }

  private arrowSeq(finalChar: string): string {
    if (this.ctrlOn) {
      return '\u001b[1;5' + finalChar;
    }
    if (this.shiftOn) {
      return '\u001b[1;2' + finalChar;
    }
    if (this.altOn) {
      return '\u001b[1;3' + finalChar;
    }
    return '\u001b[' + finalChar;
  }

  @Builder
  themeButton(label: string, value: string) {
    Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(13)
      .fontColor(this.terminalTheme === value ? ThemeColor.token('surface') : this.themeForeground())
      .backgroundColor(this.terminalTheme === value ? this.themeKeyColor() : ThemeColor.token('surfaceContainer'))
      .textAlign(TextAlign.Center)
      .height(32)
      .layoutWeight(1)
      .borderRadius(10)
      .onClick(() => {
        this.terminalTheme = value;
        AppStore.setTerminalTheme(value);
      })
  }

  @Builder
  monStat(iconKey: string, value: string, gap: number) {
    Row() {
      ThemeIcon({ iconKey: iconKey, iconSize: 11 })
      Text(value).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ left: 3 })
    }
    .margin({ left: gap })
  }

  @Builder
  keyCap(label: string, active: boolean, action: () => void) {
    Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(12)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('onSurface'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('surface'))
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .borderRadius(6)
      .margin({ left: 4 })
      .onClick(() => { action(); })
  }

  private loadKeyBarKeys(): void {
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
      this.keyBarKeys = valid;
    });
  }

  private onTermKeysEpoch(): void {
    this.loadKeyBarKeys();
  }

  private termKeyLabel(key: string): string {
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

  private termKeyActive(key: string): boolean {
    if (key === 'alt') return this.altOn;
    if (key === 'shift') return this.shiftOn;
    if (key === 'ctrl') return this.ctrlOn;
    if (key === 'ime') return this.showShortcuts;
    return false;
  }

  private termKeyAction(key: string): void {
    if (key === 'esc') { this.sendSeq('\u001b'); return; }
    if (key === 'alt') { this.altOn = !this.altOn; return; }
    if (key === 'home') { this.sendSeq('\u001b[H'); return; }
    if (key === 'up') { this.sendSeq(this.arrowSeq('A')); return; }
    if (key === 'end') { this.sendSeq('\u001b[F'); return; }
    if (key === 'pgup') { this.sendSeq('\u001b[5~'); return; }
    if (key === 'tab') { this.sendSeq('\t'); return; }
    if (key === 'shift') { this.shiftOn = !this.shiftOn; return; }
    if (key === 'ctrl') { this.ctrlOn = !this.ctrlOn; return; }
    if (key === 'left') { this.sendSeq(this.arrowSeq('D')); return; }
    if (key === 'down') { this.sendSeq(this.arrowSeq('B')); return; }
    if (key === 'right') { this.sendSeq(this.arrowSeq('C')); return; }
    if (key === 'pgdn') { this.sendSeq('\u001b[6~'); return; }
    this.showShortcuts = !this.showShortcuts;
  }

  private termKeyRows(): string[][] {
    const rows: string[][] = [];
    const keys: string[] = this.keyBarKeys;
    const perRow: number = 7;
    for (let i = 0; i < keys.length; i += perRow) {
      const row: string[] = [];
      for (let j = i; j < i + perRow && j < keys.length; j++) {
        row.push(keys[j]);
      }
      rows.push(row);
    }
    return rows;
  }

  @Builder
  shortcutBar() {
    Column() {
      ForEach(this.termKeyRows(), (row: string[], rIdx: number) => {
        Row() {
          ForEach(row, (key: string) => {
            this.keyCap(this.termKeyLabel(key), this.termKeyActive(key), () => { this.termKeyAction(key); })
          }, (key: string) => key)
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .padding({ left: 10, right: 10, top: rIdx === 0 ? 5 : 2, bottom: 2 })
      }, (row: string[], rIdx: number) => rIdx.toString() + '_' + row.join(','))
    }
    .width('100%')
    .padding({ bottom: 6 })
    .backgroundColor(ThemeColor.token('surfaceContainer'))
  }
}
