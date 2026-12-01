import { AppFont } from '../../service/AppFont';
import { AppStore, ServerInfo } from '../../store/AppStore';
import { ServerStatusService } from '../../service/ServerStatusService';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { ThemeIcon } from '../ThemeIcon';
import { toB64 } from '../../service/FwLogic';
import { Sudo } from '../../service/Sudo';
import { SudoAsk } from '../SudoAsk';
import { ActionScript, BlockDevice, DiskHealth, FILESYSTEMS, HEALTH_COMMAND, MdArray, MdMember,
  Pool, PoolLayoutChoice, RaidLevelChoice, SelfTest, SmartAttribute, StorageAction, StorageView,
  Vdev, VdevActions, buildAction, findDevice, parseHealth, parseView, vdevActions, viewScript } from '../../service/StorageLogic';

@Component
export struct StorageTool {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop serverId: number = -1;
  @Prop @Watch('onExternalRefresh') refreshTick: number = 0;
  @State loading: boolean = true;
  @State errorText: string = '';
  @State busy: boolean = false;
  @State view: StorageView | null = null;
  @State tab: string = 'disks';
  @State health: DiskHealth[] = [];
  @State healthLocked: boolean = false;
  @State confirmTitle: string = '';
  @State confirmBody: string = '';
  @State confirmWord: string = '';
  @State confirmInput: string = '';
  @State pendingAction: StorageAction | null = null;
  @State sheet: string = '';
  @State sheetDevice: string = '';
  @State fmtFs: string = 'ext4';
  @State fmtLabel: string = '';
  @State fmtEncrypt: boolean = false;
  @State fmtKey: string = '';
  @State fmtKey2: string = '';
  @State mntPoint: string = '';
  @State mntPersist: boolean = true;
  @State mntOwn: boolean = true;
  @State ulKey: string = '';
  @State createMode: string = 'raid';
  @State createPurpose: string = '';
  @State createName: string = '';
  @State createLayout: string = '1';
  @State createSelected: string[] = [];
  @State choosePurpose: string = '';
  @State chooseTitle: string = '';
  @State chooseTarget: string = '';
  @State choosePool: string = '';
  @State choosePath: string = '';
  @State detailHealth: DiskHealth | null = null;
  @State sudoAsk: boolean = false;
  @State sudoRefused: boolean = false;

