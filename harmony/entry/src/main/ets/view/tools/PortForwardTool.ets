import { promptAction } from '@kit.ArkUI';
import { AppFont } from '../../service/AppFont';
import { AppStore, ServerInfo } from '../../store/AppStore';
import { ServerStatusService } from '../../service/ServerStatusService';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { ThemeIcon } from '../ThemeIcon';
import { ForwardSession, FwdKind, FwdStateCode } from '../../service/ForwardService';

const CONFIGS_KEY: string = 'portForwardConfigs';
const POLL_MS: number = 1000;

const ACTIVE_FORWARDS: Map<string, ForwardSession> = new Map();

function fwdKey(serverId: number, configId: string): string {
  return serverId.toString() + ':' + configId;
}

class FwdConfig {
  id: string = '';
  serverId: number = 0;
  name: string = '';
  type: string = 'local';
  localHost: string = '';
  localPort: number = 0;
  remoteHost: string = '';
  remotePort: number = 0;
}

class ListenPort {
  proto: string = '';
  state: string = '';
  local: string = '';
  peer: string = '';
  process: string = '';
}

@Component
export struct PortForwardTool {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop serverId: number = -1;
  @Prop @Watch('onExternalRefresh') refreshTick: number = 0;
  @State tab: string = 'rules';
  @State configs: FwdConfig[] = [];
  @State fwdStates: Map<string, number> = new Map();
  @State fwdErrors: Map<string, string> = new Map();
  @State ports: ListenPort[] = [];
  @State portsLoading: boolean = false;
  @State portsLoaded: boolean = false;
  @State showEditor: boolean = false;
  @State edId: string = '';
  @State edName: string = '';
  @State edType: string = 'local';
  @State edLocalHost: string = '';
  @State edLocalPort: string = '';
  @State edRemoteHost: string = '';
  @State edRemotePort: string = '';
  @State busy: boolean = false;
  private pollId: number = -1;

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.reload();
    this.pollId = setInterval((): void => { this.syncRuntimeStates(); }, POLL_MS);
  }

  aboutToDisappear(): void {
    if (this.pollId >= 0) {
      clearInterval(this.pollId);
      this.pollId = -1;
    }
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
    await this.loadConfigs();
    this.syncRuntimeStates();
    if (this.tab === 'ports') {
      this.loadPorts();
    }
  }

  private async loadConfigs(): Promise<void> {
    const raw: string = await AppStore.getString(CONFIGS_KEY, '[]');
    const list: FwdConfig[] = [];
    try {
      const parsed: FwdConfig[] = JSON.parse(raw) as FwdConfig[];
      for (const c of parsed) {
        const item: FwdConfig = new FwdConfig();
        item.id = c.id !== undefined ? c.id.toString() : '';
        item.serverId = c.serverId !== undefined ? c.serverId : -1;
        item.name = c.name !== undefined ? c.name : '';
        item.type = c.type !== undefined ? c.type : 'local';
        item.localHost = c.localHost !== undefined ? c.localHost : '';
        item.localPort = c.localPort !== undefined ? c.localPort : 0;
        item.remoteHost = c.remoteHost !== undefined ? c.remoteHost : '';
        item.remotePort = c.remotePort !== undefined ? c.remotePort : 0;
        if (item.serverId === this.serverId) {
          list.push(item);
        }
      }
    } catch (err) {
    }
    this.configs = list;
  }

  private async persistConfigs(next: FwdConfig[]): Promise<void> {
    const raw: string = await AppStore.getString(CONFIGS_KEY, '[]');
    const all: FwdConfig[] = [];
    try {
      const parsed: FwdConfig[] = JSON.parse(raw) as FwdConfig[];
      for (const c of parsed) {
        if (c.serverId !== this.serverId) {
          all.push(c);
        }
      }
    } catch (err) {
    }
    for (const c of next) {
      all.push(c);
    }
    await AppStore.putString(CONFIGS_KEY, JSON.stringify(all));
    this.configs = next;
  }

  private newConfigId(): string {
    return 'f' + Date.now().toString(36) + Math.floor(Math.random() * 100000).toString(36);
  }

  private syncRuntimeStates(): void {
    const dead: string[] = [];
    ACTIVE_FORWARDS.forEach((session: ForwardSession, key: string) => {
      const sep: number = key.indexOf(':');
      if (Number(key.substring(0, sep)) !== this.serverId) {
        return;
      }
      const configId: string = key.substring(sep + 1);
      const st: number = session.state();
      if (st === FwdStateCode.STARTING || st === FwdStateCode.ACTIVE) {
        this.fwdStates.set(configId, st);
      } else {
        if (st === FwdStateCode.ERROR) {
          this.fwdErrors.set(configId, session.errorText());
        }
        dead.push(key);
        this.fwdStates.delete(configId);
      }
    });
    for (const key of dead) {
      ACTIVE_FORWARDS.delete(key);
    }
  }

  private isOn(cfg: FwdConfig): boolean {
    const st: number | undefined = this.fwdStates.get(cfg.id);
    return st !== undefined && (st === FwdStateCode.STARTING || st === FwdStateCode.ACTIVE);
  }

  private displayAddr(cfg: FwdConfig): string {
    if (cfg.type === 'dynamic') {
      return cfg.localHost + ':' + cfg.localPort.toString() + ' (SOCKS5)';
    }
    if (cfg.type === 'remote') {
      return cfg.remoteHost + ':' + cfg.remotePort.toString() +
        ' → ' + cfg.localHost + ':' + cfg.localPort.toString();
    }
    return cfg.localHost + ':' + cfg.localPort.toString() +
      ' → ' + cfg.remoteHost + ':' + cfg.remotePort.toString();
  }

  private stopConfig(configId: string): void {
    const key: string = fwdKey(this.serverId, configId);
    const session: ForwardSession | undefined = ACTIVE_FORWARDS.get(key);
    if (session !== undefined) {
      session.stop();
      ACTIVE_FORWARDS.delete(key);
    }
    this.fwdStates.delete(configId);
  }

  private async toggleForward(cfg: FwdConfig): Promise<void> {
    if (this.busy) {
      return;
    }
    if (ACTIVE_FORWARDS.has(fwdKey(this.serverId, cfg.id))) {
      this.stopConfig(cfg.id);
      return;
    }
    this.busy = true;
    const server: ServerInfo | null = await this.findServer();
    if (server === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('serverNotFound') });
      this.busy = false;
      return;
    }
    const sid: number = await ServerStatusService.acquireSession(server);
    if (sid < 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('portForwardStartFailed') });
      this.busy = false;
      return;
    }
    const kind: number = cfg.type === 'remote' ? FwdKind.REMOTE :
      (cfg.type === 'dynamic' ? FwdKind.DYNAMIC : FwdKind.LOCAL);
    const session: ForwardSession | null = ForwardSession.start(sid, kind,
      cfg.localHost, cfg.localPort, cfg.remoteHost, cfg.remotePort);
    if (session === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('portForwardStartFailed') });
      this.busy = false;
      return;
    }
    ACTIVE_FORWARDS.set(fwdKey(this.serverId, cfg.id), session);
    this.fwdErrors.delete(cfg.id);
    this.fwdStates.set(cfg.id, FwdStateCode.STARTING);
    this.busy = false;
  }

  private openAdd(): void {
    this.edId = '';
    this.edName = '';
    this.edType = 'local';
    this.edLocalHost = '127.0.0.1';
    this.edLocalPort = '';
    this.edRemoteHost = '';
    this.edRemotePort = '';
    this.showEditor = true;
  }

  private openEdit(cfg: FwdConfig): void {
    this.edId = cfg.id;
    this.edName = cfg.name;
    this.edType = cfg.type;
    this.edLocalHost = cfg.localHost;
    this.edLocalPort = cfg.localPort.toString();
    this.edRemoteHost = cfg.remoteHost;
    this.edRemotePort = cfg.remotePort.toString();
    this.showEditor = true;
  }

  private async submitEditor(): Promise<void> {
    const name: string = this.edName.trim();
    const localHost: string = this.edLocalHost.trim();
    const localPort: number = Number(this.edLocalPort.trim());
    const remoteHost: string = this.edRemoteHost.trim();
    const remotePort: number = Number(this.edRemotePort.trim());
    if (name.length === 0 || localHost.length === 0 ||
      isNaN(localPort) || localPort <= 0 || localPort > 65535) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('portForwardInvalidInput') });
      return;
    }
    if (this.edType !== 'dynamic' &&
      (remoteHost.length === 0 || isNaN(remotePort) || remotePort <= 0 || remotePort > 65535)) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('portForwardInvalidInput') });
      return;
    }
    const item: FwdConfig = new FwdConfig();
    item.id = this.edId.length > 0 ? this.edId : this.newConfigId();
    item.serverId = this.serverId;
    item.name = name;
    item.type = this.edType;
    item.localHost = localHost;
    item.localPort = localPort;
    item.remoteHost = this.edType === 'dynamic' ? '' : remoteHost;
    item.remotePort = this.edType === 'dynamic' ? 0 : remotePort;
    const wasActive: boolean = ACTIVE_FORWARDS.has(fwdKey(this.serverId, item.id));
    this.stopConfig(item.id);
    const next: FwdConfig[] = [];
    let replaced: boolean = false;
    for (const c of this.configs) {
      if (c.id === item.id) {
        next.push(item);
        replaced = true;
      } else {
        next.push(c);
      }
    }
    if (!replaced) {
      next.push(item);
    }
    await this.persistConfigs(next);
    this.showEditor = false;
    if (wasActive) {
      this.toggleForward(item);
    }
  }

  private deleteConfig(cfg: FwdConfig): void {
    this.getUIContext().showAlertDialog({
      message: this.t('portForwardDeleteConfirmFmt').replace('{0}', cfg.name),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('delete'),
        fontColor: ThemeColor.token('error'),
        action: async () => {
          this.stopConfig(cfg.id);
          this.fwdErrors.delete(cfg.id);
          const next: FwdConfig[] = [];
          for (const c of this.configs) {
            if (c.id !== cfg.id) {
              next.push(c);
            }
          }
          await this.persistConfigs(next);
          this.showEditor = false;
        }
      }
    });
  }

  private ruleMenu(cfg: FwdConfig): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: cfg.name,
      buttons: [
        { text: this.t('edit'), color: ThemeColor.menuColor() },
        { text: this.t('delete'), color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.openEdit(cfg);
      } else if (res.index === 1) {
        this.deleteConfig(cfg);
      }
    });
  }

  private switchTab(tab: string): void {
    this.tab = tab;
    if (tab === 'ports' && !this.portsLoaded) {
      this.loadPorts();
    }
  }

  private async loadPorts(): Promise<void> {
    this.portsLoading = true;
    const server: ServerInfo | null = await this.findServer();
    if (server === null) {
      this.portsLoading = false;
      return;
    }
    const out: string = await ServerStatusService.runCommand(server,
      'ss -tulpn 2>/dev/null || netstat -tulpn 2>&1');
    const items: ListenPort[] = [];
    const seen: Record<string, boolean> = {};
    for (const rawLine of out.split('\n')) {
      const line: string = rawLine.trim();
      if (line.length === 0 || line.startsWith('Netid ') || line.startsWith('Proto ')) {
        continue;
      }
      const f: string[] = line.split(/\s+/);
      const item: ListenPort = new ListenPort();
      if (f[0] === 'tcp' || f[0] === 'udp' || f[0] === 'tcp6' || f[0] === 'udp6') {
        if (f.length < 6) {
          continue;
        }
        item.proto = f[0];
        item.state = f[1];
        item.local = f[4];
        item.peer = f[5];
      } else {
        if (f.length < 5) {
          continue;
        }
        item.proto = f[0];
        item.local = f[3];
        item.peer = f[4];
        item.state = f.length >= 7 ? f[5] : '';
      }
      const pm = line.match(/users:\(\(\("([^"]+)",pid=(\d+)/);
      if (pm !== null) {
        item.process = pm[1] + ' (' + pm[2] + ')';
      } else {
        const nm = line.match(/(\d+)\/(\S+)\s*$/);
        if (nm !== null) {
          item.process = nm[2] + ' (' + nm[1] + ')';
        }
      }
      const isListen: boolean = item.state === 'LISTEN' || item.state === 'UNCONN' ||
        (item.proto.indexOf('udp') === 0 && item.state.length === 0);
      if (!isListen) {
        continue;
      }
      const key: string = item.proto + '|' + item.local + '|' + item.process;
      if (seen[key] === true) {
        continue;
      }
      seen[key] = true;
      items.push(item);
    }
    items.sort((a: ListenPort, b: ListenPort): number => a.local.localeCompare(b.local));
    this.ports = items;
    this.portsLoaded = true;
    this.portsLoading = false;
  }

  build() {
    Column() {
      Row({ space: 6 }) {
        this.chip(this.t('portForwardRules'), this.tab === 'rules', () => { this.switchTab('rules'); })
        this.chip(this.t('listeningPorts'), this.tab === 'ports', () => { this.switchTab('ports'); })
        Blank()
        ThemeIcon({ iconKey: 'nav.add', iconSize: 18, iconColor: ThemeColor.token('primary') })
          .onClick(() => { this.openAdd(); })
      }
      .width('100%')

      if (this.tab === 'rules') {
        this.rulesBody()
      } else {
        this.portsBody()
      }
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  rulesBody() {
    Column() {
      if (this.configs.length === 0) {
        Column() {
          ThemeIcon({ iconKey: 'nav.transfer', iconSize: 48, iconColor: ThemeColor.token('onSurfaceVariant') })
          Text(this.t('empty'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 12 })
          Text(this.t('portForwardStartPrompt'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 6 })
        }
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .width('100%')
      } else {
        List({ space: 6 }) {
          ForEach(this.configs, (cfg: FwdConfig) => {
            ListItem() {
              Column() {
                Row() {
                  ThemeIcon({
                    iconKey: 'nav.transfer',
                    iconSize: 18,
                    iconColor: this.isOn(cfg) ? ThemeColor.token('primary') :
                      (this.fwdErrors.has(cfg.id) ? ThemeColor.token('error') :
                      ThemeColor.token('onSurfaceVariant'))
                  })
                    .margin({ right: 10 })
                  Column() {
                    Text(cfg.name)
                      .fontFamily(AppFont.familyName(this.uiFontGlobal))
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(this.displayAddr(cfg))
                      .fontFamily(AppFont.familyName(this.uiFontGlobal))
                      .fontSize(10)
                      .fontColor(ThemeColor.token('onSurfaceVariant'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .margin({ top: 2 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.isOn(cfg) })
                    .onChange((on: boolean) => {
                      if (on !== this.isOn(cfg)) {
                        this.toggleForward(cfg);
                      }
                    })
                  ThemeIcon({ iconKey: 'nav.more', iconSize: 18 })
                    .margin({ left: 8 })
                    .onClick(() => { this.ruleMenu(cfg); })
                }
                .width('100%')

                if (this.fwdStates.get(cfg.id) === FwdStateCode.STARTING) {
                  Text(this.t('portForwardStarting'))
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(10)
                    .fontColor(ThemeColor.token('primary'))
                    .width('100%')
                    .margin({ top: 4 })
                }
                if (this.fwdErrors.has(cfg.id)) {
                  Text(this.fwdErrors.get(cfg.id) ?? '')
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(10)
                    .fontColor(ThemeColor.token('error'))
                    .width('100%')
                    .margin({ top: 4 })
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .padding(12)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .borderRadius(12)
              .width('100%')
            }
          }, (cfg: FwdConfig) => cfg.id + '_' + cfg.type + '_' + this.displayAddr(cfg))
        }
        .layoutWeight(1)
        .width('100%')
        .margin({ top: 8 })
        .scrollBar(BarState.Off)
      }

      if (this.showEditor) {
        this.editorCard()
      }
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  editorCard() {
    Column({ space: 8 }) {
      Text(this.edId.length > 0 ? this.t('edit') : this.t('add'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
      TextInput({ text: this.edName, placeholder: this.t('name') }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(36)
        .fontSize(13)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .onChange((v: string) => { this.edName = v; })
      Row({ space: 6 }) {
        this.chip(this.t('portForwardTypeLocal'), this.edType === 'local', () => { this.edType = 'local'; })
        this.chip(this.t('portForwardTypeRemote'), this.edType === 'remote', () => { this.edType = 'remote'; })
        this.chip('SOCKS5', this.edType === 'dynamic', () => { this.edType = 'dynamic'; })
      }
      .width('100%')
      Row({ space: 8 }) {
        TextInput({ text: this.edLocalHost, placeholder: this.t('portForwardLocalHost') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(12)
          .onChange((v: string) => { this.edLocalHost = v; })
        TextInput({ text: this.edLocalPort, placeholder: this.t('portForwardLocalPort') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .type(InputType.Number)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(12)
          .onChange((v: string) => { this.edLocalPort = v; })
      }
      .width('100%')
      if (this.edType !== 'dynamic') {
        Row({ space: 8 }) {
          TextInput({ text: this.edRemoteHost, placeholder: this.t('portForwardRemoteHost') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(12)
            .onChange((v: string) => { this.edRemoteHost = v; })
          TextInput({ text: this.edRemotePort, placeholder: this.t('portForwardRemotePort') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .type(InputType.Number)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(12)
            .onChange((v: string) => { this.edRemotePort = v; })
        }
        .width('100%')
      }
      Row() {
        Button(this.t('cancel')).layoutWeight(1).height(34).backgroundColor(ThemeColor.token('outline'))
          .onClick(() => { this.showEditor = false; })
        Button(this.t('ok')).layoutWeight(1).height(34).margin({ left: 10 })
          .backgroundColor(ThemeColor.token('primary'))
          .onClick(() => { this.submitEditor(); })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .padding(14)
    .backgroundColor(ThemeColor.token('surface'))
    .borderRadius(14)
    .width('100%')
    .margin({ top: 10 })
  }

  @Builder
  portsBody() {
    Column() {
      Row() {
        Text(this.t('listeningPorts') + ' · ' + this.ports.length.toString())
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
        ThemeIcon({ iconKey: 'nav.refresh', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
          .onClick(() => { this.loadPorts(); })
      }
      .width('100%')

      if (this.portsLoading) {
        Column() {
          Text(this.t('loading'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.ports.length === 0) {
        Column() {
          Text(this.t('noOutput'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 6 }) {
          ForEach(this.ports, (p: ListenPort) => {
            ListItem() {
              Row() {
                Text(p.proto.toUpperCase())
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(p.proto.indexOf('tcp') === 0
                    ? ThemeColor.token('primary') : ThemeColor.token('tertiary'))
                  .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                  .borderRadius(8)
                  .backgroundColor(ThemeColor.token('primaryContainer'))
                Column() {
                  Text(p.local)
                    .fontFamily(AppFont.familyName(this.uiFontGlobal))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (p.process.length > 0) {
                    Text(p.process)
                      .fontFamily(AppFont.familyName(this.uiFontGlobal))
                      .fontSize(10)
                      .fontColor(ThemeColor.token('onSurfaceVariant'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .margin({ top: 2 })
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .margin({ left: 10 })
              }
              .padding(12)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .borderRadius(12)
              .width('100%')
            }
          }, (p: ListenPort) => p.proto + '_' + p.local + '_' + p.process)
        }
        .layoutWeight(1)
        .width('100%')
        .margin({ top: 8 })
        .scrollBar(BarState.Off)
      }
    }
    .layoutWeight(1)
    .width('100%')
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
