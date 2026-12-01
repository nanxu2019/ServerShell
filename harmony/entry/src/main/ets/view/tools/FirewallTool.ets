import { AppFont } from '../../service/AppFont';
import { AppStore, ServerInfo } from '../../store/AppStore';
import { ServerStatusService } from '../../service/ServerStatusService';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { Sudo } from '../../service/Sudo';
import { ThemeIcon } from '../ThemeIcon';
import { SudoAsk } from '../SudoAsk';
import { FwAccess, FwEffect, FwPlan, FwProbe, FwdChange, FwdPort, FwdRichRule, FwdSnapshot, FwdZone,
  UfwApp, UfwChange, UfwRule, UfwRuleDraft, UfwSnapshot,
  buildFwdPlan, buildUfwPlan, fwdDrifted, fwdFindZone, fwdParse, fwdReadScript, fwdShutByReload,
  fwdZones, FWD_RELOAD, fwScript,
  parseProbe, planScriptCommands, probeScript, toB64, ufwParse, ufwReadScript } from '../../service/FwLogic';

@Component
export struct FirewallTool {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop serverId: number = -1;
  @Prop @Watch('onExternalRefresh') refreshTick: number = 0;
  @State loading: boolean = true;
  @State errorText: string = '';
  @State kind: string = '';
  @State kindSwitchable: boolean = false;
  @State probeUfwOn: boolean | null = null;
  @State probeFwdOn: boolean | null = null;
  @State isRoot: boolean = true;
  @State ufw: UfwSnapshot | null = null;
  @State fwd: FwdSnapshot | null = null;
  @State busy: boolean = false;
  @State plan: FwPlan | null = null;
  @State planMessage: string = '';
  @State planKeepOpen: boolean = false;
  @State countdown: number = 0;
  @State showEditor: boolean = false;
  @State edAction: string = 'allow';
  @State edDirection: string = 'in';
  @State edRouted: boolean = false;
  @State edProtocol: string = '';
  @State edPort: string = '';
  @State edSourcePort: string = '';
  @State edApp: string = '';
  @State edFrom: string = '';
  @State edTo: string = '';
  @State edIfaceIn: string = '';
  @State edIfaceOut: string = '';
  @State edLog: string = '';
  @State edComment: string = '';
  @State edPrepend: boolean = false;
  @State zoneOpen: string = '';
  @State addKind: string = 'port';
  @State addValue: string = '';
  @State ifaceValue: string = '';
  @State sudoAsk: boolean = false;
  @State sudoRefused: boolean = false;
  @State servicePick: boolean = false;
  @State servicePickZone: string = '';
  @State serviceQuery: string = '';

