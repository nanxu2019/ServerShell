import { AppFont } from '../service/AppFont';
import { pasteboard } from '@kit.BasicServicesKit';
import { promptAction, mediaquery } from '@kit.ArkUI';
import { AppStore, ServerInfo } from '../store/AppStore';
import { ServerStatusService, ServerStatusSnapshot } from '../service/ServerStatusService';
import { SeriesPalette } from '../service/SeriesPalette';
import { ServerCard } from './ServerCard';
import { EditWindowService } from '../service/EditWindowService';
import { ServerDetailSheet } from './ServerDetailSheet';
import { DockerPage } from './DockerPage';
import { common } from '@kit.AbilityKit';
import { scanBarcode } from '@kit.ScanKit';
import { ShareService } from '../service/ShareService';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';
import { SparkLine } from './SparkLine';
import { I18n } from '../service/I18n';
import { BackIntercept } from '../service/BackIntercept';
import { GlobeView, GlobeItemData, GlobeUnplacedData } from './globe/GlobeView';

interface ProbeEntry {
  id: number;
  status: string;
  latencyMs: number;
}

interface MetricsEntry {
  id: number;
  ok: boolean;
  cpu: number;
  mem: number;
  disk: number;
  netIn: number;
  netOut: number;
  swap: number;
  traffic: number;
  diskRead: number;
  diskWrite: number;
  cpuModel: string;
  memTotalKb: number;
  memAvailKb: number;
  swapTotalKb: number;
  diskTotalKb: number;
  diskUsedKb: number;
  netRx: number;
  netTx: number;
}

interface HistoryEntry {
  id: number;
  cpu: number[];
  mem: number[];
  swap: number[];
  disk: number[];
  net: number[];
}

interface MetricPick {
  id: number;
  key: string;
}

interface ServerGroup {
  label: string;
  servers: ServerInfo[];
}

interface RecentEvent {
  name: string;
  ok: boolean;
  latencyMs: number;
  at: string;
}

interface LatencyHistEntry {
  id: number;
  samples: number[];
}

interface SpeedResult {
  id: number;
  name: string;
  ok: boolean;
  samples: number[];
}

interface SpeedRow {
  id: number;
  name: string;
  state: string;
  samples: number[];
  avgMs: number;
  minMs: number;
  maxMs: number;
}

interface SortOption {
  key: string;
  icon: string;
  label: string;
}

interface OverReading {
  name: string;
  label: string;
  pct: number;
}

const MAX_POINTS: number = 24;

const LAT_HIST_MAX: number = 40;
const LAT_WARN_MS: number = 150;
const LAT_BAD_MS: number = 300;
const SPEED_BURST: number = 10;

