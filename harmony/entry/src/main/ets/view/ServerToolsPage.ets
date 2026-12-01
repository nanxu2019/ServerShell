import { AppFont } from '../service/AppFont';
import { promptAction } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { AppStore, ServerInfo } from '../store/AppStore';
import { ServerStatusService } from '../service/ServerStatusService';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';
import { I18n } from '../service/I18n';
import { FirewallTool } from './tools/FirewallTool';
import { StorageTool } from './tools/StorageTool';
import { CronTool } from './tools/CronTool';
import { SharesTool } from './tools/SharesTool';
import { DesktopTool } from './tools/DesktopTool';
import { PortForwardTool } from './tools/PortForwardTool';

class ProcessInfo {
  pid: string = '';
  ppid: string = '';
  user: string = '';
  command: string = '';
  cpu: number = 0;
  mem: number = 0;
  rssMb: number = 0;
  stat: string = '';
  args: string = '';
}

class ServiceInfo {
  unit: string = '';
  active: string = '';
  sub: string = '';
  description: string = '';
  scope: string = 'system';
}

class UserInfo {
  name: string = '';
  uid: number = 0;
  gid: number = 0;
  home: string = '';
  shell: string = '';
}

class GroupInfo {
  name: string = '';
  gid: number = 0;
  members: string = '';
}