  private ssh: FwAccess | null = null;
  private timerId: number = -1;
  private sudoResolve: ((password: string | null) => void) | null = null;

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.reload();
  }

  aboutToDisappear(): void {
    this.stopCountdown();
  }

  onExternalRefresh(): void {
    this.reload();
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

  private async reload(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.loading = true;
    this.errorText = '';
    const server = await this.findServer();
    if (server === null) {
      this.errorText = this.t('serverNotFound');
      this.loading = false;
      return;
    }
    const probeOut: string = await ServerStatusService.runCommand(server,
      "echo '" + toB64(probeScript()) + "' | base64 -d | sh");
    if (probeOut.trim().length === 0) {
      this.kind = '';
      this.kindSwitchable = false;
      this.probeUfwOn = null;
      this.probeFwdOn = null;
      this.errorText = this.t('fwProbeFailed');
      this.loading = false;
      return;
    }
    const probe: FwProbe = parseProbe(probeOut);
    this.isRoot = probe.root;
    this.ssh = probe.ssh;
    this.probeUfwOn = probe.ufwOn;
    this.probeFwdOn = probe.fwdOn;
    if (probe.preferred.length === 0) {
      this.kind = '';
      this.kindSwitchable = false;
      this.loading = false;
      return;
    }
    this.kind = probe.preferred;
    this.kindSwitchable = probe.ufwOn !== null && probe.fwdOn !== null;
    await this.readKind(server, this.kind);
    this.loading = false;
  }

  private async readKind(server: ServerInfo, kind: string): Promise<void> {
    if (kind === 'ufw') {
      this.fwd = null;
      const out: string = await this.runRootScript(server, ufwReadScript());
      const parsed: UfwSnapshot | string = ufwParse(out);
      if (parsed instanceof UfwSnapshot) {
        this.ufw = parsed;
      } else {
        this.ufw = null;
        this.errorText = this.t('fwReadFailed') + '\n' + parsed;
      }
    } else {
      this.ufw = null;
      const out: string = await this.runRootScript(server, fwdReadScript());
      const parsed: FwdSnapshot | string = fwdParse(out);
      if (parsed instanceof FwdSnapshot) {
        this.fwd = parsed;
      } else {
        this.fwd = null;
        this.errorText = this.t('fwReadFailed') + '\n' + parsed;
      }
    }
  }

  private async switchKind(k: string): Promise<void> {
    if (k === this.kind || this.busy) {
      return;
    }
    this.kind = k;
    this.zoneOpen = '';
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.loading = true;
    await this.readKind(server, k);
    this.loading = false;
  }

  private async runRootScript(server: ServerInfo, script: string): Promise<string> {
    const saved: string | null = server.sudoPwd !== undefined && server.sudoPwd.length > 0 ? server.sudoPwd : null;
    const known: string | null = Sudo.known(this.serverId, saved);
    const out: string = await ServerStatusService.runCommand(server, Sudo.rootCommand(script, this.isRoot, known));
    if (this.isRoot || !Sudo.looksRejected(out)) {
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
    const retry: string = await ServerStatusService.runCommand(server, Sudo.rootCommand(script, this.isRoot, password));
    if (Sudo.looksRejected(retry)) {
      Sudo.forget(this.serverId);
    }
    return retry;
  }

  private askSudoPassword(refused: boolean): Promise<string | null> {
    return new Promise<string | null>((resolve: (password: string | null) => void) => {
      this.sudoRefused = refused;
      this.sudoResolve = resolve;
      this.sudoAsk = true;
    });
  }

  private onSudoOk(password: string): void {
    this.sudoAsk = false;
    const resolve: ((password: string | null) => void) | null = this.sudoResolve;
    this.sudoResolve = null;
    if (resolve !== null) {
      resolve(password);
    }
  }

  private onSudoCancel(): void {
    this.sudoAsk = false;
    const resolve: ((password: string | null) => void) | null = this.sudoResolve;
    this.sudoResolve = null;
    if (resolve !== null) {
      resolve(null);
    }
  }

  private async executeCommands(commands: string[]): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.busy = true;
    const out: string = await this.runRootScript(server, fwScript(commands));
    this.busy = false;
    const rc: number = this.doneRc(out);
    if (rc === 0) {
      const line: string = this.firstLine(out);
      this.getUIContext().getPromptAction().showToast({
        message: line.length > 0 ? line.substring(0, 80) : this.t('fwExecuted')
      });
    } else if (rc > 0) {
      const line: string = this.firstLine(out);
      this.getUIContext().getPromptAction().showToast({
        message: this.t('fwExecFailedFmt')
          .replace('{0}', line.length > 0 ? line.substring(0, 80) : 'rc=' + rc.toString())
      });
    } else {
      this.getUIContext().getPromptAction().showToast({
        message: this.t('fwExecFailedFmt').replace('{0}', this.t('fwProbeFailed'))
      });
    }
    await this.reload();
  }

  private doneRc(out: string): number {
    for (const raw of out.split('\n')) {
      const line: string = raw.trim();
      if (line.indexOf('SrvBoxFw.Done ') === 0) {
        const n: number = Number(line.substring('SrvBoxFw.Done '.length));
        return isNaN(n) ? -1 : n;
      }
    }
    return -1;
  }

  private firstLine(out: string): string {
    for (const raw of out.split('\n')) {
      const line: string = raw.trim();
      if (line.length === 0 || line.indexOf('SrvBoxFw.Done') === 0) {
        continue;
      }
      return line;
    }
    return '';
  }

  private accesses(): FwAccess[] {
    const out: FwAccess[] = [];
    if (this.ssh !== null) {
      out.push(this.ssh);
    }
    return out;
  }

  private issueText(issue: string): string {
    const known: string[] = ['nothingMatched', 'invalidProtocol', 'invalidPort', 'tooManyPorts',
      'portsNeedProtocol', 'invalidAddress', 'mixedIpVersions', 'invalidInterface', 'invalidComment',
      'invalidSource', 'invalidRichRule', 'invalidForwardPort', 'unchanged', 'noSuchRule', 'noSuchZone'];
    if (known.indexOf(issue) >= 0) {
      return this.t('fwIssue' + issue.charAt(0).toUpperCase() + issue.substring(1));
    }
    return issue;
  }

  private async openPlan(result: FwPlan | string, message: string = ''): Promise<void> {
    if (result instanceof FwPlan) {
      if (!result.confirm) {
        this.planMessage = '';
        await this.executeCommands(planScriptCommands(result, false));
        return;
      }
      this.plan = result;
      this.planMessage = message;
      this.planKeepOpen = result.keepOpenDefault;
      this.countdown = 0;
      if (result.countdown) {
        this.countdown = 10;
        this.startCountdown();
      }
      return;
    }
    this.planMessage = '';
    this.getUIContext().getPromptAction().showToast({ message: this.issueText(result) });
  }

  private startCountdown(): void {
    this.stopCountdown();
    this.timerId = setInterval(() => {
      if (this.countdown > 0) {
        this.countdown--;
      }
      if (this.countdown <= 0) {
        this.stopCountdown();
      }
    }, 1000);
  }

  private stopCountdown(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private async confirmPlan(): Promise<void> {
    if (this.plan === null) {
      return;
    }
    const plan: FwPlan = this.plan;
    const keepOpen: boolean = this.planKeepOpen;
    this.stopCountdown();
    this.plan = null;
    await this.executeCommands(planScriptCommands(plan, keepOpen));
  }

  private cancelPlan(): void {
    this.stopCountdown();
    this.plan = null;
  }

  private async ufwChange(change: UfwChange, message: string = ''): Promise<void> {
    if (this.ufw === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('fwReadFailed') });
      return;
    }
    await this.openPlan(buildUfwPlan(this.ufw, change, this.accesses()), message);
  }

  private async ufwToggle(): Promise<void> {
    if (this.busy) {
      return;
    }
    const change: UfwChange = new UfwChange();
    change.kind = this.ufw !== null && this.ufw.active === true ? 'disable' : 'enable';
    await this.ufwChange(change);
  }

  private async ufwReload(): Promise<void> {
    if (this.busy) {
      return;
    }
    const change: UfwChange = new UfwChange();
    change.kind = 'reload';
    await this.ufwChange(change);
  }

  private async ufwPolicy(chain: string, policy: string): Promise<void> {
    const change: UfwChange = new UfwChange();
    change.kind = 'policy';
    change.chain = chain;
    change.policy = policy;
    await this.ufwChange(change);
  }

  private async ufwLogging(level: string): Promise<void> {
    const change: UfwChange = new UfwChange();
    change.kind = 'logging';
    change.level = level;
    await this.ufwChange(change);
  }

  private async deleteUfwRule(rule: UfwRule): Promise<void> {
    const change: UfwChange = new UfwChange();
    change.kind = 'deleteRule';
    change.rule = rule;
    await this.ufwChange(change, this.t('fwDeleteFmt').replace('{0}', this.ruleTitle(rule)));
  }

  private openEditor(): void {
    this.edAction = 'allow';
    this.edDirection = 'in';
    this.edRouted = false;
    this.edProtocol = '';
    this.edPort = '';
    this.edSourcePort = '';
    this.edApp = '';
    this.edFrom = '';
    this.edTo = '';
    this.edIfaceIn = '';
    this.edIfaceOut = '';
    this.edLog = '';
    this.edComment = '';
    this.edPrepend = false;
    this.showEditor = true;
  }

  private async submitDraft(): Promise<void> {
    const d: UfwRuleDraft = new UfwRuleDraft();
    d.action = this.edAction;
    d.direction = this.edDirection;
    d.routed = this.edRouted;
    d.protocol = this.edProtocol.length > 0 ? this.edProtocol : null;
    d.port = this.edPort.trim();
    d.sourcePort = this.edSourcePort.trim();
    d.app = this.edApp.length > 0 ? this.edApp : null;
    d.from = this.edFrom.trim();
    d.to = this.edTo.trim();
    d.interfaceIn = this.edIfaceIn.trim();
    d.interfaceOut = this.edIfaceOut.trim();
    d.log = this.edLog.length > 0 ? this.edLog : null;
    d.comment = this.edComment.trim();
    d.prepend = this.edPrepend;
    const change: UfwChange = new UfwChange();
    change.kind = 'addRule';
    change.draft = d;
    if (this.ufw === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('fwReadFailed') });
      return;
    }
    const result: FwPlan | string = buildUfwPlan(this.ufw, change, this.accesses());
    if (result instanceof FwPlan) {
      this.showEditor = false;
      await this.openPlan(result);
    } else {
      this.getUIContext().getPromptAction().showToast({ message: this.issueText(result) });
    }
  }

  private async fwdChange(change: FwdChange, message: string = ''): Promise<void> {
    if (this.fwd === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('fwReadFailed') });
      return;
    }
    await this.openPlan(buildFwdPlan(this.fwd, change, this.accesses()), message);
  }

  private async fwdToggle(): Promise<void> {
    if (this.busy) {
      return;
    }
    const change: FwdChange = new FwdChange();
    change.kind = this.fwd !== null && this.fwd.running ? 'stop' : 'start';
    await this.fwdChange(change);
  }

  private async fwdReload(): Promise<void> {
    if (this.busy) {
      return;
    }
    const change: FwdChange = new FwdChange();
    change.kind = 'reload';
    await this.fwdChange(change);
  }

  private async fwdSaveRuntime(): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'runtimeToPermanent';
    await this.fwdChange(change);
  }

  private async fwdPanicOff(): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'panicOff';
    await this.fwdChange(change);
  }

  private async fwdDefaultZone(name: string): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'defaultZone';
    change.zone = name;
    await this.fwdChange(change);
  }

  private async fwdTarget(zone: FwdZone, target: string): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'target';
    change.zone = zone.name;
    change.target = target;
    await this.fwdChange(change);
  }

  private async fwdMasqueradeChange(zone: FwdZone, on: boolean): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'masquerade';
    change.zone = zone.name;
    change.enabled = on;
    await this.fwdChange(change);
  }

  private async fwdAdd(zone: FwdZone, itemKind: string, value: string): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'add';
    change.zone = zone.name;
    change.itemKind = itemKind;
    change.value = value;
    await this.fwdChange(change);
  }

  private async fwdRemove(zone: FwdZone, itemKind: string, value: string): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'remove';
    change.zone = zone.name;
    change.itemKind = itemKind;
    change.value = value;
    await this.fwdChange(change, this.t('fwDeleteFmt').replace('{0}', value));
  }

  private async fwdRemoveIface(zone: FwdZone, iface: string): Promise<void> {
    const change: FwdChange = new FwdChange();
    change.kind = 'removeInterface';
    change.zone = zone.name;
    change.iface = iface;
    await this.fwdChange(change, this.t('fwDeleteFmt').replace('{0}', iface));
  }

  private async fwdChangeIface(zone: FwdZone): Promise<void> {
    const iface: string = this.ifaceValue.trim();
    if (iface.length === 0) {
      return;
    }
    const change: FwdChange = new FwdChange();
    change.kind = 'changeInterface';
    change.zone = zone.name;
    change.iface = iface;
    this.ifaceValue = '';
    await this.fwdChange(change);
  }

  private fwdItemToken(addKind: string): string {
    if (addKind === 'richRule') {
      return 'rich-rule';
    }
    if (addKind === 'forwardPort') {
      return 'forward-port';
    }
    return addKind;
  }

  private zoneOther(z: FwdZone): FwdZone | null {
    if (this.fwd === null || this.fwd.runtime === null) {
      return null;
    }
    return fwdFindZone(this.fwd, z.name, true);
  }

  private zoneValues(zone: FwdZone, kind: string): string[] {
    if (kind === 'service') {
      return zone.services;
    }
    if (kind === 'source') {
      return zone.sources;
    }
    if (kind === 'protocol') {
      return zone.protocols;
    }
    if (kind === 'forwardPort') {
      return zone.forwardPorts;
    }
    if (kind === 'port') {
      const out: string[] = [];
      for (const p of zone.ports) {
        out.push(p.port + '/' + p.protocol);
      }
      return out;
    }
    const rules: string[] = [];
    for (const r of zone.richRules) {
      rules.push(r.raw);
    }
    return rules;
  }

  private zoneHas(zone: FwdZone, kind: string, value: string): boolean {
    return this.zoneValues(zone, kind).indexOf(value) >= 0;
  }

  private runtimeOnlyTag(other: FwdZone | null, kind: string, value: string): string {
    if (other === null) {
      return '';
    }
    return this.zoneHas(other, kind, value) ? '' : this.t('fwRuntimeOnly');
  }

  private otherOnlyValues(z: FwdZone, other: FwdZone | null, kind: string): string[] {
    const out: string[] = [];
    if (other === null) {
      return out;
    }
    const otherValues: string[] = this.zoneValues(other, kind);
    for (const v of otherValues) {
      if (!this.zoneHas(z, kind, v)) {
        out.push(v);
      }
    }
    return out;
  }

  private sectionEmpty(z: FwdZone, kind: string): boolean {
    return this.zoneValues(z, kind).length === 0 &&
      this.otherOnlyValues(z, this.zoneOther(z), kind).length === 0;
  }

  private fwdDriftLockouts(): FwAccess[] {
    if (this.fwd === null) {
      return [];
    }
    return fwdShutByReload(this.fwd, this.accesses());
  }

  private planReloadLoses(): boolean {
    return this.plan !== null && this.plan.commands.indexOf(FWD_RELOAD) >= 0 &&
      this.fwd !== null && fwdDrifted(this.fwd);
  }

  private servicePickList(): string[] {
    if (this.fwd === null) {
      return [];
    }
    const zone: FwdZone | null = fwdFindZone(this.fwd, this.servicePickZone, false);
    const query: string = this.serviceQuery.trim().toLowerCase();
    const out: string[] = [];
    for (const name of this.fwd.serviceNames) {
      if (zone !== null && zone.services.indexOf(name) >= 0) {
        continue;
      }
      if (query.length > 0 && name.toLowerCase().indexOf(query) < 0) {
        continue;
      }
      out.push(name);
    }
    return out;
  }

  private serviceSpec(name: string): string {
    if (this.fwd === null) {
      return '--';
    }
    const ports: FwdPort[] | undefined = this.fwd.services[name];
    if (ports === undefined) {
      return '--';
    }
    const parts: string[] = [];
    for (const p of ports) {
      parts.push(p.port + '/' + p.protocol);
    }
    return parts.length > 0 ? parts.join(' ') : '--';
  }

  private async servicePickApply(name: string): Promise<void> {
    const zoneName: string = this.servicePickZone;
    this.servicePick = false;
    const change: FwdChange = new FwdChange();
    change.kind = 'add';
    change.zone = zoneName;
    change.itemKind = 'service';
    change.value = name;
    await this.fwdChange(change);
  }

  private portLabel(p: FwdPort): string {
    return p.port + '/' + p.protocol;
  }

  private addHint(): string {
    if (this.addKind === 'port') {
      return this.t('fwdAddPortHint');
    }
    if (this.addKind === 'protocol') {
      return this.t('fwdAddProtocolHint');
    }
    if (this.addKind === 'source') {
      return this.t('fwdAddSourceHint');
    }
    if (this.addKind === 'richRule') {
      return this.t('fwdAddRichRuleHint');
    }
    return this.t('fwdAddForwardPortHint');
  }

  private actionLabel(a: string): string {
    if (a === 'allow') {
      return this.t('fwAllow');
    }
    if (a === 'deny') {
      return this.t('fwDeny');
    }
    if (a === 'reject') {
      return this.t('fwReject');
    }
    return this.t('fwLimit');
  }

  private ufwStateText(): string {
    if (this.ufw === null || this.ufw.active === null) {
      return this.t('fwStateUnknown');
    }
    return this.ufw.active ? this.t('fwStateActive') : this.t('fwStateInactive');
  }

  private ruleTitle(r: UfwRule): string {
    if (r.to.app !== null) {
      return r.to.app;
    }
    if (r.to.port !== null) {
      return r.protocol !== null ? r.to.port + '/' + r.protocol : r.to.port;
    }
    return this.t('fwAnywhere');
  }

  private ruleDetails(r: UfwRule): string {
    const parts: string[] = [];
    if (r.from.address !== null) {
      parts.push('From ' + r.from.address);
    }
    if (r.interfaceIn !== null) {
      parts.push('in on ' + r.interfaceIn);
    }
    if (r.interfaceOut !== null) {
      parts.push('out on ' + r.interfaceOut);
    }
    if (r.ipVersion === 'v4') {
      parts.push('IPv4');
    } else if (r.ipVersion === 'v6') {
      parts.push('IPv6');
    }
    return parts.join(' · ');
  }

  private policyOf(chain: string): string | null {
    if (this.ufw === null) {
      return null;
    }
    if (chain === 'incoming') {
      return this.ufw.incoming;
    }
    if (chain === 'outgoing') {
      return this.ufw.outgoing;
    }
    return this.ufw.routed;
  }

  private policyLabel(p: string | null): string {
    return p === null ? '--' : this.actionLabel(p);
  }

  private targetLabel(target: string): string {
    if (target === 'default') {
      return this.t('default');
    }
    if (target === '%%REJECT%%') {
      return 'REJECT';
    }
    return target;
  }

  private reachLabel(r: string): string {
    if (r === 'open') {
      return this.t('fwReachOpen');
    }
    if (r === 'limited') {
      return this.t('fwReachLimited');
    }
    if (r === 'blocked') {
      return this.t('fwReachBlocked');
    }
    return this.t('fwReachUnknown');
  }

  private reachColor(r: string): string {
    if (r === 'open') {
      return ThemeColor.token('tertiary');
    }
    if (r === 'blocked') {
      return ThemeColor.token('error');
    }
    return ThemeColor.token('onSurfaceVariant');
  }

  private effectText(e: FwEffect): string {
    return this.t('fwEffectFmt')
      .replace('{0}', e.access.port.toString())
      .replace('{1}', this.reachLabel(e.before))
      .replace('{2}', this.reachLabel(e.after));
  }

  private zoneSubline(z: FwdZone): string {
    const parts: string[] = [];
    parts.push(this.t('fwdServices') + ' ' + z.services.length.toString());
    parts.push(this.t('fwdPorts') + ' ' + z.ports.length.toString());
    if (z.interfaces.length > 0) {
      parts.push(z.interfaces.join(','));
    }
    if (z.sources.length > 0) {
      parts.push(this.t('fwdSources') + ' ' + z.sources.length.toString());
    }
    return parts.join(' · ');
  }

  private ruleList(): UfwRule[] {
    return this.ufw !== null ? this.ufw.rules : [];
  }

  private appList(): UfwApp[] {
    return this.ufw !== null ? this.ufw.apps : [];
  }

  private fwdZoneList(): FwdZone[] {
    return this.fwd !== null ? fwdZones(this.fwd) : [];
  }

  private planCommands(): string[] {
    return this.plan !== null ? this.plan.commands : [];
  }

  private planEffects(): FwEffect[] {
    return this.plan !== null ? this.plan.effects : [];
  }

  private planKeepOpenCmds(): string[] {
    return this.plan !== null ? this.plan.keepOpen : [];
  }

  private planDestructive(): boolean {
    return this.plan !== null && (this.plan.destructive || this.plan.countdown);
  }

  private showConflictBanner(): boolean {
    if (!this.kindSwitchable || this.probeUfwOn !== true || this.probeFwdOn !== true) {
      return false;
    }
    if (this.kind === 'ufw') {
      return this.ufw !== null && this.ufw.active === true;
    }
    if (this.kind === 'firewalld') {
      return this.fwd !== null && this.fwd.running;
    }
    return false;
  }

  build() {
    Stack() {
      Column() {
        if (this.loading) {
          Column() {
            Text(this.t('loading'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.errorText.length > 0 && this.ufw === null && this.fwd === null) {
          Scroll() {
            Column() {
              Row() {
                ThemeIcon({ iconKey: 'nav.info', iconSize: 16, iconColor: ThemeColor.token('error') })
                Text(this.errorText)
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(12)
                  .fontColor(ThemeColor.token('error'))
                  .layoutWeight(1)
                  .margin({ left: 6 })
              }
              .alignItems(VerticalAlign.Top)
              .width('100%')
              .padding(12)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .borderRadius(12)
              Row() {
                this.chip(this.t('retry'), false, (): void => { this.reload(); })
              }
              .margin({ top: 10 })
            }
            .width('100%')
            .padding(14)
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .width('100%')
        } else if (this.kind.length === 0) {
          Column() {
            Text(this.t('firewallNotDetected'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          Scroll() {
            Column() {
              if (this.kindSwitchable) {
                Row({ space: 6 }) {
                  this.chip('UFW', this.kind === 'ufw', (): void => { this.switchKind('ufw'); })
                  this.chip('firewalld', this.kind === 'firewalld', (): void => { this.switchKind('firewalld'); })
                }
                .width('100%')
                .margin({ bottom: 10 })
              }
              if (this.busy) {
                Progress({ value: 0, total: 100, type: ProgressType.Linear })
                  .color(ThemeColor.token('primary'))
                  .height(2)
                  .width('100%')
              }
              if (this.showConflictBanner()) {
                Row() {
                  ThemeIcon({ iconKey: 'nav.info', iconSize: 16, iconColor: ThemeColor.token('error') })
                  Text(this.t('fwConflict'))
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(12)
                    .fontColor(ThemeColor.token('error'))
                    .margin({ left: 6 })
                }
                .alignItems(VerticalAlign.Center)
                .width('100%')
                .padding({ top: 8, bottom: 8, left: 10, right: 10 })
                .backgroundColor(ThemeColor.token('surfaceContainer'))
                .borderRadius(10)
                .margin({ bottom: 8 })
              }
              if (this.kind === 'ufw' && this.ufw !== null) {
                this.ufwBody()
              } else if (this.kind === 'firewalld' && this.fwd !== null) {
                this.fwdBody()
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
      }
      .width('100%')
      .height('100%')

      if (this.plan !== null) {
        this.planOverlay()
      }

      if (this.servicePick) {
        this.servicePickOverlay()
      }

      SudoAsk({
        show: this.sudoAsk,
        refused: this.sudoRefused,
        onOk: (password: string): void => { this.onSudoOk(password); },
        onCancel: (): void => { this.onSudoCancel(); }
      })
    }
    .width('100%')
    .height('100%')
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
  miniChip(label: string, danger: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(10)
      .fontWeight(FontWeight.Medium)
      .fontColor(danger ? ThemeColor.token('error') : ThemeColor.token('primary'))
      .backgroundColor(ThemeColor.token('surfaceContainer'))
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .borderRadius(10)
      .margin({ right: 6, bottom: 6 })
      .onClick(action)
  }

  @Builder
  tagText(tag: string) {
    if (tag.length > 0) {
      Text(tag)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(9)
        .fontColor(ThemeColor.token('tertiary'))
        .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
        .padding({ left: 4, right: 4, top: 1, bottom: 1 })
        .borderRadius(6)
        .margin({ left: 4 })
    }
  }

  @Builder
  taggedMiniChip(label: string, danger: boolean, tag: string, action: () => void) {
    Row() {
      Text(label)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontColor(danger ? ThemeColor.token('error') : ThemeColor.token('primary'))
        .maxLines(1)
      this.tagText(tag)
    }
    .alignItems(VerticalAlign.Center)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    .borderRadius(10)
    .margin({ right: 6, bottom: 6 })
    .onClick(action)
  }

  @Builder
  otherOnlyItem(label: string) {
    Row() {
      Text(label)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '70%' })
      Text(this.t('fwPermanentOnly'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(9)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
        .padding({ left: 4, right: 4, top: 1, bottom: 1 })
        .borderRadius(6)
        .margin({ left: 4 })
    }
    .alignItems(VerticalAlign.Center)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    .borderRadius(10)
    .margin({ right: 6, bottom: 6 })
  }

  @Builder
  sectionTitle(key: string) {
    Text(this.t(key))
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width('100%')
      .margin({ top: 14, bottom: 6 })
  }

  @Builder
  emptyHint(text: string) {
    Text(text)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(12)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width('100%')
      .margin({ top: 8, bottom: 8 })
  }

  @Builder
  detailLabel(key: string) {
    Text(this.t(key))
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width('100%')
      .margin({ top: 6 })
  }

  @Builder
  rootHint() {
    Row() {
      ThemeIcon({ iconKey: 'nav.lock', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(this.t('rootRequiredHint'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontColor(ThemeColor.token('tertiary'))
        .margin({ left: 6 })
    }
    .alignItems(VerticalAlign.Center)
    .width('100%')
    .margin({ top: 8 })
  }

  @Builder
  ufwBody() {
    Column() {
      Row() {
        Column() {
          Row() {
            Text('UFW')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
            if (this.ufw !== null && this.ufw.version !== null) {
              Text('v' + this.ufw.version)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ left: 6 })
            }
          }
          .alignItems(VerticalAlign.Center)
          Text(this.ufw !== null ? this.ufw.statusLine : '')
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 4 })
          if (this.ufw !== null && !this.ufw.ipv6) {
            Text(this.t('fwIpv6OffWarning'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .fontColor(ThemeColor.token('tertiary'))
              .margin({ top: 4 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Row() {
          ThemeIcon({ iconKey: 'nav.privacy', iconSize: 22,
            iconColor: this.ufw !== null && this.ufw.active === true
              ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant') })
          Text(this.ufwStateText())
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ left: 6 })
          Toggle({ type: ToggleType.Switch, isOn: this.ufw !== null && this.ufw.active === true })
            .margin({ left: 12 })
            .enabled(!this.busy)
            .onChange((on: boolean) => {
              if (this.ufw !== null && on !== (this.ufw.active === true)) {
                this.ufwToggle();
              }
            })
        }
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(VerticalAlign.Top)
      .padding(12)
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')

      if (!this.isRoot) {
        this.rootHint()
      }

      Row({ space: 6 }) {
        if (this.ufw !== null && this.ufw.active === true) {
          this.chip(this.t('reload'), false, (): void => { this.ufwReload(); })
        }
        Blank()
        Row() {
          ThemeIcon({ iconKey: 'nav.add', iconSize: 13, iconColor: ThemeColor.token('primary') })
          Text(this.t('addRule'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('primary'))
            .margin({ left: 4 })
        }
        .alignItems(VerticalAlign.Center)
        .onClick((): void => { this.openEditor(); })
      }
      .width('100%')
      .margin({ top: 10 })

      this.sectionTitle('fwDefaultPolicies')
      this.policyRow('fwIncoming', 'incoming')
      this.policyRow('fwOutgoing', 'outgoing')
      this.policyRow('fwRouted', 'routed')

      this.sectionTitle('fwLogging')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.mChip(this.t('fwLoggingOff'), this.ufw !== null && this.ufw.logLevel === 'off',
          (): void => { this.ufwLogging('off'); })
        this.mChip('low', this.ufw !== null && this.ufw.logLevel === 'low',
          (): void => { this.ufwLogging('low'); })
        this.mChip('medium', this.ufw !== null && this.ufw.logLevel === 'medium',
          (): void => { this.ufwLogging('medium'); })
        this.mChip('high', this.ufw !== null && this.ufw.logLevel === 'high',
          (): void => { this.ufwLogging('high'); })
        this.mChip('full', this.ufw !== null && this.ufw.logLevel === 'full',
          (): void => { this.ufwLogging('full'); })
      }
      .width('100%')

      Text(this.t('rules') + ' · ' + this.ruleList().length.toString())
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ top: 14, bottom: 6 })
      if (this.ruleList().length === 0) {
        this.emptyHint(this.t('noOutput'))
      }
      ForEach(this.ruleList(), (r: UfwRule) => {
        Row() {
          Column() {
            Row() {
              Text(this.actionLabel(r.action))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onPrimary'))
                .backgroundColor(r.action === 'allow' || r.action === 'limit'
                  ? ThemeColor.token('primary') : ThemeColor.token('error'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
              Text(this.ruleTitle(r))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ left: 6 })
            }
            .alignItems(VerticalAlign.Center)
            if (this.ruleDetails(r).length > 0) {
              Text(this.ruleDetails(r))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
            }
            if (r.comment !== null && r.comment.length > 0) {
              Text(r.comment)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.delete', iconSize: 17, iconColor: ThemeColor.token('error') })
            .margin({ left: 10 })
            .onClick((): void => { this.deleteUfwRule(r); })
        }
        .alignItems(VerticalAlign.Top)
        .padding(12)
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(12)
        .width('100%')
        .margin({ bottom: 6 })
      }, (r: UfwRule) => r.tuples.join('|'))

      if (this.showEditor) {
        this.ruleEditor()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  policyRow(labelKey: string, chain: string) {
    Row({ space: 6 }) {
      Text(this.t(labelKey))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .layoutWeight(1)
      Text(this.policyLabel(this.policyOf(chain)))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ right: 4 })
      this.chip(this.t('fwAllow'), this.policyOf(chain) === 'allow', (): void => { this.ufwPolicy(chain, 'allow'); })
      this.chip(this.t('fwDeny'), this.policyOf(chain) === 'deny', (): void => { this.ufwPolicy(chain, 'deny'); })
      this.chip(this.t('fwReject'), this.policyOf(chain) === 'reject', (): void => { this.ufwPolicy(chain, 'reject'); })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  ruleEditor() {
    Column({ space: 8 }) {
      Text(this.t('fwRuleEditor'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Row({ space: 6 }) {
        this.chip(this.t('fwAllow'), this.edAction === 'allow', (): void => { this.edAction = 'allow'; })
        this.chip(this.t('fwDeny'), this.edAction === 'deny', (): void => { this.edAction = 'deny'; })
        this.chip(this.t('fwReject'), this.edAction === 'reject', (): void => { this.edAction = 'reject'; })
        this.chip(this.t('fwLimit'), this.edAction === 'limit', (): void => { this.edAction = 'limit'; })
      }
      .width('100%')

      Row({ space: 6 }) {
        this.chip(this.t('fwIn'), !this.edRouted && this.edDirection === 'in',
          (): void => { this.edDirection = 'in'; })
        this.chip(this.t('fwOut'), !this.edRouted && this.edDirection === 'out',
          (): void => { this.edDirection = 'out'; })
        Blank()
        Text(this.t('fwRoutedRule'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
        Toggle({ type: ToggleType.Switch, isOn: this.edRouted })
          .onChange((on: boolean) => { this.edRouted = on; })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        this.mChip(this.t('default'), this.edProtocol.length === 0, (): void => { this.edProtocol = ''; })
        this.mChip('tcp', this.edProtocol === 'tcp', (): void => { this.edProtocol = 'tcp'; })
        this.mChip('udp', this.edProtocol === 'udp', (): void => { this.edProtocol = 'udp'; })
        this.mChip('ah', this.edProtocol === 'ah', (): void => { this.edProtocol = 'ah'; })
        this.mChip('esp', this.edProtocol === 'esp', (): void => { this.edProtocol = 'esp'; })
        this.mChip('gre', this.edProtocol === 'gre', (): void => { this.edProtocol = 'gre'; })
        this.mChip('ipv6', this.edProtocol === 'ipv6', (): void => { this.edProtocol = 'ipv6'; })
        this.mChip('igmp', this.edProtocol === 'igmp', (): void => { this.edProtocol = 'igmp'; })
        this.mChip('vrrp', this.edProtocol === 'vrrp', (): void => { this.edProtocol = 'vrrp'; })
      }
      .width('100%')

      TextInput({ text: this.edPort, placeholder: this.t('fwPortOptional') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(36)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(10)
        .onChange((v: string) => { this.edPort = v; })
      TextInput({ text: this.edSourcePort, placeholder: this.t('fwSourcePortOptional') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(36)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(10)
        .onChange((v: string) => { this.edSourcePort = v; })
      TextInput({ text: this.edFrom, placeholder: this.t('fwFromOptional') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(36)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(10)
        .onChange((v: string) => { this.edFrom = v; })
      TextInput({ text: this.edTo, placeholder: this.t('fwToOptional') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(36)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(10)
        .onChange((v: string) => { this.edTo = v; })
      if (this.edRouted || this.edDirection === 'in') {
        TextInput({ text: this.edIfaceIn, placeholder: this.t('fwIfaceInOptional') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(36)
          .fontSize(13)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .onChange((v: string) => { this.edIfaceIn = v; })
      }
      if (this.edRouted || this.edDirection === 'out') {
        TextInput({ text: this.edIfaceOut, placeholder: this.t('fwIfaceOutOptional') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(36)
          .fontSize(13)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .onChange((v: string) => { this.edIfaceOut = v; })
      }

      if (this.appList().length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          this.mChip(this.t('default'), this.edApp.length === 0, (): void => { this.edApp = ''; })
          ForEach(this.appList(), (a: UfwApp) => {
            this.mChip(a.name, this.edApp === a.name, (): void => { this.edApp = a.name; })
          }, (a: UfwApp) => a.name)
        }
        .width('100%')
      }

      Row({ space: 6 }) {
        this.chip(this.t('fwLogNone'), this.edLog.length === 0, (): void => { this.edLog = ''; })
        this.chip('log', this.edLog === 'log', (): void => { this.edLog = 'log'; })
        this.chip('log-all', this.edLog === 'log-all', (): void => { this.edLog = 'log-all'; })
      }
      .width('100%')

      TextInput({ text: this.edComment, placeholder: this.t('fwCommentOptional') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(36)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(10)
        .onChange((v: string) => { this.edComment = v; })

      Row() {
        Text(this.t('fwPrepend'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.edPrepend })
          .onChange((on: boolean) => { this.edPrepend = on; })
      }
      .width('100%')

      Row() {
        Button(this.t('cancel'))
          .layoutWeight(1)
          .height(34)
          .backgroundColor(ThemeColor.token('outline'))
          .onClick((): void => { this.showEditor = false; })
        Button(this.t('add'))
          .layoutWeight(1)
          .height(34)
          .margin({ left: 10 })
          .backgroundColor(ThemeColor.token('primary'))
          .onClick((): void => { this.submitDraft(); })
      }
      .width('100%')
    }
    .padding(14)
    .backgroundColor(ThemeColor.token('surface'))
    .borderRadius(14)
    .width('100%')
    .margin({ top: 10 })
  }

  @Builder
  fwdBody() {
    Column() {
      if (this.fwd !== null && !this.fwd.running) {
        Row() {
          ThemeIcon({ iconKey: 'nav.info', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
          Text(this.t('fwdNotRunning'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ left: 6 })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')
        .padding({ top: 8, bottom: 8, left: 10, right: 10 })
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(10)
        .margin({ bottom: 8 })
      }
      if (this.fwd !== null && fwdDrifted(this.fwd)) {
        this.fwdDriftBanner()
      }
      Row() {
        Column() {
          Row() {
            Text('firewalld')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
            if (this.fwd !== null && this.fwd.version !== null) {
              Text('v' + this.fwd.version)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ left: 6 })
            }
          }
          .alignItems(VerticalAlign.Center)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Row() {
          ThemeIcon({ iconKey: 'nav.privacy', iconSize: 22,
            iconColor: this.fwd !== null && this.fwd.running
              ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant') })
          Text(this.fwd !== null && this.fwd.running
            ? this.t('fwStateActive') : this.t('fwStateInactive'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ left: 6 })
          Toggle({ type: ToggleType.Switch, isOn: this.fwd !== null && this.fwd.running })
            .margin({ left: 12 })
            .enabled(!this.busy)
            .onChange((on: boolean) => {
              if (this.fwd !== null && on !== this.fwd.running) {
                this.fwdToggle();
              }
            })
        }
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(VerticalAlign.Top)
      .padding(12)
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')

      if (this.fwd !== null && this.fwd.panic) {
        Row() {
          Text(this.t('fwdPanicBanner'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('error'))
            .layoutWeight(1)
          this.chip(this.t('disable'), false, (): void => { this.fwdPanicOff(); })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')
        .padding(10)
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(12)
        .margin({ top: 8 })
      }

      if (!this.isRoot) {
        this.rootHint()
      }

      Row({ space: 6 }) {
        Row() {
          this.chip(this.t('reload'), false, (): void => { this.fwdReload(); })
        }
        .enabled(!this.busy)
        if (this.fwd !== null && this.fwd.running && this.fwd.runtime !== null) {
          Row() {
            this.chip(this.t('fwdSaveRuntime'), false, (): void => { this.fwdSaveRuntime(); })
          }
          .enabled(!this.busy)
        }
      }
      .width('100%')
      .margin({ top: 10 })

      this.sectionTitle('fwdDefaultZone')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.fwdZoneList(), (z: FwdZone) => {
          this.mChip(z.name, this.fwd !== null && this.fwd.defaultZone === z.name,
            (): void => { this.fwdDefaultZone(z.name); })
        }, (z: FwdZone) => z.name)
      }
      .width('100%')

      this.sectionTitle('fwdZones')
      ForEach(this.fwdZoneList(), (z: FwdZone) => {
        this.zoneCard(z)
      }, (z: FwdZone) => z.name)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  zoneCard(z: FwdZone) {
    Column() {
      Row() {
        Column() {
          Row() {
            Circle({ width: 8, height: 8 })
              .fill(z.active ? ThemeColor.token('tertiary') : ThemeColor.token('outline'))
            Text(z.name)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .margin({ left: 8 })
            if (this.fwd !== null && this.fwd.defaultZone === z.name) {
              Text(this.t('default'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(9)
                .fontColor(ThemeColor.token('primary'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(ThemeColor.token('primaryContainer'))
                .margin({ left: 8 })
            }
          }
          .alignItems(VerticalAlign.Center)
          Text(this.zoneSubline(z))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 3 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18 })
      }
      .alignItems(VerticalAlign.Center)
      .width('100%')
      .onClick((): void => {
        this.zoneOpen = this.zoneOpen === z.name ? '' : z.name;
      })

      if (this.zoneOpen === z.name) {
        Divider()
          .margin({ top: 10, bottom: 10 })
        this.zoneDetail(z)
      }
    }
    .padding(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .margin({ bottom: 6 })
  }

  @Builder
  zoneDetail(z: FwdZone) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(this.t('fwdTarget'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .layoutWeight(1)
        this.chip(this.targetLabel('default'), z.target === 'default',
          (): void => { this.fwdTarget(z, 'default'); })
        this.chip('ACCEPT', z.target === 'ACCEPT', (): void => { this.fwdTarget(z, 'ACCEPT'); })
        this.chip('DROP', z.target === 'DROP', (): void => { this.fwdTarget(z, 'DROP'); })
        this.chip('REJECT', z.target === '%%REJECT%%', (): void => { this.fwdTarget(z, '%%REJECT%%'); })
      }
      .width('100%')

      Row() {
        Text(this.t('fwdMasquerade'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: z.masquerade })
          .onChange((on: boolean) => {
            if (on !== z.masquerade) {
              this.fwdMasqueradeChange(z, on);
            }
          })
      }
      .width('100%')

      this.detailLabel('fwdInterfaces')
      if (z.interfaces.length === 0) {
        this.emptyHint(this.t('noOutput'))
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(z.interfaces, (iface: string) => {
          this.miniChip(iface + '  ✕', true, (): void => { this.fwdRemoveIface(z, iface); })
        }, (iface: string) => iface)
      }
      .width('100%')
      Row({ space: 6 }) {
        TextInput({ text: this.ifaceValue, placeholder: this.t('fwdAddIfaceHint') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(34)
          .fontSize(12)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .layoutWeight(1)
          .onChange((v: string) => { this.ifaceValue = v; })
        Button(this.t('fwdMoveIface'))
          .height(32)
          .fontSize(11)
          .onClick((): void => { this.fwdChangeIface(z); })
      }
      .width('100%')

      this.detailLabel('fwdSources')
      if (this.sectionEmpty(z, 'source')) {
        this.emptyHint(this.t('noOutput'))
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(z.sources, (s: string) => {
          this.taggedMiniChip(s + '  ✕', true, this.runtimeOnlyTag(this.zoneOther(z), 'source', s),
            (): void => { this.fwdRemove(z, 'source', s); })
        }, (s: string) => s)
        ForEach(this.otherOnlyValues(z, this.zoneOther(z), 'source'), (s: string) => {
          this.otherOnlyItem(s)
        }, (s: string) => s)
      }
      .width('100%')

      this.detailLabel('fwdServices')
      if (this.sectionEmpty(z, 'service')) {
        this.emptyHint(this.t('noOutput'))
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(z.services, (s: string) => {
          this.taggedMiniChip(s + '  ✕', true, this.runtimeOnlyTag(this.zoneOther(z), 'service', s),
            (): void => { this.fwdRemove(z, 'service', s); })
        }, (s: string) => s)
        ForEach(this.otherOnlyValues(z, this.zoneOther(z), 'service'), (s: string) => {
          this.otherOnlyItem(s)
        }, (s: string) => s)
        Row() {
          ThemeIcon({ iconKey: 'nav.add', iconSize: 13, iconColor: ThemeColor.token('primary') })
          Text(this.t('add') + ' ' + this.t('fwdServices'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('primary'))
            .margin({ left: 3 })
        }
        .alignItems(VerticalAlign.Center)
        .backgroundColor(ThemeColor.token('primaryContainer'))
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .borderRadius(12)
        .margin({ right: 6, bottom: 6 })
        .onClick((): void => {
          this.servicePickZone = z.name;
          this.serviceQuery = '';
          this.servicePick = true;
        })
      }
      .width('100%')

      this.detailLabel('fwdPorts')
      if (this.sectionEmpty(z, 'port')) {
        this.emptyHint(this.t('noOutput'))
      }
      ForEach(z.ports, (p: FwdPort) => {
        Row() {
          Row() {
            Text(this.portLabel(p))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .maxLines(1)
            this.tagText(this.runtimeOnlyTag(this.zoneOther(z), 'port', this.portLabel(p)))
          }
          .alignItems(VerticalAlign.Center)
          .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.delete', iconSize: 15, iconColor: ThemeColor.token('error') })
            .onClick((): void => { this.fwdRemove(z, 'port', this.portLabel(p)); })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')
        .padding({ top: 3, bottom: 3 })
      }, (p: FwdPort) => p.port + '/' + p.protocol)
      ForEach(this.otherOnlyValues(z, this.zoneOther(z), 'port'), (v: string) => {
        this.otherOnlyItem(v)
      }, (v: string) => v)

      this.detailLabel('fwdProtocols')
      if (this.sectionEmpty(z, 'protocol')) {
        this.emptyHint(this.t('noOutput'))
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(z.protocols, (p: string) => {
          this.taggedMiniChip(p + '  ✕', true, this.runtimeOnlyTag(this.zoneOther(z), 'protocol', p),
            (): void => { this.fwdRemove(z, 'protocol', p); })
        }, (p: string) => p)
        ForEach(this.otherOnlyValues(z, this.zoneOther(z), 'protocol'), (p: string) => {
          this.otherOnlyItem(p)
        }, (p: string) => p)
      }
      .width('100%')

      this.detailLabel('fwdForwardPorts')
      if (this.sectionEmpty(z, 'forwardPort')) {
        this.emptyHint(this.t('noOutput'))
      }
      ForEach(z.forwardPorts, (fp: string) => {
        Row() {
          Row() {
            Text(fp)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            this.tagText(this.runtimeOnlyTag(this.zoneOther(z), 'forwardPort', fp))
          }
          .alignItems(VerticalAlign.Center)
          .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.delete', iconSize: 15, iconColor: ThemeColor.token('error') })
            .onClick((): void => { this.fwdRemove(z, 'forward-port', fp); })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')
        .padding({ top: 3, bottom: 3 })
      }, (fp: string) => fp)
      ForEach(this.otherOnlyValues(z, this.zoneOther(z), 'forwardPort'), (fp: string) => {
        this.otherOnlyItem(fp)
      }, (fp: string) => fp)

      this.detailLabel('fwdRichRules')
      if (this.sectionEmpty(z, 'richRule')) {
        this.emptyHint(this.t('noOutput'))
      }
      ForEach(z.richRules, (rr: FwdRichRule) => {
        Row() {
          Row() {
            Text(rr.raw)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            this.tagText(this.runtimeOnlyTag(this.zoneOther(z), 'richRule', rr.raw))
          }
          .alignItems(VerticalAlign.Top)
          .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.delete', iconSize: 15, iconColor: ThemeColor.token('error') })
            .onClick((): void => { this.fwdRemove(z, 'rich-rule', rr.raw); })
        }
        .alignItems(VerticalAlign.Top)
        .width('100%')
        .padding({ top: 3, bottom: 3 })
      }, (rr: FwdRichRule) => rr.raw)
      ForEach(this.otherOnlyValues(z, this.zoneOther(z), 'richRule'), (raw: string) => {
        this.otherOnlyItem(raw)
      }, (raw: string) => raw)

      Flex({ wrap: FlexWrap.Wrap }) {
        this.mChip(this.t('fwdPorts'), this.addKind === 'port', (): void => { this.addKind = 'port'; })
        this.mChip(this.t('fwdProtocols'), this.addKind === 'protocol', (): void => { this.addKind = 'protocol'; })
        this.mChip(this.t('fwdSources'), this.addKind === 'source', (): void => { this.addKind = 'source'; })
        this.mChip(this.t('fwdRichRules'), this.addKind === 'richRule', (): void => { this.addKind = 'richRule'; })
        this.mChip(this.t('fwdForwardPorts'), this.addKind === 'forwardPort', (): void => { this.addKind = 'forwardPort'; })
      }
      .width('100%')
      .margin({ top: 6 })

      Row({ space: 6 }) {
        TextInput({ text: this.addValue, placeholder: this.addHint() })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(34)
          .fontSize(12)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .layoutWeight(1)
          .onChange((v: string) => { this.addValue = v; })
        Button(this.t('add'))
          .height(32)
          .fontSize(11)
          .onClick((): void => {
            this.fwdAdd(z, this.fwdItemToken(this.addKind), this.addValue.trim());
            this.addValue = '';
          })
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  planOverlay() {
    Column() {
      Column() {
        Text(this.t('fwPlanTitle'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .width('100%')

        if (this.planMessage.length > 0) {
          Text(this.planMessage)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurface'))
            .width('100%')
            .margin({ top: 10 })
        } else {
          Text(this.t('fwPlanCommands'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 10 })
          Scroll() {
            Column() {
              ForEach(this.planCommands(), (c: string) => {
                Text(c)
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurface'))
                  .width('100%')
              }, (c: string) => c)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .constraintSize({ maxHeight: 120 })
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .padding(8)
          .width('100%')
          .margin({ top: 4 })
        }

        if (this.planReloadLoses()) {
          Text(this.t('fwReloadLoses'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('tertiary'))
            .width('100%')
            .margin({ top: 8 })
        }

        if (this.planEffects().length > 0) {
          Text(this.t('fwPlanEffects'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 10 })
          ForEach(this.planEffects(), (e: FwEffect) => {
            Row() {
              Text(this.effectText(e))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(e.worse ? ThemeColor.token('error') : ThemeColor.token('onSurface'))
                .layoutWeight(1)
              if (e.after === 'blocked') {
                Text(this.reachLabel(e.after))
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(this.reachColor(e.after))
              }
            }
            .alignItems(VerticalAlign.Center)
            .width('100%')
            .padding({ top: 2, bottom: 2 })
          }, (e: FwEffect) => e.access.port.toString() + '_' + e.before + '_' + e.after)
        }

        if (this.plan !== null && this.plan.keepOpen.length > 0) {
          Row() {
            Text(this.t('fwKeepOpen'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.planKeepOpen })
              .onChange((on: boolean) => { this.planKeepOpen = on; })
          }
          .alignItems(VerticalAlign.Center)
          .width('100%')
          .margin({ top: 10 })
          if (this.planKeepOpen) {
            ForEach(this.planKeepOpenCmds(), (c: string) => {
              Text(c)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .width('100%')
                .margin({ top: 2 })
            }, (c: string) => c)
          }
        }

        if (this.plan !== null && this.plan.countdown) {
          Text(this.t('fwCountdownNote'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('tertiary'))
            .width('100%')
            .margin({ top: 8 })
        }

        Row() {
          Button(this.t('cancel'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('outline'))
            .onClick((): void => { this.cancelPlan(); })
          Button(this.countdown > 0
            ? this.t('fwConfirmIn').replace('{0}', this.countdown.toString()) : this.t('confirm'))
            .layoutWeight(1)
            .height(36)
            .margin({ left: 10 })
            .fontColor(ThemeColor.token('onPrimary'))
            .backgroundColor(this.countdown > 0
              ? ThemeColor.token('outline')
              : this.planDestructive() ? ThemeColor.token('error') : ThemeColor.token('primary'))
            .enabled(this.countdown <= 0)
            .onClick((): void => { this.confirmPlan(); })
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
  fwdDriftBanner() {
    Column({ space: 4 }) {
      Row() {
        ThemeIcon({ iconKey: 'nav.refresh', iconSize: 16,
          iconColor: this.fwdDriftLockouts().length > 0 ? ThemeColor.token('error') : ThemeColor.token('tertiary') })
        Text(this.t('fwDrift'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(this.fwdDriftLockouts().length > 0 ? ThemeColor.token('error') : ThemeColor.token('tertiary'))
          .margin({ left: 6 })
          .layoutWeight(1)
      }
      .alignItems(VerticalAlign.Center)
      .width('100%')

      ForEach(this.fwdDriftLockouts(), (a: FwAccess) => {
        Text(this.t('fwDriftLockoutFmt').replace('{0}', a.port.toString()))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('error'))
          .width('100%')
      }, (a: FwAccess) => a.port.toString() + '_' + (a.client ?? '') + '_' + (a.server ?? '') + '_' + (a.iface ?? ''))

      Row({ space: 6 }) {
        this.chip(this.t('fwdSaveRuntime'), false, (): void => { this.fwdSaveRuntime(); })
        this.chip(this.t('reload'), false, (): void => { this.fwdReload(); })
      }
      .alignItems(VerticalAlign.Center)
      .width('100%')
      .margin({ top: 2 })
      .enabled(!this.busy)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ top: 8, bottom: 8, left: 10, right: 10 })
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .borderRadius(10)
    .margin({ bottom: 8 })
  }

  @Builder
  servicePickOverlay() {
    Column() {
      Column() {
        Row() {
          Text(this.t('fwdServices'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.close', iconSize: 18, iconColor: ThemeColor.token('onSurfaceVariant') })
            .onClick((): void => { this.servicePick = false; })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')

        TextInput({ text: this.serviceQuery, placeholder: this.t('search') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .height(38)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .margin({ top: 10 })
          .onChange((v: string) => { this.serviceQuery = v; })

        if (this.servicePickList().length === 0) {
          Text(this.t('fwIssueNothingMatched'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 20 })
        } else {
          List() {
            ForEach(this.servicePickList(), (name: string) => {
              ListItem() {
                Column() {
                  Text(name)
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(14)
                    .fontColor(ThemeColor.token('onSurface'))
                    .width('100%')
                  Text(this.serviceSpec(name))
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(11)
                    .fontColor(ThemeColor.token('onSurfaceVariant'))
                    .width('100%')
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .onClick((): void => { this.servicePickApply(name); })
              }
            }, (name: string) => name)
          }
          .layoutWeight(1)
          .width('100%')
          .margin({ top: 6 })
          .scrollBar(BarState.Auto)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .padding(14)
      .backgroundColor(ThemeColor.token('surface'))
      .borderRadius(16)
      .width('100%')
      .height('80%')
      .onClick((): void => {
      })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.End)
    .padding({ left: 14, right: 14, bottom: 14 })
    .backgroundColor('rgba(0,0,0,0.45)')
    .onClick((): void => { this.servicePick = false; })
  }
}