@Component
export struct ServerListPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Consume('navStack') navStack: NavPathStack;
  @State servers: ServerInfo[] = [];  @State probes: ProbeEntry[] = [];
  @State metricsList: MetricsEntry[] = [];
  @State histories: HistoryEntry[] = [];
  @State picks: MetricPick[] = [];
  @State expandedIds: number[] = [];
  @State mutedIds: number[] = [];
  @State monitoring: boolean = true;
  @State keyword: string = '';
  @State searchVisible: boolean = false;
  @State selectedTag: string = '';
  @State sortKey: string = 'manual';
  @State groupByTag: boolean = true;
  @State density: string = 'auto';
  @State sortSheetOpen: boolean = false;
  @State densitySheetOpen: boolean = false;
  @State listH: number = 600;
  @State pullRefreshing: boolean = false;
  @State showActions: boolean = false;
  @State stripExpanded: boolean = false;
  @State recentEvents: RecentEvent[] = [];
  @State latencyHist: LatencyHistEntry[] = [];
  @State speedSheetOpen: boolean = false;
  @State speedTesting: boolean = false;
  @State speedResults: SpeedResult[] = [];
  @State globeView: boolean = false;
  @State actionServer: ServerInfo | null = null;
  @StorageProp('serverListDirty') @Watch('onDirty') serverListDirty: number = 0;
  @StorageProp('editServerRequest') @Watch('onEditRequest') editServerRequest: number = -1;
  @StorageProp('kbServerCycle') @Watch('onKbServerCycle') kbServerCycle: string = '';
  @StorageProp('kbServerClose') @Watch('onKbServerClose') kbServerClose: number = 0;
  @State showDetail: boolean = false;
  @State detailId: number = -1;
  @State showDocker: boolean = false;
  @State dockerId: number = -1;
  @State showImportPwd: boolean = false;
  @State importPwd: string = '';
  @State importMode: string = 'file';
  @State scanRaw: string = '';
  @StorageProp('fullScreen') @Watch('onFsSettingChange') fullScreenEnabled: boolean = false;
  @StorageProp('fullScreenJitter') @Watch('onFsSettingChange') fullScreenJitterOn: boolean = true;
  @State @Watch('onLandscapeChange') isLandscape: boolean = false;
  @State jitterX: number = 0;
  @State jitterY: number = 0;
  @StorageLink('fsManual') fsManual: boolean = false;
  @State fsBarVisible: boolean = false;
  @State fsMode: string = 'all';
  @State fsSeenId: number = -1;
  @State fsRootW: number = 0;
  @State fsRootH: number = 0;
  @State fsChartH: number = 140;
  private orientationListener: mediaquery.MediaQueryListener | null = null;
  private fsModeInited: boolean = false;
  private jitterTimer: number = -1;

  private addMenu(): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: this.t('addServer'),
      buttons: [
        { text: this.t('addManually'), color: ThemeColor.menuColor() },
        { text: this.t('scanQrCode'), color: ThemeColor.menuColor() },
        { text: this.t('importFromShareFile'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.openEdit(-1);
      } else if (res.index === 1) {
        this.scanQr();
      } else if (res.index === 2) {
        this.importMode = 'file';
        this.importPwd = '';
        this.showImportPwd = true;
      }
    });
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

  private async scanQr(): Promise<void> {
    try {
      const ctx = this.abilityContext();
      if (ctx === null) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('contextUnavailable') });
        return;
      }
      const result = await scanBarcode.startScanForResult(ctx);
      if (!ShareService.isQrShare(result.originalValue)) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('notServerBoxQr') });
        return;
      }
      this.scanRaw = result.originalValue;
      this.importMode = 'qr';
      this.importPwd = '';
      this.showImportPwd = true;
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('scanCancelledOrFailed') });
    }
  }

  private async doImport(): Promise<void> {
    if (this.importPwd.length < (this.importMode === 'qr' ? 6 : 1)) {
      this.getUIContext().getPromptAction().showToast({ message: this.importMode === 'qr' ? this.t('enterVerifyCode6') : this.t('enterSharePassphrase') });
      return;
    }
    const ctx = this.abilityContext();
    if (ctx === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('contextUnavailable') });
      return;
    }
    const server: ServerInfo | null = this.importMode === 'qr'
      ? await ShareService.importQr(this.scanRaw, this.importPwd)
      : await ShareService.importServer(ctx, this.importPwd);
    this.showImportPwd = false;
    if (server === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.importMode === 'qr' ? this.t('importFailedBadCode') : this.t('importFailedBadFile') });
      return;
    }
    try {
      await AppStore.upsertServer(server);
      AppStorage.setOrCreate('serverListDirty', Date.now());
      this.getUIContext().getPromptAction().showToast({ message: this.t('importedServerFmt').replace('{0}', server.name) });
      this.refreshAll();
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('saveFailed') });
    }
  }

  private openDetail(id: number): void {
    this.detailId = id;
    this.showDetail = true;
  }

  private onKbServerCycle(): void {
    const parts: string[] = this.kbServerCycle.split(':');
    if (parts.length < 2 || this.servers.length === 0) {
      return;
    }
    const prev: boolean = parts[0] === 'server.prev';
    if (!this.showDetail) {
      const edge: ServerInfo = this.servers[prev ? this.servers.length - 1 : 0];
      this.openDetail(edge.id);
      return;
    }
    let idx: number = -1;
    for (let i = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === this.detailId) {
        idx = i;
        break;
      }
    }
    if (idx < 0) {
      return;
    }
    const delta: number = prev ? -1 : 1;
    const next: number = (idx + delta + this.servers.length) % this.servers.length;
    this.openDetail(this.servers[next].id);
  }

  private onKbServerClose(): void {
    if (this.showDetail) {
      this.showDetail = false;
    }
  }

  private openEdit(id: number): void {
    EditWindowService.open(id);
  }

  private onEditRequest(): void {
    if (this.editServerRequest >= 0) {
      this.openEdit(this.editServerRequest);
    }
  }
  private timerId: number = -1;
  private refreshing: boolean = false;

  aboutToAppear(): void {
    BackIntercept.register('serverList', (): boolean => { return this.handleBack(); });
    this.refreshAll();
    this.loadDensity();
    this.loadSortPrefs();
    AppStore.getBool('serverPageGlobe', false).then((v: boolean) => {
      this.globeView = v;
    });
    this.timerId = setInterval(() => {
      this.refreshAll();
    }, 5000);
    AppStore.getBool('fullScreen', false).then((v: boolean) => { AppStorage.setOrCreate('fullScreen', v); });
    AppStore.getBool('fullScreenJitter', true).then((v: boolean) => { AppStorage.setOrCreate('fullScreenJitter', v); });
    const mq = this.getUIContext().getMediaQuery();
    this.orientationListener = mq.matchMediaSync('(orientation: landscape)');
    this.isLandscape = this.orientationListener.matches;
    this.orientationListener.on('change', (result: mediaquery.MediaQueryResult) => {
      this.isLandscape = result.matches;
    });
    this.syncJitter();
  }

  aboutToDisappear(): void {
    BackIntercept.unregister('serverList');
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
    if (this.orientationListener !== null) {
      this.orientationListener.off('change');
      this.orientationListener = null;
    }
    if (this.jitterTimer >= 0) {
      clearInterval(this.jitterTimer);
      this.jitterTimer = -1;
    }
  }

  private handleBack(): boolean {
    if (this.showImportPwd) {
      this.showImportPwd = false;
      return true;
    }
    if (this.showDocker) {
      this.showDocker = false;
      return true;
    }
    if (this.showDetail) {
      this.showDetail = false;
      return true;
    }
    if (this.stripExpanded) {
      this.stripExpanded = false;
      return true;
    }
    if (this.showActions) {
      this.showActions = false;
      return true;
    }
    if (this.globeView) {
      this.globeView = false;
      AppStore.putBool('serverPageGlobe', false);
      return true;
    }
    if (this.searchVisible) {
      this.searchVisible = false;
      this.keyword = '';
      return true;
    }
    if (this.fsManual) {
      this.fsManual = false;
      return true;
    }
    return false;
  }

  private fullscreenActive(): boolean {
    return this.fsManual || (this.fullScreenEnabled && this.isLandscape);
  }

  private onLandscapeChange(): void {
    if (!this.isLandscape && this.fsManual) {
      this.fsManual = false;
      this.fsBarVisible = false;
    }
    this.syncJitter();
  }

  private onFsSettingChange(): void {
    if (!this.fullScreenEnabled && this.fsManual) {
      this.fsManual = false;
      this.fsBarVisible = false;
    }
    this.syncJitter();
  }

  private syncJitter(): void {
    const active: boolean = this.fullscreenActive() && this.fullScreenJitterOn;
    if (active && this.jitterTimer < 0) {
      this.applyJitter();
      this.jitterTimer = setInterval(() => {
        this.applyJitter();
      }, 30000);
    } else if (!active && this.jitterTimer >= 0) {
      clearInterval(this.jitterTimer);
      this.jitterTimer = -1;
      this.jitterX = 0;
      this.jitterY = 0;
    }
  }

  private applyJitter(): void {
    this.jitterX = Math.floor(Math.random() * 15) - 7;
    this.jitterY = Math.floor(Math.random() * 15) - 7;
  }

  private exitFullscreen(): void {
    this.fsManual = false;
    this.fsBarVisible = false;
    this.syncJitter();
  }

  private onDirty(): void {
    this.refreshAll();
  }

  private async refreshAll(): Promise<void> {
    if (this.refreshing) {
      return;
    }
    this.refreshing = true;
    try {
      this.servers = await AppStore.getServers();
      const seeded: ProbeEntry[] = [];
      for (const s of this.servers) {
        const existing: ProbeEntry | null = this.probeOf(s.id);
        if (existing !== null) {
          seeded.push(existing);
        } else {
          seeded.push({ id: s.id, status: 'checking', latencyMs: 0 } as ProbeEntry);
        }
      }
      this.probes = seeded;

      for (const s of this.servers) {
        const prevProbe: ProbeEntry | null = this.probeOf(s.id);
        const prevStatus: string = prevProbe !== null ? prevProbe.status : '';
        const st: ServerStatusSnapshot = await ServerStatusService.refresh(s);
        this.upsertProbe({
          id: s.id,
          status: st.online ? 'online' : 'offline',
          latencyMs: st.latencyMs
        } as ProbeEntry);
        if (st.online && st.latencyMs > 0) {
          this.pushLatency(s.id, st.latencyMs);
        }
        const newStatus: string = st.online ? 'online' : 'offline';
        if (st.connectMs > 0 || prevStatus !== newStatus) {
          this.pushRecentEvent({
            name: s.name,
            ok: st.online,
            latencyMs: st.connectMs > 0 ? st.connectMs : st.latencyMs,
            at: this.eventTime()
          } as RecentEvent);
        }

        if (this.monitoring && !this.isMuted(s.id) && st.hasMetrics) {
          const m: MetricsEntry = {
            id: s.id,
            ok: true,
            cpu: st.cpu,
            mem: st.mem,
            disk: st.disk,
            netIn: st.netIn,
            netOut: st.netOut,
            swap: st.swap,
            traffic: st.traffic,
            diskRead: st.diskRead,
            diskWrite: st.diskWrite,
            cpuModel: st.cpuModel,
            memTotalKb: st.memTotalKb,
            memAvailKb: st.memAvailableKb,
            swapTotalKb: st.swapTotalKb,
            diskTotalKb: st.diskTotalKb,
            diskUsedKb: st.diskUsedKb,
            netRx: st.netRx,
            netTx: st.netTx
          } as MetricsEntry;
          this.upsertMetrics(m);
          this.pushHistory(m);
        }
      }
    } finally {
      this.refreshing = false;
    }
  }

  private upsertProbe(pe: ProbeEntry): void {
    const next: ProbeEntry[] = [];
    let found = false;
    for (const p of this.probes) {
      if (p.id === pe.id) {
        next.push(pe);
        found = true;
      } else {
        next.push(p);
      }
    }
    if (!found) {
      next.push(pe);
    }
    this.probes = next;
    let online = 0;
    for (const p of this.probes) {
      if (p.status === 'online') {
        online++;
      }
    }
    AppStorage.setOrCreate('serverConnStats', online.toString() + '/' + this.servers.length.toString());
  }

  private pushRecentEvent(ev: RecentEvent): void {
    const next: RecentEvent[] = [ev];
    for (const e of this.recentEvents) {
      next.push(e);
    }
    while (next.length > 10) {
      next.pop();
    }
    this.recentEvents = next;
  }

  private eventTime(): string {
    const d: Date = new Date();
    const hh: string = d.getHours() < 10 ? '0' + d.getHours().toString() : d.getHours().toString();
    const mm: string = d.getMinutes() < 10 ? '0' + d.getMinutes().toString() : d.getMinutes().toString();
    return hh + ':' + mm;
  }

  private uptimeOf(id: number): string {
    const snap: ServerStatusSnapshot | null = ServerStatusService.cached(id);
    return snap !== null ? snap.uptime : '';
  }

  private upsertMetrics(entry: MetricsEntry): void {
    const next: MetricsEntry[] = [];
    let found = false;
    for (const m of this.metricsList) {
      if (m.id === entry.id) {
        next.push(entry);
        found = true;
      } else {
        next.push(m);
      }
    }
    if (!found) {
      next.push(entry);
    }
    this.metricsList = next;
  }

  private pushHistory(m: MetricsEntry): void {
    const next: HistoryEntry[] = [];
    let found = false;
    for (const h of this.histories) {
      if (h.id === m.id) {
        next.push({
          id: h.id,
          cpu: ServerListPage.appendPoint(h.cpu, m.cpu),
          mem: ServerListPage.appendPoint(h.mem, m.mem),
          swap: ServerListPage.appendPoint(h.swap, m.swap),
          disk: ServerListPage.appendPoint(h.disk, m.disk),
          net: ServerListPage.appendPoint(h.net, m.netIn)
        } as HistoryEntry);
        found = true;
      } else {
        next.push(h);
      }
    }
    if (!found) {
      next.push({
        id: m.id,
        cpu: [m.cpu],
        mem: [m.mem],
        swap: [m.swap],
        disk: [m.disk],
        net: [m.netIn]
      } as HistoryEntry);
    }
    this.histories = next;
  }

  private static appendPoint(arr: number[], v: number): number[] {
    const next: number[] = [];
    for (const x of arr) {
      next.push(x);
    }
    next.push(v);
    while (next.length > MAX_POINTS) {
      next.shift();
    }
    return next;
  }

  private probeOf(id: number): ProbeEntry | null {
    for (const p of this.probes) {
      if (p.id === id) {
        return p;
      }
    }
    return null;
  }

  private swapOf(id: number): number {
    const m = this.metricsOf(id);
    return m !== null ? m.swap : 0;
  }

  private gb(kb: number): string {
    if (kb <= 0) {
      return '0 GB';
    }
    return (kb / 1024 / 1024).toFixed(1) + ' GB';
  }

  private detailOf(id: number): string {
    const m = this.metricsOf(id);
    if (m === null || !m.ok) {
      return '';
    }
    const key: string = this.pickOf(id);
    if (key === 'cpu') {
      return m.cpuModel.length > 0 ? m.cpuModel : '';
    }
    if (key === 'mem') {
      return '↑ ' + this.gb(m.memTotalKb - m.memAvailKb) + ' ↓ ' + this.gb(m.memAvailKb);
    }
    if (key === 'swap') {
      return this.t('ofFmt').replace('{0}', this.gb(m.swapTotalKb));
    }
    if (key === 'disk') {
      return '↑ ' + this.gb(m.diskUsedKb) + ' ↓ ' + this.gb(m.diskTotalKb - m.diskUsedKb) +
        ' · ' + this.t('read') + ' ' + ServerStatusService.formatRate(m.diskRead);
    }
    if (key === 'diskio') {
      return this.t('read') + ' ' + ServerStatusService.formatRate(m.diskRead) +
        ' · ' + this.t('write') + ' ' + ServerStatusService.formatRate(m.diskWrite);
    }
    if (key === 'net') {
      return '↑ ' + ServerStatusService.formatRate(m.netOut) + ' · ↓ ' + ServerStatusService.formatRate(m.netIn);
    }
    return '↑ ' + this.gb(m.netTx / 1024) + ' · ↓ ' + this.gb(m.netRx / 1024);
  }

  private diskReadOf(id: number): number {
    const m = this.metricsOf(id);
    return m !== null ? m.diskRead : 0;
  }

  private diskWriteOf(id: number): number {
    const m = this.metricsOf(id);
    return m !== null ? m.diskWrite : 0;
  }

  private trafficOf(id: number): number {
    const m = this.metricsOf(id);
    return m !== null ? m.traffic : 0;
  }

  private metricsOf(id: number): MetricsEntry | null {
    for (const m of this.metricsList) {
      if (m.id === id) {
        return m;
      }
    }
    return null;
  }

  private historyOf(id: number): HistoryEntry | null {
    for (const h of this.histories) {
      if (h.id === id) {
        return h;
      }
    }
    return null;
  }

  private pickOf(id: number): string {
    for (const p of this.picks) {
      if (p.id === id) {
        return p.key;
      }
    }
    return 'mem';
  }

  private selectMetric(id: number, key: string): void {
    const next: MetricPick[] = [];
    let found = false;
    for (const p of this.picks) {
      if (p.id === id) {
        next.push({ id: id, key: key } as MetricPick);
        found = true;
      } else {
        next.push(p);
      }
    }
    if (!found) {
      next.push({ id: id, key: key } as MetricPick);
    }
    this.picks = next;
  }

  private isMuted(id: number): boolean {
    for (const m of this.mutedIds) {
      if (m === id) {
        return true;
      }
    }
    return false;
  }

  private toggleMuted(id: number): void {
    const next: number[] = [];
    let removed = false;
    for (const m of this.mutedIds) {
      if (m === id) {
        removed = true;
      } else {
        next.push(m);
      }
    }
    if (!removed) {
      next.push(id);
    }
    this.mutedIds = next;
  }

  private toggleExpanded(id: number): void {
    const next: number[] = [];
    let removed = false;
    for (const e of this.expandedIds) {
      if (e === id) {
        removed = true;
      } else {
        next.push(e);
      }
    }
    if (!removed) {
      next.push(id);
    }
    this.expandedIds = next;
  }

  private isExpanded(id: number): boolean {
    for (const e of this.expandedIds) {
      if (e === id) {
        return true;
      }
    }
    return false;
  }

  private metricText(key: string, m: MetricsEntry | null): string {
    if (m === null || !m.ok) {
      return '--';
    }
    if (key === 'cpu') {
      return m.cpu.toFixed(1) + '%';
    }
    if (key === 'mem') {
      return m.mem.toFixed(1) + '%';
    }
    if (key === 'swap') {
      return m.swap.toFixed(1) + '%';
    }
    if (key === 'disk') {
      return m.disk.toFixed(1) + '%';
    }
    if (key === 'net') {
      return ServerStatusService.formatRate(m.netIn);
    }
    return '--';
  }

  private chartValues(id: number): number[] {
    const key: string = this.pickOf(id);
    const h = this.historyOf(id);
    if (h === null) {
      return [];
    }
    if (key === 'cpu') {
      return h.cpu;
    }
    if (key === 'mem') {
      return h.mem;
    }
    if (key === 'swap') {
      return h.swap;
    }
    if (key === 'disk') {
      return h.disk;
    }
    return h.net;
  }

  private fsOneHasBody(s: ServerInfo): boolean {
    const m = this.metricsOf(s.id);
    return m !== null && m.ok;
  }

  private fsChartValues(id: number): number[] {
    const key: string = this.pickOf(id);
    const h = this.historyOf(id);
    if (h === null) {
      return [];
    }
    if (key === 'cpu') {
      return h.cpu;
    }
    if (key === 'mem') {
      return h.mem;
    }
    if (key === 'swap') {
      return h.swap;
    }
    if (key === 'disk') {
      return h.disk;
    }
    if (key === 'net') {
      return h.net;
    }
    return [];
  }

  private fsMetricKeys(s: ServerInfo): string[] {
    const out: string[] = ['cpu', 'mem'];
    const m = this.metricsOf(s.id);
    if (m !== null && m.swapTotalKb > 0) {
      out.push('swap');
    }
    out.push('disk');
    out.push('diskio');
    out.push('net');
    out.push('traffic');
    return out;
  }

  private fsMetricLabelOf(key: string): string {
    if (key === 'cpu') return 'CPU';
    if (key === 'mem') return this.t('memory');
    if (key === 'swap') return 'Swap';
    if (key === 'disk') return this.t('disk');
    if (key === 'diskio') return this.t('diskIo');
    if (key === 'net') return this.t('netSpeed');
    return this.t('traffic');
  }

  private fsMetricIconOf(key: string): string {
    if (key === 'cpu') return 'nav.process';
    if (key === 'mem') return 'nav.folder';
    if (key === 'swap') return 'nav.swap';
    if (key === 'disk') return 'nav.disk';
    if (key === 'diskio') return 'nav.sort';
    if (key === 'net') return 'nav.net';
    return 'nav.traffic';
  }

  private fsMetricPercentOf(s: ServerInfo, key: string): number {
    const m = this.metricsOf(s.id);
    if (m === null || !m.ok) {
      return -1;
    }
    if (key === 'cpu') return m.cpu;
    if (key === 'mem') return m.mem;
    if (key === 'swap') return m.swap;
    if (key === 'disk') return m.disk;
    return -1;
  }

  private fsMetricValueOf(s: ServerInfo): string {
    return this.fsMetricValueOfKey(s, this.pickOf(s.id));
  }

  private fsMetricValueOfKey(s: ServerInfo, key: string): string {
    const m = this.metricsOf(s.id);
    if (m === null || !m.ok) {
      return '--';
    }
    if (key === 'cpu') return m.cpu.toFixed(1) + '%';
    if (key === 'mem') return m.mem.toFixed(1) + '%';
    if (key === 'swap') return m.swap.toFixed(1) + '%';
    if (key === 'disk') return m.disk.toFixed(1) + '%';
    if (key === 'diskio') return ServerStatusService.formatRate(m.diskWrite);
    if (key === 'net') return '↑ ' + ServerStatusService.formatRate(m.netOut);
    return '↑ ' + this.gb(m.netTx / 1024);
  }

  private fsMetricRowNoteOf(s: ServerInfo, key: string): string {
    const m = this.metricsOf(s.id);
    if (m === null || !m.ok) {
      return '';
    }
    if (key === 'diskio') {
      return this.t('read') + ' ' + ServerStatusService.formatRate(m.diskRead) +
        ' · ' + this.t('write') + ' ' + ServerStatusService.formatRate(m.diskWrite);
    }
    if (key === 'net') {
      return '↑ ' + ServerStatusService.formatRate(m.netOut) + ' · ↓ ' + ServerStatusService.formatRate(m.netIn);
    }
    if (key === 'traffic') {
      return '↑ ' + this.gb(m.netTx / 1024) + ' · ↓ ' + this.gb(m.netRx / 1024);
    }
    return '';
  }

  private fsMetricBigNoteOf(s: ServerInfo): string {
    const m = this.metricsOf(s.id);
    if (m === null || !m.ok) {
      return '';
    }
    const key: string = this.pickOf(s.id);
    if (key === 'mem') return this.t('ofFmt').replace('{0}', this.gb(m.memTotalKb));
    if (key === 'swap') return this.t('ofFmt').replace('{0}', this.gb(m.swapTotalKb));
    if (key === 'disk') return this.t('ofFmt').replace('{0}', this.gb(m.diskTotalKb));
    if (key === 'diskio') return this.t('read') + ' ' + ServerStatusService.formatRate(m.diskRead);
    if (key === 'net') return '↓ ' + ServerStatusService.formatRate(m.netIn);
    if (key === 'traffic') return '↓ ' + this.gb(m.netRx / 1024);
    return '';
  }

  private fsDotColor(s: ServerInfo): string {
    const p = this.probeOf(s.id);
    const status: string = p !== null ? p.status : 'unknown';
    if (status === 'online') {
      return ThemeColor.token('tertiary');
    }
    if (status === 'offline') {
      return ThemeColor.token('error');
    }
    return ThemeColor.token('onSurfaceVariant');
  }

  private fsStatusTextOf(s: ServerInfo): string {
    const p = this.probeOf(s.id);
    const status: string = p !== null ? p.status : 'unknown';
    if (status === 'online') {
      return p !== null && p.latencyMs > 0
        ? this.t('connection') + ' · ' + p.latencyMs.toString() + ' ms' : this.t('online');
    }
    if (status === 'offline') {
      return this.t('connFailed');
    }
    return '';
  }

  private filteredServers(): ServerInfo[] {
    const out: ServerInfo[] = [];
    for (const s of this.servers) {
      if (this.selectedTag.length > 0 && s.tags.indexOf(this.selectedTag) < 0) {
        continue;
      }
      if (this.keyword.length > 0) {
        const kw: string = this.keyword.toLowerCase();
        let hit: boolean = s.name.toLowerCase().indexOf(kw) >= 0 || s.ip.toLowerCase().indexOf(kw) >= 0;
        if (!hit) {
          for (const tag of s.tags) {
            if (tag.toLowerCase().indexOf(kw) >= 0) {
              hit = true;
              break;
            }
          }
        }
        if (!hit) {
          continue;
        }
      }
      out.push(s);
    }
    return out;
  }

  private allTags(): string[] {
    const out: string[] = [];
    for (const s of this.servers) {
      for (const tag of s.tags) {
        if (tag.length > 0 && out.indexOf(tag) < 0) {
          out.push(tag);
        }
      }
    }
    return out;
  }

  private statusRankOf(id: number): number {
    const p = this.probeOf(id);
    const status: string = p !== null ? p.status : 'unknown';
    if (status === 'online') {
      return 0;
    }
    if (status === 'checking') {
      return 1;
    }
    if (status === 'offline') {
      return 2;
    }
    return 3;
  }

  private cpuOf(id: number): number {
    const m = this.metricsOf(id);
    return m !== null && m.ok ? m.cpu : -1;
  }

  private sortedFiltered(): ServerInfo[] {
    const list: ServerInfo[] = this.filteredServers();
    const field: string = this.sortKey.indexOf(':') >= 0 ? this.sortKey.substring(0, this.sortKey.indexOf(':')) : this.sortKey;
    const asc: boolean = !this.sortKey.endsWith(':desc');
    if (field === 'manual') {
      return list;
    }
    const rank: Map<number, number> = new Map();
    for (let i = 0; i < list.length; i++) {
      rank.set(list[i].id, i);
    }
    const tie = (a: ServerInfo, b: ServerInfo): number => {
      const ra: number = rank.get(a.id) ?? 0;
      const rb: number = rank.get(b.id) ?? 0;
      return ra - rb;
    };
    if (field === 'name') {
      list.sort((a: ServerInfo, b: ServerInfo): number => {
        const an: string = a.name.toLowerCase();
        const bn: string = b.name.toLowerCase();
        const by: number = an < bn ? -1 : (an > bn ? 1 : 0);
        if (by !== 0) {
          return asc ? by : -by;
        }
        return tie(a, b);
      });
    } else if (field === 'status') {
      list.sort((a: ServerInfo, b: ServerInfo): number => {
        const by: number = this.statusRankOf(a.id) - this.statusRankOf(b.id);
        if (by !== 0) {
          return asc ? by : -by;
        }
        return tie(a, b);
      });
    } else if (field === 'cpu') {
      list.sort((a: ServerInfo, b: ServerInfo): number => {
        const ca: number = this.cpuOf(a.id);
        const cb: number = this.cpuOf(b.id);
        if (ca >= 0 && cb >= 0) {
          const by: number = asc ? cb - ca : ca - cb;
          if (by !== 0) {
            return by;
          }
        } else if (ca >= 0 && cb < 0) {
          return -1;
        } else if (ca < 0 && cb >= 0) {
          return 1;
        }
        return tie(a, b);
      });
    } else if (field === 'alert') {
      list.sort((a: ServerInfo, b: ServerInfo): number => {
        const aa: number = this.serverOver(a.id) ? 0 : 1;
        const bb: number = this.serverOver(b.id) ? 0 : 1;
        if (aa !== bb) {
          return aa - bb;
        }
        return tie(a, b);
      });
    } else if (field === 'uptime') {
      list.sort((a: ServerInfo, b: ServerInfo): number => {
        const ua: number = ServerStatusService.uptimeSecondsOf(a.id);
        const ub: number = ServerStatusService.uptimeSecondsOf(b.id);
        if (ua >= 0 && ub >= 0) {
          const by: number = ua - ub;
          if (by !== 0) {
            return asc ? by : -by;
          }
        } else if (ua >= 0 && ub < 0) {
          return -1;
        } else if (ua < 0 && ub >= 0) {
          return 1;
        }
        return tie(a, b);
      });
    }
    return list;
  }

  private serverOver(id: number): boolean {
    const m = this.metricsOf(id);
    return m !== null && m.ok && (m.cpu >= 85 || m.mem >= 85 || m.disk >= 85 || m.swap >= 85);
  }

  private loadDensity(): void {
    AppStore.getString('serverListDensity', '').then((v: string) => {
      let val: string = 'auto';
      if (v.length > 0) {
        try {
          const map: Record<string, string> = JSON.parse(v) as Record<string, string>;
          const stored: string = map[this.selectedTag] ?? '';
          if (stored === 'auto' || stored === 'cards' || stored === 'rows' || stored === 'grid') {
            val = stored;
          }
        } catch (err) {
        }
      }
      this.density = val;
    });
  }

  private loadSortPrefs(): void {
    AppStore.getString('serverSortKey', 'manual').then((v: string) => {
      this.sortKey = v.length > 0 ? v : 'manual';
    });
    AppStore.getBool('serverGroupByTag', true).then((v: boolean) => {
      this.groupByTag = v;
    });
  }

  private saveDensity(value: string): void {
    this.density = value;
    AppStore.getString('serverListDensity', '').then((v: string) => {
      const map: Record<string, string> = {};
      if (v.length > 0) {
        try {
          const parsed: Record<string, string> = JSON.parse(v) as Record<string, string>;
          const keys: string[] = Object.keys(parsed);
          for (const k of keys) {
            map[k] = parsed[k];
          }
        } catch (err) {
        }
      }
      map[this.selectedTag] = value;
      AppStore.putString('serverListDensity', JSON.stringify(map));
    });
  }

  private resolvedDensity(): string {
    if (this.density !== 'auto') {
      return this.density;
    }
    const count: number = this.filteredServers().length;
    const h: number = this.listH > 0 ? this.listH : 600;
    if (count <= Math.max(1, Math.floor(h * 2 / 168))) {
      return 'cards';
    }
    if (count <= Math.floor(h / 42)) {
      return 'rows';
    }
    return 'grid';
  }

  private densityIconOf(d: string): string {
    if (d === 'cards') {
      return 'nav.viewAgenda';
    }
    if (d === 'rows') {
      return 'nav.viewList';
    }
    if (d === 'grid') {
      return 'nav.gridView';
    }
    return 'nav.autoMode';
  }

  private densityLabelOf(d: string): string {
    if (d === 'cards') {
      return this.t('densityCards');
    }
    if (d === 'rows') {
      return this.t('densityRows');
    }
    if (d === 'grid') {
      return this.t('densityGrid');
    }
    return this.t('auto');
  }

  private densityFooter(): string {
    if (this.density === 'auto') {
      return this.t('auto') + ' · ' + this.filteredServers().length.toString() +
        ' → ' + this.densityLabelOf(this.resolvedDensity());
    }
    return this.densityLabelOf(this.density);
  }

  private gridRowPairs(): ServerInfo[][] {
    const list: ServerInfo[] = this.sortedFiltered();
    const out: ServerInfo[][] = [];
    for (let i = 0; i < list.length; i += 2) {
      const row: ServerInfo[] = [list[i]];
      if (i + 1 < list.length) {
        row.push(list[i + 1]);
      }
      out.push(row);
    }
    return out;
  }

  private groupedServers(): ServerGroup[] {
    const list: ServerInfo[] = this.sortedFiltered();
    const tags: string[] = this.allTags();
    if (!this.groupByTag || this.selectedTag.length > 0 || tags.length === 0) {
      return [{ label: '', servers: list } as ServerGroup];
    }
    const groups: ServerGroup[] = [];
    for (const tag of tags) {
      const inTag: ServerInfo[] = [];
      for (const s of list) {
        if (s.tags.indexOf(tag) >= 0) {
          inTag.push(s);
        }
      }
      if (inTag.length > 0) {
        groups.push({ label: tag, servers: inTag } as ServerGroup);
      }
    }
    const none: ServerInfo[] = [];
    for (const s of list) {
      if (s.tags.length === 0) {
        none.push(s);
      }
    }
    if (none.length > 0) {
      groups.push({ label: this.t('ungrouped'), servers: none } as ServerGroup);
    }
    if (groups.length === 1 && groups[0].label === this.t('ungrouped')) {
      return [{ label: '', servers: list } as ServerGroup];
    }
    return groups;
  }

  private overCount(servers: ServerInfo[]): number {
    let n = 0;
    for (const s of servers) {
      const m = this.metricsOf(s.id);
      if (m !== null && m.ok && (m.cpu >= 85 || m.mem >= 85)) {
        n++;
      }
    }
    return n;
  }

  @Builder
  overviewStrip() {
    Row() {
    Column() {
      Row() {
        Row() {
          Column().width(7).height(7).borderRadius(3.5)
            .backgroundColor(this.onlineCount() === this.servers.length ? '#22C55E' : '#F59E0B')
          Text(this.onlineCount().toString() + '/' + this.servers.length.toString())
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .margin({ left: 7 })
        }
        .padding({ left: 9, right: 9 })

        Column().width(1).height(24).backgroundColor(ThemeColor.token('outlineVariant'))

        Row() {
          Row() {
            if (this.avgCpu() > 0) {
              Column().layoutWeight(Math.min(100, Math.max(0, this.avgCpu())) / 100)
                .height('100%')
                .backgroundColor(this.seriesReadingColor('cpu', this.avgCpu() >= 85))
            }
            if (this.avgMem() > 0) {
              Column().layoutWeight(Math.min(100, Math.max(0, this.avgMem())) / 100 * 0.5)
                .height('100%')
                .backgroundColor(this.seriesReadingColor('mem', this.avgMem() >= 85))
            }
            if (this.avgDisk() > 0) {
              Column().layoutWeight(Math.min(100, Math.max(0, this.avgDisk())) / 100 * 0.5)
                .height('100%')
                .backgroundColor(this.seriesReadingColor('disk', this.avgDisk() >= 85))
            }
            Blank().layoutWeight(this.stripTrackWeight())
          }
          .height(6)
          .layoutWeight(1)
          .borderRadius(3)
          .backgroundColor(this.stripTrackColor())
          .clip(true)

          Row() {
            Text('CPU')
              .fontSize(10)
              .fontColor(this.seriesReadingColor('cpu', this.avgCpu() >= 85))
            Text(this.avgCpu().toFixed(1) + '%')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColor.token('onSurface'))
              .margin({ left: 5 })
          }
          .margin({ left: 11 })
        }
        .layoutWeight(1)
        .margin({ left: 11, right: 11 })
        .alignItems(VerticalAlign.Center)

        Column().width(1).height(24).backgroundColor(ThemeColor.token('outlineVariant'))

        if (this.stripSaidColor().length > 0) {
          Row() {
            Column().width(7).height(7).borderRadius(3.5)
              .backgroundColor(this.stripSaidColor())
            ThemeIcon({ iconKey: 'nav.expand', iconSize: 15, iconColor: ThemeColor.token('onSurfaceVariant') })
              .rotate({ angle: this.stripExpanded ? 180 : 0 })
              .margin({ left: 3 })
          }
          .height(26)
          .padding({ left: 9, right: 7 })
          .justifyContent(FlexAlign.Center)
          .borderRadius(13)
          .backgroundColor(ThemeColor.token('surfaceContainerHighest'))
          .margin({ left: 11 })
          .onClick(() => { this.stripExpanded = !this.stripExpanded; })
        }
      }
      .width('100%')
      .height(50)
      .alignItems(VerticalAlign.Center)

      if (this.stripExpanded) {
        ForEach(this.recentEvents.slice(0, 3), (ev: RecentEvent) => {
          Row() {
            Column().width(7).height(7).borderRadius(3.5)
              .backgroundColor(ev.ok ? '#22C55E' : '#EF4444')
            Text(ev.name)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .maxLines(1)
              .width(96)
              .margin({ left: 11 })
            Text(ev.ok ? this.t('connection') + ' · ' + ev.latencyMs.toString() + ' ms' : this.t('connFailed'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ev.ok ? ThemeColor.token('onSurface') : ThemeColor.token('error'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(ev.at)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ left: 11 })
          }
          .width('100%')
          .height(36)
          .alignItems(VerticalAlign.Center)
          .border({ width: { top: 1 }, color: ThemeColor.token('outlineVariant') })
        }, (ev: RecentEvent) => ev.name + '_' + ev.ok.toString() + '_' + ev.at + '_' + ev.latencyMs.toString())

        ForEach(this.servers, (s: ServerInfo) => {
          if (this.samplesOf(s.id).length >= 2) {
            Row() {
              Text(s.name)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .maxLines(1)
                .width(96)
                .margin({ left: 11 })
              Row({ space: 2 }) {
                ForEach(this.samplesOf(s.id).slice(-24), (ms: number, idx: number) => {
                  Column().width(3)
                    .height(this.latBarH(ms, s.id))
                    .borderRadius(1.5)
                    .backgroundColor(this.latColorOf(ms))
                }, (ms: number, idx: number) => s.id.toString() + '_' + idx.toString() + '_' + ms.toString())
              }
              .layoutWeight(1)
              .height(22)
              .alignItems(VerticalAlign.Bottom)
              Text(this.latStatsOf(s.id))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ left: 11 })
            }
            .width('100%')
            .height(34)
            .alignItems(VerticalAlign.Center)
            .border({ width: { top: 1 }, color: ThemeColor.token('outlineVariant') })
          }
        }, (s: ServerInfo) => s.id.toString() + '_' + this.samplesOf(s.id).length.toString())

        Row() {
          Text(this.t('speedTest'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
          Text(this.t('speedTestHint'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .margin({ left: 12 })
          if (this.speedTesting) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(ThemeColor.token('primary'))
          } else {
            ThemeIcon({ iconKey: 'nav.expand', iconSize: 15, iconColor: ThemeColor.token('onSurfaceVariant') })
              .rotate({ angle: -90 })
          }
        }
        .width('100%')
        .height(38)
        .alignItems(VerticalAlign.Center)
        .border({ width: { top: 1 }, color: ThemeColor.token('outlineVariant') })
        .onClick(() => {
          this.speedSheetOpen = true;
        })
        .bindSheet($$this.speedSheetOpen, this.speedSheetContent(), {
          detents: [SheetSize.FIT_CONTENT],
          dragBar: true
        })
      }
    }
    .padding({ left: 13, right: 13 })
    .layoutWeight(1)
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .clip(true)
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .margin({ top: 6, bottom: 12 })
  }

  private stripTrackWeight(): number {
    const cpu: number = Math.min(100, Math.max(0, this.avgCpu())) / 100;
    const mem: number = Math.min(100, Math.max(0, this.avgMem())) / 100 * 0.5;
    const disk: number = Math.min(100, Math.max(0, this.avgDisk())) / 100 * 0.5;
    const track: number = 1 - (cpu + mem + disk);
    return track > 0.01 ? track : 0.01;
  }

  private themeDark(): boolean {
    let mode: string = AppStorage.get<string>('themeMode') ?? 'auto';
    if (mode === 'auto') {
      mode = AppStorage.get<string>('systemColorMode') ?? 'light';
    }
    return mode === 'dark';
  }

  private seriesReadingColor(kind: string, over: boolean): string {
    return SeriesPalette.readingColor(kind, over, false,
      AppStorage.get<string>('themeSeed') ?? '#C2185B', this.themeDark());
  }

  private firstOverReading(): OverReading | null {
    for (const s of this.filteredServers()) {
      const m = this.metricsOf(s.id);
      if (m === null || !m.ok) {
        continue;
      }
      if (m.cpu >= 85) {
        return { name: s.name, label: 'CPU', pct: m.cpu } as OverReading;
      }
      if (m.mem >= 85) {
        return { name: s.name, label: this.t('memory'), pct: m.mem } as OverReading;
      }
      if (m.disk >= 85) {
        return { name: s.name, label: this.t('disk'), pct: m.disk } as OverReading;
      }
      if (m.swap >= 85) {
        return { name: s.name, label: 'Swap', pct: m.swap } as OverReading;
      }
    }
    return null;
  }

  private stripTrackColor(): string {
    return ThemeColor.mix(ThemeColor.token('surfaceContainerHighest'), ThemeColor.token('outlineVariant'), 0.3);
  }

  private stripSaidColor(): string {
    let sum = 0;
    let n = 0;
    for (const s of this.servers) {
      const p: ProbeEntry | null = this.probeOf(s.id);
      if (p === null) {
        continue;
      }
      if (p.status === 'offline') {
        return '#EF4444';
      }
      if (p.status === 'online' && p.latencyMs > 0) {
        sum += p.latencyMs;
        n++;
      }
    }
    if (n === 0) {
      return '';
    }
    const avg: number = sum / n;
    if (avg >= LAT_BAD_MS) {
      return '#EF4444';
    }
    if (avg >= LAT_WARN_MS) {
      return '#F59E0B';
    }
    return '#22C55E';
  }

  private pushLatency(id: number, ms: number): void {
    const next: LatencyHistEntry[] = [];
    let found = false;
    for (const h of this.latencyHist) {
      if (h.id === id) {
        const samples: number[] = h.samples.slice();
        samples.push(ms);
        while (samples.length > LAT_HIST_MAX) {
          samples.shift();
        }
        next.push({ id: h.id, samples: samples } as LatencyHistEntry);
        found = true;
      } else {
        next.push(h);
      }
    }
    if (!found) {
      next.push({ id: id, samples: [ms] } as LatencyHistEntry);
    }
    this.latencyHist = next;
  }

  private samplesOf(id: number): number[] {
    for (const h of this.latencyHist) {
      if (h.id === id) {
        return h.samples;
      }
    }
    return [];
  }

  private latColorOf(ms: number): string {
    if (ms >= LAT_BAD_MS) {
      return '#EF4444';
    }
    if (ms >= LAT_WARN_MS) {
      return '#F59E0B';
    }
    return '#22C55E';
  }

  private latBarH(ms: number, id: number): number {
    const samples: number[] = this.samplesOf(id);
    let max = 0;
    for (const v of samples) {
      if (v > max) {
        max = v;
      }
    }
    if (max <= 0) {
      return 3;
    }
    const h: number = Math.round(3 + 19 * Math.min(1, ms / max));
    return h;
  }

  private latStatsOf(id: number): string {
    const samples: number[] = this.samplesOf(id);
    if (samples.length === 0) {
      return '—';
    }
    let min = samples[0];
    let max = samples[0];
    let sum = 0;
    for (const v of samples) {
      if (v < min) {
        min = v;
      }
      if (v > max) {
        max = v;
      }
      sum += v;
    }
    const avg: number = Math.round(sum / samples.length);
    return min.toString() + ' ~ ' + max.toString() + ' ms · ' + this.t('avg') + ' ' + avg.toString();
  }

  private speedResultOf(id: number): SpeedResult | null {
    for (const r of this.speedResults) {
      if (r.id === id) {
        return r;
      }
    }
    return null;
  }

  private upsertSpeedResult(r: SpeedResult): void {
    const next: SpeedResult[] = [];
    let found = false;
    for (const x of this.speedResults) {
      if (x.id === r.id) {
        next.push(r);
        found = true;
      } else {
        next.push(x);
      }
    }
    if (!found) {
      next.push(r);
    }
    this.speedResults = next;
  }

  private speedRows(): SpeedRow[] {
    const rows: SpeedRow[] = [];
    for (const s of this.servers) {
      const r: SpeedResult | null = this.speedResultOf(s.id);
      if (r === null) {
        rows.push({ id: s.id, name: s.name, state: 'idle', samples: [], avgMs: 0, minMs: 0, maxMs: 0 } as SpeedRow);
        continue;
      }
      if (!r.ok || r.samples.length === 0) {
        rows.push({ id: s.id, name: s.name, state: r.ok ? 'idle' : 'fail', samples: [], avgMs: 0, minMs: 0, maxMs: 0 } as SpeedRow);
        continue;
      }
      let min = r.samples[0];
      let max = r.samples[0];
      let sum = 0;
      for (const v of r.samples) {
        if (v < min) {
          min = v;
        }
        if (v > max) {
          max = v;
        }
        sum += v;
      }
      const done: boolean = r.samples.length >= SPEED_BURST;
      rows.push({
        id: s.id,
        name: s.name,
        state: done ? 'done' : 'run',
        samples: r.samples,
        avgMs: Math.round(sum / r.samples.length),
        minMs: min,
        maxMs: max
      } as SpeedRow);
    }
    return rows;
  }

  private async runSpeedTest(): Promise<void> {
    if (this.speedTesting) {
      return;
    }
    this.speedTesting = true;
    this.speedResults = [];
    try {
      for (const s of this.servers) {
        const samples: number[] = [];
        let failed = false;
        for (let i = 0; i < SPEED_BURST; i++) {
          const ms: number = await ServerStatusService.ping(s);
          if (ms < 0) {
            failed = true;
            break;
          }
          samples.push(ms);
          this.pushLatency(s.id, ms);
          this.upsertSpeedResult({ id: s.id, name: s.name, ok: true, samples: samples.slice() } as SpeedResult);
        }
        if (failed) {
          this.upsertSpeedResult({ id: s.id, name: s.name, ok: false, samples: [] } as SpeedResult);
        }
      }
    } finally {
      this.speedTesting = false;
    }
  }

  private parseGeo(geo: string): number[] | null {
    const parts: string[] = geo.split(',');
    if (parts.length !== 2) {
      return null;
    }
    const lat: number = Number(parts[0].trim());
    const lon: number = Number(parts[1].trim());
    if (!Number.isFinite(lat) || !Number.isFinite(lon)) {
      return null;
    }
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
      return null;
    }
    return [lat, lon];
  }

  private globeItems(): GlobeItemData[] {
    const out: GlobeItemData[] = [];
    for (const s of this.servers) {
      const geoStr: string = s.geo ?? '';
      if (geoStr.length === 0) {
        continue;
      }
      const parsed: number[] | null = this.parseGeo(geoStr);
      if (parsed === null) {
        continue;
      }
      out.push({
        id: s.id,
        name: s.name,
        lat: parsed[0],
        lon: parsed[1],
        dotColor: this.globeDotColorOf(s.id),
        statusText: this.globeStatusText(s.id)
      });
    }
    return out;
  }

  private globeUnplaced(): GlobeUnplacedData[] {
    const out: GlobeUnplacedData[] = [];
    for (const s of this.servers) {
      const geoStr: string = s.geo ?? '';
      if (geoStr.length === 0 || this.parseGeo(geoStr) === null) {
        out.push({ id: s.id, name: s.name });
      }
    }
    return out;
  }

  private globeDotColorOf(id: number): string {
    const p: ProbeEntry | null = this.probeOf(id);
    if (p === null || p.status === 'checking') {
      return '#F59E0B';
    }
    return p.status === 'online' ? '#22C55E' : '#EF4444';
  }

  private globeStatusText(id: number): string {
    const p: ProbeEntry | null = this.probeOf(id);
    const m: MetricsEntry | null = this.metricsOf(id);
    if (m !== null && m.ok) {
      return 'CPU ' + Math.round(m.cpu).toString() + '% · MEM ' + Math.round(m.mem).toString() + '%';
    }
    if (p !== null && p.status === 'online') {
      return p.latencyMs > 0 ? p.latencyMs.toString() + ' ms' : this.t('connection');
    }
    if (p !== null && p.status === 'offline') {
      return this.t('connFailed');
    }
    return '—';
  }

  private sortOptions(): SortOption[] {
    const asc: string = ' (' + this.t('ascending') + ')';
    const desc: string = ' (' + this.t('descending') + ')';
    return [
      { key: 'manual', icon: 'nav.drag', label: this.t('sequence') } as SortOption,
      { key: 'name:asc', icon: 'nav.sort', label: this.t('sortByName') + ' (A-Z)' } as SortOption,
      { key: 'name:desc', icon: 'nav.sort', label: this.t('sortByName') + ' (Z-A)' } as SortOption,
      { key: 'status:asc', icon: 'nav.up', label: this.t('status') + asc } as SortOption,
      { key: 'status:desc', icon: 'nav.down', label: this.t('status') + desc } as SortOption,
      { key: 'cpu:asc', icon: 'nav.traffic', label: 'CPU' + asc } as SortOption,
      { key: 'cpu:desc', icon: 'nav.traffic', label: 'CPU' + desc } as SortOption,
      { key: 'alert', icon: 'nav.info', label: this.t('alerts') } as SortOption,
      { key: 'uptime:asc', icon: 'nav.schedule', label: this.t('uptime') + asc } as SortOption,
      { key: 'uptime:desc', icon: 'nav.schedule', label: this.t('uptime') + desc } as SortOption
    ];
  }

  private onlineCount(): number {
    let n = 0;
    for (const p of this.probes) {
      if (p.status === 'online') {
        n++;
      }
    }
    return n;
  }

  private avgCpu(): number {
    let sum = 0;
    let n = 0;
    for (const m of this.metricsList) {
      if (m.ok) {
        sum += m.cpu;
        n++;
      }
    }
    return n > 0 ? sum / n : 0;
  }

  private avgMem(): number {
    let sum = 0;
    let n = 0;
    for (const m of this.metricsList) {
      if (m.ok) {
        sum += m.mem;
        n++;
      }
    }
    return n > 0 ? sum / n : 0;
  }

  private avgDisk(): number {
    let sum = 0;
    let n = 0;
    for (const m of this.metricsList) {
      if (m.ok) {
        sum += m.disk;
        n++;
      }
    }
    return n > 0 ? sum / n : 0;
  }

  private tagMenu(): MenuElement[] {
    const items: MenuElement[] = [
      {
        value: (this.selectedTag.length === 0 ? '✓ ' : '') + this.t('tagAll'),
        action: (): void => { this.selectedTag = ''; this.loadDensity(); }
      } as MenuElement
    ];
    for (const tag of this.allTags()) {
      items.push({
        value: (this.selectedTag === tag ? '✓ ' : '') + tag,
        action: (): void => { this.selectedTag = tag; this.loadDensity(); }
      } as MenuElement);
    }
    return items;
  }

  private copyText(text: string, tip: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.getUIContext().getPromptAction().showToast({ message: tip });
      }).catch(() => {
        this.getUIContext().getPromptAction().showToast({ message: this.t('copyFailed') });
      });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('copyFailed') });
    }
  }

  private sshLink(s: ServerInfo): string {
    return 'ssh://' + s.user + '@' + s.ip + ':' + s.port.toString();
  }

  private goTerminal(): void {
    AppStorage.setOrCreate('switchTabRequest', 1);
    this.showActions = false;
    this.getUIContext().getPromptAction().showToast({ message: this.t('connectTerminalFirst') });
  }

  private powerAction(s: ServerInfo, cmd: string, label: string): void {
    this.getUIContext().showAlertDialog({
      title: label,
      message: this.t('sshExecFmt').replace('{0}', s.name).replace('{1}', cmd),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('goTerminal'),
        fontColor: ThemeColor.token('primary'),
        action: () => { this.goTerminal(); }
      }
    });
  }

  private removeServer(s: ServerInfo): void {
    this.getUIContext().showAlertDialog({
      message: this.t('deleteServerFmt').replace('{0}', s.name),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('delete'),
        fontColor: ThemeColor.token('error'),
        action: () => {
          AppStore.deleteServer(s.id).then(() => {
            this.showActions = false;
            this.refreshAll();
          });
        }
      }
    });
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (this.fullscreenActive()) {
        this.fullscreenView()
      } else if (this.globeView && this.servers.length > 0) {
        this.globeScreen()
      } else {
      Column() {
        Row() {
          Row() {
            Text('# ' + (this.selectedTag.length > 0 ? this.selectedTag : this.t('tagAll')))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColor.token('onSurface'))
              .maxLines(1)
              .constraintSize({ maxWidth: 150 })
            ThemeIcon({ iconKey: 'nav.expand', iconSize: 14, iconColor: ThemeColor.token('onSurfaceVariant') })
              .margin({ left: 5 })
          }
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(16)
          .bindMenu(this.tagMenu())
          Blank()
          ThemeIcon({ iconKey: this.densityIconOf(this.resolvedDensity()), iconSize: 18, iconColor: ThemeColor.token('onSurface') })
            .margin({ right: 16 })
            .onClick(() => { this.densitySheetOpen = true; })
            .bindSheet($$this.densitySheetOpen, this.densitySheetContent(), {
              detents: [SheetSize.FIT_CONTENT],
              dragBar: true
            })
          ThemeIcon({ iconKey: 'nav.search', iconSize: 18, iconColor: ThemeColor.token('onSurface') })
            .margin({ right: 16 })
            .onClick(() => { this.searchVisible = !this.searchVisible; })
          ThemeIcon({ iconKey: 'nav.sort', iconSize: 18, iconColor: ThemeColor.token('onSurface') })
            .margin({ right: 16 })
            .onClick(() => { this.sortSheetOpen = true; })
            .bindSheet($$this.sortSheetOpen, this.sortSheetContent(), {
              detents: [SheetSize.FIT_CONTENT],
              dragBar: true
            })
          ThemeIcon({ iconKey: 'nav.globe', iconSize: 18,
            iconColor: this.globeView ? ThemeColor.token('primary') : ThemeColor.token('onSurface') })
            .margin({ right: 16 })
            .onClick(() => {
              this.globeView = !this.globeView;
              AppStore.putBool('serverPageGlobe', this.globeView);
            })
          ThemeIcon({ iconKey: 'nav.fullscreen', iconSize: 18, iconColor: ThemeColor.token('onSurface') })
            .margin({ right: 16 })
            .onClick(() => {
              this.fsManual = true;
              this.fsBarVisible = false;
              this.syncJitter();
            })
          ThemeIcon({ iconKey: 'nav.add', iconSize: 20, iconColor: ThemeColor.token('primary') })
            .onClick(() => { this.addMenu(); })
        }
        .width('100%')
        .padding({ left: 13, right: 13, top: 8, bottom: 4 })

        if (this.searchVisible) {
          TextInput({ text: this.keyword, placeholder: this.t('searchServerHint') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(34)
            .margin({ left: 16, right: 16, bottom: 6 })
            .onChange((v: string) => { this.keyword = v; })
        }

        if (this.servers.length > 0) {
          this.overviewStrip()
        }

        if (this.servers.length === 0) {
          Column() {
            Text(this.t('noServers')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(16)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
            Text(this.t('noServersHint')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 6 })
            Text(this.t('addServer')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontColor(ThemeColor.token('onPrimary'))
              .padding({ left: 18, right: 18, top: 9, bottom: 9 })
              .borderRadius(20)
              .backgroundColor(ThemeColor.token('primary'))
              .margin({ top: 14 })
              .onClick(() => { this.addMenu(); })
          }
          .justifyContent(FlexAlign.Center)
          .layoutWeight(1)
          .width('100%')
        } else if (this.sortedFiltered().length === 0) {
          Column() {
            Text(this.t('noMatchServer')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(15)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
            if (this.keyword.length > 0) {
              Text(this.t('clearSearch')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontColor(ThemeColor.token('primary'))
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .borderRadius(16)
                .backgroundColor(ThemeColor.token('surfaceContainer'))
                .margin({ top: 12 })
                .onClick(() => {
                  this.keyword = '';
                  this.searchVisible = false;
                })
            } else {
              Text(this.t('clearTag')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontColor(ThemeColor.token('primary'))
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .borderRadius(16)
                .backgroundColor(ThemeColor.token('surfaceContainer'))
                .margin({ top: 12 })
                .onClick(() => {
                  this.selectedTag = '';
                })
            }
          }
          .justifyContent(FlexAlign.Center)
          .layoutWeight(1)
          .width('100%')
        } else {
          Refresh({ refreshing: $$this.pullRefreshing }) {
            List({ space: this.resolvedDensity() === 'cards' ? 12 : 8 }) {
              if (this.resolvedDensity() === 'cards') {
              ForEach(this.groupedServers(), (g: ServerGroup) => {
                if (g.label.length > 0) {
                  ListItem() {
                    this.groupHeading(g)
                  }
                }
                ForEach(g.servers, (s: ServerInfo) => {
                  ListItem() {
                    Column() {
                      ServerCard({
                        server: s,
                        status: this.probeOf(s.id) !== null ? (this.probeOf(s.id) as ProbeEntry).status : 'unknown',
                        latencyMs: this.probeOf(s.id) !== null ? (this.probeOf(s.id) as ProbeEntry).latencyMs : 0,
                        uptime: this.uptimeOf(s.id),
                        monitoring: this.monitoring && !this.isMuted(s.id),
                        expanded: this.isExpanded(s.id),
                        metricKey: this.pickOf(s.id),
                        metricText: this.metricText(this.pickOf(s.id), this.metricsOf(s.id)),
                        values: this.chartValues(s.id),
                        cpu: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).cpu : 0,
                        mem: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).mem : 0,
                        disk: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).disk : 0,
                        netIn: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netIn : 0,
                        netOut: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netOut : 0,
                        swap: this.swapOf(s.id),
                        traffic: this.trafficOf(s.id),
                        diskRead: this.diskReadOf(s.id),
                        diskWrite: this.diskWriteOf(s.id),
                        detailText: this.detailOf(s.id),
                        netRx: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netRx : 0,
                        netTx: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netTx : 0,
                        hasMetrics: this.metricsOf(s.id) !== null,
                        onSelectMetric: (key: string) => {
                          this.selectMetric(s.id, key);
                        },
                        onToggleMonitoring: () => {
                          this.toggleMuted(s.id);
                        },
                        onRetry: () => {
                          this.refreshAll();
                        },
                        onToggleMore: () => {
                          this.toggleExpanded(s.id);
                        },
                        onOpenActions: () => {
                          this.actionServer = s;
                          this.showActions = true;
                        },
                        onOpenEdit: () => {
                          this.openEdit(s.id);
                        }
                      })
                    }
                    .onClick(() => { this.openDetail(s.id); })
                  }
                }, (s: ServerInfo) => s.id.toString() + '_' + s.name + '_' + s.ip + '_' + s.port.toString())
              }, (g: ServerGroup) => g.label + '_' + g.servers.length.toString() + '_' + this.sortKey + '_' + this.selectedTag + '_' + this.groupByTag.toString())
              } else if (this.resolvedDensity() === 'rows') {
                ForEach(this.sortedFiltered(), (s: ServerInfo) => {
                  ListItem() {
                    this.rowItem(s)
                  }
                }, (s: ServerInfo) => s.id.toString() + '_' + s.name + '_' + this.probeKeyOf(s.id))
              } else {
                ForEach(this.gridRowPairs(), (pair: ServerInfo[]) => {
                  ListItem() {
                     Row({ space: 8 }) {
                       ForEach(pair, (s: ServerInfo) => {
                         Column() {
                           this.tileItem(s)
                         }
                         .layoutWeight(1)
                       }, (s: ServerInfo) => s.id.toString() + '_' + s.name)
                       if (pair.length === 1) {
                         Column().layoutWeight(1)
                       }
                     }
                    .width('100%')
                    .alignItems(VerticalAlign.Top)
                  }
                }, (pair: ServerInfo[]) => this.pairKey(pair))
              }
            }
            .layoutWeight(1)
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 20 })
            .scrollBar(BarState.Off)
            .onAreaChange((o: Area, n: Area) => {
              const h: number = typeof n.height === 'number' ? n.height : 0;
              if (h > 100 && Math.abs(h - this.listH) > 2) {
                this.listH = h;
              }
            })
          }
          .onRefreshing(() => {
            this.refreshAll().then(() => {
              this.pullRefreshing = false;
            });
          })
          .layoutWeight(1)
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')
      }

      if (this.showActions && this.actionServer !== null) {
        this.actionSheet()
      }

      if (this.showDetail) {
        Column() {
          ServerDetailSheet({
            serverId: this.detailId,
            onClose: () => {
              this.showDetail = false;
            },
            onEdit: (id: number) => {
              this.showDetail = false;
              this.openEdit(id);
            },
            onOpenDocker: (id: number) => {
              this.showDetail = false;
              this.dockerId = id;
              this.showDocker = true;
            }
          })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
      }

      if (this.showDocker) {
        Column() {
          DockerPage({
            serverId: this.dockerId,
            onClose: () => {
              this.showDocker = false;
            }
          })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
      }

    if (this.showImportPwd) {
      Column() {
        this.importDialog()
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
  globeScreen() {
    Stack({ alignContent: Alignment.TopEnd }) {
      GlobeView({
        items: this.globeItems(),
        unplaced: this.globeUnplaced(),
        onTapItem: (id: number) => {
          this.openDetail(id);
        },
        onEditUnplaced: (id: number) => {
          EditWindowService.open(id);
        }
      })
      Row() {
        ThemeIcon({ iconKey: 'nav.globe', iconSize: 20, iconColor: ThemeColor.token('primary') })
      }
      .width(42)
      .height(42)
      .justifyContent(FlexAlign.Center)
      .borderRadius(21)
      .backgroundColor(ThemeColor.token('surfaceContainer'))
      .margin(16)
      .onClick(() => {
        this.globeView = false;
        AppStore.putBool('serverPageGlobe', false);
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  fullscreenView() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.servers.length === 0) {
        Column() {
          Text(this.t('noServers')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(16)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .onClick(() => { this.fsBarVisible = !this.fsBarVisible; })
      } else if (this.fsMode === 'one') {
        this.fsOneView()
      } else {
        this.fsAllView()
      }

      if (this.fsBarVisible) {
        this.fsBar()
      }
    }
    .width('100%')
    .height('100%')
    .translate({ x: this.jitterX, y: this.jitterY })
    .onAreaChange((o: Area, n: Area) => { this.onFsAreaChange(n.width, n.height); })
  }

  private onFsAreaChange(w: Length, h: Length): void {
    const wv: number = typeof w === 'number' ? w : (typeof w === 'string' ? Number.parseFloat(w) : 0);
    const hv: number = typeof h === 'number' ? h : (typeof h === 'string' ? Number.parseFloat(h) : 0);
    if (wv !== this.fsRootW || hv !== this.fsRootH) {
      this.fsRootW = wv;
      this.fsRootH = hv;
      if (!this.fsModeInited && Math.min(wv, hv) > 0) {
        this.fsModeInited = true;
        this.fsMode = Math.min(wv, hv) >= 600 ? 'all' : 'one';
      }
    }
  }

  private fsColumns(): number {
    const w: number = this.fsRootW > 0 ? this.fsRootW : 360;
    const n: number = Math.min(6, Math.max(1, Math.floor((w - 34) / 330)));
    if (w >= 340 && n < 2) {
      return 2;
    }
    return n;
  }

  private fsIndexOf(id: number): number {
    for (let i = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === id) {
        return i;
      }
    }
    return 0;
  }

  private fsNameOf(id: number): string {
    for (let i = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === id) {
        return this.servers[i].name;
      }
    }
    return '';
  }

  private fsColumnIndexes(): number[] {
    const out: number[] = [];
    const n: number = this.fsColumns();
    for (let c = 0; c < n; c++) {
      out.push(c);
    }
    return out;
  }

  private fsColumnServers(c: number): ServerInfo[] {
    const out: ServerInfo[] = [];
    const n: number = this.fsColumns();
    for (let i = c; i < this.servers.length; i += n) {
      out.push(this.servers[i]);
    }
    return out;
  }

  @Builder
  fsAllView() {
    Scroll() {
      Row({ space: 12 }) {
        ForEach(this.fsColumnIndexes(), (c: number) => {
          Column({ space: 12 }) {
            ForEach(this.fsColumnServers(c), (s: ServerInfo) => {
              Column() {
                this.fsOneCard(s)
              }
              .width('100%')
              .onClick(() => {
                this.fsSeenId = s.id;
                this.fsMode = 'one';
              })
            }, (s: ServerInfo) => s.id.toString() + '_' + s.name)
          }
          .layoutWeight(1)
        }, (c: number) => c.toString())
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ left: 13, right: 13, bottom: 13 })
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .padding({ top: this.fsBarVisible ? 56 : 0 })
    .onClick(() => { this.fsBarVisible = !this.fsBarVisible; })
  }

  @Builder
  fsOneView() {
    Swiper() {
      ForEach(this.servers, (s: ServerInfo) => {
        if (this.fsOneHasBody(s)) {
          this.fsOneDetail(s)
        } else {
          Scroll() {
            Column() {
              this.fsOneCard(s)
            }
            .constraintSize({ maxWidth: 520 })
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 24 })
          }
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .width('100%')
          .height('100%')
          .padding({ top: this.fsBarVisible ? 56 : 0 })
          .onClick(() => { this.fsBarVisible = !this.fsBarVisible; })
        }
      }, (s: ServerInfo) => s.id.toString() + '_' + s.name)
    }
    .loop(false)
    .index(this.fsSeenId >= 0 ? this.fsIndexOf(this.fsSeenId) : 0)
    .indicator(this.servers.length > 1)
    .onChange((i: number) => {
      if (i >= 0 && i < this.servers.length) {
        this.fsSeenId = this.servers[i].id;
      }
    })
    .width('100%')
    .height('100%')
  }

  @Builder
  fsOneDetail(s: ServerInfo) {
    if (this.fsRootW > this.fsRootH) {
      Row({ space: 11 }) {
        Column() {
          this.fsOneFocusBody(s)
        }
        .layoutWeight(135)
        .height('100%')
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(13)
        .clip(true)
        Column() {
          this.fsOneRowsBody(s)
        }
        .layoutWeight(100)
        .height('100%')
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(13)
        .clip(true)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 11, right: 11, top: this.fsBarVisible ? 56 : 11, bottom: 11 })
      .onClick(() => { this.fsBarVisible = !this.fsBarVisible; })
    } else {
      Column({ space: 11 }) {
        Column() {
          this.fsOneFocusBody(s)
        }
        .layoutWeight(3)
        .width('100%')
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(13)
        .clip(true)
        Column() {
          this.fsOneRowsBody(s)
        }
        .layoutWeight(2)
        .width('100%')
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(13)
        .clip(true)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 11, right: 11, top: this.fsBarVisible ? 56 : 11, bottom: 11 })
      .onClick(() => { this.fsBarVisible = !this.fsBarVisible; })
    }
  }

  @Builder
  fsOneFocusBody(s: ServerInfo) {
    Column() {
      Row() {
        Column().width(9).height(9).borderRadius(4.5).backgroundColor(this.fsDotColor(s))
        Text(s.name).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 8 })
          .layoutWeight(1)
        Text(this.fsStatusTextOf(s)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
      }
      .width('100%')
      .onClick(() => { this.openDetail(s.id); })

      Row() {
        ThemeIcon({ iconKey: this.fsMetricIconOf(this.pickOf(s.id)), iconSize: 18, iconColor: ThemeColor.token('primary') })
        Text(this.fsMetricLabelOf(this.pickOf(s.id))).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .margin({ left: 7 })
      }
      .width('100%')
      .margin({ top: 13 })

      Row() {
        Text(this.fsMetricValueOf(s)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(27)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
        Text(this.fsMetricBigNoteOf(s)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ left: 9 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
      .margin({ top: 7 })

      Column() {
        SparkLine({
          values: this.fsChartValues(s.id),
          color: ThemeColor.token('primary'),
          fillColor: ThemeColor.token('primaryContainer'),
          chartHeight: this.fsChartH,
          showGrid: true
        })
      }
      .layoutWeight(1)
      .width('100%')
      .margin({ top: 13 })
      .onAreaChange((o: Area, n: Area) => {
        const h: number = typeof n.height === 'number' ? n.height : 0;
        if (h > 20 && Math.abs(h - this.fsChartH) > 1) {
          this.fsChartH = h;
        }
      })

      Text(this.detailOf(s.id)).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 7 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 17, right: 17, top: 13, bottom: 13 })
  }

  @Builder
  fsOneRowsBody(s: ServerInfo) {
    Column() {
      List() {
        ForEach(this.fsMetricKeys(s), (key: string) => {
          ListItem() {
            this.fsOneMetricRow(s, key)
          }
        }, (key: string) => key)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding(7)
  }

  @Builder
  fsOneMetricRow(s: ServerInfo, key: string) {
    Row() {
      ThemeIcon({ iconKey: this.fsMetricIconOf(key), iconSize: 17 })
        .width(17)
      Text(this.fsMetricLabelOf(key)).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width(58)
        .maxLines(1)
        .margin({ left: 9 })
      if (this.fsMetricPercentOf(s, key) >= 0) {
        Progress({ value: this.fsMetricPercentOf(s, key), total: 100, type: ProgressType.Linear })
          .color(ThemeColor.token('primary'))
          .style({ strokeWidth: 3 })
          .layoutWeight(1)
          .margin({ left: 9, right: 9 })
      } else {
        Text(this.fsMetricRowNoteOf(s, key)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 9 })
      }
      Text(this.fsMetricValueOfKey(s, key))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.token('onSurface'))
        .margin({ left: 9 })
    }
    .height(48)
    .padding({ left: 9, right: 9 })
    .width('100%')
    .borderRadius(13)
    .backgroundColor(this.pickOf(s.id) === key ? ThemeColor.token('secondaryContainer') : Color.Transparent)
    .onClick(() => { this.selectMetric(s.id, key); })
  }

  @Builder
  fsOneCard(s: ServerInfo) {
    ServerCard({
      server: s,
      status: this.probeOf(s.id) !== null ? (this.probeOf(s.id) as ProbeEntry).status : 'unknown',
      latencyMs: this.probeOf(s.id) !== null ? (this.probeOf(s.id) as ProbeEntry).latencyMs : 0,
      uptime: this.uptimeOf(s.id),
      monitoring: this.monitoring && !this.isMuted(s.id),
      expanded: this.isExpanded(s.id),
      metricKey: this.pickOf(s.id),
      metricText: this.metricText(this.pickOf(s.id), this.metricsOf(s.id)),
      values: this.chartValues(s.id),
      cpu: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).cpu : 0,
      mem: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).mem : 0,
      disk: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).disk : 0,
      netIn: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netIn : 0,
      netOut: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netOut : 0,
      swap: this.swapOf(s.id),
      traffic: this.trafficOf(s.id),
      diskRead: this.diskReadOf(s.id),
      diskWrite: this.diskWriteOf(s.id),
      detailText: this.detailOf(s.id),
      netRx: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netRx : 0,
      netTx: this.metricsOf(s.id) !== null ? (this.metricsOf(s.id) as MetricsEntry).netTx : 0,
      hasMetrics: this.metricsOf(s.id) !== null,
      onSelectMetric: (key: string) => {
        this.selectMetric(s.id, key);
      },
      onToggleMonitoring: () => {
        this.toggleMuted(s.id);
      },
      onRetry: () => {
        this.refreshAll();
      },
      onToggleMore: () => {
        this.toggleExpanded(s.id);
      },
      onOpenActions: () => {
        this.actionServer = s;
        this.showActions = true;
      },
      onOpenEdit: () => {
        this.openEdit(s.id);
      }
    })
  }

  @Builder
  fsBar() {
    Row() {
      if (this.fsMode === 'all') {
        Text(this.t('fullScreenAllServers')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 220 })
        Text(this.t('fullScreenConnectedFmt')
          .replace('{0}', this.onlineCount().toString())
          .replace('{1}', this.servers.length.toString())).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ left: 13 })
      } else {
        Text(this.fsNameOf(this.fsSeenId)).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 320 })
        Text((this.fsIndexOf(this.fsSeenId) + 1).toString() + ' / ' + this.servers.length.toString())
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ left: 13 })
      }
      Blank()
      Text(this.fsMode === 'all' ? this.t('fullScreenOneServer') : this.t('fullScreenAllServers'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(ThemeColor.token('primary'))
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .onClick(() => {
          this.fsMode = this.fsMode === 'all' ? 'one' : 'all';
          this.fsBarVisible = false;
        })
      Text(this.t('settings')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(ThemeColor.token('primary'))
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .onClick(() => {
          this.fsBarVisible = false;
          AppStorage.setOrCreate('switchTabRequest', 4);
        })
      if (this.fsManual) {
        Text(this.t('fullScreenExit')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('primary'))
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .onClick(() => { this.exitFullscreen(); })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 12, top: 10, bottom: 10 })
    .backgroundColor(ThemeColor.token('surfaceContainer'))
  }

  @Builder
  importDialog() {
    Column() {
      Text(this.importMode === 'qr' ? this.t('scanImport') : this.t('importFromShareFile'))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
      Text(this.importMode === 'qr'
        ? this.t('qrImportDesc')
        : this.t('fileImportDesc'))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ top: 6, bottom: 10 })
      TextInput({ text: this.importPwd, placeholder: this.importMode === 'qr' ? this.t('oneTimeCode6Short') : this.t('sharePassphrase') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .type(InputType.Password)
        .height(38)
        .defaultFocus(true)
        .onChange((v: string) => { this.importPwd = v; })
      Row() {
        Button(this.t('cancel'))
          .layoutWeight(1)
          .height(36)
          .backgroundColor(ThemeColor.token('secondary'))
          .onClick(() => {
            this.showImportPwd = false;
            this.importPwd = '';
          })
        Button(this.t('pickFileAndImport'))
          .layoutWeight(1)
          .height(36)
          .margin({ left: 10 })
          .onClick(() => { this.doImport(); })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .padding(18)
    .width('86%')
    .backgroundColor(ThemeColor.token('surface'))
    .borderRadius(16)
  }

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  @Builder
  actionSheet() {
    Column() {
      Column() {
        Row() {
          Text(this.actionServer !== null ? (this.actionServer as ServerInfo).name : '')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .layoutWeight(1)
          Text(this.t('cancel'))
            .fontSize(13)
            .fontColor(ThemeColor.token('primary'))
            .onClick(() => { this.showActions = false; })
        }
        .width('100%')
        .padding({ bottom: 8 })

        this.actionItem('nav.copy', this.t('copy'), () => {
          if (this.actionServer !== null) {
            this.copyText((this.actionServer as ServerInfo).ip, this.t('addressCopied'));
          }
        }, false)
        this.actionItem('nav.copy', this.t('copyLink'), () => {
          if (this.actionServer !== null) {
            this.copyText(this.sshLink(this.actionServer as ServerInfo), this.t('linkCopied'));
          }
        }, false)
        this.actionItem('nav.share', this.t('share'), () => {
          this.getUIContext().getPromptAction().showToast({ message: this.t('sharePanelPending') });
        }, false)
        this.actionItem('nav.app', this.t('addToHomeScreen'), () => {
          this.getUIContext().getPromptAction().showToast({ message: this.t('addToHomeScreenHint') });
        }, false)
        this.actionItem('nav.close', this.t('disconnect'), () => {
          AppStorage.setOrCreate('stopAllRequested', Date.now());
          this.showActions = false;
          this.getUIContext().getPromptAction().showToast({ message: this.t('disconnected') });
        }, false)
        this.actionItem('nav.power', this.t('suspend'), () => {
          if (this.actionServer !== null) {
            this.powerAction(this.actionServer as ServerInfo, 'systemctl suspend', this.t('suspend'));
          }
        }, true)
        this.actionItem('nav.reboot', this.t('reboot'), () => {
          if (this.actionServer !== null) {
            this.powerAction(this.actionServer as ServerInfo, 'reboot', this.t('reboot'));
          }
        }, true)
        this.actionItem('nav.power', this.t('poweroff'), () => {
          if (this.actionServer !== null) {
            this.powerAction(this.actionServer as ServerInfo, 'poweroff', this.t('poweroff'));
          }
        }, true)
        this.actionItem('nav.delete', this.t('delete'), () => {
          if (this.actionServer !== null) {
            this.removeServer(this.actionServer as ServerInfo);
          }
        }, true)
      }
      .padding(16)
      .width('100%')
      .backgroundColor(ThemeColor.token('surfaceContainer'))
      .borderRadius({ topLeft: 18, topRight: 18 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.End)
    .backgroundColor(ThemeColor.token('scrim'))
    .onClick(() => { this.showActions = false; })
  }

  @Builder
  actionItem(icon: string, label: string, action: () => void, danger: boolean) {
    Row() {
      ThemeIcon({ iconKey: icon, iconSize: 18, iconColor: danger ? ThemeColor.token('error') : ThemeColor.token('onSurfaceVariant') })
        .margin({ right: 14 })
      Text(label)
        .fontSize(15)
        .fontColor(danger ? ThemeColor.token('error') : ThemeColor.token('onSurface'))
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .onClick(() => { action(); })
  }

  private probeKeyOf(id: number): string {
    const p = this.probeOf(id);
    return p !== null ? p.status : 'unknown';
  }

  private pairKey(pair: ServerInfo[]): string {
    let k: string = '';
    for (const s of pair) {
      k += s.id.toString() + '_';
    }
    return k;
  }

  private rowTrackWeight(id: number): number {
    const m = this.metricsOf(id);
    const cpu: number = m !== null && m.ok ? Math.min(100, Math.max(0, m.cpu)) / 100 : 0;
    const mem: number = m !== null && m.ok ? Math.min(100, Math.max(0, m.mem)) / 100 * 0.5 : 0;
    const disk: number = m !== null && m.ok ? Math.min(100, Math.max(0, m.disk)) / 100 * 0.5 : 0;
    const track: number = 1 - (cpu + mem + disk);
    return track > 0.01 ? track : 0.01;
  }

  private slotShortOf(id: number): string {
    const key: string = this.pickOf(id);
    if (key === 'cpu') {
      return 'CPU';
    }
    if (key === 'mem') {
      return 'MEM';
    }
    if (key === 'swap') {
      return 'SWAP';
    }
    if (key === 'disk') {
      return 'DIS';
    }
    return 'NET';
  }

  private densityChoices(): string[] {
    return ['auto', 'cards', 'rows', 'grid'];
  }

  @Builder
  rowItem(s: ServerInfo) {
    Row() {
      Column().width(7).height(7).borderRadius(3.5).backgroundColor(this.fsDotColor(s))
      Text(s.name)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(96)
        .margin({ left: 11 })
      Row() {
        Row() {
          if (this.metricsOf(s.id) !== null && (this.metricsOf(s.id) as MetricsEntry).cpu > 0) {
            Column().layoutWeight(Math.min(100, Math.max(0, (this.metricsOf(s.id) as MetricsEntry).cpu)) / 100)
              .height('100%')
              .backgroundColor(this.seriesReadingColor('cpu', (this.metricsOf(s.id) as MetricsEntry).cpu >= 85))
          }
          if (this.metricsOf(s.id) !== null && (this.metricsOf(s.id) as MetricsEntry).mem > 0) {
            Column().layoutWeight(Math.min(100, Math.max(0, (this.metricsOf(s.id) as MetricsEntry).mem)) / 100 * 0.5)
              .height('100%')
              .backgroundColor(this.seriesReadingColor('mem', (this.metricsOf(s.id) as MetricsEntry).mem >= 85))
          }
          if (this.metricsOf(s.id) !== null && (this.metricsOf(s.id) as MetricsEntry).disk > 0) {
            Column().layoutWeight(Math.min(100, Math.max(0, (this.metricsOf(s.id) as MetricsEntry).disk)) / 100 * 0.5)
              .height('100%')
              .backgroundColor(this.seriesReadingColor('disk', (this.metricsOf(s.id) as MetricsEntry).disk >= 85))
          }
          Blank().layoutWeight(this.rowTrackWeight(s.id))
        }
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.stripTrackColor())
        .clip(true)
        .layoutWeight(1)

        Row() {
          Text(this.slotShortOf(s.id))
            .fontSize(10)
            .fontColor(this.seriesReadingColor(this.pickOf(s.id), this.slotPctOf(s.id) >= 85))
          Text(this.metricText(this.pickOf(s.id), this.metricsOf(s.id)))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
            .margin({ left: 4 })
            .maxLines(1)
        }
        .width(72)
        .justifyContent(FlexAlign.End)
        .margin({ left: 11 })
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)
      .margin({ left: 13, right: 13 })

      if (this.probeKeyOf(s.id) === 'online') {
        Column().width(8).height(8).borderRadius(4)
          .backgroundColor(ThemeColor.token('primary'))
      } else {
        ThemeIcon({ iconKey: 'nav.refresh', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
          .onClick(() => { this.refreshAll(); })
      }
    }
    .width('100%')
    .height(50)
    .padding({ left: 13, right: 13 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => { this.openDetail(s.id); })
  }

  private slotPctOf(id: number): number {
    const key: string = this.pickOf(id);
    const m = this.metricsOf(id);
    if (m === null || !m.ok) {
      return -1;
    }
    if (key === 'cpu') {
      return m.cpu;
    }
    if (key === 'mem') {
      return m.mem;
    }
    if (key === 'swap') {
      return m.swap;
    }
    if (key === 'disk') {
      return m.disk;
    }
    return -1;
  }

  @Builder
  tileItem(s: ServerInfo) {
    Column() {
      Row() {
        Column().width(6).height(6).borderRadius(3).backgroundColor(this.fsDotColor(s))
        Text(s.name)
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 5 })
          .layoutWeight(1)
        Text(this.metricText(this.pickOf(s.id), this.metricsOf(s.id)))
          .fontSize(10)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ left: 5 })
      }
      .width('100%')

      Row() {
        if (this.metricsOf(s.id) !== null && (this.metricsOf(s.id) as MetricsEntry).cpu > 0) {
          Column().layoutWeight(Math.min(100, Math.max(0, (this.metricsOf(s.id) as MetricsEntry).cpu)) / 100)
            .height('100%')
            .backgroundColor(this.seriesReadingColor('cpu', (this.metricsOf(s.id) as MetricsEntry).cpu >= 85))
        }
        if (this.metricsOf(s.id) !== null && (this.metricsOf(s.id) as MetricsEntry).mem > 0) {
          Column().layoutWeight(Math.min(100, Math.max(0, (this.metricsOf(s.id) as MetricsEntry).mem)) / 100 * 0.5)
            .height('100%')
            .backgroundColor(this.seriesReadingColor('mem', (this.metricsOf(s.id) as MetricsEntry).mem >= 85))
        }
        if (this.metricsOf(s.id) !== null && (this.metricsOf(s.id) as MetricsEntry).disk > 0) {
          Column().layoutWeight(Math.min(100, Math.max(0, (this.metricsOf(s.id) as MetricsEntry).disk)) / 100 * 0.5)
            .height('100%')
            .backgroundColor(this.seriesReadingColor('disk', (this.metricsOf(s.id) as MetricsEntry).disk >= 85))
        }
        Blank().layoutWeight(this.rowTrackWeight(s.id))
      }
      .height(6)
      .width('100%')
      .borderRadius(3)
      .backgroundColor(this.stripTrackColor())
      .clip(true)
      .margin({ top: 5 })
    }
    .width('100%')
    .padding({ left: 9, right: 9, top: 7, bottom: 7 })
    .borderRadius(10)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .onClick(() => { this.openDetail(s.id); })
  }

  @Builder
  sortSheetContent() {
    Column() {
      ForEach(this.sortOptions(), (opt: SortOption) => {
        Row() {
          ThemeIcon({ iconKey: opt.icon, iconSize: 18, iconColor: this.sortKey === opt.key ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant') })
          Text(opt.label)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontColor(this.sortKey === opt.key ? ThemeColor.token('primary') : ThemeColor.token('onSurface'))
            .margin({ left: 14 })
            .maxLines(1)
            .layoutWeight(1)
          if (this.sortKey === opt.key) {
            ThemeIcon({ iconKey: 'nav.check', iconSize: 18, iconColor: ThemeColor.token('primary') })
          }
        }
        .width('100%')
        .height(46)
        .padding({ left: 18, right: 18 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.sortKey = opt.key;
          AppStore.putString('serverSortKey', opt.key);
          this.sortSheetOpen = false;
        })
      }, (opt: SortOption) => opt.key + '_' + (this.sortKey === opt.key).toString())

      Divider()
        .color(ThemeColor.token('outlineVariant'))
        .margin({ left: 18, right: 18, top: 4, bottom: 4 })

      Row() {
        Text(this.t('groupByTag'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.groupByTag })
          .onChange((isOn: boolean) => {
            this.groupByTag = isOn;
            AppStore.putBool('serverGroupByTag', isOn);
          })
      }
      .width('100%')
      .height(50)
      .padding({ left: 18, right: 18 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ top: 6, bottom: 12 })
  }

  @Builder
  densitySheetContent() {
    Column() {
      ForEach(this.densityChoices(), (d: string) => {
        Row() {
          ThemeIcon({ iconKey: this.densityIconOf(d), iconSize: 18, iconColor: this.density === d ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant') })
          Text(this.densityLabelOf(d))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontColor(this.density === d ? ThemeColor.token('primary') : ThemeColor.token('onSurface'))
            .margin({ left: 14 })
            .maxLines(1)
            .layoutWeight(1)
          if (this.density === d) {
            ThemeIcon({ iconKey: 'nav.check', iconSize: 18, iconColor: ThemeColor.token('primary') })
          }
        }
        .width('100%')
        .height(46)
        .padding({ left: 18, right: 18 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.saveDensity(d);
          this.densitySheetOpen = false;
        })
      }, (d: string) => d + '_' + (this.density === d).toString())

      Text(this.densityFooter())
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ top: 10, bottom: 4 })
    }
    .width('100%')
    .padding({ top: 6 })
  }

  @Builder
  speedSheetContent() {
    Column() {
      Row() {
        Text(this.t('speedTest'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.token('onSurface'))
        Blank()
        if (this.speedTesting) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(ThemeColor.token('primary'))
        }
      }
      .width('100%')
      .height(40)
      .alignItems(VerticalAlign.Center)

      Text(this.t('speedTestHint'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ bottom: 4 })

      ForEach(this.speedRows(), (row: SpeedRow) => {
        Row() {
          Text(row.name)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
            .maxLines(1)
            .width(92)
          if (row.state === 'fail') {
            Text(this.t('connFailed'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('error'))
              .layoutWeight(1)
          } else if (row.samples.length === 0) {
            Text('—')
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .layoutWeight(1)
          } else {
            Row({ space: 2 }) {
              ForEach(row.samples, (ms: number, idx: number) => {
                Column().width(5)
                  .height(Math.max(4, Math.round(ms / Math.max(1, row.maxMs) * 18)))
                  .borderRadius(2)
                  .backgroundColor(this.latColorOf(ms))
              }, (ms: number, idx: number) => row.id.toString() + '_' + idx.toString() + '_' + ms.toString())
            }
            .height(20)
            .alignItems(VerticalAlign.Bottom)
            .margin({ left: 8 })
            Text(row.avgMs.toString() + ' ms · ' + row.minMs.toString() + '~' + row.maxMs.toString() +
              ' · ' + this.t('jitter') + ' ' + (row.maxMs - row.minMs).toString())
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .textAlign(TextAlign.End)
              .margin({ left: 8 })
          }
        }
        .width('100%')
        .height(40)
        .alignItems(VerticalAlign.Center)
      }, (row: SpeedRow) => row.id.toString() + '_' + row.state + '_' + row.samples.length.toString() +
        '_' + (row.samples.length > 0 ? row.samples[row.samples.length - 1].toString() : ''))

      Button(this.speedTesting ? this.t('speedTesting') : this.t('speedTestStart'))
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontColor(ThemeColor.token('onPrimary'))
        .backgroundColor(ThemeColor.token('primary'))
        .enabled(!this.speedTesting)
        .margin({ top: 8, bottom: 4 })
        .onClick(() => {
          this.runSpeedTest();
        })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 6, bottom: 12 })
  }

  @Builder
  groupHeading(g: ServerGroup) {
    Row() {
      Text(g.label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .maxLines(1)
        .constraintSize({ maxWidth: 180 })
      Divider()
        .color(ThemeColor.token('outlineVariant'))
        .strokeWidth(1)
        .layoutWeight(1)
        .margin({ left: 9, right: 9 })
      Text(g.servers.length.toString()).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
      if (this.overCount(g.servers) > 0) {
        Text('⚠ ' + this.overCount(g.servers).toString()).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('error'))
          .margin({ left: 7 })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

}
