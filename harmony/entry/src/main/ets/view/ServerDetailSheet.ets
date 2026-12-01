import { AppFont } from '../service/AppFont';
import { promptAction } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';
import { pasteboard } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import fs from '@ohos.file.fs';
import { ShareService, ShareResult } from '../service/ShareService';
import { AppStore, ServerInfo, Snippet } from '../store/AppStore';
import { ServerStatusService, ServerStatusSnapshot } from '../service/ServerStatusService';
import { I18n } from '../service/I18n';
import { SparkLine } from './SparkLine';
import { ServerToolsPage } from './ServerToolsPage';
import { ThemeIcon } from './ThemeIcon';
import { ThemeColor } from '../service/ThemeColor';
import { AssetLibrary, KeyIconEntry } from '../service/AssetLibrary';

class MonitorPeriod {
  label: string = '';
  sampleMs: number = 2000;
  windowMs: number = 0;

  constructor(label: string, sampleMs: number, windowMs: number) {
    this.label = label;
    this.sampleMs = sampleMs;
    this.windowMs = windowMs;
  }
}

class CpuPoint {
  t: number = 0;
  cpu: number = 0;
  user: number = 0;
  sys: number = 0;
  idle: number = 0;
  io: number = 0;
  mem: number = 0;
  swap: number = 0;
  disk: number = 0;
  diskRead: number = 0;
  diskWrite: number = 0;
  netIn: number = 0;
  netOut: number = 0;
  traffic: number = 0;
  trafficRx: number = 0;
  trafficTx: number = 0;
}

const MONITOR_PERIODS: MonitorPeriod[] = [
  new MonitorPeriod('live', 1000, 0),
  new MonitorPeriod('5m', 5000, 5 * 60 * 1000),
  new MonitorPeriod('1h', 60000, 60 * 60 * 1000),
  new MonitorPeriod('6h', 300000, 6 * 60 * 60 * 1000),
  new MonitorPeriod('24h', 600000, 24 * 60 * 60 * 1000),
  new MonitorPeriod('7d', 1800000, 7 * 24 * 60 * 60 * 1000),
  new MonitorPeriod('30d', 3600000, 30 * 24 * 60 * 60 * 1000)
];

@Component
export struct ServerDetailSheet {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @Prop serverId: number = -1;
  onClose: () => void = () => {
  };
  onEdit: (id: number) => void = (id: number) => {
  };
  onOpenDocker: (id: number) => void = (id: number) => {
  };
  @State name: string = '';
  @State ip: string = '';
  @State logoUrl: string = '';
  @State port: number = 22;
  @State user: string = '';
  @State authType: string = '';
  @State autoConnect: boolean = false;
  @State status: string = 'checking';
  @State latency: number = 0;
  @State cpu: number = 0;
  @State cpuUser: number = 0;
  @State cpuSys: number = 0;
  @State cpuIdle: number = 0;
  @State cpuIo: number = 0;
  @State cpuPeriod: number = 0;
  @State cpuPeriodUser: number = 0;
  @State cpuPeriodSys: number = 0;
  @State cpuPeriodIdle: number = 0;
  @State cpuPeriodIo: number = 0;
  @State periodIndex: number = 0;
  @State showCustomPeriod: boolean = false;
  @State customInput: string = '';
  @State customLabel: string = '';
  @State customMs: number = 0;
  @State mem: number = 0;
  @State swap: number = 0;
  @State disk: number = 0;
  @State netIn: number = 0;
  @State netOut: number = 0;
  @State rxGb: string = '0 GB';
  @State txGb: string = '0 GB';
  @State netRxBytes: number = 0;
  @State netTxBytes: number = 0;
  @State memUsed: string = '0 GB';
  @State memFree: string = '0 GB';
  @State memTotal: string = '0 GB';
  @State diskUsed: string = '0 GB';
  @State diskTotal: string = '0 GB';
  @State swapTotal: string = '0 GB';
  @State diskRead: number = 0;
  @State diskWrite: number = 0;
  @State cpuModel: string = '';
  @State cpuCores: number = 0;
  @State hasMetrics: boolean = false;
  @State curve: number[] = [];
  @State showThreadUsage: boolean = false;
  @State threadUsage: number[] = [];
  @State detailMetric: string = 'cpu';
  @StorageProp('themeAccent') themeAccent: string = ThemeColor.token('primary');
  @State shortcutOrder: string[] = [];
  @State funcBarHidden: boolean = false;
  @State showSnippetSheet: boolean = false;
  @State snippets: Snippet[] = [];
  @State snippetPicked: Snippet | null = null;
  @State snippetRan: boolean = false;
  @State snippetRunning: boolean = false;
  @State snippetOutput: string = '';
  private scrollAccum: number = 0;
  @State showTools: string = '';
  @State showTool: boolean = false;
  @State toolTitle: string = '';
  @State toolText: string = '';
  @State toolLoading: boolean = false;
  @State updated: string = '--';
  @State showPwd: boolean = false;
  @State pwdInput: string = '';
  @State showQr: boolean = false;
  @State qrPayload: string = '';
  @State qrCode: string = '';
  @State qrExpire: string = '';
  @State qrSavedPath: string = '';
  @State hasCpu: boolean = false;
  @State hasMem: boolean = false;
  @State hasSwap: boolean = false;
  @State hasDisk: boolean = false;
  @State hasNet: boolean = false;
  @State hasSys: boolean = false;
  @State hostName: string = '';
  @State osInfo: string = '';
  @State uptime: string = '';
  @State publicIp: string = '';
  @State showPublicIp: boolean = false;
  private timer: number = -1;
  private mainScroller: Scroller = new Scroller();
  private history: CpuPoint[] = [];
  private busy: boolean = false;
  @State keyIcons: KeyIconEntry[] = [];
  private qrController: webview.WebviewController = new webview.WebviewController();

  private t(key: string): string {
    return I18n.t(key);
  }

  aboutToAppear(): void {
    const history = ServerStatusService.history(this.serverId);
    for (const s of history) {
      if (s.hasMetrics) {
        const p = new CpuPoint();
        p.t = s.updatedAt;
        p.cpu = s.cpu;
        p.user = s.cpuUser;
        p.sys = s.cpuSys;
        p.idle = s.cpuIdle;
        p.io = s.cpuIo;
        p.mem = s.mem;
        p.swap = s.swap;
        p.disk = s.disk;
        p.diskRead = s.diskRead;
        p.diskWrite = s.diskWrite;
        p.netIn = s.netIn;
        p.netOut = s.netOut;
        p.traffic = s.netRx + s.netTx;
        p.trafficRx = s.netRx;
        p.trafficTx = s.netTx;
        this.history.push(p);
      }
    }
    const cached = ServerStatusService.cached(this.serverId);
    if (cached !== null) {
      this.applySnapshot(cached);
    }
    this.loadShortcutOrder();
    AssetLibrary.listKeyIcons().then((list: KeyIconEntry[]) => {
      this.keyIcons = list;
    });
    this.start();
  }

  private loadShortcutOrder(): void {
    const defaults: string[] = ['terminal', 'file', 'docker', 'process', 'snippet',
      'services', 'ports', 'power', 'users', 'cron', 'desktop', 'firewall', 'storage', 'share'];
    this.shortcutOrder = defaults;
    AppStore.getString('serverShortcutOrder', JSON.stringify(defaults)).then((v: string) => {
      try {
        const parsed = JSON.parse(v) as string[];
        if (Array.isArray(parsed) && parsed.length > 0) {
          this.shortcutOrder = parsed;
        }
      } catch (err) {
      }
    });
  }

  private saveShortcutOrder(): void {
    AppStore.putString('serverShortcutOrder', JSON.stringify(this.shortcutOrder));
  }

  private shortcutIcon(key: string): string {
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
    if (key === 'share') return 'key.share';
    return 'nav.more';
  }

  private shortcutLabel(key: string): string {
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
    if (key === 'share') return this.t('shares');
    return '';
  }

  private shortcutAction(key: string): void {
    if (key === 'terminal') { this.switchTab(1); return; }
    if (key === 'file') { this.switchTab(2); return; }
    if (key === 'docker') { this.onOpenDocker(this.serverId); return; }
    if (key === 'snippet') { this.openSnippetSheet(); return; }
    if (key === 'share') { this.showTools = 'shares'; return; }
    this.showTools = key;
  }

