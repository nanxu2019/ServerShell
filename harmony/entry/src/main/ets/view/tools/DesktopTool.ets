import { AppFont } from '../../service/AppFont';
import { AppStore, ServerInfo } from '../../store/AppStore';
import { ServerStatusService } from '../../service/ServerStatusService';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { ThemeIcon } from '../ThemeIcon';
import { RemoteDesktopSession, VncSession } from '../../service/VncService';
import { RdpSession } from '../../service/RdpService';
import { DesktopViewer } from './DesktopViewer';

const PROFILES_KEY: string = 'remoteDesktopProfiles';

class RdProfile {
  id: string = '';
  serverId: number = 0;
  name: string = '';
  protocol: string = 'rdp';
  host: string = '127.0.0.1';
  port: number = 3389;
  username: string = '';
  domain: string = '';
  password: string = '';
  savePassword: boolean = false;
  viewOnly: boolean = false;
  shared: boolean = true;
}

class DesktopSvc {
  name: string = '';
  state: string = 'inactive';
}

@Component
export struct DesktopTool {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop serverId: number = -1;
  @Prop @Watch('onExternalRefresh') refreshTick: number = 0;
  @State loading: boolean = true;
  @State errorText: string = '';
  @State profiles: RdProfile[] = [];
  @State svcs: DesktopSvc[] = [];
  @State ports: string[] = [];
  @State tools: string[] = [];
  @State showEditor: boolean = false;
  @State edId: string = '';
  @State edName: string = '';
  @State edProto: string = 'rdp';
  @State edHost: string = '';
  @State edPort: string = '3389';
  @State edUser: string = '';
  @State edDomain: string = '';
  @State edPass: string = '';
  @State edSavePass: boolean = false;
  @State edViewOnly: boolean = false;
  @State edShared: boolean = true;
  @State busy: boolean = false;
  @State viewerOpen: boolean = false;
  @State viewerTitle: string = '';
  @State viewerViewOnly: boolean = false;
  private viewerSession: RemoteDesktopSession | null = null;
  private viewerProfile: RdProfile | null = null;

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.reload();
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
    await this.loadProfiles();
    const server = await this.findServer();
    if (server === null) {
      this.errorText = this.t('serverNotFound');
      this.loading = false;
      return;
    }
    const out: string = await ServerStatusService.runCommand(server,
      "echo '###ACT'; systemctl is-active xrdp xrdp-sesman vncserver-x11-serviced 2>&1; " +
      "echo '###PORTS'; ss -tln 2>/dev/null | grep -E ':(3389|3390|590[0-9]|5800)'; " +
      "echo '###TOOLS'; for t in xrdp vncserver vncserver-x11 tigervncserver x11vnc; do command -v $t 2>/dev/null; done");
    if (out.trim().length === 0) {
      this.errorText = this.t('fwProbeFailed');
      this.loading = false;
      return;
    }
    this.errorText = '';
    const section = (tag: string): string => {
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
    };
    const actLines: string[] = section('ACT').split('\n').map((l: string) => l.trim());
    const names: string[] = ['xrdp', 'xrdp-sesman', 'vncserver-x11-serviced'];
    const svcs: DesktopSvc[] = [];
    for (let i: number = 0; i < names.length; i++) {
      const s: DesktopSvc = new DesktopSvc();
      s.name = names[i];
      s.state = i < actLines.length && actLines[i].length > 0 ? actLines[i] : 'inactive';
      svcs.push(s);
    }
    this.svcs = svcs;
    const ports: string[] = [];
    for (const rawLine of section('PORTS').split('\n')) {
      const line: string = rawLine.trim();
      if (line.length > 0) {
        ports.push(line);
      }
    }
    this.ports = ports;
    const tools: string[] = [];
    for (const rawLine of section('TOOLS').split('\n')) {
      const line: string = rawLine.trim();
      if (line.length > 0) {
        tools.push(line);
      }
    }
    this.tools = tools;
    this.loading = false;
  }

  private async loadProfiles(): Promise<void> {
    const raw: string = await AppStore.getString(PROFILES_KEY, '[]');
    const list: RdProfile[] = [];
    try {
      const parsed: RdProfile[] = JSON.parse(raw) as RdProfile[];
      for (const p of parsed) {
        const item: RdProfile = new RdProfile();
        item.id = p.id !== undefined ? p.id.toString() : '';
        item.serverId = p.serverId !== undefined ? p.serverId : -1;
        item.name = p.name !== undefined ? p.name : '';
        item.protocol = p.protocol !== undefined ? p.protocol : 'rdp';
        item.host = p.host !== undefined ? p.host : '127.0.0.1';
        item.port = p.port !== undefined ? p.port : 3389;
        item.username = p.username !== undefined ? p.username : '';
        item.domain = p.domain !== undefined ? p.domain : '';
        item.password = p.password !== undefined ? p.password : '';
        item.savePassword = p.savePassword !== undefined ? p.savePassword : false;
        item.viewOnly = p.viewOnly !== undefined ? p.viewOnly : false;
        item.shared = p.shared !== undefined ? p.shared : true;
        if (item.serverId === this.serverId) {
          list.push(item);
        }
      }
    } catch (err) {
    }
    this.profiles = list;
  }

  private async persistProfiles(next: RdProfile[]): Promise<void> {
    const raw: string = await AppStore.getString(PROFILES_KEY, '[]');
    const all: RdProfile[] = [];
    try {
      const parsed: RdProfile[] = JSON.parse(raw) as RdProfile[];
      for (const p of parsed) {
        if (p.serverId !== this.serverId) {
          all.push(p);
        }
      }
    } catch (err) {
    }
    for (const p of next) {
      all.push(p);
    }
    await AppStore.putString(PROFILES_KEY, JSON.stringify(all));
    this.profiles = next;
  }

  private newProfileId(): string {
    return 'p' + Date.now().toString(36) + Math.floor(Math.random() * 100000).toString(36);
  }

  private isAsciiPrintable(s: string): boolean {
    for (let i: number = 0; i < s.length; i++) {
      const c: number = s.charCodeAt(i);
      if (c < 0x20 || c > 0x7E) {
        return false;
      }
    }
    return true;
  }

  private openAdd(): void {
    this.edId = '';
    this.edName = '';
    this.edProto = 'rdp';
    this.edHost = '127.0.0.1';
    this.edPort = '3389';
    this.edUser = '';
    this.edDomain = '';
    this.edPass = '';
    this.edSavePass = false;
    this.edViewOnly = false;
    this.edShared = true;
    this.showEditor = true;
  }

  private openEdit(p: RdProfile): void {
    this.edId = p.id;
    this.edName = p.name;
    this.edProto = p.protocol;
    this.edHost = p.host;
    this.edPort = p.port.toString();
    this.edUser = p.username;
    this.edDomain = p.domain;
    this.edPass = p.savePassword ? p.password : '';
    this.edSavePass = p.savePassword;
    this.edViewOnly = p.viewOnly;
    this.edShared = p.shared;
    this.showEditor = true;
  }

  private switchProto(proto: string): void {
    const oldDefault: number = this.edProto === 'vnc' ? 5900 : 3389;
    const newDefault: number = proto === 'vnc' ? 5900 : 3389;
    if (this.edPort.trim() === oldDefault.toString() || this.edPort.trim().length === 0) {
      this.edPort = newDefault.toString();
    }
    this.edProto = proto;
  }

  private async submitEditor(): Promise<void> {
    const name: string = this.edName.trim();
    const host: string = this.edHost.trim();
    const port: number = Number(this.edPort.trim());
    if (name.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('rdErrNameRequired') });
      return;
    }
    if (name.length > 64 || name.indexOf('\n') >= 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('remoteDesktopNameInvalid') });
      return;
    }
    for (const p of this.profiles) {
      if (p.id !== this.edId && p.name === name) {
        this.getUIContext().getPromptAction().showToast({ message: this.t('remoteDesktopUniqueName') });
        return;
      }
    }
    if (host.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('rdErrHostPortRequired') });
      return;
    }
    if (host.indexOf(' ') >= 0 || host.indexOf('\t') >= 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('remoteDesktopHostInvalid') });
      return;
    }
    if (isNaN(port) || port < 1 || port > 65535) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('rdErrHostPortRequired') });
      return;
    }
    if (this.edProto === 'vnc' && this.edPass.length > 0 && !this.isAsciiPrintable(this.edPass)) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('remoteDesktopVncPasswordAscii') });
      return;
    }
    const next: RdProfile[] = [];
    const item: RdProfile = new RdProfile();
    item.id = this.edId.length > 0 ? this.edId : this.newProfileId();
    item.serverId = this.serverId;
    item.name = name;
    item.protocol = this.edProto;
    item.host = host;
    item.port = port;
    item.username = this.edUser.trim();
    item.domain = this.edDomain.trim();
    item.savePassword = this.edSavePass;
    item.password = this.edSavePass ? this.edPass : '';
    item.viewOnly = this.edViewOnly;
    item.shared = this.edShared;
    let replaced: boolean = false;
    for (const p of this.profiles) {
      if (p.id === item.id) {
        next.push(item);
        replaced = true;
      } else {
        next.push(p);
      }
    }
    if (!replaced) {
      next.push(item);
    }
    await this.persistProfiles(next);
    this.showEditor = false;
  }

  private deleteProfile(p: RdProfile): void {
    this.getUIContext().showAlertDialog({
      message: this.t('rdDeleteConfirmFmt').replace('{0}', p.name.length > 0 ? p.name : p.host),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('delete'),
        fontColor: ThemeColor.token('error'),
        action: async () => {
          const next: RdProfile[] = [];
          for (const q of this.profiles) {
            if (q.id !== p.id) {
              next.push(q);
            }
          }
          await this.persistProfiles(next);
          this.showEditor = false;
        }
      }
    });
  }

  private connectProfile(p: RdProfile): void {
    this.connectRemote(p);
  }

  private connectRemote(p: RdProfile): void {
    if (p.protocol === 'vnc') {
      this.connectVnc(p);
    } else {
      this.connectRdp(p);
    }
  }

  private async connectVnc(p: RdProfile): Promise<void> {
    const server: ServerInfo | null = await this.findServer();
    if (server === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('serverNotFound') });
      return;
    }
    this.busy = true;
    const sid: number = await ServerStatusService.acquireSession(server);
    if (sid < 0) {
      this.busy = false;
      this.getUIContext().getPromptAction().showToast({ message: this.t('rdConnectFailed') });
      return;
    }
    const session: VncSession | null = VncSession.open(sid, p.host, p.port, p.password, p.shared);
    this.busy = false;
    if (session === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('rdConnectFailed') });
      return;
    }
    this.viewerSession = session;
    this.viewerProfile = p;
    this.viewerTitle = (p.name.length > 0 ? p.name : p.host) + ' · VNC';
    this.viewerViewOnly = p.viewOnly;
    this.viewerOpen = true;
  }

  private async connectRdp(p: RdProfile): Promise<void> {
    const server: ServerInfo | null = await this.findServer();
    if (server === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('serverNotFound') });
      return;
    }
    this.busy = true;
    const sid: number = await ServerStatusService.acquireSession(server);
    if (sid < 0) {
      this.busy = false;
      this.getUIContext().getPromptAction().showToast({ message: this.t('rdConnectFailed') });
      return;
    }
    const session: RdpSession | null = RdpSession.open(sid, p.host, p.port, p.username, p.domain,
      p.password, 1280, 720, 100);
    this.busy = false;
    if (session === null) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('rdConnectFailed') });
      return;
    }
    this.viewerSession = session;
    this.viewerProfile = p;
    this.viewerTitle = (p.name.length > 0 ? p.name : p.host) + ' · RDP';
    this.viewerViewOnly = p.viewOnly;
    this.viewerOpen = true;
  }

  private closeViewer(): void {
    if (this.viewerSession !== null) {
      this.viewerSession.close();
      this.viewerSession = null;
    }
    this.viewerOpen = false;
  }

  private retryViewer(): void {
    const p: RdProfile | null = this.viewerProfile;
    this.closeViewer();
    if (p !== null) {
      this.connectRemote(p);
    }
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
        } else if (this.errorText.length > 0 && this.profiles.length === 0 && this.svcs.length === 0) {
          Column() {
            Text(this.errorText)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('error'))
              .padding(12)
            Row() {
              this.chip(this.t('retry'), false, (): void => { this.reload(); })
            }
            .margin({ top: 10 })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          this.desktopBody()
        }
      }
      .width('100%')
      .height('100%')

      if (this.showEditor) {
        this.editorOverlay()
      }

      if (this.viewerOpen) {
        DesktopViewer({
          session: this.viewerSession,
          title: this.viewerTitle,
          viewOnly: this.viewerViewOnly,
          onClose: (): void => { this.closeViewer(); },
          onRetry: (): void => { this.retryViewer(); }
        })
          .width('100%')
          .height('100%')
      }

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(30)
            .height(30)
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0,0,0,0.35)')
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  desktopBody() {
    Scroll() {
      Column() {
        Row() {
          Text(this.t('rdProfiles') + ' · ' + this.profiles.length.toString())
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .layoutWeight(1)
          Row() {
            ThemeIcon({ iconKey: 'nav.add', iconSize: 14, iconColor: ThemeColor.token('primary') })
            Text(this.t('add'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('primary'))
              .margin({ left: 4 })
          }
          .onClick((): void => { this.openAdd(); })
        }
        .width('100%')
        .margin({ top: 2, bottom: 6 })

        if (this.profiles.length === 0) {
          this.emptyProfiles()
        }
        ForEach(this.profiles, (p: RdProfile) => {
          this.profileCard(p)
        }, (p: RdProfile) => p.id + '_' + p.name + '_' + p.protocol + '_' + p.host + '_' + p.port.toString())

        this.sectionTitle('serviceStatus')
        ForEach(this.svcs, (s: DesktopSvc) => {
          Row() {
            Circle({ width: 8, height: 8 })
              .fill(s.state === 'active' ? ThemeColor.token('tertiary') : ThemeColor.token('outline'))
            Text(s.name)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .layoutWeight(1)
              .margin({ left: 8 })
            Text(s.state)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(s.state === 'active' ? ThemeColor.token('tertiary') : ThemeColor.token('onSurfaceVariant'))
          }
          .padding(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(12)
          .width('100%')
          .margin({ bottom: 6 })
        }, (s: DesktopSvc) => s.name + '_' + s.state)

        this.sectionTitle('listeningPorts')
        if (this.ports.length === 0) {
          this.emptyHint(this.t('noOutput'))
        } else {
          ForEach(this.ports, (line: string) => {
            Text(line)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .fontColor(ThemeColor.token('onSurface'))
              .width('100%')
              .padding(10)
              .backgroundColor(ThemeColor.token('surfaceContainerLow'))
              .borderRadius(12)
              .margin({ bottom: 6 })
          }, (line: string) => line)
        }

        this.sectionTitle('installedTools')
        if (this.tools.length === 0) {
          this.emptyHint(this.t('noOutput'))
        } else {
          ForEach(this.tools, (line: string) => {
            Text(line)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurface'))
              .width('100%')
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .margin({ bottom: 6 })
          }, (line: string) => line)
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

  @Builder
  profileCard(p: RdProfile) {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.desktop', iconSize: 22, iconColor: ThemeColor.token('primary') })
          .margin({ right: 10 })
        Column() {
          Row() {
            Text(p.name.length > 0 ? p.name : (this.t('rdDefaultNameFmt').replace('{0}', p.id)))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(p.protocol.toUpperCase())
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(9)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColor.token('primary'))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(ThemeColor.token('primaryContainer'))
              .margin({ left: 8 })
          }
          .alignItems(VerticalAlign.Center)
          Text(p.protocol.toUpperCase() + ' · ' + p.host + ':' + p.port.toString() +
            (p.username.length > 0 ? ' · ' + p.username : ''))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 3 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick((): void => { this.openEdit(p); })
        Column() {
          Row({ space: 10 }) {
            ThemeIcon({ iconKey: 'nav.edit', iconSize: 15, iconColor: ThemeColor.token('onSurfaceVariant') })
              .onClick((): void => { this.openEdit(p); })
            ThemeIcon({ iconKey: 'nav.delete', iconSize: 15, iconColor: ThemeColor.token('error') })
              .onClick((): void => { this.deleteProfile(p); })
          }
          Button(this.t('rdConnect'))
            .height(28)
            .fontSize(11)
            .backgroundColor(ThemeColor.token('primary'))
            .margin({ top: 6 })
            .onClick((): void => { this.connectProfile(p); })
        }
        .alignItems(HorizontalAlign.End)
        .margin({ left: 8 })
      }
      .alignItems(VerticalAlign.Top)
      .width('100%')
    }
    .padding(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .margin({ bottom: 6 })
  }

  @Builder
  editorOverlay() {
    Column() {
      Scroll() {
        Column({ space: 8 }) {
          Text(this.edId.length > 0 ? this.t('edit') : this.t('rdAddProfile'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .width('100%')

          Row() {
            ThemeIcon({ iconKey: 'nav.desktop', iconSize: 14, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('remoteDesktopProtocol'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ left: 4 })
          }
          .alignItems(VerticalAlign.Center)
          .width('100%')

          Row({ space: 6 }) {
            this.chip('RDP', this.edProto === 'rdp', (): void => { this.switchProto('rdp'); })
            this.chip('VNC', this.edProto === 'vnc', (): void => { this.switchProto('vnc'); })
          }
          .width('100%')

          TextInput({ text: this.edName, placeholder: this.t('name') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edName = v; })
          TextInput({ text: this.edHost, placeholder: this.t('host') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edHost = v; })
          TextInput({ text: this.edPort, placeholder: this.t('port') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .type(InputType.Number)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edPort = v; })
          Text(this.t('remoteDesktopTargetTip'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')

          if (this.edProto === 'rdp') {
            TextInput({ text: this.edUser, placeholder: this.t('userName') })
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .height(36)
              .fontSize(13)
              .backgroundColor(ThemeColor.token('surfaceContainer'))
              .borderRadius(10)
              .onChange((v: string) => { this.edUser = v; })
            TextInput({ text: this.edDomain, placeholder: this.t('remoteDesktopDomain') })
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .height(36)
              .fontSize(13)
              .backgroundColor(ThemeColor.token('surfaceContainer'))
              .borderRadius(10)
              .onChange((v: string) => { this.edDomain = v; })
          }

          TextInput({ text: this.edPass, placeholder: this.edProto === 'vnc' ? this.t('remoteDesktopVncPasswordHint') : this.t('password') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .type(InputType.Password)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edPass = v; })

          Row() {
            Text(this.t('rdSavePassword'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.edSavePass })
              .onChange((on: boolean) => { this.edSavePass = on; })
          }
          .width('100%')
          Text(this.t('remoteDesktopSavePasswordTip'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')

          Row() {
            Text(this.t('rdViewOnly'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.edViewOnly })
              .onChange((on: boolean) => { this.edViewOnly = on; })
          }
          .width('100%')

          if (this.edProto === 'vnc') {
            Row() {
              Text(this.t('rdShared'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.edShared })
                .onChange((on: boolean) => { this.edShared = on; })
            }
            .width('100%')
          }

          Row() {
            Button(this.t('cancel'))
              .layoutWeight(1)
              .height(34)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick((): void => { this.showEditor = false; })
            Button(this.t('save'))
              .layoutWeight(1)
              .height(34)
              .margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick((): void => { this.submitEditor(); })
          }
          .width('100%')
          .margin({ top: 4 })
        }
        .padding(16)
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .scrollBar(BarState.Auto)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .padding({ top: 40 })
    .backgroundColor(ThemeColor.token('surface'))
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
  emptyProfiles() {
    Column() {
      ThemeIcon({ iconKey: 'nav.desktop', iconSize: 30, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(this.t('rdNoProfiles'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ top: 6 })
      Button(this.t('rdAddProfile'), { type: ButtonType.Capsule })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .height(32)
        .fontColor(ThemeColor.token('onPrimaryContainer'))
        .backgroundColor(ThemeColor.token('primaryContainer'))
        .margin({ top: 10 })
        .onClick((): void => { this.openAdd(); })
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .width('100%')
    .margin({ top: 16, bottom: 12 })
  }
}