@Component
export struct ServerToolsPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop serverId: number = -1;
  @Prop tool: string = '';
  onClose: () => void = () => {
  };

  @State loading: boolean = false;
  @State serverName: string = '';
  @State rawText: string = '';
  @State loadAvg: string = '';
  @State processCount: number = 0;
  @State processes: ProcessInfo[] = [];
  @State processSearch: string = '';
  @State processSort: string = 'cpu';
  @State processThreads: boolean = false;
  @State selectedProcess: ProcessInfo | null = null;
  @State services: ServiceInfo[] = [];
  @State serviceSearch: string = '';
  @State serviceScope: string = 'all';
  @State selectedService: ServiceInfo | null = null;
  @State detailText: string = '';
  @State users: UserInfo[] = [];
  @State groups: GroupInfo[] = [];
  @State userTab: string = 'user';
  @State userScope: string = 'all';
  @State showAddUser: boolean = false;
  @State addUser: string = '';
  @State addUserPassword: string = '';
  @State addUserShell: string = '/bin/bash';
  @State refreshTick: number = 0;

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    if (this.tool === 'firewall' || this.tool === 'storage' || this.tool === 'cron' ||
      this.tool === 'shares' || this.tool === 'desktop' || this.tool === 'ports') {
      const bypassServer: ServerInfo | null = await this.findServer();
      if (bypassServer !== null) {
        this.serverName = bypassServer.name.length > 0 ? bypassServer.name : bypassServer.ip;
      }
      this.refreshTick++;
      this.loading = false;
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      this.rawText = this.t('serverNotFound');
      this.loading = false;
      return;
    }
    this.serverName = server.name.length > 0 ? server.name : server.ip;
    if (this.tool === 'process') {
      await this.loadProcesses(server);
    } else if (this.tool === 'services') {
      await this.loadServices(server);
    } else if (this.tool === 'users') {
      await this.loadUsers(server);
    }
    this.loading = false;
  }

  private section(out: string, tag: string): string {
    const marker: string = '###' + tag;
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

  private pageTitle(): string {
    if (this.tool === 'process') return this.t('process');
    if (this.tool === 'services') return this.t('services');
    if (this.tool === 'users') return this.t('systemUsers');
    if (this.tool === 'cron') return this.t('scheduledTasks');
    if (this.tool === 'ports') return this.t('portForward');
    if (this.tool === 'shares') return this.t('shares');
    if (this.tool === 'power') return this.t('power');
    if (this.tool === 'storage') return this.t('storage');
    if (this.tool === 'firewall') return this.t('firewall');
    if (this.tool === 'desktop') return this.t('remoteDesktop');
    return this.t('tools');
  }

  private async loadProcesses(server: ServerInfo): Promise<void> {
    const out: string = await ServerStatusService.runCommand(server,
      "cat /proc/loadavg 2>/dev/null; echo '#PS'; " +
        (this.processThreads ? 'ps -eLo' : 'ps -eo') +
        ' pid=,ppid=,user=,comm=,pcpu=,pmem=,rss=,stat=,args= --sort=-pcpu 2>/dev/null | head -n 160');
    const lines: string[] = out.split('\n');
    const items: ProcessInfo[] = [];
    for (const raw of lines) {
      const line = raw.trim();
      if (line.length === 0) {
        continue;
      }
      if (line.startsWith('#PS')) {
        continue;
      }
      if (this.loadAvg.length === 0 && !line.startsWith('#')) {
        const m = line.match(/^([\d.]+)\s+([\d.]+)\s+([\d.]+)/);
        if (m !== null) {
          this.loadAvg = m[1] + ' · ' + m[2] + ' · ' + m[3];
          continue;
        }
      }
      const p = line.match(/^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(.*)$/);
      if (p === null) {
        continue;
      }
      const item = new ProcessInfo();
      item.pid = p[1];
      item.ppid = p[2];
      item.user = p[3];
      item.command = p[4];
      item.cpu = Number(p[5]);
      item.mem = Number(p[6]);
      item.rssMb = Number(p[7]) / 1024;
      item.stat = p[8];
      item.args = p[9].length > 0 ? p[9] : p[4];
      if (!Number.isNaN(item.cpu)) {
        items.push(item);
      }
    }
    this.processCount = items.length;
    this.processes = this.sortProcesses(items);
  }

  private sortProcesses(items: ProcessInfo[]): ProcessInfo[] {
    const out: ProcessInfo[] = [];
    for (const p of items) {
      out.push(p);
    }
    out.sort((a: ProcessInfo, b: ProcessInfo): number => {
      if (this.processSort === 'mem') {
        return b.mem - a.mem;
      }
      if (this.processSort === 'rss') {
        return b.rssMb - a.rssMb;
      }
      if (this.processSort === 'pid') {
        return Number(a.pid) - Number(b.pid);
      }
      return b.cpu - a.cpu;
    });
    return out;
  }

  private filteredProcesses(): ProcessInfo[] {
    const keyword = this.processSearch.trim().toLowerCase();
    const out: ProcessInfo[] = [];
    for (const p of this.processes) {
      if (keyword.length === 0 ||
        p.command.toLowerCase().indexOf(keyword) >= 0 ||
        p.user.toLowerCase().indexOf(keyword) >= 0 ||
        p.pid.indexOf(keyword) >= 0) {
        out.push(p);
      }
    }
    return out;
  }

  private async copyProcess(p: ProcessInfo): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, p.args);
      await pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: this.t('commandCopied') });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('copyFailed') });
    }
  }

  private async signalProcess(p: ProcessInfo, force: boolean): Promise<void> {
    this.getUIContext().showAlertDialog({
      message: (force ? this.t('killProcessFmt') : this.t('stopProcessFmt'))
        .replace('{0}', p.pid).replace('{1}', p.command),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: force ? this.t('forceKill') : this.t('stop'),
        fontColor: ThemeColor.token('error'),
        action: async () => {
          const server = await this.findServer();
          if (server === null) {
            return;
          }
          const sig = force ? '-9' : '-15';
          await ServerStatusService.runCommand(server, 'kill ' + sig + ' ' + p.pid + ' 2>&1');
          this.getUIContext().getPromptAction().showToast({ message: this.t('signalSent') });
          await this.load();
        }
      }
    });
  }

  private async loadServices(server: ServerInfo): Promise<void> {
    const scopeCmd = this.serviceScope === 'user' ? 'systemctl --user' : 'systemctl';
    const out: string = await ServerStatusService.runCommand(server,
      scopeCmd + ' list-units --type=service --all --no-legend --plain 2>&1 | head -n 180');
    const items: ServiceInfo[] = [];
    for (const raw of out.split('\n')) {
      const line = raw.trim();
      if (line.length === 0 || line.indexOf('Failed to') >= 0) {
        continue;
      }
      const parts = line.split(/\s+/);
      if (parts.length < 4) {
        continue;
      }
      const item = new ServiceInfo();
      item.unit = parts[0];
      item.active = parts[1];
      item.sub = parts[2];
      item.description = line.substring(line.indexOf(parts[3]) + parts[3].length).trim();
      item.scope = this.serviceScope === 'user' ? 'user' : 'system';
      items.push(item);
    }
    this.services = items;
  }

  private filteredServices(): ServiceInfo[] {
    const keyword = this.serviceSearch.trim().toLowerCase();
    const out: ServiceInfo[] = [];
    for (const s of this.services) {
      if (keyword.length === 0 || s.unit.toLowerCase().indexOf(keyword) >= 0 ||
        s.description.toLowerCase().indexOf(keyword) >= 0) {
        out.push(s);
      }
    }
    return out;
  }

  private failedServices(): ServiceInfo[] {
    const out: ServiceInfo[] = [];
    for (const s of this.filteredServices()) {
      if (s.active.toLowerCase() === 'failed') {
        out.push(s);
      }
    }
    return out;
  }

  private async serviceAction(service: ServiceInfo, action: string): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    const scopeCmd = service.scope === 'user' ? 'systemctl --user' : 'systemctl';
    await ServerStatusService.runCommand(server, scopeCmd + ' ' + action + ' ' + service.unit + ' 2>&1');
    await this.load();
  }

  private async serviceDetail(service: ServiceInfo, kind: string): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    const scopeCmd = service.scope === 'user' ? 'systemctl --user' : 'systemctl';
    if (kind === 'status') {
      this.detailText = await ServerStatusService.runCommand(server,
        scopeCmd + ' status ' + service.unit + ' --no-pager 2>&1 | head -n 80');
    } else if (kind === 'logs') {
      this.detailText = await ServerStatusService.runCommand(server,
        'journalctl -u ' + service.unit + ' -n 100 --no-pager 2>&1 | head -n 120');
    } else {
      this.detailText = await ServerStatusService.runCommand(server,
        scopeCmd + ' cat ' + service.unit + ' 2>&1 | head -n 120');
    }
  }

  private async loadUsers(server: ServerInfo): Promise<void> {
    const out: string = await ServerStatusService.runCommand(server, 'getent passwd 2>&1');
    const items: UserInfo[] = [];
    for (const raw of out.split('\n')) {
      const line = raw.trim();
      if (line.length === 0) {
        continue;
      }
      const f = line.split(':');
      if (f.length < 7) {
        continue;
      }
      const item = new UserInfo();
      item.name = f[0];
      item.uid = Number(f[2]);
      item.gid = Number(f[3]);
      item.home = f[5];
      item.shell = f[6];
      if (!Number.isNaN(item.uid)) {
        items.push(item);
      }
    }
    this.users = items;
    const gout: string = await ServerStatusService.runCommand(server, 'getent group 2>&1');
    const groups: GroupInfo[] = [];
    for (const raw of gout.split('\n')) {
      const line = raw.trim();
      if (line.length === 0) {
        continue;
      }
      const f = line.split(':');
      if (f.length < 4) {
        continue;
      }
      const item = new GroupInfo();
      item.name = f[0];
      item.gid = Number(f[2]);
      item.members = f[3];
      if (!Number.isNaN(item.gid)) {
        groups.push(item);
      }
    }
    this.groups = groups;
  }

  private filteredUsers(): UserInfo[] {
    const out: UserInfo[] = [];
    for (const u of this.users) {
      const system = u.uid < 1000;
      if (this.userScope === 'normal' && (system && u.uid !== 0)) {
        continue;
      }
      if (this.userScope === 'system' && (!system || u.uid === 0)) {
        continue;
      }
      out.push(u);
    }
    return out;
  }

  private filteredGroups(): GroupInfo[] {
    const out: GroupInfo[] = [];
    for (const g of this.groups) {
      const system = g.gid < 1000;
      if (this.userScope === 'normal' && system) {
        continue;
      }
      if (this.userScope === 'system' && !system) {
        continue;
      }
      out.push(g);
    }
    return out;
  }

  private async submitAddUser(): Promise<void> {
    const name = this.addUser.trim();
    if (name.length === 0 || name.match(/^[a-z_][a-z0-9_-]*$/) === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('invalidUserName') });
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    const createCmd = 'useradd -m -s ' + this.addUserShell + ' ' + name + ' 2>&1';
    const r = await ServerStatusService.runCommand(server, createCmd);
    if (this.addUserPassword.length > 0 && r.toLowerCase().indexOf('error') < 0) {
      const payload: Uint8Array = util.TextEncoder.create('utf-8').encodeInto(name + ':' + this.addUserPassword);
      const b64: string = new util.Base64Helper().encodeToStringSync(payload);
      await ServerStatusService.runCommand(server, "echo '" + b64 + "' | base64 -d | chpasswd 2>&1");
    }
    this.showAddUser = false;
    this.addUser = '';
    this.addUserPassword = '';
    await this.load();
  }

  private async powerAction(action: string): Promise<void> {
    this.getUIContext().showAlertDialog({
      message: this.t('confirmExecuteFmt').replace('{0}', action),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('confirm'),
        fontColor: ThemeColor.token('error'),
        action: async () => {
          const server = await this.findServer();
          if (server === null) {
            return;
          }
          await ServerStatusService.runCommand(server, 'systemctl ' + action + ' 2>&1');
          this.getUIContext().getPromptAction().showToast({ message: this.t('sentActionFmt').replace('{0}', action) });
        }
      }
    });
  }

  build() {
    Stack() {
      Column() {
        Row() {
          ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36)
            .onClick(() => { this.onClose(); })
          Column() {
            Text(this.pageTitle()).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(18).fontWeight(FontWeight.Bold)
            Text(this.serverName).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(11).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.refresh', iconSize: 18 })
            .margin({ right: 16 })
            .onClick(() => { this.load(); })
        }
        .width('100%')
        .padding({ left: 12, right: 16, top: 10, bottom: 8 })

        if (this.loading) {
          Column() { Text(this.t('loading')).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('onSurfaceVariant')) }
            .layoutWeight(1)
            .width('100%')
            .justifyContent(FlexAlign.Center)
        } else {
          this.toolBody()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.token('surface'))
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  toolBody() {
    if (this.tool === 'process') {
      this.processPage()
    } else if (this.tool === 'services') {
      this.servicePage()
    } else if (this.tool === 'users') {
      this.userPage()
    } else if (this.tool === 'cron') {
      CronTool({ serverId: this.serverId, refreshTick: this.refreshTick })
    } else if (this.tool === 'power') {
      this.powerPage()
    } else if (this.tool === 'ports') {
      PortForwardTool({ serverId: this.serverId, refreshTick: this.refreshTick })
    } else if (this.tool === 'storage') {
      StorageTool({ serverId: this.serverId, refreshTick: this.refreshTick })
    } else if (this.tool === 'firewall') {
      FirewallTool({ serverId: this.serverId, refreshTick: this.refreshTick })
    } else if (this.tool === 'shares') {
      SharesTool({ serverId: this.serverId, refreshTick: this.refreshTick })
    } else if (this.tool === 'desktop') {
      DesktopTool({ serverId: this.serverId, refreshTick: this.refreshTick })
    } else {
      Column() {
        Scroll() {
          Text(this.rawText.length > 0 ? this.rawText : this.t('noOutput')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurface'))
            .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
      .layoutWeight(1)
      .width('100%')
    }
  }

  @Builder
  processPage() {
    Column() {
      TextInput({ text: this.processSearch, placeholder: this.t('searchProcessHint') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(38)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .onChange((v: string) => { this.processSearch = v; })

      Row() {
        Text('load ' + (this.loadAvg.length > 0 ? this.loadAvg : '--')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
        Text(this.t('processCountFmt').replace('{0}', this.processCount.toString())).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
      }
      .width('100%')
      .margin({ top: 8 })

      Row({ space: 6 }) {
        this.chip('CPU ↓', this.processSort === 'cpu', () => { this.processSort = 'cpu'; this.load(); })
        this.chip('MEM', this.processSort === 'mem', () => { this.processSort = 'mem'; this.load(); })
        this.chip('RSS', this.processSort === 'rss', () => { this.processSort = 'rss'; this.load(); })
        this.chip('PID', this.processSort === 'pid', () => { this.processSort = 'pid'; this.load(); })
      }
      .width('100%')
      .margin({ top: 8 })

      Row() {
        Text(this.t('showKernelThreads')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.processThreads })
          .onChange((on: boolean) => {
            this.processThreads = on;
            this.load();
          })
      }
      .width('100%')
      .margin({ top: 6 })

      List({ space: 6 }) {
        ForEach(this.filteredProcesses(), (p: ProcessInfo) => {
          ListItem() {
            Column() {
              Row() {
                Text(p.command).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14).fontWeight(FontWeight.Medium).layoutWeight(1)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(p.cpu.toFixed(1) + '%').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('primary'))
              }
              .width('100%')
              Row() {
                Text(p.pid + ' · ' + p.user).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).layoutWeight(1)
                Text((p.mem.toFixed(1) + '% · ' + p.rssMb.toFixed(1) + ' MB')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant'))
              }
              .width('100%')
              .margin({ top: 3 })

              if (this.selectedProcess !== null && this.selectedProcess.pid === p.pid) {
                Column() {
                  Text(p.args).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(11).fontColor(ThemeColor.token('onSurface')).width('100%')
                  Text('PID ' + p.pid + ' · PPID ' + p.ppid + ' · ' + this.t('status') + ' ' + p.stat).fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).width('100%').margin({ top: 4 })
                  Row({ space: 8 }) {
                    Button(this.t('copy'), { stateEffect: true })
                      .height(32).fontSize(12).layoutWeight(1)
                      .backgroundColor(ThemeColor.token('primaryContainer')).fontColor(ThemeColor.token('primary'))
                      .onClick(() => { this.copyProcess(p); })
                    Button(this.t('stop'), { stateEffect: true })
                      .height(32).fontSize(12).layoutWeight(1)
                      .backgroundColor(ThemeColor.token('surface')).fontColor(ThemeColor.token('error'))
                      .onClick(() => { this.signalProcess(p, false); })
                    Button(this.t('forceKill'), { stateEffect: true })
                      .height(32).fontSize(12).layoutWeight(1)
                      .backgroundColor(ThemeColor.token('surface')).fontColor(ThemeColor.token('error'))
                      .onClick(() => { this.signalProcess(p, true); })
                  }
                  .width('100%')
                  .margin({ top: 8 })
                }
                .padding(10)
                .margin({ top: 6 })
                .borderRadius(10)
                .backgroundColor(ThemeColor.token('surfaceContainer'))
              }
            }
            .padding(12)
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .width('100%')
            .onClick(() => {
              this.selectedProcess = this.selectedProcess !== null && this.selectedProcess.pid === p.pid
                ? null : p;
            })
          }
        }, (p: ProcessInfo) => p.pid + '_' + p.cpu.toFixed(2) + '_' + p.stat)
      }
      .layoutWeight(1)
      .width('100%')
      .margin({ top: 8 })
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  servicePage() {
    Column() {
      TextInput({ text: this.serviceSearch, placeholder: this.t('searchUnitHint') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(38)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .onChange((v: string) => { this.serviceSearch = v; })

      Row({ space: 6 }) {
        this.chip(this.t('all'), this.serviceScope === 'all', () => { this.serviceScope = 'all'; this.load(); })
        this.chip(this.t('system'), this.serviceScope === 'system', () => { this.serviceScope = 'system'; this.load(); })
        this.chip(this.t('user'), this.serviceScope === 'user', () => { this.serviceScope = 'user'; this.load(); })
      }
      .width('100%')
      .margin({ top: 8 })

      if (this.failedServices().length > 0) {
        Column() {
          Text(this.t('needsAttention')).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(12).fontColor(ThemeColor.token('primary')).width('100%')
          ForEach(this.failedServices(), (s: ServiceInfo) => {
            Row() {
              Column() {
                Text(s.unit).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontWeight(FontWeight.Medium)
                Text(s.active + ' · ' + s.sub).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Button(this.t('logs')).fontSize(10).height(26)
                .onClick(() => { this.serviceDetail(s, 'logs'); this.selectedService = s; })
            }
            .width('100%')
            .padding(10)
            .margin({ top: 6 })
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
          }, (s: ServiceInfo) => s.unit)
        }
        .padding(10)
        .margin({ top: 8 })
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(12)
        .width('100%')
      }

      List({ space: 6 }) {
        ForEach(this.filteredServices(), (s: ServiceInfo) => {
          ListItem() {
            Row() {
              Text(s.active.toLowerCase() === 'failed' ? '●' : '●').fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(s.active.toLowerCase() === 'failed' ? ThemeColor.token('error') : ThemeColor.token('tertiary'))
              Column() {
                Text(s.unit).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontWeight(FontWeight.Medium).maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text((s.scope === 'user' ? s.sub + ' · ' + this.t('user') : s.sub + ' · ' + this.t('system')) + ' · ' + s.description).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .margin({ left: 6 })
              ThemeIcon({ iconKey: 'nav.more', iconSize: 18 })
                .onClick(() => {
                  this.getUIContext().getPromptAction().showActionMenu({
                    title: s.unit,
                    buttons: [
                      { text: this.t('stop'), color: ThemeColor.menuColor() },
                      { text: this.t('reboot'), color: ThemeColor.menuColor() },
                      { text: this.t('status'), color: ThemeColor.menuColor() },
                      { text: this.t('fullLogs'), color: ThemeColor.menuColor() },
                      { text: this.t('unitFile'), color: ThemeColor.menuColor() }
                    ]
                  }).then((res: promptAction.ActionMenuSuccessResponse) => {
                    if (res.index === 0) {
                      this.serviceAction(s, 'stop');
                    } else if (res.index === 1) {
                      this.serviceAction(s, 'restart');
                    } else if (res.index === 2) {
                      this.serviceDetail(s, 'status');
                      this.selectedService = s;
                    } else if (res.index === 3) {
                      this.serviceDetail(s, 'logs');
                      this.selectedService = s;
                    } else if (res.index === 4) {
                      this.serviceDetail(s, 'file');
                      this.selectedService = s;
                    }
                  });
                })
            }
            .padding(12)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .borderRadius(12)
            .width('100%')
            .onClick(() => { this.selectedService = s; })
          }
        }, (s: ServiceInfo) => s.unit + s.active + s.sub)
      }
      .layoutWeight(1)
      .width('100%')
      .margin({ top: 8 })

      if (this.selectedService !== null && this.detailText.length > 0) {
        Column() {
          Text(this.selectedService.unit).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontWeight(FontWeight.Bold).width('100%')
          Scroll() {
            Text(this.detailText).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('onSurface')).width('100%')
          }
          .height(160)
          .margin({ top: 6 })
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(8)
        }
        .padding(10)
        .backgroundColor(ThemeColor.token('surfaceContainerLow'))
        .borderRadius(12)
        .width('100%')
        .margin({ top: 8 })
      }
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  userPage() {
    Column() {
      Row({ space: 6 }) {
        this.chip(this.t('user'), this.userTab === 'user', () => { this.userTab = 'user'; })
        this.chip(this.t('userGroup'), this.userTab === 'group', () => { this.userTab = 'group'; })
        Blank()
        ThemeIcon({ iconKey: 'nav.add', iconSize: 18, iconColor: ThemeColor.token('primary') })
          .onClick(() => { this.showAddUser = true; })
      }
      .width('100%')

      Row({ space: 6 }) {
        this.chip(this.t('all'), this.userScope === 'all', () => { this.userScope = 'all'; })
        this.chip(this.t('normal'), this.userScope === 'normal', () => { this.userScope = 'normal'; })
        this.chip(this.t('system'), this.userScope === 'system', () => { this.userScope = 'system'; })
      }
      .width('100%')
      .margin({ top: 8 })

      if (this.userTab === 'user') {
        List({ space: 6 }) {
          ForEach(this.filteredUsers(), (u: UserInfo) => {
            ListItem() {
              Row() {
                Text(u.uid.toString()).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(11).fontColor(ThemeColor.token('onSurfaceVariant')).width(56)
                Column() {
                  Text(u.name).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontWeight(FontWeight.Medium)
                  Text(u.home + ' · ' + u.shell).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(u.uid === 0 ? this.t('currentAccount') : '').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('primary'))
              }
              .padding(12)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .borderRadius(12)
              .width('100%')
            }
          }, (u: UserInfo) => u.name + u.uid.toString())
        }
        .layoutWeight(1)
        .width('100%')
        .margin({ top: 8 })
      } else {
        List({ space: 6 }) {
          ForEach(this.filteredGroups(), (g: GroupInfo) => {
            ListItem() {
              Row() {
                Text(g.gid.toString()).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(11).fontColor(ThemeColor.token('onSurfaceVariant')).width(56)
                Column() {
                  Text(g.name).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontWeight(FontWeight.Medium)
                  Text(g.members.length > 0 ? g.members : this.t('noMembers')).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10)
                    .fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .padding(12)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .borderRadius(12)
              .width('100%')
            }
          }, (g: GroupInfo) => g.name + g.gid.toString())
        }
        .layoutWeight(1)
        .width('100%')
        .margin({ top: 8 })
      }

      if (this.showAddUser) {
        Column({ space: 8 }) {
          Text(this.t('addUser')).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(16).fontWeight(FontWeight.Bold).width('100%')
          TextInput({ text: this.addUser, placeholder: this.t('userName') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36).onChange((v: string) => { this.addUser = v; })
          TextInput({ text: this.addUserPassword, placeholder: this.t('passwordOptional') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .type(InputType.Password)
            .height(36).onChange((v: string) => { this.addUserPassword = v; })
          TextInput({ text: this.addUserShell, placeholder: '/bin/bash' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36).onChange((v: string) => { this.addUserShell = v; })
          Row() {
            Button(this.t('cancel')).layoutWeight(1).height(34).backgroundColor(ThemeColor.token('outline'))
              .onClick(() => { this.showAddUser = false; })
            Button(this.t('ok')).layoutWeight(1).height(34).margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick(() => { this.submitAddUser(); })
          }
          .width('100%')
          .margin({ top: 8 })
        }
        .padding(14)
        .backgroundColor(ThemeColor.token('surface'))
        .borderRadius(14)
        .width('100%')
        .margin({ top: 10 })
      }
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  powerPage() {
    Column({ space: 10 }) {
      this.powerRow(this.t('suspend'), 'suspend')
      this.powerRow(this.t('reboot'), 'reboot')
      this.powerRow(this.t('poweroff'), 'poweroff')
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  powerRow(label: string, action: string) {
    Row() {
      ThemeIcon({ iconKey: 'nav.power', iconSize: 16 })
        .margin({ right: 10 })
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(15).layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18 })
    }
    .padding(14)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .onClick(() => { this.powerAction(action); })
  }

  @Builder
  chip(label: string, active: boolean, action: () => void) {
    Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .onClick(action)
  }
}