  private isRoot: boolean = false;
  private healthTried: boolean = false;
  private pendingPassphrase: string | null = null;
  private pollId: number = -1;
  private healthPollId: number = -1;
  private reloadRunning: boolean = false;
  private sudoResolve: ((password: string | null) => void) | null = null;

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.reload(true);
  }

  aboutToDisappear(): void {
    this.stopPoll();
    this.stopHealthPoll();
  }

  onExternalRefresh(): void {
    this.reload(true);
  }

  private rawSection(out: string, name: string): string {
    const marker: string = '### ' + name;
    const start: number = out.indexOf(marker);
    if (start < 0) {
      return '';
    }
    let end: number = out.length;
    const next: number = out.indexOf('###', start + marker.length);
    if (next >= 0) {
      end = next;
    }
    return out.substring(start + marker.length, end).trim();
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

  private async reload(full: boolean): Promise<void> {
    if (this.busy || this.reloadRunning) {
      return;
    }
    this.reloadRunning = true;
    if (full) {
      this.loading = true;
      this.errorText = '';
    }
    const server = await this.findServer();
    if (server === null) {
      this.errorText = this.t('serverNotFound');
      this.loading = false;
      this.reloadRunning = false;
      return;
    }
    this.isRoot = server.user === 'root';
    const out: string = await ServerStatusService.runCommand(server,
      "echo '" + toB64(viewScript()) + "' | base64 -d | sh");
    const view: StorageView | null = parseView(out);
    if (view === null) {
      this.view = null;
      const unameText: string = this.rawSection(out, 'uname');
      if (unameText.length > 0 && unameText !== 'Linux') {
        this.errorText = this.t('storageLinuxOnly');
      } else {
        const detail: string = out.trim();
        this.errorText = detail.length > 0 ? detail.substring(0, 300) : this.t('noOutput');
      }
      this.loading = false;
      this.reloadRunning = false;
      return;
    }
    this.view = view;
    this.loading = false;
    this.reloadRunning = false;
    this.syncPoll();
    if (!this.healthTried && view.tools.indexOf('smartctl') >= 0) {
      this.healthTried = true;
      await this.readHealth(false);
    }
  }

  private async readHealth(manual: boolean): Promise<void> {
    if (this.view === null) {
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    const out: string = await this.runRootScript(server, HEALTH_COMMAND, manual);
    if (out.trim().length === 0) {
      if (manual) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('noOutput') });
      }
      return;
    }
    if (Sudo.looksRejected(out)) {
      this.healthLocked = true;
      this.stopHealthPoll();
      if (manual) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('storageNeedsSudo') });
      }
      return;
    }
    this.health = parseHealth(out);
    this.healthLocked = false;
    this.syncHealthPoll();
  }

  private syncPoll(): void {
    this.stopPoll();
    const view: StorageView | null = this.view;
    if (view === null) {
      return;
    }
    let active: boolean = false;
    for (const a of view.arrays) {
      if (a.sync !== null) {
        active = true;
      }
    }
    for (const p of view.pools) {
      if (p.scanning) {
        active = true;
      }
    }
    if (!active) {
      return;
    }
    this.pollId = setInterval(() => {
      this.reload(false);
    }, 3000);
  }

  private stopPoll(): void {
    if (this.pollId >= 0) {
      clearInterval(this.pollId);
      this.pollId = -1;
    }
  }

  private syncHealthPoll(): void {
    this.stopHealthPoll();
    if (this.healthLocked) {
      return;
    }
    let testing: boolean = false;
    for (const h of this.health) {
      if (h.testing !== null) {
        testing = true;
      }
    }
    if (!testing) {
      return;
    }
    this.healthPollId = setInterval(() => {
      this.readHealth(false);
    }, 30000);
  }

  private stopHealthPoll(): void {
    if (this.healthPollId >= 0) {
      clearInterval(this.healthPollId);
      this.healthPollId = -1;
    }
  }

  private async runRootScript(server: ServerInfo, script: string, allowAsk: boolean): Promise<string> {
    const savedRaw: string | undefined = server.sudoPwd;
    const saved: string | null = savedRaw !== undefined && Sudo.usable(savedRaw) ? savedRaw : null;
    const known: string | null = Sudo.known(this.serverId, saved);
    const out: string = await ServerStatusService.runCommand(server,
      Sudo.rootCommand(script, this.isRoot, known));
    if (this.isRoot || !Sudo.looksRejected(out)) {
      return out;
    }
    if (!allowAsk || this.sudoResolve !== null) {
      return out;
    }
    if (Sudo.typed(this.serverId) !== null) {
      Sudo.forget(this.serverId);
    }
    const password: string | null = await this.askSudoPassword(known !== null);
    if (password === null) {
      return out;
    }
    Sudo.remember(this.serverId, password);
    const retry: string = await ServerStatusService.runCommand(server,
      Sudo.rootCommand(script, this.isRoot, password));
    if (Sudo.looksRejected(retry)) {
      Sudo.forget(this.serverId);
    }
    return retry;
  }

  private askSudoPassword(refused: boolean): Promise<string | null> {
    return new Promise<string | null>((resolve) => {
      this.sudoResolve = resolve;
      this.sudoRefused = refused;
      this.sudoAsk = true;
    });
  }

  private onSudoOk(password: string): void {
    const resolve: ((password: string | null) => void) | null = this.sudoResolve;
    this.sudoAsk = false;
    this.sudoRefused = false;
    this.sudoResolve = null;
    if (resolve !== null) {
      resolve(password);
    }
  }

  private onSudoCancel(): void {
    const resolve: ((password: string | null) => void) | null = this.sudoResolve;
    this.sudoAsk = false;
    this.sudoRefused = false;
    this.sudoResolve = null;
    if (resolve !== null) {
      resolve(null);
    }
  }

  private doneRc(out: string): number {
    for (const raw of out.split('\n')) {
      const line: string = raw.trim();
      if (line.indexOf('SrvBoxSt.Done ') === 0) {
        const n: number = Number(line.substring('SrvBoxSt.Done '.length));
        return isNaN(n) ? -1 : n;
      }
    }
    return -1;
  }

  private firstLine(out: string): string {
    for (const raw of out.split('\n')) {
      const line: string = raw.trim();
      if (line.length === 0 || line.indexOf('SrvBoxSt.Done') === 0) {
        continue;
      }
      return line;
    }
    return '';
  }

  private askRun(action: StorageAction, title: string, body: string, confirmWord: string): void {
    if (this.busy || this.pendingAction !== null) {
      return;
    }
    this.pendingAction = action;
    this.confirmTitle = title;
    this.confirmBody = body;
    this.confirmWord = confirmWord;
    this.confirmInput = '';
  }

  private cancelConfirm(): void {
    this.pendingAction = null;
    this.pendingPassphrase = null;
    this.confirmInput = '';
  }

  private async confirmPending(): Promise<void> {
    const action: StorageAction | null = this.pendingAction;
    if (action === null) {
      return;
    }
    if (this.confirmWord.length > 0 && this.confirmInput.trim() !== this.confirmWord) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('storageConfirmationMismatch') });
      return;
    }
    const passphrase: string | null = this.pendingPassphrase;
    const title: string = this.confirmTitle;
    this.cancelConfirm();
    await this.execute(action, passphrase, title);
  }

  private async execute(action: StorageAction, passphrase: string | null, title: string): Promise<void> {
    if (this.busy) {
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.busy = true;
    const out: string = await ServerStatusService.runCommand(server,
      "echo '" + toB64(viewScript()) + "' | base64 -d | sh");
    const view: StorageView | null = parseView(out);
    if (view === null) {
      this.busy = false;
      this.getUIContext().getPromptAction().showToast({ message: this.t('noOutput') });
      return;
    }
    const built: ActionScript = buildAction(view, action, passphrase);
    if (built.error.length > 0) {
      this.busy = false;
      this.getUIContext().getPromptAction().showToast({ message: this.refusalText(built.error, built.device) });
      return;
    }
    const res: string = await this.runRootScript(server, built.script, true);
    this.busy = false;
    const rc: number = this.doneRc(res);
    if (rc === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('saved') });
    } else {
      const line: string = this.firstLine(res);
      this.getUIContext().getPromptAction().showToast({
        message: line.length > 0 ? line.substring(0, 80) : 'rc=' + rc.toString()
      });
    }
    await this.reload(false);
  }

  private refusalText(error: string, device: string): string {
    if (error === 'inUse') {
      return this.t('storageInUse').replace('{0}', device.length > 0 ? device : '?');
    }
    if (error === 'busy') {
      return this.t('storageBusy');
    }
    if (error === 'systemMount') {
      return this.t('storageSystemMount');
    }
    if (error === 'notMounted') {
      return this.t('storageNotMounted');
    }
    if (error === 'mounted') {
      return this.t('storageMountedInside');
    }
    if (error === 'notRemovable') {
      return this.t('storageNotRemovable');
    }
    if (error === 'notGrowable') {
      return this.t('storageNotGrowable');
    }
    if (error === 'overlapping') {
      return this.t('storageOverlapping');
    }
    if (error === 'invalidDevice') {
      return this.t('storageInvalidDevice');
    }
    if (error === 'invalidMountpoint') {
      return this.t('storageInvalidMountpoint');
    }
    if (error === 'invalidName') {
      return this.t('storageInvalidName');
    }
    if (error === 'invalidFilesystem') {
      return this.t('storageInvalidFilesystem');
    }
    if (error === 'invalidLabel') {
      return this.t('storageInvalidLabel');
    }
    if (error === 'invalidLevel') {
      return this.t('storageInvalidLevel');
    }
    if (error === 'tooFewDevices') {
      return this.t('storageTooFewDevices');
    }
    if (error === 'keyRequired') {
      return this.t('storageKeyRequired');
    }
    if (error === 'invalidPassphrase') {
      return this.t('storageInvalidPassphrase');
    }
    return error;
  }

  private humanBytes(bytes: number): string {
    if (bytes <= 0) {
      return '--';
    }
    const units: string[] = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
    let v: number = bytes;
    let i: number = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return (i === 0 ? v.toFixed(0) : v.toFixed(1)) + ' ' + units[i];
  }

  private shortName(path: string): string {
    return path.startsWith('/dev/') ? path.substring('/dev/'.length) : path;
  }

  private hasTool(tool: string): boolean {
    return this.view !== null && this.view.tools.indexOf(tool) >= 0;
  }

  private disksList(): BlockDevice[] {
    const view: StorageView | null = this.view;
    if (view === null) {
      return [];
    }
    const out: BlockDevice[] = [];
    for (const d of view.disks) {
      if (d.kind !== 'rom' && d.size > 0) {
        out.push(d);
      }
    }
    return out;
  }

  private arraysList(): MdArray[] {
    return this.view !== null ? this.view.arrays : [];
  }

  private poolsList(): Pool[] {
    return this.view !== null ? this.view.pools : [];
  }

  private volumesOf(disk: BlockDevice): BlockDevice[] {
    const parts: BlockDevice[] = [];
    for (const c of disk.children) {
      if (c.kind === 'part') {
        parts.push(c);
      }
    }
    return parts.length === 0 ? [disk] : parts;
  }

  private busyCode(path: string): string {
    const view: StorageView | null = this.view;
    if (view === null) {
      return '';
    }
    const code: string = view.busy[path];
    return code !== undefined ? code : '';
  }

  private busyTextOf(path: string): string {
    const code: string = this.busyCode(path);
    if (code === 'mounted') {
      return this.t('storageBusyMounted');
    }
    if (code === 'swap') {
      return this.t('storageBusySwap');
    }
    if (code === 'raidMember') {
      return this.t('storageBusyRaid');
    }
    if (code === 'poolMember') {
      return this.t('storageBusyPool');
    }
    if (code === 'lvmMember' || code === 'holdsVolume') {
      return this.t('storageBusyVolume');
    }
    if (code === 'readOnly') {
      return this.t('storageBusyReadOnly');
    }
    if (code === 'systemPartition') {
      return this.t('storageBusySystem');
    }
    return code;
  }

  private isSystemPath(path: string): boolean {
    const view: StorageView | null = this.view;
    if (view === null) {
      return false;
    }
    return view.system.indexOf(path) >= 0;
  }

  private growablePart(path: string): boolean {
    const view: StorageView | null = this.view;
    if (view === null) {
      return false;
    }
    return view.growable_partitions.indexOf(path) >= 0;
  }

  private arrayDevice(name: string): BlockDevice | null {
    const view: StorageView | null = this.view;
    if (view === null) {
      return null;
    }
    return findDevice(view.disks, '/dev/' + name);
  }

  private freeDevices(): BlockDevice[] {
    const view: StorageView | null = this.view;
    if (view === null) {
      return [];
    }
    const out: BlockDevice[] = [];
    for (const path of view.free) {
      const d: BlockDevice | null = findDevice(view.disks, path);
      if (d !== null) {
        out.push(d);
      }
    }
    return out;
  }

  private raidLevelChoices(): RaidLevelChoice[] {
    return this.view !== null ? this.view.raid_levels : [];
  }

  private poolLayoutChoices(): PoolLayoutChoice[] {
    return this.view !== null ? this.view.pool_layouts : [];
  }

  private createMinimum(): number {
    const view: StorageView | null = this.view;
    if (view === null) {
      return 1;
    }
    if (this.createMode === 'raid') {
      const level: number = Number(this.createLayout);
      for (const c of view.raid_levels) {
        if (c.value === level) {
          return c.minimum;
        }
      }
      return 1;
    }
    for (const c of view.pool_layouts) {
      if (c.value === this.createLayout) {
        return c.minimum;
      }
    }
    return 1;
  }

  private createSelectable(path: string): boolean {
    if (this.createSelected.indexOf(path) >= 0) {
      return true;
    }
    const view: StorageView | null = this.view;
    if (view === null) {
      return true;
    }
    const withs: string[] = view.overlaps[path];
    if (withs === undefined) {
      return true;
    }
    for (const w of withs) {
      if (this.createSelected.indexOf(w) >= 0) {
        return false;
      }
    }
    return true;
  }

  private toggleCreateDevice(path: string): void {
    const next: string[] = this.createSelected.slice();
    const at: number = next.indexOf(path);
    if (at >= 0) {
      next.splice(at, 1);
    } else {
      if (!this.createSelectable(path)) {
        return;
      }
      next.push(path);
    }
    this.createSelected = next;
  }

  private healthOfPath(path: string): DiskHealth | null {
    for (const h of this.health) {
      if (h.device === path) {
        return h;
      }
    }
    return null;
  }

  private healthSupported(path: string): boolean {
    const h: DiskHealth | null = this.healthOfPath(path);
    return h !== null && h.supported;
  }

  private healthTesting(path: string): boolean {
    const h: DiskHealth | null = this.healthOfPath(path);
    return h !== null && h.testing !== null;
  }

  private lastTestOf(path: string): SelfTest | null {
    const h: DiskHealth | null = this.healthOfPath(path);
    return h !== null ? h.last_test : null;
  }

  private healthTextOf(path: string): string {
    const h: DiskHealth | null = this.healthOfPath(path);
    if (h === null) {
      return '';
    }
    if (h.verdict === 'asleep') {
      return this.t('storageHealthAsleep');
    }
    if (h.verdict === 'unsupported') {
      return this.t('storageHealthUnsupported');
    }
    if (h.verdict === 'failing') {
      return this.t('storageHealthFailing');
    }
    if (h.verdict === 'wearing') {
      return this.t('storageHealthWearing');
    }
    return this.t('storageHealthy');
  }

  private healthColorOf(path: string): string {
    const h: DiskHealth | null = this.healthOfPath(path);
    if (h === null) {
      return ThemeColor.token('onSurfaceVariant');
    }
    if (h.verdict === 'failing') {
      return ThemeColor.token('error');
    }
    if (h.verdict === 'wearing') {
      return ThemeColor.token('tertiary');
    }
    return ThemeColor.token('onSurfaceVariant');
  }

  private healthFactsOf(path: string): string {
    const h: DiskHealth | null = this.healthOfPath(path);
    if (h === null) {
      return '';
    }
    const parts: string[] = [];
    if (h.testing !== null) {
      parts.push(this.t('storageTesting').replace('{0}', h.testing.toString()));
    }
    if (h.temperature !== null) {
      parts.push(this.t('storageTemperature').replace('{0}', h.temperature.toString()));
    }
    if (h.power_on_hours !== null) {
      parts.push(this.t('storagePowerOn').replace('{0}', h.power_on_hours.toString()));
    }
    if (h.bad_sectors !== null && h.bad_sectors > 0) {
      parts.push(this.t('storageBadSectors').replace('{0}', h.bad_sectors.toString()));
    }
    return parts.join(' · ');
  }

  private testText(st: SelfTest): string {
    const parts: string[] = [];
    parts.push(st.long ? this.t('storageTestLong') : this.t('storageTestShort'));
    if (st.outcome === 'passed') {
      parts.push(this.t('storageTestPassed'));
    } else if (st.outcome === 'failed') {
      parts.push(this.t('storageTestFailed'));
    } else {
      parts.push(this.t('storageTestAborted'));
    }
    if (st.hours !== null) {
      parts.push(this.t('storageAtHours').replace('{0}', st.hours.toString()));
    }
    return parts.join(' · ');
  }

  private healthAttrs(): SmartAttribute[] {
    return this.detailHealth !== null ? this.detailHealth.attributes : [];
  }

  private healthTests(): SelfTest[] {
    return this.detailHealth !== null ? this.detailHealth.tests : [];
  }

  private healthDeviceName(): string {
    return this.detailHealth !== null ? this.detailHealth.device : '';
  }

  private attrTitle(a: SmartAttribute): string {
    return (a.id !== null ? a.id.toString() + ' ' : '') + a.name;
  }

  private attrSub(a: SmartAttribute): string {
    return this.t('storageAttrValue') + ': ' + (a.value !== null ? a.value.toString() : '–') +
      ' · ' + this.t('storageAttrWorst') + ': ' + (a.worst !== null ? a.worst.toString() : '–') +
      ' · ' + this.t('storageAttrThresh') + ': ' + (a.thresh !== null ? a.thresh.toString() : '–');
  }

  private diskTitle(disk: BlockDevice): string {
    return (disk.model !== null && disk.model.length > 0 ? disk.model : disk.name) + ' · ' + this.humanBytes(disk.size);
  }

  private diskSub(disk: BlockDevice): string {
    const parts: string[] = [];
    parts.push(disk.path);
    if (disk.transport !== null) {
      parts.push(disk.transport.toUpperCase());
    }
    parts.push(disk.rotational ? 'HDD' : 'SSD');
    if (disk.serial !== null) {
      parts.push(disk.serial);
    }
    return parts.join(' · ');
  }

  private openedChild(volume: BlockDevice): BlockDevice | null {
    if (volume.fstype !== 'crypto_LUKS') {
      return null;
    }
    for (const c of volume.children) {
      if (c.kind === 'crypt') {
        return c;
      }
    }
    return null;
  }

  private volumeFacts(volume: BlockDevice): string {
    const parts: string[] = [];
    if (volume.fstype === 'crypto_LUKS') {
      parts.push(this.t('storageEncrypted'));
      if (this.openedChild(volume) === null) {
        parts.push(this.t('storageLocked'));
      }
    } else {
      if (volume.fstype !== null) {
        parts.push(volume.fstype);
      }
      if (volume.label !== null) {
        parts.push(volume.label);
      }
      if (volume.mounted && volume.mountpoints.length > 0) {
        parts.push(volume.mountpoints.join(', '));
      }
    }
    return parts.length === 0 ? this.t('storageNoFilesystem') : parts.join(' · ');
  }

  private volumeBadge(volume: BlockDevice): string {
    if (this.isSystemPath(volume.path) || this.busyCode(volume.path) === 'systemPartition') {
      return this.t('storageBusySystem');
    }
    const code: string = this.busyCode(volume.path);
    return code.length > 0 ? this.busyTextOf(volume.path) : '';
  }

  private memberStatus(m: MdMember): string {
    if (m.faulty) {
      return this.t('storageFaulty');
    }
    if (m.spare) {
      return this.t('storageSpare');
    }
    return this.t('storageActive');
  }

  private raidBadge(array: MdArray): string {
    if (array.state !== 'active') {
      return array.state;
    }
    return array.degraded() ? this.t('storageDegraded') : this.t('storageHealthy');
  }

  private raidBadgeColor(array: MdArray): string {
    if (array.state === 'active' && !array.degraded()) {
      return ThemeColor.token('tertiary');
    }
    if (array.state === 'active') {
      return ThemeColor.token('tertiary');
    }
    return ThemeColor.token('onSurfaceVariant');
  }

  private syncPermille(array: MdArray): number {
    return array.sync !== null ? array.sync.permille : 0;
  }

  private syncPercentText(array: MdArray): string {
    const pm: number = this.syncPermille(array);
    return (pm / 10).toFixed(1) + '%';
  }

  private poolSub(pool: Pool): string {
    return this.t('storageUsage')
      .replace('{0}', this.humanBytes(pool.allocated))
      .replace('{1}', this.humanBytes(pool.size)) +
      ' · ' + this.t('storageFree').replace('{0}', this.humanBytes(pool.free));
  }

  private poolHealthColor(pool: Pool): string {
    return pool.health === 'ONLINE' ? ThemeColor.token('tertiary') : ThemeColor.token('error');
  }

  private vdevSub(vdev: Vdev): string {
    const parts: string[] = [];
    if (vdev.section !== null) {
      parts.push(vdev.section);
    }
    parts.push(vdev.state);
    if (vdev.errors > 0) {
      parts.push(this.t('storageErrors').replace('{0}', vdev.errors.toString()));
    }
    return parts.join(' · ');
  }

  private vdevIndent(vdev: Vdev): number {
    return (vdev.depth + (vdev.section !== null ? 1 : 0)) * 14;
  }

  private fsOptions(): string[] {
    const out: string[] = [];
    for (const fs of FILESYSTEMS) {
      if (this.hasTool('mkfs.' + fs)) {
        out.push(fs);
      }
    }
    return out;
  }

  private lastTestText(path: string): string {
    const st: SelfTest | null = this.lastTestOf(path);
    return st !== null ? this.testText(st) : '';
  }

  private firstMountpoint(volume: BlockDevice): string {
    return volume.mountpoints.length > 0 ? volume.mountpoints[0] : '';
  }

  private canUnmount(volume: BlockDevice): boolean {
    return volume.mountpoints.length > 0 && volume.mounted && !this.isSystemPath(volume.path) &&
      this.busyCode(volume.path) !== 'systemPartition';
  }

  private canMount(volume: BlockDevice): boolean {
    return this.busyCode(volume.path).length === 0 && volume.mountable;
  }

  private volumeChain(volume: BlockDevice): BlockDevice[] {
    const out: BlockDevice[] = [volume];
    const child: BlockDevice | null = this.openedChild(volume);
    if (child !== null) {
      out.push(child);
    }
    return out;
  }

  private hasCryptChild(volume: BlockDevice): boolean {
    return this.openedChild(volume) !== null;
  }

  private arrayVolumes(name: string): BlockDevice[] {
    const d: BlockDevice | null = this.arrayDevice(name);
    return d !== null ? [d] : [];
  }

  private syncActionOf(array: MdArray): string {
    return array.sync !== null ? array.sync.action : '';
  }

  private poolScanText(pool: Pool): string {
    return pool.scan !== null ? pool.scan : '';
  }

  private vdevCan(pool: Pool, index: number, which: string): boolean {
    const acts: VdevActions = vdevActions(pool.vdevs, index);
    if (which === 'online') {
      return acts.online;
    }
    if (which === 'replace') {
      return acts.replace;
    }
    if (which === 'attach') {
      return acts.attach;
    }
    return acts.remove;
  }

  private createChoices(): string[] {
    const out: string[] = [];
    if (this.createMode === 'raid') {
      for (const c of this.raidLevelChoices()) {
        out.push(c.value.toString());
      }
    } else {
      for (const c of this.poolLayoutChoices()) {
        out.push(c.value);
      }
    }
    return out;
  }

  private createChoiceLabel(value: string): string {
    return this.createMode === 'raid' ? 'RAID ' + value : value;
  }

  private runSmartTest(path: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'smartTest';
    a.device = path;
    a.long = false;
    this.askRun(a, this.t('storageSmartTest'),
      this.t('storageSmartTestBody').replace('{0}', path), '');
  }

  private runLongTest(path: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'smartTest';
    a.device = path;
    a.long = true;
    this.askRun(a, this.t('storageLongTest'),
      this.t('storageSmartLongTestBody').replace('{0}', path), '');
  }

  private runInitialize(path: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'partition';
    a.device = path;
    this.askRun(a, this.t('storageInitialize'),
      this.t('storageInitializeBody').replace('{0}', path), path);
  }

  private runLock(path: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'lock';
    a.device = path;
    this.askRun(a, this.t('storageLock'),
      this.t('storageLockBody').replace('{0}', path), '');
  }

  private runUnmount(mountpoint: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'unmount';
    a.mountpoint = mountpoint;
    this.askRun(a, this.t('storageUnmount'),
      this.t('storageUnmountBody').replace('{0}', mountpoint), '');
  }

  private runGrowPartition(path: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'growPartition';
    a.device = path;
    this.askRun(a, this.t('storageGrowPartition'),
      this.t('storageGrowPartitionBody').replace('{0}', path), '');
  }

  private runExpand(path: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'expandFilesystem';
    a.device = path;
    this.askRun(a, this.t('storageExpand'),
      this.t('storageExpandBody').replace('{0}', path), '');
  }

  private runRemoveMember(arrayName: string, device: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'removeFromRaid';
    a.array = arrayName;
    a.device = device;
    this.askRun(a, this.t('storageRemoveMember'),
      this.t('storageRemoveMemberBody').replace('{0}', arrayName).replace('{1}', device),
      this.shortName(device));
  }

  private runDeleteRaid(arrayName: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'deleteRaid';
    a.array = arrayName;
    this.askRun(a, this.t('storageDeleteRaid'),
      this.t('storageDeleteRaidBody').replace('{0}', arrayName), arrayName);
  }

  private runScrub(poolName: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'scrubPool';
    a.name = poolName;
    this.askRun(a, this.t('storageScrub'),
      this.t('storageScrubBody').replace('{0}', poolName), '');
  }

  private runDestroyPool(poolName: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'destroyPool';
    a.name = poolName;
    this.askRun(a, this.t('storageDestroyPool'),
      this.t('storageDestroyPoolBody').replace('{0}', poolName), poolName);
  }

  private runPoolOnline(poolName: string, device: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'onlineInPool';
    a.name = poolName;
    a.device = device;
    this.askRun(a, this.t('storageOnline'),
      this.t('storageOnlineBody').replace('{0}', device).replace('{1}', poolName), '');
  }

  private runPoolRemove(poolName: string, device: string): void {
    const a: StorageAction = new StorageAction();
    a.kind = 'removeFromPool';
    a.name = poolName;
    a.device = device;
    this.askRun(a, this.t('storageRemoveDevice'),
      this.t('storageRemoveDeviceBody').replace('{0}', device).replace('{1}', poolName), '');
  }

  private openFormat(volume: BlockDevice): void {
    const opts: string[] = this.fsOptions();
    if (opts.length === 0) {
      return;
    }
    this.sheetDevice = volume.path;
    this.fmtFs = opts[0];
    this.fmtLabel = '';
    this.fmtEncrypt = false;
    this.fmtKey = '';
    this.fmtKey2 = '';
    this.sheet = 'format';
  }

  private submitFormat(): void {
    const device: string = this.sheetDevice;
    const label: string = this.fmtLabel.trim();
    const encrypt: boolean = this.fmtEncrypt && this.hasTool('cryptsetup');
    if (encrypt && (this.fmtKey.trim().length === 0 || this.fmtKey !== this.fmtKey2)) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('storagePassphrasesDiffer') });
      return;
    }
    const key: string = this.fmtKey;
    const a: StorageAction = new StorageAction();
    a.kind = 'format';
    a.device = device;
    a.fstype = this.fmtFs;
    a.label = label.length > 0 ? label : null;
    a.encrypt = encrypt;
    this.closeSheet();
    this.pendingPassphrase = encrypt ? key : null;
    this.askRun(a, this.t('storageFormat'),
      this.t('storageFormatBody').replace('{0}', device), device);
  }

  private openMount(volume: BlockDevice): void {
    const raw: string = volume.label !== null && volume.label.length > 0 ? volume.label : volume.name;
    let cleaned: string = '';
    for (let i: number = 0; i < raw.length; i++) {
      const ch: string = raw.charAt(i);
      const ok: boolean = (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') ||
        (ch >= '0' && ch <= '9') || ch === '_' || ch === '.' || ch === '-';
      cleaned += ok ? ch : '-';
    }
    this.sheetDevice = volume.path;
    this.mntPoint = '/mnt/' + cleaned;
    this.mntPersist = true;
    this.mntOwn = true;
    this.sheet = 'mount';
  }

  private submitMount(): void {
    const device: string = this.sheetDevice;
    const mp: string = this.mntPoint.trim();
    if (mp.length < 2 || !mp.startsWith('/')) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('storageInvalidMountpoint') });
      return;
    }
    const a: StorageAction = new StorageAction();
    a.kind = 'mount';
    a.device = device;
    a.mountpoint = mp;
    a.persist = this.mntPersist;
    a.own = this.mntOwn;
    this.closeSheet();
    this.askRun(a, this.t('storageMount'),
      this.t('storageMountBody').replace('{0}', device).replace('{1}', mp), '');
  }

  private openUnlock(device: string): void {
    this.sheetDevice = device;
    this.ulKey = '';
    this.sheet = 'unlock';
  }

  private submitUnlock(): void {
    const device: string = this.sheetDevice;
    const key: string = this.ulKey;
    const a: StorageAction = new StorageAction();
    a.kind = 'unlock';
    a.device = device;
    this.closeSheet();
    this.pendingPassphrase = key;
    this.askRun(a, this.t('storageUnlock'),
      this.t('storageUnlockBody').replace('{0}', device), '');
  }

  private openCreateRaid(): void {
    const view: StorageView | null = this.view;
    if (view === null) {
      return;
    }
    this.createMode = 'raid';
    this.createName = view.next_md;
    this.createLayout = '1';
    this.createSelected = [];
    this.sheet = 'create';
  }

  private openCreatePool(): void {
    this.createMode = 'pool';
    this.createName = 'tank';
    this.createLayout = 'mirror';
    this.createSelected = [];
    this.sheet = 'create';
  }

  private openCreateAddToPool(poolName: string): void {
    this.createMode = 'addPool';
    this.createName = poolName;
    this.createLayout = 'mirror';
    this.createSelected = [];
    this.sheet = 'create';
  }

  private submitCreate(): void {
    const mode: string = this.createMode;
    const name: string = this.createName.trim();
    const layout: string = this.createLayout;
    const devices: string[] = this.createSelected.slice();
    if (name.length === 0 || devices.length < this.createMinimum()) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('storageTooFewDevices') });
      return;
    }
    const a: StorageAction = new StorageAction();
    a.name = name;
    a.layout = layout;
    a.devices = devices;
    if (mode === 'raid') {
      a.kind = 'createRaid';
      a.level = Number(layout);
      this.closeSheet();
      this.askRun(a, this.t('storageCreateRaid'),
        this.t('storageCreateRaidBody').replace('{0}', devices.join(', '))
          .replace('{1}', layout).replace('{2}', name), name);
      return;
    }
    if (mode === 'pool') {
      a.kind = 'createPool';
      this.closeSheet();
      this.askRun(a, this.t('storageCreatePool'),
        this.t('storageCreatePoolBody').replace('{0}', devices.join(', '))
          .replace('{1}', layout).replace('{2}', name), name);
      return;
    }
    a.kind = 'addToPool';
    this.closeSheet();
    this.askRun(a, this.t('storageAddToPool'),
      this.t('storageAddToPoolBody').replace('{0}', devices.join(', '))
        .replace('{1}', layout).replace('{2}', name), name);
  }

  private openChoose(purpose: string, title: string, target: string, poolName: string): void {
    const free: BlockDevice[] = this.freeDevices();
    if (free.length === 0) {
      return;
    }
    this.choosePurpose = purpose;
    this.chooseTitle = title;
    this.chooseTarget = target;
    this.choosePool = poolName;
    this.choosePath = free[0].path;
    this.sheet = 'choose';
  }

  private submitChoose(): void {
    const purpose: string = this.choosePurpose;
    const path: string = this.choosePath;
    const target: string = this.chooseTarget;
    const pool: string = this.choosePool;
    const a: StorageAction = new StorageAction();
    if (purpose === 'addRaid') {
      a.kind = 'addToRaid';
      a.array = target;
      a.device = path;
      this.closeSheet();
      this.askRun(a, this.t('storageAddMember'),
        this.t('storageAddMemberBody').replace('{0}', target).replace('{1}', path), path);
      return;
    }
    if (purpose === 'growRaid') {
      a.kind = 'growRaid';
      a.array = target;
      a.device = path;
      this.closeSheet();
      this.askRun(a, this.t('storageGrowRaid'),
        this.t('storageGrowRaidBody').replace('{0}', target).replace('{1}', path), path);
      return;
    }
    if (purpose === 'addSpare') {
      a.kind = 'addSpare';
      a.name = pool;
      a.devices = [path];
      this.closeSheet();
      this.askRun(a, this.t('storageAddSpare'),
        this.t('storageAddSpareBody').replace('{0}', path).replace('{1}', pool), path);
      return;
    }
    if (purpose === 'replace') {
      a.kind = 'replaceInPool';
      a.name = pool;
      a.old = target;
      a.newDevice = path;
      this.closeSheet();
      this.askRun(a, this.t('storageReplace'),
        this.t('storageReplaceBody').replace('{0}', pool).replace('{1}', target).replace('{2}', path), path);
      return;
    }
    if (purpose === 'attach') {
      a.kind = 'attachToPool';
      a.name = pool;
      a.existing = target;
      a.newDevice = path;
      this.closeSheet();
      this.askRun(a, this.t('storageAttach'),
        this.t('storageAttachBody').replace('{0}', target).replace('{1}', path), path);
    }
  }

  private openHealthDetailOf(path: string): void {
    const h: DiskHealth | null = this.healthOfPath(path);
    if (h === null) {
      return;
    }
    this.detailHealth = h;
    this.sheet = 'health';
  }

  private runDetailLongTest(): void {
    const device: string = this.healthDeviceName();
    this.closeSheet();
    this.runLongTest(device);
  }

  private sheetTitle(): string {
    if (this.sheet === 'format') {
      return this.t('storageFormat');
    }
    if (this.sheet === 'mount') {
      return this.t('storageMount');
    }
    if (this.sheet === 'unlock') {
      return this.t('storageUnlock');
    }
    if (this.sheet === 'choose') {
      return this.chooseTitle;
    }
    if (this.sheet === 'health') {
      return this.t('storageDetails');
    }
    if (this.createMode === 'raid') {
      return this.t('storageCreateRaid');
    }
    if (this.createMode === 'pool') {
      return this.t('storageCreatePool');
    }
    return this.t('storageAddToPool');
  }

  private submitSheet(): void {
    if (this.sheet === 'format') {
      this.submitFormat();
      return;
    }
    if (this.sheet === 'mount') {
      this.submitMount();
      return;
    }
    if (this.sheet === 'unlock') {
      this.submitUnlock();
      return;
    }
    if (this.sheet === 'create') {
      this.submitCreate();
      return;
    }
    if (this.sheet === 'choose') {
      this.submitChoose();
      return;
    }
    this.closeSheet();
  }

  private closeSheet(): void {
    this.sheet = '';
    this.pendingPassphrase = null;
    this.detailHealth = null;
  }

  build() {
    Stack() {
      Column() {
        if (this.loading) {
          Column() {
            LoadingProgress()
              .width(28)
              .height(28)
            Text(this.t('loading'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 6 })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.errorText.length > 0 && this.view === null) {
          Scroll() {
            Column() {
              Row() {
                ThemeIcon({ iconKey: 'nav.info', iconSize: 28, iconColor: ThemeColor.token('onSurfaceVariant') })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .margin({ bottom: 10 })
              if (this.errorText === this.t('storageLinuxOnly')) {
                Text(this.t('storageLinuxOnly'))
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColor.token('onSurface'))
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .margin({ bottom: 6 })
              }
              Text(this.errorText)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontColor(ThemeColor.token('error'))
                .width('100%')
                .padding(12)
                .backgroundColor(ThemeColor.token('surfaceContainerLow'))
                .borderRadius(12)
              Row() {
                this.chip(this.t('retry'), false, (): void => { this.reload(true); })
              }
              .margin({ top: 10 })
            }
            .width('100%')
            .padding(14)
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Column() {
            this.tabBar()
            if (this.busy) {
              Progress({ value: 0, total: 100, type: ProgressType.Linear })
                .color(ThemeColor.token('primary'))
                .height(2)
                .width('100%')
            }
            Scroll() {
              Column() {
                if (this.tab === 'disks') {
                  this.disksBody()
                } else if (this.tab === 'raid') {
                  this.raidBody()
                } else {
                  this.zfsBody()
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, bottom: 20 })
              .alignItems(HorizontalAlign.Start)
            }
            .layoutWeight(1)
            .width('100%')
            .scrollBar(BarState.Auto)
          }
          .width('100%')
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')

      if (this.sheet.length > 0) {
        this.sheetOverlay()
      }

      if (this.pendingAction !== null) {
        this.confirmOverlay()
      }

      SudoAsk({
        show: this.sudoAsk, refused: this.sudoRefused,
        onOk: (password: string): void => { this.onSudoOk(password); },
        onCancel: (): void => { this.onSudoCancel(); }
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  tabBar() {
    Row({ space: 6 }) {
      this.tabChip('storageDisks', 'disks')
      this.tabChip('storageRaid', 'raid')
      this.tabChip('storagePools', 'zfs')
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10 })
    .margin({ bottom: 4 })
  }

  @Builder
  tabChip(key: string, value: string) {
    Text(this.t(key))
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(12)
      .fontWeight(this.tab === value ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.tab === value ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant'))
      .backgroundColor(this.tab === value ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainerLow'))
      .padding({ top: 7, bottom: 7 })
      .borderRadius(12)
      .layoutWeight(1)
      .textAlign(TextAlign.Center)
      .onClick((): void => { this.tab = value; })
  }

  @Builder
  disksBody() {
    Row() {
      Text(this.t('storageDisks'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .layoutWeight(1)
      Row({ space: 3 }) {
        Text(this.t('storageHealthRead'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(this.healthLocked ? ThemeColor.token('tertiary') : ThemeColor.token('primary'))
          .onClick((): void => { this.readHealth(true); })
        if (this.healthLocked) {
          ThemeIcon({ iconKey: 'nav.lock', iconSize: 12, iconColor: ThemeColor.token('error') })
        }
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .margin({ top: 8, bottom: 4 })

    if (this.disksList().length === 0) {
      this.emptyHintIcon('nav.disk', this.t('storageNoDisks'))
    } else {
      ForEach(this.disksList(), (disk: BlockDevice) => {
        this.diskCard(disk)
      }, (disk: BlockDevice) => disk.path)
    }
  }

  @Builder
  raidBody() {
    if (!this.hasTool('mdadm')) {
      this.notice(this.t('storageNoMdadm'))
    }
    if (this.hasTool('mdadm')) {
      Button(this.t('storageCreateRaid'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('primary'))
        .backgroundColor(ThemeColor.token('primaryContainer'))
        .height(34)
        .width('100%')
        .margin({ top: 8 })
        .onClick((): void => { this.openCreateRaid(); })
    }
    if (this.arraysList().length === 0) {
      this.emptyHintIcon('nav.disk', this.t('storageNoArrays'))
    } else {
      ForEach(this.arraysList(), (array: MdArray) => {
        this.raidCard(array)
      }, (array: MdArray) => array.name)
    }
  }

  @Builder
  zfsBody() {
    if (!this.hasTool('zpool')) {
      this.notice(this.t('storageNoZfs'))
    }
    if (this.hasTool('zpool')) {
      Button(this.t('storageCreatePool'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('primary'))
        .backgroundColor(ThemeColor.token('primaryContainer'))
        .height(34)
        .width('100%')
        .margin({ top: 8 })
        .onClick((): void => { this.openCreatePool(); })
    }
    if (this.poolsList().length === 0) {
      this.emptyHintIcon('nav.disk', this.t('storageNoPools'))
    } else {
      ForEach(this.poolsList(), (pool: Pool) => {
        this.poolCard(pool)
      }, (pool: Pool) => pool.name)
    }
  }

  @Builder
  diskCard(disk: BlockDevice) {
    Column() {
      Row() {
        Column() {
          Text(this.diskTitle(disk))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
          Text(this.diskSub(disk))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column() {
          if (this.busyCode(disk.path).length > 0) {
            this.badge(this.busyTextOf(disk.path), ThemeColor.token('onSurfaceVariant'))
          }
          if (this.healthOfPath(disk.path) !== null) {
            this.badge(this.healthTextOf(disk.path), this.healthColorOf(disk.path))
          }
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      ForEach(this.volumesOf(disk), (volume: BlockDevice) => {
        this.volumeRow(volume)
      }, (volume: BlockDevice) => volume.path)

      if (this.healthSupported(disk.path)) {
        Row() {
          Column() {
            Text(this.healthFactsOf(disk.path))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
            if (this.lastTestText(disk.path).length > 0) {
              Text(this.lastTestText(disk.path))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ top: 2 })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Text(this.t('storageDetails'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('primary'))
            .onClick((): void => { this.openHealthDetailOf(disk.path); })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 4 })
      }

      Row() {
        if (this.healthSupported(disk.path)) {
          Text(this.t('storageSmartTest'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('primary'))
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .borderRadius(12)
            .margin({ left: 6 })
            .enabled(!this.healthTesting(disk.path))
            .onClick((): void => { this.runSmartTest(disk.path); })
        }
        if (this.busyCode(disk.path).length === 0 && this.hasTool('sfdisk')) {
          this.miniBtn(this.t('storageInitialize'), (): void => { this.runInitialize(disk.path); })
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: 6 })
    }
    .padding(12)
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ top: 10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  volumeRow(volume: BlockDevice) {
    ForEach(this.volumeChain(volume), (v: BlockDevice) => {
      this.volumeLine(v)
    }, (v: BlockDevice) => v.path)
  }

  @Builder
  volumeLine(volume: BlockDevice) {
    Column() {
      Row() {
        Column() {
          Text(volume.path)
            .fontFamily('monospace')
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurface'))
          Text(this.volumeFacts(volume))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.volumeBadge(volume).length > 0) {
          this.badge(this.volumeBadge(volume), ThemeColor.token('onSurfaceVariant'))
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row() {
        if (this.hasCryptChild(volume)) {
          this.miniBtn(this.t('storageLock'), (): void => { this.runLock(volume.path); })
        } else if (volume.fstype === 'crypto_LUKS' && this.hasTool('cryptsetup')) {
          this.miniBtn(this.t('storageUnlock'), (): void => { this.openUnlock(volume.path); })
        }
        if (this.growablePart(volume.path) && this.hasTool('sfdisk')) {
          this.miniBtn(this.t('storageGrowPartition'), (): void => { this.runGrowPartition(volume.path); })
        }
        if (this.canUnmount(volume)) {
          this.miniBtn(this.t('storageUnmount'), (): void => { this.runUnmount(this.firstMountpoint(volume)); })
        } else if (this.canMount(volume)) {
          this.miniBtn(this.t('storageMount'), (): void => { this.openMount(volume); })
        }
        if (volume.expandable) {
          this.miniBtn(this.t('storageExpand'), (): void => { this.runExpand(volume.path); })
        }
        if (this.busyCode(volume.path).length === 0) {
          this.miniBtn(this.t('storageFormat'), (): void => { this.openFormat(volume); })
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: 4 })

      Divider()
        .strokeWidth(1)
        .color(ThemeColor.token('outline'))
        .margin({ top: 8 })
    }
    .width('100%')
    .margin({ top: 8 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  raidCard(array: MdArray) {
    Column() {
      Row() {
        Column() {
          Text('/dev/' + array.name + ' · ' + (array.level !== null ? array.level : array.state))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
          Text(this.t('storageState') + ': ' + array.state)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        this.badge(this.raidBadge(array), this.raidBadgeColor(array))
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      ForEach(this.arrayVolumes(array.name), (v: BlockDevice) => {
        this.volumeRow(v)
      }, (v: BlockDevice) => v.path)

      if (array.sync !== null) {
        Column() {
          Text(this.t('storageSync').replace('{0}', this.syncActionOf(array)))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
          Progress({ value: this.syncPermille(array), total: 1000, type: ProgressType.Linear })
            .color(ThemeColor.token('primary'))
            .height(4)
            .width('100%')
            .margin({ top: 4 })
          Text(this.syncPercentText(array))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 2 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 6 })
      }

      ForEach(array.members, (m: MdMember) => {
        Row() {
          Column() {
            Text('/dev/' + m.name)
              .fontFamily('monospace')
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurface'))
            Text(this.memberStatus(m))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 2 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          this.miniBtn(this.t('storageRemoveMember'), (): void => {
            this.runRemoveMember(array.name, '/dev/' + m.name);
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 6 })
      }, (m: MdMember) => m.name)

      Row() {
        this.miniBtn(this.t('storageDeleteRaid'), (): void => { this.runDeleteRaid(array.name); })
        if (array.growable) {
          this.miniBtn(this.t('storageGrowRaid'), (): void => {
            this.openChoose('growRaid', this.t('storageGrowRaid'), array.name, '');
          })
        }
        this.miniBtn(this.t('storageAddMember'), (): void => {
          this.openChoose('addRaid', this.t('storageAddMember'), array.name, '');
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: 8 })
    }
    .padding(12)
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ top: 10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  poolCard(pool: Pool) {
    Column() {
      Row() {
        Column() {
          Text(pool.name + ' · ' + this.humanBytes(pool.size))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
          Text(this.poolSub(pool))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        this.badge(pool.health, this.poolHealthColor(pool))
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (this.poolScanText(pool).length > 0) {
        Row() {
          Text(this.t('storageScan'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
          Text(this.poolScanText(pool))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurface'))
            .margin({ left: 6 })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .margin({ top: 4 })
      }

      ForEach(pool.vdevs, (vdev: Vdev, index: number) => {
        this.vdevRow(pool, vdev, index)
      }, (vdev: Vdev) => vdev.name)

      Row() {
        this.miniBtn(this.t('storageDestroyPool'), (): void => { this.runDestroyPool(pool.name); })
        this.miniBtn(this.t('storageAddSpare'), (): void => {
          this.openChoose('addSpare', this.t('storageAddSpare'), pool.name, pool.name);
        })
        this.miniBtn(this.t('storageAddToPool'), (): void => { this.openCreateAddToPool(pool.name); })
        this.miniBtn(this.t('storageScrub'), (): void => { this.runScrub(pool.name); })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: 8 })
    }
    .padding(12)
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ top: 10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  vdevRow(pool: Pool, vdev: Vdev, index: number) {
    Row() {
      Column() {
        Text(vdev.name)
          .fontFamily('monospace')
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurface'))
        Text(this.vdevSub(vdev))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(10)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: this.vdevIndent(vdev) })

      Row() {
        if (this.vdevCan(pool, index, 'online')) {
          this.miniBtn(this.t('storageOnline'), (): void => { this.runPoolOnline(pool.name, vdev.name); })
        }
        if (this.vdevCan(pool, index, 'replace')) {
          this.miniBtn(this.t('storageReplace'), (): void => {
            this.openChoose('replace', this.t('storageReplace'), vdev.name, pool.name);
          })
        }
        if (this.vdevCan(pool, index, 'attach')) {
          this.miniBtn(this.t('storageAttach'), (): void => {
            this.openChoose('attach', this.t('storageAttach'), vdev.name, pool.name);
          })
        }
        if (this.vdevCan(pool, index, 'remove')) {
          this.miniBtn(this.t('storageRemoveDevice'), (): void => { this.runPoolRemove(pool.name, vdev.name); })
        }
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .margin({ top: 6 })
  }

  @Builder
  sheetOverlay() {
    Column() {
      Column() {
        Text(this.sheetTitle())
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')

        Scroll() {
          Column() {
            if (this.sheet === 'format') {
              this.formatSheet()
            } else if (this.sheet === 'mount') {
              this.mountSheet()
            } else if (this.sheet === 'unlock') {
              this.unlockSheet()
            } else if (this.sheet === 'create') {
              this.createSheet()
            } else if (this.sheet === 'choose') {
              this.chooseSheet()
            } else {
              this.healthSheet()
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .constraintSize({ maxHeight: 430 })
        .margin({ top: 10 })
        .width('100%')

        if (this.sheet === 'health') {
          Row() {
            Button(this.t('storageLongTest'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .height(36)
              .layoutWeight(1)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick((): void => { this.runDetailLongTest(); })
            Button(this.t('ok'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .height(36)
              .layoutWeight(1)
              .margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick((): void => { this.closeSheet(); })
          }
          .width('100%')
          .margin({ top: 12 })
        } else {
          Row() {
            Button(this.t('cancel'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .height(36)
              .layoutWeight(1)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick((): void => { this.closeSheet(); })
            Button(this.t('ok'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .height(36)
              .layoutWeight(1)
              .margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick((): void => { this.submitSheet(); })
          }
          .width('100%')
          .margin({ top: 12 })
        }
      }
      .padding(14)
      .backgroundColor(ThemeColor.token('surface'))
      .borderRadius(16)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 20, right: 20 })
    .backgroundColor('rgba(0,0,0,0.45)')
  }

  @Builder
  formatSheet() {
    Column() {
      Text(this.t('storageFormatBody').replace('{0}', this.sheetDevice))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width('100%')

      this.fieldLabel(this.t('storageFilesystem'))
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.fsOptions(), (fs: string) => {
          this.mChip(fs, this.fmtFs === fs, (): void => { this.fmtFs = fs; })
        }, (fs: string) => fs)
      }
      .width('100%')

      this.fieldLabel(this.t('storageLabel'))
      TextInput({ text: this.fmtLabel, placeholder: this.t('storageLabel') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .height(40)
        .width('100%')
        .onChange((v: string) => { this.fmtLabel = v; })

      if (this.hasTool('cryptsetup')) {
        Row() {
          Text(this.t('storageEncrypt'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.fmtEncrypt })
            .onChange((on: boolean) => { this.fmtEncrypt = on; })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 10 })
      }

      if (this.fmtEncrypt) {
        this.fieldLabel(this.t('storagePassphrase'))
        TextInput({ text: this.fmtKey, placeholder: this.t('storagePassphraseHint') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .height(40)
          .width('100%')
          .type(InputType.Password)
          .onChange((v: string) => { this.fmtKey = v; })
        this.fieldLabel(this.t('storagePassphraseAgain'))
        TextInput({ text: this.fmtKey2, placeholder: this.t('storagePassphrase') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .height(40)
          .width('100%')
          .type(InputType.Password)
          .onChange((v: string) => { this.fmtKey2 = v; })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  mountSheet() {
    Column() {
      Text(this.sheetDevice)
        .fontFamily('monospace')
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width('100%')

      this.fieldLabel(this.t('storageMountpoint'))
      TextInput({ text: this.mntPoint, placeholder: '/mnt/…' })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .height(40)
        .width('100%')
        .onChange((v: string) => { this.mntPoint = v; })

      Row() {
        Text(this.t('storageMountPersist'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.mntPersist })
          .onChange((on: boolean) => { this.mntPersist = on; })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 10 })

      Row() {
        Text(this.t('storageMountOwn'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.mntOwn })
          .onChange((on: boolean) => { this.mntOwn = on; })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 10 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  unlockSheet() {
    Column() {
      Text(this.t('storageUnlockBody').replace('{0}', this.sheetDevice))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width('100%')

      this.fieldLabel(this.t('storagePassphrase'))
      TextInput({ text: this.ulKey, placeholder: this.t('storagePassphrase') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .height(40)
        .width('100%')
        .type(InputType.Password)
        .onChange((v: string) => { this.ulKey = v; })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  createSheet() {
    Column() {
      if (this.createMode !== 'addPool') {
        this.fieldLabel(this.t('storageName'))
        TextInput({ text: this.createName, placeholder: this.createMode === 'raid' ? 'md0' : 'tank' })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .height(40)
          .width('100%')
          .onChange((v: string) => { this.createName = v; })
      }

      this.fieldLabel(this.createMode === 'raid' ? this.t('storageLevel') : this.t('storageLayout'))
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.createChoices(), (v: string) => {
          this.mChip(this.createChoiceLabel(v), this.createLayout === v, (): void => { this.createLayout = v; })
        }, (v: string) => v)
      }
      .width('100%')

      Text(this.t('storagePickDevices').replace('{0}', this.createMinimum().toString()))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ top: 10 })

      ForEach(this.freeDevices(), (d: BlockDevice) => {
        Row() {
          if (this.createSelected.indexOf(d.path) >= 0) {
            ThemeIcon({ iconKey: 'nav.check', iconSize: 18, iconColor: ThemeColor.token('primary') })
          } else {
            Circle({ width: 18, height: 18 })
              .fill(Color.Transparent)
              .stroke(ThemeColor.token('outline'))
              .strokeWidth(1)
          }
          Text(d.path + ' · ' + this.humanBytes(d.size))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
            .margin({ left: 8 })
        }
        .width('100%')
        .padding({ top: 6, bottom: 6 })
        .alignItems(VerticalAlign.Center)
        .opacity(this.createSelectable(d.path) ? 1 : 0.4)
        .enabled(this.createSelectable(d.path))
        .onClick((): void => { this.toggleCreateDevice(d.path); })
      }, (d: BlockDevice) => d.path)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  chooseSheet() {
    Column() {
      Text(this.chooseTarget)
        .fontFamily('monospace')
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width('100%')

      ForEach(this.freeDevices(), (d: BlockDevice) => {
        Row() {
          Circle({ width: 18, height: 18 })
            .fill(this.choosePath === d.path ? ThemeColor.token('primary') : Color.Transparent)
            .stroke(this.choosePath === d.path ? ThemeColor.token('primary') : ThemeColor.token('outline'))
            .strokeWidth(1)
          Text(d.path + ' · ' + this.humanBytes(d.size))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
            .margin({ left: 8 })
        }
        .width('100%')
        .padding({ top: 6, bottom: 6 })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => { this.choosePath = d.path; })
      }, (d: BlockDevice) => d.path)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  healthSheet() {
    Column() {
      Text(this.healthDeviceName())
        .fontFamily('monospace')
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width('100%')

      this.fieldLabel(this.t('storageAttributes'))
      if (this.healthAttrs().length === 0) {
        Text(this.t('storageNothingToShow'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 4 })
      } else {
        ForEach(this.healthAttrs(), (a: SmartAttribute) => {
          Row() {
            Column() {
              Text(this.attrTitle(a))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurface'))
              Text(this.attrSub(a))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text(a.raw)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ left: 8 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding({ top: 4, bottom: 4 })
        }, (a: SmartAttribute) => this.attrTitle(a) + '_' + a.raw)
      }

      this.fieldLabel(this.t('storageSelfTests'))
      if (this.healthTests().length === 0) {
        Text(this.t('storageNothingToShow'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 4 })
      } else {
        ForEach(this.healthTests(), (st: SelfTest) => {
          Text(this.testText(st))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurface'))
            .width('100%')
            .padding({ top: 3, bottom: 3 })
        }, (st: SelfTest) => this.testText(st))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  confirmOverlay() {
    Column() {
      Column() {
        Text(this.confirmTitle)
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')

        Text(this.confirmBody)
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 10 })

        if (this.confirmWord.length > 0) {
          Text(this.t('storageTypeToConfirm').replace('{0}', this.confirmWord))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('error'))
            .width('100%')
            .margin({ top: 10 })
          TextInput({ text: this.confirmInput, placeholder: this.confirmWord })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .height(40)
            .width('100%')
            .margin({ top: 6 })
            .onChange((v: string) => { this.confirmInput = v; })
        }

        Row() {
          Button(this.t('cancel'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .height(36)
            .layoutWeight(1)
            .backgroundColor(ThemeColor.token('outline'))
            .onClick((): void => { this.cancelConfirm(); })
          Button(this.t('confirm'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .height(36)
            .layoutWeight(1)
            .margin({ left: 10 })
            .backgroundColor(this.confirmWord.length > 0 ? ThemeColor.token('error') : ThemeColor.token('primary'))
            .onClick((): void => { this.confirmPending(); })
        }
        .width('100%')
        .margin({ top: 12 })
      }
      .padding(14)
      .backgroundColor(ThemeColor.token('surface'))
      .borderRadius(16)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 20, right: 20 })
    .backgroundColor('rgba(0,0,0,0.45)')
  }

  @Builder
  chip(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .onClick(action)
  }

  @Builder
  mChip(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .margin({ right: 6, bottom: 6 })
      .onClick(action)
  }

  @Builder
  miniBtn(label: string, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(ThemeColor.token('primary'))
      .backgroundColor(ThemeColor.token('surfaceContainer'))
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(12)
      .margin({ left: 6 })
      .onClick(action)
  }

  @Builder
  badge(text: string, color: string) {
    Text(text)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(10)
      .fontColor(color)
      .backgroundColor(ThemeColor.token('surfaceContainer'))
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .borderRadius(10)
      .margin({ left: 6, bottom: 4 })
  }

  @Builder
  fieldLabel(text: string) {
    Text(text)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width('100%')
      .margin({ top: 10 })
  }

  @Builder
  emptyHintIcon(iconKey: string, text: string) {
    Column() {
      ThemeIcon({ iconKey: iconKey, iconSize: 30, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(text)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ top: 6 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .margin({ top: 50, bottom: 30 })
  }

  @Builder
  notice(text: string) {
    Row({ space: 6 }) {
      ThemeIcon({ iconKey: 'nav.info', iconSize: 14, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(text)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('tertiary'))
        .layoutWeight(1)
    }
    .alignItems(VerticalAlign.Center)
    .padding(10)
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ top: 8 })
  }
}