  private abilityContext(): common.UIAbilityContext | null {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (ctx !== null && ctx !== undefined) {
        return ctx;
      }
    } catch (err) {
    }
    try {
      return this.getUIContext().getHostContext() as common.UIAbilityContext;
    } catch (err) {
      return null;
    }
  }

  private applySnapshot(st: ServerStatusSnapshot): void {
    this.status = st.online ? 'online' : 'offline';
    this.latency = st.latencyMs;
    this.hasMetrics = st.hasMetrics;
    this.hasCpu = st.hasCpu;
    this.hasMem = st.hasMem;
    this.hasSwap = st.hasSwap;
    this.hasDisk = st.hasDisk;
    this.hasNet = st.hasNet;
    this.hasSys = st.hasSys;
    this.hostName = st.hostName;
    this.osInfo = st.osInfo;
    this.uptime = st.uptime;
    this.publicIp = ServerStatusService.pickPublicIp(st.ips);
    this.cpu = st.cpu;
    this.cpuUser = st.cpuUser;
    this.cpuSys = st.cpuSys;
    this.cpuIdle = st.cpuIdle;
    this.cpuIo = st.cpuIo;
    this.mem = st.mem;
    this.swap = st.swap;
    this.disk = st.disk;
    this.netIn = st.netIn;
    this.netOut = st.netOut;
    this.diskRead = st.diskRead;
    this.diskWrite = st.diskWrite;
    this.cpuModel = st.cpuModel;
    this.cpuCores = st.cpuCores;
    if (st.perCpu.length > 0) {
      this.threadUsage = st.perCpu;
    }
    this.memUsed = st.hasMem ? this.gb(st.memTotalKb - st.memAvailableKb) : '--';
    this.memFree = st.hasMem && st.memAvailableKb > 0 ? this.gb(st.memAvailableKb) : '--';
    this.memTotal = st.hasMem ? this.gb(st.memTotalKb) : '--';
    this.diskUsed = st.hasDisk ? this.gb(st.diskUsedKb) : '--';
    this.diskTotal = st.hasDisk ? this.gb(st.diskTotalKb) : '--';
    this.swapTotal = st.hasSwap ? this.gb(st.swapTotalKb) : '--';
    this.rxGb = this.gb(st.netRx / 1024);
    this.txGb = this.gb(st.netTx / 1024);
    this.netRxBytes = st.netRx;
    this.netTxBytes = st.netTx;
    this.updated = this.timeText(st.updatedAt);
    if (st.hasCpu || st.hasMem || st.hasSwap || st.hasDisk || st.hasNet) {
      const point = new CpuPoint();
      point.t = Date.now();
      point.cpu = st.cpu;
      point.user = st.cpuUser;
      point.sys = st.cpuSys;
      point.idle = st.cpuIdle;
      point.io = st.cpuIo;
      point.mem = st.mem;
      point.swap = st.swap;
      point.disk = st.disk;
      point.diskRead = st.diskRead;
      point.diskWrite = st.diskWrite;
      point.netIn = st.netIn;
      point.netOut = st.netOut;
      point.traffic = st.netRx + st.netTx;
      point.trafficRx = st.netRx;
      point.trafficTx = st.netTx;
      this.history.push(point);
      const keepFrom: number = Date.now() - 30 * 24 * 60 * 60 * 1000;
      while (this.history.length > 0 && this.history[0].t < keepFrom) {
        this.history.shift();
      }
      this.recalcPeriodValues();
    }
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private windowMs(): number {
    if (this.periodIndex === 0) {
      return 0;
    }
    if (this.periodIndex < MONITOR_PERIODS.length) {
      return MONITOR_PERIODS[this.periodIndex].windowMs;
    }
    return this.customMs > 0 ? this.customMs : 0;
  }

  private recalcPeriodValues(): void {
    const win: number = this.windowMs();
    if (win <= 0 || this.history.length === 0) {
      this.cpuPeriod = this.cpu;
      this.cpuPeriodUser = this.cpuUser;
      this.cpuPeriodSys = this.cpuSys;
      this.cpuPeriodIdle = this.cpuIdle;
      this.cpuPeriodIo = this.cpuIo;
      const live: number[] = [];
      const start: number = this.history.length > 60 ? this.history.length - 60 : 0;
      for (let i = start; i < this.history.length; i++) {
        live.push(this.history[i].cpu);
      }
      if (live.length > 0) {
        this.curve = live;
      }
    } else {
      const from: number = Date.now() - win;
      let n = 0;
      let cpu = 0;
      let user = 0;
      let sys = 0;
      let idle = 0;
      let io = 0;
      const chart: number[] = [];
      for (const p of this.history) {
        if (p.t < from) {
          continue;
        }
        n++;
        cpu += p.cpu;
        user += p.user;
        sys += p.sys;
        idle += p.idle;
        io += p.io;
        chart.push(p.cpu);
      }
      if (n === 0) {
        this.cpuPeriod = this.cpu;
        this.cpuPeriodUser = this.cpuUser;
        this.cpuPeriodSys = this.cpuSys;
        this.cpuPeriodIdle = this.cpuIdle;
        this.cpuPeriodIo = this.cpuIo;
      } else {
        this.cpuPeriod = cpu / n;
        this.cpuPeriodUser = user / n;
        this.cpuPeriodSys = sys / n;
        this.cpuPeriodIdle = idle / n;
        this.cpuPeriodIo = io / n;
      }
      while (chart.length > 60) {
        chart.shift();
      }
      this.curve = chart;
    }
    if (this.curve.length > 60) {
      this.curve = this.curve.slice(this.curve.length - 60);
    }
  }

  private sampleMs(): number {
    return this.periodIndex < MONITOR_PERIODS.length
      ? MONITOR_PERIODS[this.periodIndex].sampleMs : 2000;
  }

  private start(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
    }
    this.timer = setInterval(() => {
      this.refresh();
    }, this.sampleMs() > 0 ? this.sampleMs() : 2000);
    this.refresh();
  }

  private periodText(p: MonitorPeriod): string {
    return p.label === 'live' ? this.t('live') : p.label;
  }

  private periodLabel(): string {
    return this.periodIndex < MONITOR_PERIODS.length
      ? this.periodText(MONITOR_PERIODS[this.periodIndex]) : (this.customLabel.length > 0 ? this.customLabel : this.t('custom'));
  }

  private choosePeriod(index: number): void {
    if (index === this.periodIndex) {
      return;
    }
    this.periodIndex = index;
    this.recalcPeriodValues();
    this.start();
  }

  private applyCustomPeriod(): void {
    const sec: number = Number(this.customInput);
    if (Number.isNaN(sec) || sec < 2) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('periodMinSeconds') });
      return;
    }
    this.customMs = sec * 1000;
    this.customLabel = sec.toString() + 's';
    this.periodIndex = MONITOR_PERIODS.length;
    this.showCustomPeriod = false;
    this.recalcPeriodValues();
    this.start();
  }

  private periodMenu(): MenuElement[] {
    const menu: MenuElement[] = [];
    for (let i = 0; i < MONITOR_PERIODS.length; i++) {
      const p = MONITOR_PERIODS[i];
      menu.push({
        value: (i === this.periodIndex ? '✓ ' : '') + this.periodText(p),
        action: () => { this.choosePeriod(i); }
      });
    }
    menu.push({
      value: (this.periodIndex === MONITOR_PERIODS.length ? '✓ ' : '') + this.t('custom') + '…',
      action: () => {
        this.customInput = this.customMs > 0 ? (this.customMs / 1000).toString() : '';
        this.showCustomPeriod = true;
      }
    });
    return menu;
  }

  private gb(kb: number): string {
    if (kb <= 0) {
      return '0 GB';
    }
    return (kb / 1024 / 1024).toFixed(1) + ' GB';
  }

  private timeText(ts: number): string {
    if (ts <= 0) {
      return '--';
    }
    const d = new Date(ts);
    const h = (d.getHours() < 10 ? '0' : '') + d.getHours().toString();
    const m = (d.getMinutes() < 10 ? '0' : '') + d.getMinutes().toString();
    const s = (d.getSeconds() < 10 ? '0' : '') + d.getSeconds().toString();
    return h + ':' + m + ':' + s;
  }

  private async refresh(): Promise<void> {
    if (this.busy || this.serverId < 0) {
      return;
    }
    this.busy = true;
    try {
      const list: ServerInfo[] = await AppStore.getServers();
      let target: ServerInfo | null = null;
      for (const s of list) {
        if (s.id === this.serverId) {
          target = s;
          break;
        }
      }
      if (target === null) {
        return;
      }
      this.name = target.name;
      this.ip = target.ip;
      this.port = target.port;
      this.user = target.user;
      this.authType = target.authType === 'privateKey' ? this.t('privateKey') : this.t('password');
      this.autoConnect = target.autoConnect;
      this.logoUrl = target.logoUrl ?? '';

      const st: ServerStatusSnapshot = await ServerStatusService.refresh(target);
      this.applySnapshot(st);
    } finally {
      this.busy = false;
    }
  }

  private share(): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: this.t('shareVia'),
      buttons: [
        { text: this.t('copySshLink'), color: ThemeColor.menuColor() },
        { text: this.t('qrCode10min'), color: ThemeColor.menuColor() },
        { text: this.t('encryptedFilePassphrase'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.copyLink();
      } else if (res.index === 1) {
        this.createQr();
      } else if (res.index === 2) {
        this.showPwd = true;
      }
    });
  }

  private connectionText(): string {
    if (this.status !== 'online') {
      return 'SSH';
    }
    return 'SSH' + (this.latency > 0 ? ' · ' + this.latency.toString() + 'ms' : '');
  }

  private maskText(value: string): string {
    let out: string = '';
    for (let i = 0; i < value.length; i++) {
      out += '•';
    }
    return out;
  }

  private copyText(text: string, successKey: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.getUIContext().getPromptAction().showToast({ message: this.t(successKey) });
      });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('copyFailed') });
    }
  }

  private copyLink(): void {
    const link: string = 'ssh://' + this.user + '@' + this.ip + ':' + this.port.toString();
    this.copyText(link, 'copiedToClipboard');
  }

  private toggleThreadUsage(): void {
    this.showThreadUsage = !this.showThreadUsage;
    if (this.showThreadUsage && this.threadUsage.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('waitingNextSample') });
    }
  }

  private async openTool(title: string, command: string): Promise<void> {
    this.toolTitle = title;
    this.toolText = '';
    this.toolLoading = true;
    this.showTool = true;
    const server: ServerInfo | null = await this.findServer();
    this.toolText = server === null ? this.t('serverNotFound') : await ServerStatusService.runCommand(server, command);
    this.toolLoading = false;
  }

  private switchTab(tab: number): void {
    AppStorage.setOrCreate('switchTabRequest', tab);
    this.onClose();
  }

  private async findServer(): Promise<ServerInfo | null> {
    const list: ServerInfo[] = await AppStore.getServers();
    for (const s of list) {
      if (s.id === this.serverId) {
        return s;
      }
    }
    return null;
  }

  private async createQr(): Promise<void> {
    try {
      const target: ServerInfo | null = await this.findServer();
      if (target === null) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('serverNotFound') });
        return;
      }
      this.getUIContext().getPromptAction().showToast({ message: this.t('generatingQr') });
      const q = await ShareService.createQr(target);
      this.qrPayload = q.payload;
      this.qrCode = q.code;
      this.qrExpire = this.timeText(q.expiresAt);
      this.qrSavedPath = '';
      this.showQr = true;
    } catch (err) {
      const e = err as Error;
      this.getUIContext().getPromptAction().showToast({ message: this.t('qrGenFailedPrefix') + (e.message !== undefined ? e.message : this.t('unknownError')) });
    }
  }

  private injectQr(): void {
    if (this.qrPayload.length === 0) {
      return;
    }
    try {
      const bytes: Uint8Array = new util.TextEncoder().encodeInto(this.qrPayload);
      const b64: string = new util.Base64Helper().encodeToStringSync(bytes);
      this.qrController.runJavaScript("render('" + b64 + "')");
      setTimeout(() => { this.saveQrToSandbox(); }, 900);
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('qrRenderFailed') });
    }
  }

  private async saveQrToSandbox(): Promise<void> {
    if (this.qrPayload.length === 0) {
      return;
    }
    const ctx = this.abilityContext();
    if (ctx === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('contextUnavailable') });
      return;
    }
    try {
      const dir: string = ctx.filesDir;
      const stamp: string = Date.now().toString();
      const textPath: string = dir + '/ServerBox_qr_' + stamp + '.txt';
      const text: string = 'ServerBox QR share\ncode=' + this.qrCode + '\nexpires=' + this.qrExpire +
        '\npayload=' + this.qrPayload + '\n';
      const textFile = fs.openSync(textPath,
        fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
      fs.writeSync(textFile.fd, text);
      fs.closeSync(textFile);
      this.qrSavedPath = textPath;
      try {
        const pixelMap = await this.getUIContext().getComponentSnapshot().get('shareQrCard');
        const packer = image.createImagePacker();
        const png = await packer.packToData(pixelMap, { format: 'image/png', quality: 100 });
        const pngPath: string = dir + '/ServerBox_qr_' + stamp + '.png';
        const pngFile = fs.openSync(pngPath,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(pngFile.fd, png);
        fs.closeSync(pngFile);
        this.qrSavedPath = pngPath;
      } catch (err) {
      }
      this.getUIContext().getPromptAction().showToast({ message: this.t('qrSavedToSandbox') });
    } catch (err) {
      const e = err as Error;
      this.getUIContext().getPromptAction().showToast({
        message: this.t('qrSaveFailedPrefix') + (e.message !== undefined ? e.message : this.t('unknownError'))
      });
    }
  }

  private async exportFile(): Promise<void> {
    if (this.pwdInput.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('enterPassphrase') });
      return;
    }
    const target: ServerInfo | null = await this.findServer();
    if (target === null) {
      return;
    }
    const ctx = this.abilityContext();
    if (ctx === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('contextUnavailable') });
      return;
    }
    const r = await ShareService.exportServer(ctx, target, this.pwdInput);
    this.showPwd = false;
    this.pwdInput = '';
    this.getUIContext().getPromptAction().showToast({ message: r.message });
  }

  @Builder
  funcBar() {
    Scroll() {
      Row() {
        ForEach(this.shortcutOrder, (key: string) => {
          this.funcBarItem(key)
        }, (key: string) => key + '|' + this.keyIconUrl(key))
      }
      .padding({ left: 11, right: 11 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .height(56)
    .constraintSize({ maxWidth: '92%' })
    .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
    .borderRadius(19)
    .clip(true)
    .shadow({
      radius: 10,
      color: ThemeColor.token('scrim'),
      offsetX: 0,
      offsetY: 4
    })
    .translate({ y: this.funcBarHidden ? 76 : 0 })
    .opacity(this.funcBarHidden ? 0 : 1)
  }

  @Builder
  funcBarItem(key: string) {
    Column() {
      if (this.keyIconUrl(key).length > 0) {
        Image(this.keyIconUrl(key))
          .width(17)
          .height(17)
          .objectFit(ImageFit.Contain)
      } else {
        ThemeIcon({ iconKey: this.shortcutIcon(key), iconSize: 17, iconColor: ThemeColor.token('primary') })
      }
      Text(this.shortcutLabel(key))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .maxLines(1)
        .margin({ top: 7 })
    }
    .height(56)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 9, right: 9 })
    .onClick(() => { this.shortcutAction(key); })
  }

  private keyIconUrl(key: string): string {
    const path: string = AssetLibrary.keyIconPathFor(this.keyIcons, key);
    return path.length > 0 ? AssetLibrary.displayUrl(path) : '';
  }

  private setFuncBarHidden(hidden: boolean): void {
    if (this.funcBarHidden === hidden) {
      return;
    }
    this.getUIContext().animateTo({ duration: 220, curve: Curve.Friction }, () => {
      this.funcBarHidden = hidden;
    });
  }

  private onMainScroll(yOffset: number): void {
    if (yOffset > 0 && this.scrollAccum < 0) {
      this.scrollAccum = 0;
    }
    if (yOffset < 0 && this.scrollAccum > 0) {
      this.scrollAccum = 0;
    }
    this.scrollAccum += yOffset;
    if (this.scrollAccum > 12) {
      this.setFuncBarHidden(true);
      this.scrollAccum = 0;
    } else if (this.scrollAccum < -12) {
      this.setFuncBarHidden(false);
      this.scrollAccum = 0;
    }
  }

  private async openSnippetSheet(): Promise<void> {
    this.snippets = await AppStore.getSnippets();
    this.snippetPicked = null;
    this.snippetRan = false;
    this.snippetRunning = false;
    this.snippetOutput = '';
    this.showSnippetSheet = true;
  }

  private pickSnippet(s: Snippet): void {
    this.showSnippetSheet = false;
    this.snippetPicked = s;
    this.snippetRan = false;
    this.snippetRunning = false;
    this.snippetOutput = '';
  }

  private async runSnippet(): Promise<void> {
    const s = this.snippetPicked;
    if (s === null) {
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('serverNotFound') });
      return;
    }
    this.snippetRunning = true;
    this.snippetRan = false;
    this.snippetOutput = '';
    try {
      this.snippetOutput = await ServerStatusService.runCommand(server, s.script);
    } catch (err) {
      const e = err as Error;
      this.snippetOutput = e.message !== undefined ? e.message : this.t('unknownError');
    }
    this.snippetRunning = false;
    this.snippetRan = true;
  }

  @Builder
  snippetSheet() {
    Column() {
      Blank()
      Column() {
        Row() {
          Text(this.t('snippets'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.close', iconSize: 20, iconColor: ThemeColor.token('onSurfaceVariant') })
            .onClick(() => { this.showSnippetSheet = false; })
        }
        .width('100%')
        .margin({ bottom: 8 })

        if (this.snippets.length === 0) {
          Text(this.t('noSnippets'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 8, bottom: 14 })
          Button(this.t('snippets'))
            .height(36)
            .width('100%')
            .backgroundColor(ThemeColor.token('primary'))
            .onClick(() => { this.showSnippetSheet = false; this.switchTab(3); })
        } else {
          List({ space: 6 }) {
            ForEach(this.snippets, (s: Snippet) => {
              ListItem() {
                Column() {
                  Text(s.name)
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .width('100%')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(s.script)
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(11)
                    .fontColor(ThemeColor.token('onSurfaceVariant'))
                    .width('100%')
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .margin({ top: 3 })
                }
                .padding(12)
                .borderRadius(12)
                .backgroundColor(ThemeColor.token('surfaceContainerLow'))
                .width('100%')
                .onClick(() => { this.pickSnippet(s); })
              }
            }, (s: Snippet) => s.id.toString() + '_' + s.name + '_' + s.script)
          }
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .constraintSize({ maxHeight: 380 })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 24 })
      .backgroundColor(ThemeColor.token('surface'))
      .borderRadius({ topLeft: 20, topRight: 20 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('scrim'))
    .onClick(() => { this.showSnippetSheet = false; })
  }

  @Builder
  snippetDialog() {
    Column() {
      Column() {
        Text(this.snippetPicked !== null ? this.snippetPicked.name : '')
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .width('100%')

        if (this.snippetRunning) {
          Row() {
            LoadingProgress()
              .width(22)
              .height(22)
              .color(ThemeColor.token('primary'))
            Text(this.t('running'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ left: 10 })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ top: 24, bottom: 24 })
        } else if (this.snippetRan) {
          Text(this.t('snippetOutput'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 10 })
          Scroll() {
            Text(this.snippetOutput.length > 0 ? this.snippetOutput : this.t('noOutput'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurface'))
              .width('100%')
          }
          .align(Alignment.TopStart)
          .constraintSize({ maxHeight: 260 })
          .width('100%')
          .margin({ top: 6 })
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .padding(10)
        } else {
          Scroll() {
            Text(this.snippetPicked !== null ? this.snippetPicked.script : '')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurface'))
              .width('100%')
          }
          .align(Alignment.TopStart)
          .constraintSize({ maxHeight: 180 })
          .width('100%')
          .margin({ top: 10 })
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .padding(10)
        }

        Row() {
          if (this.snippetRan) {
            Button(this.t('copy'))
              .layoutWeight(1)
              .height(36)
              .backgroundColor(ThemeColor.token('surfaceContainer'))
              .fontColor(ThemeColor.token('primary'))
              .onClick(() => { this.copyText(this.snippetOutput, 'copiedToClipboard'); })
            Button(this.t('close'))
              .layoutWeight(1)
              .height(36)
              .margin({ left: 10 })
              .backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.snippetPicked = null; })
          } else if (this.snippetRunning) {
            Button(this.t('close'))
              .layoutWeight(1)
              .height(36)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.snippetPicked = null; })
          } else {
            Button(this.t('cancel'))
              .layoutWeight(1)
              .height(36)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.snippetPicked = null; })
            Button(this.t('run'))
              .layoutWeight(1)
              .height(36)
              .margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick(() => { this.runSnippet(); })
          }
        }
        .width('100%')
        .margin({ top: 14 })
      }
      .padding(18)
      .width('88%')
      .backgroundColor(ThemeColor.token('surface'))
      .borderRadius(16)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(ThemeColor.token('scrim'))
    .onClick(() => {
      if (!this.snippetRunning) {
        this.snippetPicked = null;
      }
    })
  }

  private selectMetric(metric: string): void {
    this.detailMetric = metric;
    if (metric !== 'cpu') {
      this.showThreadUsage = false;
    }
    try {
      this.mainScroller.scrollEdge(Edge.Top);
    } catch (err) {
    }
  }

  private metricHistory(): CpuPoint[] {
    const win: number = this.windowMs();
    const out: CpuPoint[] = [];
    const from: number = win > 0 ? Date.now() - win : 0;
    for (const p of this.history) {
      if (win <= 0 || p.t >= from) {
        out.push(p);
      }
    }
    if (win <= 0 && out.length > 60) {
      return out.slice(out.length - 60);
    }
    if (out.length > 240) {
      return out.slice(out.length - 240);
    }
    return out;
  }

  private metricValue(p: CpuPoint, key: string): number {
    if (key === 'cpu') return p.cpu;
    if (key === 'mem') return p.mem;
    if (key === 'swap') return p.swap;
    if (key === 'disk') return p.disk;
    if (key === 'diskio') return p.diskRead;
    if (key === 'net') return p.netOut;
    return p.traffic;
  }

  private metricSecond(p: CpuPoint, key: string): number {
    if (key === 'diskio') return p.diskWrite;
    if (key === 'net') return p.netIn;
    if (key === 'traffic') return p.traffic;
    return 0;
  }

  private metricAxisMode(): string {
    if (this.detailMetric === 'diskio' || this.detailMetric === 'net') {
      return 'rate';
    }
    if (this.detailMetric === 'traffic') {
      return 'bytes';
    }
    return 'percent';
  }

  private metricChart(key: string): number[] {
    const points: CpuPoint[] = this.metricHistory();
    const out: number[] = [];
    for (let i = 0; i < points.length; i++) {
      if (key === 'traffic') {
        out.push(i === 0 ? 0 : Math.max(0, points[i].trafficTx - points[i - 1].trafficTx));
      } else {
        out.push(this.metricValue(points[i], key));
      }
    }
    if (out.length === 0) {
      if (key === 'cpu') out.push(this.cpuPeriod);
      else if (key === 'mem') out.push(this.mem);
      else if (key === 'swap') out.push(this.swap);
      else if (key === 'disk') out.push(this.disk);
      else if (key === 'diskio') out.push(this.diskRead);
      else if (key === 'net') out.push(this.netOut);
      else out.push(0);
    }
    while (out.length < 2) {
      out.push(out[0]);
    }
    return out;
  }

  private metricChart2(key: string): number[] {
    if (key !== 'diskio' && key !== 'traffic') {
      return [];
    }
    const points: CpuPoint[] = this.metricHistory();
    const out: number[] = [];
    for (let i = 0; i < points.length; i++) {
      if (key === 'traffic') {
        out.push(i === 0 ? 0 : Math.max(0, points[i].trafficRx - points[i - 1].trafficRx));
      } else {
        out.push(points[i].diskWrite);
      }
    }
    while (out.length < 2) {
      out.push(out.length > 0 ? out[0] : 0);
    }
    return out;
  }

  private metricTitle(): string {
    if (this.detailMetric === 'cpu') return 'CPU';
    if (this.detailMetric === 'mem') return this.t('memory');
    if (this.detailMetric === 'swap') return 'Swap';
    if (this.detailMetric === 'disk') return this.t('disk');
    if (this.detailMetric === 'diskio') return this.t('diskIo');
    if (this.detailMetric === 'net') return this.t('netSpeed');
    return this.t('traffic');
  }

  private windowAverage(key: string, current: number): number {
    if (this.windowMs() <= 0) {
      return current;
    }
    const points: CpuPoint[] = this.metricHistory();
    if (points.length === 0) {
      return current;
    }
    let sum = 0;
    for (const p of points) {
      if (key === 'mem') sum += p.mem;
      else if (key === 'swap') sum += p.swap;
      else if (key === 'disk') sum += p.disk;
      else if (key === 'diskRead') sum += p.diskRead;
      else if (key === 'diskWrite') sum += p.diskWrite;
      else if (key === 'netIn') sum += p.netIn;
      else if (key === 'netOut') sum += p.netOut;
    }
    return sum / points.length;
  }

  private trafficWindow(tx: boolean): number {
    if (this.windowMs() <= 0) {
      return tx ? this.netTxBytes : this.netRxBytes;
    }
    const points: CpuPoint[] = this.metricHistory();
    if (points.length < 2) {
      return tx ? this.netTxBytes : this.netRxBytes;
    }
    const first: number = tx ? points[0].trafficTx : points[0].trafficRx;
    const last: number = tx ? points[points.length - 1].trafficTx
      : points[points.length - 1].trafficRx;
    return Math.max(0, last - first);
  }

  private metricMain(): string {
    if (this.detailMetric === 'cpu') return this.cpuPeriod.toFixed(1) + '%';
    if (this.detailMetric === 'mem') {
      return this.windowAverage('mem', this.mem).toFixed(1) + '%';
    }
    if (this.detailMetric === 'swap') {
      return this.windowAverage('swap', this.swap).toFixed(1) + '%';
    }
    if (this.detailMetric === 'disk') {
      return this.windowAverage('disk', this.disk).toFixed(1) + '%';
    }
    if (this.detailMetric === 'diskio') {
      return ServerStatusService.formatRate(
        this.windowAverage('diskRead', this.diskRead) +
        this.windowAverage('diskWrite', this.diskWrite));
    }
    if (this.detailMetric === 'net') {
      return '↑ ' + ServerStatusService.formatRate(
        this.windowAverage('netOut', this.netOut));
    }
    return '↑ ' + this.gb(this.netTxBytes / 1024);
  }

  private bytesLabel(v: number): string {
    if (v < 0 || Number.isNaN(v)) {
      v = 0;
    }
    if (v >= 1024 * 1024 * 1024) return (v / (1024 * 1024 * 1024)).toFixed(1) + ' GB';
    if (v >= 1024 * 1024) return (v / (1024 * 1024)).toFixed(1) + ' MB';
    if (v >= 1024) return (v / 1024).toFixed(1) + ' KB';
    return v.toFixed(0) + ' B';
  }

  private metricPeak(): number {
    let peak = 0;
    for (const v of this.metricChart(this.detailMetric)) {
      if (v > peak) {
        peak = v;
      }
    }
    for (const v of this.metricChart2(this.detailMetric)) {
      if (v > peak) {
        peak = v;
      }
    }
    return peak;
  }

  private metricSub(): string {
    if (this.detailMetric === 'mem') return this.memUsed + ' / ' + this.memTotal;
    if (this.detailMetric === 'swap') return this.t('ofFmt').replace('{0}', this.swapTotal);
    if (this.detailMetric === 'disk') return this.diskUsed + ' / ' + this.diskTotal;
    if (this.detailMetric === 'diskio') {
      return 'R ' + ServerStatusService.formatRate(this.windowAverage('diskRead', this.diskRead)) +
        ' / W ' + ServerStatusService.formatRate(this.windowAverage('diskWrite', this.diskWrite)) +
        ' · ' + this.t('peak') + ' ' + ServerStatusService.formatRate(this.metricPeak());
    }
    if (this.detailMetric === 'net') {
      return '↓ ' + ServerStatusService.formatRate(this.windowAverage('netIn', this.netIn)) +
        ' · ' + this.t('peak') + ' ' + ServerStatusService.formatRate(this.metricPeak());
    }
    if (this.detailMetric === 'traffic') {
      return '↓ ' + this.gb(this.trafficWindow(false) / 1024) + ' · ' + this.t('windowPeak') + ' ' +
        this.bytesLabel(this.metricPeak());
    }
    return this.cpuModel.length > 0 ? this.cpuModel : this.t('processor');
  }

  private metricFacts(): string[] {
    const facts: string[] = [];
    const m: string = this.detailMetric;
    if (m === 'cpu') {
      facts.push(this.cpuPeriodIdle.toFixed(1) + '% ' + this.t('idle'));
      facts.push(this.cpuPeriodUser.toFixed(1) + '% ' + this.t('user'));
      facts.push(this.cpuPeriodSys.toFixed(1) + '% ' + this.t('sysCpu'));
      facts.push(this.cpuPeriodIo.toFixed(1) + '% ' + 'IO');
    } else if (m === 'mem') {
      if (this.hasMem) {
        facts.push(this.t('ofFmt').replace('{0}', this.memTotal));
      }
    } else if (m === 'swap') {
      if (this.hasSwap) {
        facts.push(this.t('ofFmt').replace('{0}', this.swapTotal));
      }
    } else if (m === 'disk') {
      if (this.hasDisk) {
        facts.push(this.t('ofFmt').replace('{0}', this.diskTotal));
      }
    } else if (m === 'diskio') {
      facts.push(this.t('write') + ' ' +
        ServerStatusService.formatRate(this.windowAverage('diskWrite', this.diskWrite)) +
        ' · ' + ServerStatusService.formatRate(this.windowAverage('diskRead', this.diskRead)) +
        ' ' + this.t('read'));
      facts.push(ServerStatusService.formatRate(this.metricPeak()) + ' ' + this.t('peak'));
    } else if (m === 'net') {
      facts.push('↓ ' + ServerStatusService.formatRate(this.windowAverage('netIn', this.netIn)));
      facts.push('↑ ' + ServerStatusService.formatRate(this.metricPeak()) + ' ' + this.t('peak'));
    } else {
      facts.push('↓ ' + this.gb(this.netRxBytes / 1024));
      facts.push('↑ ' + this.gb(this.trafficWindow(true) / 1024) + ' ' + this.t('inRange'));
      facts.push('↓ ' + this.gb(this.trafficWindow(false) / 1024) + ' ' + this.t('inRange'));
    }
    return facts;
  }

  private metricRowText(metric: string): string {
    if (metric === 'cpu') {
      return this.hasCpu ? this.cpuPeriod.toFixed(1) + '%' : '--';
    }
    if (metric === 'mem') {
      return this.hasMem ? this.windowAverage('mem', this.mem).toFixed(1) + '%' : '--';
    }
    if (metric === 'swap') {
      return this.hasSwap ? this.windowAverage('swap', this.swap).toFixed(1) + '%' : '--';
    }
    if (metric === 'disk') {
      return this.hasDisk ? this.windowAverage('disk', this.disk).toFixed(1) + '%' : '--';
    }
    if (metric === 'diskio') {
      return ServerStatusService.formatRate(
        this.windowAverage('diskRead', this.diskRead) +
        this.windowAverage('diskWrite', this.diskWrite));
    }
    if (metric === 'net') {
      return this.hasNet ? ('↑ ' + ServerStatusService.formatRate(
        this.windowAverage('netOut', this.netOut))) : '--';
    }
    return this.hasNet ? ('↑ ' + this.gb(this.netTxBytes / 1024)) : '--';
  }

  private metricRowPercent(metric: string): number {
    if (metric === 'cpu') {
      return this.hasCpu ? this.cpuPeriod : -1;
    }
    if (metric === 'mem') {
      return this.hasMem ? this.windowAverage('mem', this.mem) : -1;
    }
    if (metric === 'swap') {
      return this.hasSwap ? this.windowAverage('swap', this.swap) : -1;
    }
    if (metric === 'disk') {
      return this.hasDisk ? this.windowAverage('disk', this.disk) : -1;
    }
    return -1;
  }

  private metricStatsText(): string {
    if (this.detailMetric === 'traffic') {
      return '';
    }
    const points: CpuPoint[] = this.metricHistory();
    if (points.length < 2) {
      return '';
    }
    let min = -1;
    let max = -1;
    let sum = 0;
    let n = 0;
    for (const p of points) {
      const v: number = this.metricValue(p, this.detailMetric);
      if (min < 0 || v < min) {
        min = v;
      }
      if (v > max) {
        max = v;
      }
      sum += v;
      n++;
    }
    if (n < 2 || min < 0) {
      return '';
    }
    const fmt = (v: number): string => {
      if (this.detailMetric === 'diskio' || this.detailMetric === 'net') {
        return ServerStatusService.formatRate(v);
      }
      return v.toFixed(1) + '%';
    };
    return fmt(min) + ' ~ ' + fmt(max) + ' · ' + this.t('avg') + ' ' + fmt(sum / n);
  }

  @Builder
  metricRow(label: string, metric: string) {
    Row() {
      ThemeIcon({
        iconKey: this.iconOf(metric),
        iconSize: 18,
        iconColor: metric === this.detailMetric ? ThemeColor.token('onSecondaryContainer') : this.themeAccent
      })
      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(metric === this.detailMetric
          ? ThemeColor.token('onSecondaryContainer') : ThemeColor.token('onSurface'))
        .margin({ left: 13 })
        .width(84)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.metricRowPercent(metric) >= 0) {
        Row() {
          Progress({
            value: Math.min(100, Math.max(0, this.metricRowPercent(metric))),
            total: 100,
            type: ProgressType.Linear
          })
            .layoutWeight(1)
            .height(3)
            .style({ strokeWidth: 3 })
            .borderRadius(3)
            .color(metric === this.detailMetric
              ? ThemeColor.token('onSecondaryContainer') : this.themeAccent)
            .backgroundColor(metric === this.detailMetric
              ? ThemeColor.mix(ThemeColor.token('secondaryContainer'),
                ThemeColor.token('onSecondaryContainer'), 0.15)
              : ThemeColor.token('surfaceContainerHighest'))
          Text(this.metricRowSub(label, metric))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ left: 13 })
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
      } else {
        Text(this.metricRowSub(label, metric))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Text(this.metricRowText(metric))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(metric === this.detailMetric
          ? ThemeColor.token('onSecondaryContainer') : ThemeColor.token('onSurface'))
        .margin({ left: 13 })
        .maxLines(1)
      ThemeIcon({
        iconKey: metric === this.detailMetric ? 'nav.showChart' : 'nav.chevronRight',
        iconSize: 17,
        iconColor: metric === this.detailMetric
          ? ThemeColor.token('onSecondaryContainer') : ThemeColor.token('onSurfaceVariant')
      })
        .margin({ left: 9 })
    }
    .width('100%')
    .padding({ left: 17, right: 13, top: 11, bottom: 11 })
    .borderRadius(12)
    .backgroundColor(metric === this.detailMetric
      ? ThemeColor.token('secondaryContainer') : ThemeColor.token('surfaceContainerLow'))
    .margin({ bottom: 8 })
    .onClick(() => { this.selectMetric(metric); })
  }

  private metricRowSub(label: string, metric: string): string {
    if (metric === 'cpu') return this.cpuModel.length > 0 ? this.cpuModel : this.t('processor');
    if (metric === 'mem') return this.hasMem ? (this.memUsed + ' / ' + this.memTotal) : '--';
    if (metric === 'swap') return this.hasSwap ? (this.t('ofFmt').replace('{0}', this.swapTotal)) : '--';
    if (metric === 'disk') return this.hasDisk ? (this.diskUsed + ' / ' + this.diskTotal) : '--';
    if (metric === 'diskio') {
      return 'R ' + ServerStatusService.formatRate(this.windowAverage('diskRead', this.diskRead)) +
        ' / W ' + ServerStatusService.formatRate(this.windowAverage('diskWrite', this.diskWrite));
    }
    if (metric === 'net') {
      return this.hasNet ? ('↑ ' + ServerStatusService.formatRate(
        this.windowAverage('netOut', this.netOut)) + ' / ↓ ' + ServerStatusService.formatRate(
        this.windowAverage('netIn', this.netIn))) : '--';
    }
    return this.hasNet ? ('↑ ' + this.gb(this.trafficWindow(true) / 1024)) : '--';
  }

  private rowMain(metric: string, fallback: string): string {
    if (metric.length > 0 && metric === this.detailMetric) {
      return this.metricMain();
    }
    return fallback;
  }

  private metricLegend(): string {
    if (this.detailMetric === 'diskio') {
      return '● ' + this.t('read') + ' ' + ServerStatusService.formatRate(
        this.windowAverage('diskRead', this.diskRead)) +
        '   ● ' + this.t('write') + ' ' + ServerStatusService.formatRate(
          this.windowAverage('diskWrite', this.diskWrite));
    }
    if (this.detailMetric === 'net') {
      return '● eth0 ↑ ' + ServerStatusService.formatRate(
        this.windowAverage('netOut', this.netOut)) +
        '   ● eth0 ↓ ' + ServerStatusService.formatRate(
          this.windowAverage('netIn', this.netIn));
    }
    if (this.detailMetric === 'traffic') {
      return '● eth0 ↑ ' + this.gb(this.trafficWindow(true) / 1024) +
        '   ● eth0 ↓ ' + this.gb(this.trafficWindow(false) / 1024);
    }
    if (this.detailMetric === 'mem') {
      return this.t('available') + ' ' + this.memFree;
    }
    if (this.detailMetric === 'swap') {
      return this.t('ofFmt').replace('{0}', this.swapTotal);
    }
    if (this.detailMetric === 'disk') {
      return this.t('used') + ' ' + this.diskUsed;
    }
    return '';
  }

  private metricColor(): string {
    if (this.detailMetric === 'mem') return ThemeColor.token('secondary');
    if (this.detailMetric === 'swap') return ThemeColor.token('primary');
    if (this.detailMetric === 'disk') return ThemeColor.token('primary');
    if (this.detailMetric === 'diskio') return ThemeColor.token('primary');
    if (this.detailMetric === 'net') return ThemeColor.token('secondary');
    if (this.detailMetric === 'traffic') return ThemeColor.token('secondary');
    return ThemeColor.token('primary');
  }

  @Builder
  metricDetail() {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36).onClick(() => { this.detailMetric = ''; })
        Text(this.metricTitle()).fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
        Row() {
          Text(this.periodLabel()).fontSize(12).fontColor(ThemeColor.token('primary'))
          ThemeIcon({ iconKey: 'nav.tabs', iconSize: 12, iconColor: ThemeColor.token('primary') }).margin({ left: 12 })
        }
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(ThemeColor.token('primaryContainer'))
        .bindMenu(this.periodMenu())
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 10, bottom: 8 })

      Scroll() {
        Column() {
          Column() {
            Row() {
              ThemeIcon({ iconKey: this.iconOf(this.detailMetric), iconSize: 14 })
              Text(this.metricTitle()).fontSize(13).fontColor(ThemeColor.token('primary')).margin({ left: 6 })
            }
            .width('100%')
            Text(this.metricMain())
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .width('100%')
              .margin({ top: 4 })
            Text(this.metricSub())
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
            if (this.metricChart(this.detailMetric).length > 1) {
              SparkLine({
                values: this.metricChart(this.detailMetric),
                values2: this.metricChart2(this.detailMetric),
                color: this.metricColor(),
                fillColor: ThemeColor.token('primaryContainer'),
                chartHeight: 190,
                showGrid: true,
                showAxisLabels: true,
                axisMode: this.metricAxisMode()
              })
                .margin({ top: 20, bottom: 10 })
                .width('100%')
            } else {
              Text(this.t('waitingSamples'))
                .fontSize(12)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .height(190)
                .width('100%')
                .textAlign(TextAlign.Center)
                .margin({ top: 20 })
            }
          }
          .padding(16)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(16)
          .width('100%')

          Column() {
            this.row('CPU', this.cpuModel.length > 0 ? this.cpuModel : this.t('processor'),
              this.hasCpu ? this.cpuPeriod.toFixed(1) + '%' : '--', 'cpu')
            this.row(this.t('memory'), this.hasMem ? (this.memUsed + ' / ' + this.memTotal) : '--',
              this.hasMem ? this.mem.toFixed(1) + '%' : '--', 'mem')
            this.row('Swap', this.hasSwap ? (this.t('ofFmt').replace('{0}', this.swapTotal)) : '--',
              this.hasSwap ? this.swap.toFixed(1) + '%' : '--', 'swap')
            this.row(this.t('disk'), this.hasDisk ? (this.diskUsed + ' / ' + this.diskTotal) : '--',
              this.hasDisk ? this.disk.toFixed(1) + '%' : '--', 'disk')
            this.row(this.t('diskIo'), 'R ' + ServerStatusService.formatRate(this.diskRead) +
              ' / W ' + ServerStatusService.formatRate(this.diskWrite), '', 'diskio')
            this.row(this.t('netSpeed'), this.hasNet ? ('↑ ' + ServerStatusService.formatRate(this.netOut)) : '--',
              this.hasNet ? ('↓ ' + ServerStatusService.formatRate(this.netIn)) : '--', 'net')
            this.row(this.t('traffic'), this.hasNet ? ('↑ ' + this.txGb) : '--',
              this.hasNet ? ('↓ ' + this.rxGb) : '--', 'traffic')
          }
          .width('100%')
          .margin({ top: 10 })
        }
        .padding({ left: 16, right: 16, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('surface'))
  }

  build() {
    Stack() {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22, iconColor: ThemeColor.token('onSurface') })
          .width(36)
          .onClick(() => { this.onClose(); })
        Text(this.name.length > 0 ? this.name : this.t('serverDetail'))
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row() {
          ThemeIcon({ iconKey: 'nav.share', iconSize: 24, iconColor: ThemeColor.token('onSurface') })
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .margin({ right: 4 })
        .onClick(() => { this.share(); })
        Row() {
          ThemeIcon({ iconKey: 'nav.edit', iconSize: 24, iconColor: ThemeColor.token('onSurface') })
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => { this.onEdit(this.serverId); })
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 10, bottom: 8 })

      Scroll(this.mainScroller) {
        Column() {
          if (this.logoUrl.length > 0) {
            Image(this.logoUrl)
              .width('100%')
              .height(110)
              .objectFit(ImageFit.Cover)
              .borderRadius(12)
              .margin({ bottom: 10 })
          }
          if (this.status === 'offline') {
            Row() {
              ThemeIcon({ iconKey: 'nav.info', iconSize: 16, iconColor: ThemeColor.token('error') })
                .width(20)
              Text(this.t('offline'))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.token('error'))
                .margin({ left: 8 })
                .layoutWeight(1)
              Button(this.t('retry'))
                .fontSize(12)
                .height(30)
                .backgroundColor(ThemeColor.token('surface'))
                .fontColor(ThemeColor.token('error'))
                .onClick(() => { this.refresh(); })
            }
            .width('100%')
            .padding({ left: 14, right: 10, top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor(ThemeColor.mix(ThemeColor.token('surface'), ThemeColor.token('error'), 0.1))
            .margin({ bottom: 10 })
          }
          Column() {
            Row() {
              ThemeIcon({ iconKey: this.iconOf(this.detailMetric), iconSize: 18, iconColor: this.themeAccent })
              Text(this.metricTitle())
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themeAccent)
                .margin({ left: 9 })
              Blank()
              Row() {
                Text(this.periodLabel())
                  .fontSize(13)
                  .fontColor(ThemeColor.token('primary'))
                ThemeIcon({ iconKey: 'nav.tabs', iconSize: 14 })
                  .margin({ left: 14 })
              }
              .padding({ left: 14, right: 12, top: 6, bottom: 6 })
              .borderRadius(16)
              .backgroundColor(ThemeColor.token('primaryContainer'))
              .bindMenu(this.periodMenu())
            }
            .width('100%')
            Row() {
              Text(this.detailMetric === 'cpu'
                ? (this.hasCpu ? this.cpuPeriod.toFixed(1) + '%' : '--') : this.metricMain())
                .fontSize(27)
                .fontColor(ThemeColor.token('onSurface'))
              Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.End }) {
                ForEach(this.metricFacts(), (fact: string) => {
                  Text(fact)
                    .fontSize(13)
                    .fontColor(ThemeColor.token('onSurfaceVariant'))
                    .maxLines(1)
                    .margin({ left: 13 })
                }, (fact: string) => fact)
              }
              .layoutWeight(1)
              .margin({ left: 9 })
            }
            .width('100%')
            .margin({ top: 7 })
            .alignItems(VerticalAlign.Bottom)
            Row() {
              Text(this.status === 'online' ? this.t('sampling') + ' ' + this.periodLabel() + ' · ' + this.updated
                : (this.status === 'offline' ? this.t('offline') : this.t('checking')))
                .fontSize(11)
                .fontColor(this.status === 'online' ? ThemeColor.token('tertiary') : ThemeColor.token('error'))
              Blank()
              if (this.detailMetric === 'cpu') {
                Row() {
                  ThemeIcon({ iconKey: 'nav.process', iconSize: 11 })
                    .margin({ right: 4 })
                  Text(this.cpuCores > 0 ? this.t('threadsFmt').replace('{0}', this.cpuCores.toString()) : '')
                    .fontSize(11)
                    .fontColor(ThemeColor.token('onSurfaceVariant'))
                  ThemeIcon({ iconKey: this.showThreadUsage ? 'nav.up' : 'nav.down', iconSize: 11 })
                    .margin({ left: 4 })
                }
                .onClick(() => { this.toggleThreadUsage(); })
              }
            }
            .width('100%')
            .margin({ top: 8 })
            if (this.detailMetric === 'cpu' && this.curve.length > 1) {
              SparkLine({
                values: this.curve,
                color: this.themeAccent,
                fillColor: ThemeColor.token('primaryContainer'),
                chartHeight: 170,
                showGrid: true,
                showAxisLabels: true,
                axisMode: 'percent'
              })
                .margin({ top: 18, bottom: 14 })
                .width('100%')
            } else if (this.detailMetric !== 'cpu') {
              SparkLine({
                values: this.metricChart(this.detailMetric),
                values2: this.metricChart2(this.detailMetric),
                color: this.metricColor(),
                color2: ThemeColor.token('secondary'),
                fillColor: ThemeColor.token('primaryContainer'),
                chartHeight: 170,
                showGrid: true,
                showAxisLabels: true,
                axisMode: this.metricAxisMode()
              })
                .margin({ top: 18, bottom: 14 })
                .width('100%')
            }
            if (this.showThreadUsage && this.detailMetric === 'cpu') {
              Column({ space: 6 }) {
                Text(this.t('threadUsage'))
                  .fontSize(11)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .width('100%')
                if (this.threadUsage.length === 0) {
                  Text(this.t('waitingNextSample'))
                    .fontSize(11)
                    .fontColor(ThemeColor.token('onSurfaceVariant'))
                    .width('100%')
                } else {
                  ForEach(this.threadUsage, (v: number, i: number) => {
                    Row() {
                      Text('T' + (i + 1).toString())
                        .fontSize(10)
                        .fontColor(ThemeColor.token('onSurfaceVariant'))
                        .width(34)
                      Progress({ value: Math.round(v), total: 100, type: ProgressType.Linear })
                        .layoutWeight(1)
                        .height(14)
                        .style({ strokeWidth: 10 })
                        .color(ThemeColor.token('primary'))
                        .backgroundColor(ThemeColor.token('primaryContainer'))
                      Text(v.toFixed(1) + '%')
                        .fontSize(10)
                        .fontColor(ThemeColor.token('primary'))
                        .width(48)
                        .textAlign(TextAlign.End)
                    }
                    .width('100%')
                  }, (v: number, i: number) => i.toString())
                }
              }
              .padding(12)
              .margin({ top: 18, bottom: 4 })
              .borderRadius(12)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .width('100%')
            }
          }
          .padding({ left: 16, right: 16, top: 16, bottom: 20 })
          .borderRadius(14)
          .backgroundColor(this.detailMetric === 'cpu' ? ThemeColor.token('surfaceContainer') : ThemeColor.token('primaryContainer'))
          .width('100%')

          Column() {
            this.metricRow('CPU', 'cpu')
            this.metricRow(this.t('memory'), 'mem')
            this.metricRow('Swap', 'swap')
            this.metricRow(this.t('disk'), 'disk')
            this.metricRow(this.t('diskIo'), 'diskio')
            this.metricRow(this.t('netSpeed'), 'net')
            this.metricRow(this.t('traffic'), 'traffic')
          }
          .width('100%')
          .margin({ top: 10 })

          Column() {
            Row() {
              Text(this.t('hardware'))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ bottom: 4 })
            this.row('CPU', '', this.hasCpu && this.cpuModel.length > 0 ? this.cpuModel : '--', '', 'nav.memory')
            this.row(this.t('cores'), '', this.cpuCores > 0 ? '×' + this.cpuCores.toString() : '--', '', 'nav.memory')
            this.row(this.t('memory'), '', this.hasMem ? this.memTotal : '--', '', 'nav.ram')
            this.row('Swap', '', this.hasSwap ? this.swapTotal : '--', '', 'nav.swapHoriz')
            this.row(this.t('disk'), '', this.hasDisk ? this.diskTotal : '--', '', 'nav.hdd')
          }
          .padding(14)
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .width('100%')
          .margin({ top: 10 })

          Column() {
            Row() {
              Text(this.t('about'))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ bottom: 4 })
            this.info(this.t('connection'), this.connectionText())
            this.info(this.t('system'), this.hasSys ? this.osInfo : '--')
            this.info(this.t('host'), this.hasSys ? this.hostName : '--')
            this.info(this.t('uptime'), this.hasSys && this.uptime.length > 0 ? this.uptime : '--')
            if (this.publicIp.length > 0) {
              this.infoSecret(this.t('publicIp'), this.publicIp)
            }
          }
          .padding(14)
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .width('100%')
          .margin({ top: 10, bottom: 20 })
        }
        .padding({ left: 16, right: 16 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .onScroll((xOffset: number, yOffset: number) => {
        this.onMainScroll(yOffset);
      })
      Stack({ alignContent: Alignment.Top }) {
        this.funcBar()
      }
      .width('100%')
      .height(69)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('surface'))

    if (this.showPwd) {
      Column() {
        this.pwdDialog()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }

    if (this.showCustomPeriod) {
      Column() {
        Column() {
          Text(this.t('customMonitorPeriod'))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .width('100%')
          Text(this.t('sampleIntervalMin'))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 6, bottom: 10 })
          TextInput({ text: this.customInput, placeholder: this.t('eg') + ' 30' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .type(InputType.Number)
            .height(38)
            .onChange((v: string) => { this.customInput = v; })
          Row() {
            Button(this.t('cancel'))
              .layoutWeight(1)
              .height(36)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.showCustomPeriod = false; })
            Button(this.t('confirm'))
              .layoutWeight(1)
              .height(36)
              .margin({ left: 10 })
              .onClick(() => { this.applyCustomPeriod(); })
          }
          .width('100%')
          .margin({ top: 12 })
        }
        .padding(18)
        .width('86%')
        .backgroundColor(ThemeColor.token('surface'))
        .borderRadius(16)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColor.token('scrim'))
    }

    if (this.showTools.length > 0) {
      ServerToolsPage({
        serverId: this.serverId,
        tool: this.showTools,
        onClose: () => { this.showTools = ''; }
      })
    }

    if (this.showSnippetSheet) {
      this.snippetSheet()
    }

    if (this.snippetPicked !== null) {
      this.snippetDialog()
    }

    if (this.showQr) {
      Column() {
        Column() {
          Row() {
            ThemeIcon({ iconKey: 'nav.share', iconSize: 17 })
            Text(this.t('share')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .margin({ left: 6 })
          }
          .width('100%')
          .margin({ bottom: 10 })
          Web({ src: $rawfile('qrcode/index.html'), controller: this.qrController })
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .width(300)
            .height(300)
            .onPageEnd(() => {
              this.injectQr();
            })
          Text(this.name).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .margin({ top: 6 })
          Text(this.t('servers') + ' · ServerBox').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
          Text(this.t('oneTimeCode6')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 14 })
          Text(this.qrCode).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.token('onSurface'))
          Text(this.t('qrCodeTipFmt').replace('{0}', this.qrExpire)).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 10, bottom: 8 })
          if (this.qrSavedPath.length > 0) {
            Text(this.t('savedAtPrefix') + this.qrSavedPath).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(9)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ bottom: 8 })
          }
          Row() {
            Button(this.t('save'))
              .layoutWeight(1)
              .height(36)
              .backgroundColor(ThemeColor.token('primary'))
              .onClick(() => { this.saveQrToSandbox(); })
            Button(this.t('close'))
              .layoutWeight(1)
              .height(36)
              .margin({ left: 8 })
              .backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.showQr = false; })
          }
          .width('100%')
        }
        .id('shareQrCard')
        .padding(18)
        .width('92%')
        .backgroundColor(ThemeColor.token('surfaceContainer'))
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
  }

  @Builder
  pwdDialog() {
    Column() {
      Text(this.t('setSharePassphrase')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
      Text(this.t('passphraseDesc')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ top: 6, bottom: 10 })
      TextInput({ text: this.pwdInput, placeholder: this.t('passphraseMin4') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .type(InputType.Password)
        .height(38)
        .defaultFocus(true)
        .onChange((v: string) => { this.pwdInput = v; })
      Row() {
        Button(this.t('cancel'))
          .layoutWeight(1)
          .height(36)
          .backgroundColor(ThemeColor.token('secondary'))
          .onClick(() => {
            this.showPwd = false;
            this.pwdInput = '';
          })
        Button(this.t('export'))
          .layoutWeight(1)
          .height(36)
          .margin({ left: 10 })
          .onClick(() => { this.exportFile(); })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .padding(18)
    .width('86%')
    .backgroundColor(ThemeColor.token('surface'))
    .borderRadius(16)
  }

  private iconOf(metric: string): string {
    if (metric === 'cpu' || metric === 'cores') {
      return 'nav.memory';
    }
    if (metric === 'mem') {
      return 'nav.ram';
    }
    if (metric === 'swap') {
      return 'nav.swapHoriz';
    }
    if (metric === 'disk') {
      return 'nav.hdd';
    }
    if (metric === 'diskio') {
      return 'nav.transfer';
    }
    if (metric === 'net') {
      return 'nav.network';
    }
    if (metric === 'traffic') {
      return 'nav.chartBar';
    }
    return 'nav.tune';
  }

  @Builder
  row(label: string, sub: string, main: string, metric: string = '', icon: string = '') {
    Row() {
      ThemeIcon({ iconKey: icon.length > 0 ? icon : (metric.length > 0 ? this.iconOf(metric) : 'nav.tune'), iconSize: 13 })
        .width(24)
      Column() {
        Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
        if (sub.length > 0) {
          Text(sub).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 2 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (main.length > 0) {
        Text(main).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(metric.length > 0 && metric === this.detailMetric ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainer'))
    .margin({ bottom: 8 })
    .onClick(() => {
      if (metric.length > 0) {
        this.selectMetric(metric);
      }
    })
  }

  @Builder
  info(label: string, value: string) {
    Row() {
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width(76)
      Text(value).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ top: 6 })
  }

  @Builder
  infoSecret(label: string, value: string) {
    Row() {
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width(76)
      Text(this.showPublicIp ? value : this.maskText(value))
        .fontSize(12)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      ThemeIcon({
        iconKey: this.showPublicIp ? 'nav.eyeOff' : 'nav.eye',
        iconSize: 15,
        iconColor: ThemeColor.token('primary')
      })
        .width(24)
        .margin({ left: 6 })
        .onClick(() => { this.showPublicIp = !this.showPublicIp; })
      ThemeIcon({ iconKey: 'nav.copy', iconSize: 15, iconColor: ThemeColor.token('primary') })
        .width(22)
        .margin({ left: 2 })
        .onClick(() => { this.copyText(value, 'copiedToClipboard'); })
    }
    .width('100%')
    .margin({ top: 6 })
  }
}
