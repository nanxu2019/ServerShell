import { AppFont } from '../../service/AppFont';
import { AppStore, ServerInfo } from '../../store/AppStore';
import { ServerStatusService } from '../../service/ServerStatusService';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { ThemeIcon } from '../ThemeIcon';
import { SudoAsk } from '../SudoAsk';
import { Sudo } from '../../service/Sudo';
import {
  ConnectionsSnapshot, NfsClient, NfsExport, SharesSnapshot, SmbConnection, SmbShare,
  EXIT_NOT_A_FOLDER, EXIT_REFUSED, installScript, nfsScript, parseConnections,
  sharesConnectionsScript, sharesParse, sharesReadScript, smbPasswordScript, smbScript
} from '../../service/SharesLogic';

class RootResult {
  rc: number = -1;
  text: string = '';
}

class EdClient {
  host: string = '';
  readOnly: boolean = true;
  squash: string = 'root';
}

@Component
export struct SharesTool {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop serverId: number = -1;
  @Prop @Watch('onExternalRefresh') refreshTick: number = 0;
  @State loading: boolean = true;
  @State errorText: string = '';
  @State linuxUnsupported: boolean = false;
  @State busy: boolean = false;
  @State snap: SharesSnapshot | null = null;
  @State conns: ConnectionsSnapshot | null = null;
  @State tab: string = 'smb';
  @State isRoot: boolean = true;
  @State showSmbEditor: boolean = false;
  @State smbEdIndex: number = -1;
  @State edName: string = '';
  @State edPath: string = '';
  @State edComment: string = '';
  @State edReadOnly: boolean = true;
  @State edGuest: boolean = false;
  @State edUsers: string = '';
  @State edTimeMachine: boolean = false;
  @State edRecycle: boolean = false;
  @State showNfsEditor: boolean = false;
  @State nfsEdIndex: number = -1;
  @State nfsEdPath: string = '';
  @State nfsEdClients: EdClient[] = [];
  @State pwUser: string = '';
  @State pwPass: string = '';
  @State sudoAsk: boolean = false;
  @State sudoRefused: boolean = false;
  private sudoResolve: ((password: string | null) => void) | null = null;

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
    if (this.busy) {
      return;
    }
    this.linuxUnsupported = false;
    const server = await this.findServer();
    if (server === null) {
      this.errorText = this.t('serverNotFound');
      this.loading = false;
      return;
    }
    const out: string = await ServerStatusService.runCommand(server, sharesReadScript());
    if (out.trim().length === 0) {
      this.errorText = this.t('fwProbeFailed');
      this.loading = false;
      return;
    }
    const uname: string = this.unameOf(out);
    if (uname !== 'Linux') {
      this.errorText = '';
      this.linuxUnsupported = true;
      this.loading = false;
      return;
    }
    this.errorText = '';
    this.snap = sharesParse(out);
    this.isRoot = this.snap.isRoot;
    const connRes: RootResult = await this.runRoot(server, sharesConnectionsScript());
    if (connRes.rc === 0) {
      this.conns = parseConnections(connRes.text);
    } else {
      this.conns = null;
    }
    this.loading = false;
  }

  private unameOf(out: string): string {
    const start: number = out.indexOf('### uname');
    if (start < 0) {
      return '';
    }
    let rest: string = out.substring(start + '### uname'.length);
    const next: number = rest.indexOf('###');
    if (next >= 0) {
      rest = rest.substring(0, next);
    }
    return rest.trim();
  }

  private async runRoot(server: ServerInfo, script: string): Promise<RootResult> {
    const isRoot: boolean = this.isRoot;
    const savedPwd: string = server.sudoPwd !== undefined ? server.sudoPwd : '';
    const saved: string | null = Sudo.usable(savedPwd) ? savedPwd : null;
    const known: string | null = Sudo.known(this.serverId, saved);
    const res: RootResult = await this.execRoot(server, script, isRoot, known);
    if (isRoot || !Sudo.looksRejected(res.text)) {
      return res;
    }
    Sudo.forget(this.serverId);
    const password: string | null = await this.askSudoPassword(known !== null);
    if (password === null) {
      return res;
    }
    Sudo.remember(this.serverId, password);
    const retry: RootResult = await this.execRoot(server, script, isRoot, password);
    if (Sudo.looksRejected(retry.text)) {
      Sudo.forget(this.serverId);
    }
    return retry;
  }

  private async execRoot(server: ServerInfo, script: string, isRoot: boolean,
    password: string | null): Promise<RootResult> {
    const inner: string = Sudo.rootCommand(script, isRoot, password);
    const wrapped: string = "out=$(" + inner + " 2>&1); rc=$?; printf 'SrvBoxRc %s\\n' \"$rc\"; printf '%s' \"$out\"";
    const out: string = await ServerStatusService.runCommand(server, wrapped);
    return this.parseRc(out);
  }

  private parseRc(out: string): RootResult {
    const res: RootResult = new RootResult();
    const idx: number = out.indexOf('SrvBoxRc ');
    if (idx < 0) {
      res.rc = -1;
      res.text = out;
      return res;
    }
    const after: string = out.substring(idx + 'SrvBoxRc '.length);
    const nl: number = after.indexOf('\n');
    const rcText: string = nl >= 0 ? after.substring(0, nl) : after;
    res.rc = Number(rcText.trim());
    if (isNaN(res.rc)) {
      res.rc = -1;
    }
    res.text = nl >= 0 ? after.substring(nl + 1) : '';
    return res;
  }

  private askSudoPassword(refused: boolean): Promise<string | null> {
    this.sudoRefused = refused;
    this.sudoAsk = true;
    return new Promise<string | null>((resolve) => {
      this.sudoResolve = resolve;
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

  private resultText(res: RootResult): string {
    if (res.rc === 0) {
      return '';
    }
    if (res.rc === EXIT_NOT_A_FOLDER) {
      return this.t('sharingNotAFolderFmt').replace('{0}', res.text.trim().split('\n')[0]);
    }
    if (res.rc === EXIT_REFUSED) {
      return this.t('sharingRefused');
    }
    const text: string = res.text.trim();
    if (Sudo.looksRejected(res.text) || text.indexOf('sudo:') >= 0 || res.rc === -1) {
      return this.t('sharingRootRequired');
    }
    if (text.indexOf('refused') >= 0) {
      return this.t('sharingRefused');
    }
    if (text.startsWith('/')) {
      return this.t('sharingNotAFolderFmt').replace('{0}', text.split('\n')[0]);
    }
    const firstLine: string = text.split('\n')[0];
    if (firstLine.length > 0) {
      return this.t('sharingFailedFmt').replace('{0}', firstLine.substring(0, 80));
    }
    return this.t('sharingFailedFmt').replace('{0}', 'rc=' + res.rc.toString());
  }

  private managedSmb(): SmbShare[] {
    return this.snap !== null ? this.snap.smb.filter((s: SmbShare) => s.managed) : [];
  }

  private otherSmb(): SmbShare[] {
    return this.snap !== null ? this.snap.smb.filter((s: SmbShare) => !s.managed) : [];
  }

  private managedNfs(): NfsExport[] {
    return this.snap !== null ? this.snap.nfs.filter((e: NfsExport) => e.managed) : [];
  }

  private otherNfs(): NfsExport[] {
    return this.snap !== null ? this.snap.nfs.filter((e: NfsExport) => !e.managed) : [];
  }

  private smbInstalled(): boolean {
    if (this.snap === null) {
      return true;
    }
    return this.snap.tools.indexOf('smbd') >= 0;
  }

  private nfsInstalled(): boolean {
    return this.snap !== null ? this.snap.tools.indexOf('exportfs') >= 0 : true;
  }

  private hasSmbpasswd(): boolean {
    return this.snap !== null ? this.snap.tools.indexOf('smbpasswd') >= 0 : false;
  }

  private smbSubline(s: SmbShare): string {
    const parts: string[] = [];
    parts.push(s.readOnly ? this.t('sharingReadOnly') : this.t('sharingReadWrite'));
    if (s.guest) {
      parts.push(this.t('guest'));
    }
    if (s.timeMachine) {
      parts.push(this.t('sharingTimeMachine'));
    }
    if (s.recycle) {
      parts.push(this.t('sharingRecycle'));
    }
    if (s.users.length > 0) {
      parts.push(s.users.join(', '));
    }
    return parts.join(' · ');
  }

  private squashLabel(squash: string): string {
    if (squash === 'all') {
      return this.t('sharingSquashAll');
    }
    if (squash === 'none') {
      return this.t('sharingSquashNone');
    }
    return this.t('sharingSquashRoot');
  }

  private clientText(c: NfsClient): string {
    let text: string = c.host + ' · ' + (c.readOnly ? this.t('readOnly') : this.t('writable')) +
      ' · ' + this.squashLabel(c.squash);
    if (c.options.length > 0) {
      text += ' · ' + c.options.join(', ');
    }
    return text;
  }

  private openSmbAdd(): void {
    this.smbEdIndex = -1;
    this.edName = '';
    this.edPath = '';
    this.edComment = '';
    this.edReadOnly = true;
    this.edGuest = false;
    this.edUsers = '';
    this.edTimeMachine = false;
    this.edRecycle = false;
    this.showSmbEditor = true;
  }

  private openSmbEdit(s: SmbShare): void {
    const managed: SmbShare[] = this.managedSmb();
    this.smbEdIndex = -1;
    for (let i: number = 0; i < managed.length; i++) {
      if (managed[i] === s) {
        this.smbEdIndex = i;
        break;
      }
    }
    this.edName = s.name;
    this.edPath = s.path;
    this.edComment = s.comment;
    this.edReadOnly = s.readOnly;
    this.edGuest = s.guest;
    this.edUsers = s.users.join(' ');
    this.edTimeMachine = s.timeMachine;
    this.edRecycle = s.recycle;
    this.showSmbEditor = true;
  }

  private async submitSmbEditor(): Promise<void> {
    this.getUIContext().showAlertDialog({
      title: this.t('attention'),
      message: this.t('sharingSaveSmbBodyFmt').replace('{0}', this.edPath).replace('{1}', this.edName),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('ok'),
        fontColor: ThemeColor.token('primary'),
        action: (): void => { this.doSubmitSmbEditor(); }
      }
    });
  }

  private async doSubmitSmbEditor(): Promise<void> {
    const next: SmbShare[] = [];
    const item: SmbShare = new SmbShare();
    item.name = this.edName.trim();
    item.path = this.edPath.trim();
    item.comment = this.edComment.trim();
    item.readOnly = this.edReadOnly;
    item.guest = this.edGuest;
    item.timeMachine = this.edTimeMachine;
    item.recycle = this.edRecycle;
    const users: string[] = [];
    for (const u of this.edUsers.split(/[\s,]+/)) {
      if (u.length > 0) {
        users.push(u);
      }
    }
    item.users = users;
    const managed: SmbShare[] = this.managedSmb();
    for (let i: number = 0; i < managed.length; i++) {
      if (i !== this.smbEdIndex) {
        next.push(managed[i]);
      }
    }
    next.push(item);
    const built: string[] = smbScript(next);
    if (built[0].length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.errText(built[0]) });
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.busy = true;
    const res: RootResult = await this.runRoot(server, built[1]);
    this.busy = false;
    const msg: string = this.resultText(res);
    if (msg.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: msg });
    } else {
      this.showSmbEditor = false;
      this.getUIContext().getPromptAction().showToast({ message: this.t('saved') });
    }
    await this.reload();
  }

  private deleteSmb(s: SmbShare): void {
    const managed: SmbShare[] = this.managedSmb();
    let idx: number = -1;
    for (let i: number = 0; i < managed.length; i++) {
      if (managed[i] === s) {
        idx = i;
        break;
      }
    }
    if (idx < 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      message: this.t('sharingRemoveSmbBodyFmt').replace('{0}', s.name),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('delete'),
        fontColor: ThemeColor.token('error'),
        action: async () => {
          const next: SmbShare[] = [];
          for (let i: number = 0; i < managed.length; i++) {
            if (i !== idx) {
              next.push(managed[i]);
            }
          }
          const built: string[] = smbScript(next);
          if (built[0].length > 0) {
            this.getUIContext().getPromptAction().showToast({ message: this.errText(built[0]) });
            return;
          }
          const server = await this.findServer();
          if (server === null) {
            return;
          }
          this.busy = true;
          const res: RootResult = await this.runRoot(server, built[1]);
          this.busy = false;
          const msg: string = this.resultText(res);
          if (msg.length > 0) {
            this.getUIContext().getPromptAction().showToast({ message: msg });
          } else {
            this.getUIContext().getPromptAction().showToast({ message: this.t('saved') });
          }
          await this.reload();
        }
      }
    });
  }

  private openNfsAdd(): void {
    this.nfsEdIndex = -1;
    this.nfsEdPath = '';
    const c: EdClient = new EdClient();
    c.host = '';
    c.readOnly = false;
    c.squash = 'root';
    this.nfsEdClients = [c];
    this.showNfsEditor = true;
  }

  private openNfsEdit(e: NfsExport): void {
    const managed: NfsExport[] = this.managedNfs();
    this.nfsEdIndex = -1;
    for (let i: number = 0; i < managed.length; i++) {
      if (managed[i] === e) {
        this.nfsEdIndex = i;
        break;
      }
    }
    this.nfsEdPath = e.path;
    const clients: EdClient[] = [];
    for (const c of e.clients) {
      const ed: EdClient = new EdClient();
      ed.host = c.host;
      ed.readOnly = c.readOnly;
      ed.squash = c.squash;
      clients.push(ed);
    }
    this.nfsEdClients = clients.length > 0 ? clients : this.newClientList();
    this.showNfsEditor = true;
  }

  private newClientList(): EdClient[] {
    const c: EdClient = new EdClient();
    c.host = '';
    c.readOnly = false;
    c.squash = 'root';
    return [c];
  }

  private addEditorClient(): void {
    const next: EdClient[] = this.nfsEdClients.slice();
    const c: EdClient = new EdClient();
    c.host = '';
    c.readOnly = false;
    c.squash = 'root';
    next.push(c);
    this.nfsEdClients = next;
  }

  private removeEditorClient(index: number): void {
    if (this.nfsEdClients.length <= 1) {
      return;
    }
    const next: EdClient[] = [];
    for (let i: number = 0; i < this.nfsEdClients.length; i++) {
      if (i !== index) {
        next.push(this.nfsEdClients[i]);
      }
    }
    this.nfsEdClients = next;
  }

  private updateEditorClient(index: number, host: string): void {
    const next: EdClient[] = this.nfsEdClients.slice();
    if (index >= 0 && index < next.length) {
      next[index] = this.copyClient(next[index], host);
      this.nfsEdClients = next;
    }
  }

  private copyClient(src: EdClient, host: string): EdClient {
    const c: EdClient = new EdClient();
    c.host = host;
    c.readOnly = src.readOnly;
    c.squash = src.squash;
    return c;
  }

  private toggleEditorClient(index: number, field: string, value: string): void {
    const next: EdClient[] = this.nfsEdClients.slice();
    if (index < 0 || index >= next.length) {
      return;
    }
    const c: EdClient = new EdClient();
    c.host = next[index].host;
    if (field === 'readOnly') {
      c.readOnly = value === 'ro';
      c.squash = next[index].squash;
    } else {
      c.readOnly = next[index].readOnly;
      c.squash = value;
    }
    next[index] = c;
    this.nfsEdClients = next;
  }

  private async submitNfsEditor(): Promise<void> {
    this.getUIContext().showAlertDialog({
      title: this.t('attention'),
      message: this.t('sharingSaveNfsBodyFmt').replace('{0}', this.nfsEdPath),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('ok'),
        fontColor: ThemeColor.token('primary'),
        action: (): void => { this.doSubmitNfsEditor(); }
      }
    });
  }

  private async doSubmitNfsEditor(): Promise<void> {
    const item: NfsExport = new NfsExport();
    item.path = this.nfsEdPath.trim();
    const clients: NfsClient[] = [];
    for (const ed of this.nfsEdClients) {
      const c: NfsClient = new NfsClient();
      c.host = ed.host.trim();
      c.readOnly = ed.readOnly;
      c.squash = ed.squash;
      clients.push(c);
    }
    item.clients = clients;
    const next: NfsExport[] = [];
    const managed: NfsExport[] = this.managedNfs();
    for (let i: number = 0; i < managed.length; i++) {
      if (i !== this.nfsEdIndex) {
        next.push(managed[i]);
      }
    }
    next.push(item);
    const built: string[] = nfsScript(next);
    if (built[0].length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.errText(built[0]) });
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.busy = true;
    const res: RootResult = await this.runRoot(server, built[1]);
    this.busy = false;
    const msg: string = this.resultText(res);
    if (msg.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: msg });
    } else {
      this.showNfsEditor = false;
      this.getUIContext().getPromptAction().showToast({ message: this.t('saved') });
    }
    await this.reload();
  }

  private deleteNfs(e: NfsExport): void {
    const managed: NfsExport[] = this.managedNfs();
    let idx: number = -1;
    for (let i: number = 0; i < managed.length; i++) {
      if (managed[i] === e) {
        idx = i;
        break;
      }
    }
    if (idx < 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      message: this.t('sharingRemoveNfsBodyFmt').replace('{0}', e.path),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('delete'),
        fontColor: ThemeColor.token('error'),
        action: async () => {
          const next: NfsExport[] = [];
          for (let i: number = 0; i < managed.length; i++) {
            if (i !== idx) {
              next.push(managed[i]);
            }
          }
          const built: string[] = nfsScript(next);
          if (built[0].length > 0) {
            this.getUIContext().getPromptAction().showToast({ message: this.errText(built[0]) });
            return;
          }
          const server = await this.findServer();
          if (server === null) {
            return;
          }
          this.busy = true;
          const res: RootResult = await this.runRoot(server, built[1]);
          this.busy = false;
          const msg: string = this.resultText(res);
          if (msg.length > 0) {
            this.getUIContext().getPromptAction().showToast({ message: msg });
          } else {
            this.getUIContext().getPromptAction().showToast({ message: this.t('saved') });
          }
          await this.reload();
        }
      }
    });
  }

  private confirmInstallSmb(): void {
    this.getUIContext().showAlertDialog({
      title: this.t('attention'),
      message: this.t('sharingInstallSambaBody'),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('ok'),
        fontColor: ThemeColor.token('primary'),
        action: (): void => { this.install('smb'); }
      }
    });
  }

  private confirmInstallNfs(): void {
    this.getUIContext().showAlertDialog({
      title: this.t('attention'),
      message: this.t('sharingInstallNfsBody'),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('ok'),
        fontColor: ThemeColor.token('primary'),
        action: (): void => { this.install('nfs'); }
      }
    });
  }

  private async install(kind: string): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.busy = true;
    const res: RootResult = await this.runRoot(server, installScript(kind === 'nfs'));
    this.busy = false;
    const msg: string = this.resultText(res);
    if (msg.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: msg });
    } else {
      this.getUIContext().getPromptAction().showToast({ message: this.t('sharingInstalled') });
    }
    await this.reload();
  }

  private async submitPassword(): Promise<void> {
    const user: string = this.pwUser.trim();
    const password: string = this.pwPass;
    const built: string[] = smbPasswordScript(user, password);
    if (built[0].length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.errText(built[0]) });
      return;
    }
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.busy = true;
    const res: RootResult = await this.runRoot(server, built[1]);
    this.busy = false;
    const msg: string = this.resultText(res);
    if (msg.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: msg });
    } else {
      this.pwPass = '';
      this.getUIContext().getPromptAction().showToast({ message: this.t('sharingPasswordSet') });
    }
  }

  private errText(err: string): string {
    if (err === 'invalidName') {
      return this.t('sharingErrInvalidName');
    }
    if (err === 'invalidPath') {
      return this.t('sharingErrInvalidPath');
    }
    if (err === 'invalidComment') {
      return this.t('sharingErrInvalidComment');
    }
    if (err === 'invalidUser') {
      return this.t('sharingErrInvalidUser');
    }
    if (err === 'invalidClient') {
      return this.t('sharingErrInvalidClient');
    }
    if (err === 'invalidSquash') {
      return this.t('sharingErrInvalidSquash');
    }
    if (err === 'duplicate') {
      return this.t('sharingErrDuplicate');
    }
    if (err === 'invalidPassword') {
      return this.t('sharingErrInvalidPassword');
    }
    return err;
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
        } else if (this.linuxUnsupported) {
          Column() {
            ThemeIcon({ iconKey: 'nav.info', iconSize: 30, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('sharingLinuxOnly'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 8 })
              .padding({ left: 24, right: 24 })
              .textAlign(TextAlign.Center)
            Button(this.t('retry'))
              .height(30)
              .fontSize(12)
              .backgroundColor(ThemeColor.token('primary'))
              .margin({ top: 10 })
              .onClick((): void => { this.reload(); })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.errorText.length > 0 && this.snap === null) {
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
          Scroll() {
            Column() {
              Row({ space: 6 }) {
                this.tabChip(this.t('sharingSmb'), this.tab === 'smb', (): void => { this.tab = 'smb'; })
                this.tabChip(this.t('sharingNfs'), this.tab === 'nfs', (): void => { this.tab = 'nfs'; })
                this.stateChip('SMB', this.snap !== null && this.snap.smbActive)
                this.stateChip('NFS', this.snap !== null && this.snap.nfsActive)
              }
              .width('100%')
              .margin({ bottom: 10 })

              if (!this.isRoot) {
                Text(this.t('sharingRootRequired'))
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('tertiary'))
                  .width('100%')
                  .margin({ bottom: 8 })
              }

              if (this.tab === 'smb') {
                this.smbBody()
              } else {
                this.nfsBody()
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 4, bottom: 20 })
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Auto)
        }
      }
      .width('100%')
      .height('100%')

      if (this.showSmbEditor) {
        this.smbEditorOverlay()
      }

      if (this.showNfsEditor) {
        this.nfsEditorOverlay()
      }

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(30)
            .height(30)
          Text(this.t('loading'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 6 })
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0,0,0,0.35)')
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
  smbBody() {
    Column() {
      if (!this.smbInstalled()) {
        Column() {
          Text(this.t('sharingNoSamba'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .width('100%')
          Button() {
            Row() {
              ThemeIcon({ iconKey: 'nav.download', iconSize: 14, iconColor: ThemeColor.token('onPrimary') })
              Text(this.t('sharingInstallSamba'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontColor(ThemeColor.token('onPrimary'))
                .margin({ left: 4 })
            }
          }
          .height(36)
          .fontSize(12)
          .backgroundColor(ThemeColor.token('primary'))
          .margin({ top: 10 })
          .onClick((): void => { this.confirmInstallSmb(); })
        }
        .padding(14)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .width('100%')
      } else {

      Row() {
        Text(this.t('managedByApp') + ' · ' + this.managedSmb().length.toString())
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
        Row() {
          ThemeIcon({ iconKey: 'nav.add', iconSize: 14, iconColor: ThemeColor.token('primary') })
          Text(this.t('sharingAddSmb'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('primary'))
            .margin({ left: 4 })
        }
        .onClick((): void => { this.openSmbAdd(); })
      }
      .width('100%')
      .margin({ top: 12, bottom: 6 })

      if (this.managedSmb().length === 0) {
        this.emptyState('nav.folder', this.t('sharingNoShares'))
      }
      ForEach(this.managedSmb(), (s: SmbShare) => {
        this.smbCard(s, true)
      }, (s: SmbShare) => s.name + '_' + s.path + '_' + s.readOnly.toString() + '_' + s.guest.toString())

      if (this.otherSmb().length > 0) {
        Text(this.t('sharingOtherShares'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 12, bottom: 6 })
        ForEach(this.otherSmb(), (s: SmbShare) => {
          this.smbCard(s, false)
        }, (s: SmbShare) => s.name + '_' + s.path)
      }

      if (this.hasSmbpasswd()) {
      Column() {
        Row() {
          ThemeIcon({ iconKey: 'nav.key', iconSize: 14, iconColor: ThemeColor.token('onSurfaceVariant') })
          Text(this.t('sharingSmbPassword'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .margin({ left: 4 })
        }
        .width('100%')
        Text(this.t('sharingSmbPasswordHint'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(10)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 4 })
        TextInput({ text: this.pwUser, placeholder: this.t('userName') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(36)
          .fontSize(13)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .margin({ top: 8 })
          .onChange((v: string) => { this.pwUser = v; })
        TextInput({ text: this.pwPass, placeholder: this.t('password') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(36)
          .fontSize(13)
          .type(InputType.Password)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((v: string) => { this.pwPass = v; })
        Button(this.t('sharingSetPassword'))
          .height(30)
          .fontSize(12)
          .backgroundColor(ThemeColor.token('primary'))
          .margin({ top: 8 })
          .onClick((): void => { this.submitPassword(); })
      }
      .padding(12)
      .backgroundColor(ThemeColor.token('surfaceContainerLow'))
      .borderRadius(12)
      .width('100%')
      .margin({ top: 14 })
      }

      Row() {
        Text(this.t('sharingConnectedNow'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
        Blank()
        ThemeIcon({ iconKey: 'nav.refresh', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
          .onClick((): void => { this.reload(); })
      }
      .width('100%')
      .margin({ top: 14, bottom: 6 })
      if (this.conns !== null && this.conns.smb.length > 0) {
        ForEach(this.conns.smb, (c: SmbConnection) => {
          Column() {
            Row() {
              Text(c.share)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .layoutWeight(1)
              Text(c.machine)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
            }
            .width('100%')
            if (c.user.length > 0 || c.since.length > 0) {
              Text((c.user.length > 0 ? c.user : '') + (c.user.length > 0 && c.since.length > 0 ? ' · ' : '') + c.since)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .width('100%')
                .margin({ top: 2 })
            }
          }
          .padding(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(12)
          .width('100%')
          .margin({ bottom: 6 })
        }, (c: SmbConnection) => c.share + '_' + c.machine + '_' + c.user)
      } else {
        Text(this.t('sharingNobodyConnected'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .padding(8)
      }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  nfsBody() {
    Column() {
      if (!this.nfsInstalled()) {
        Column() {
          Text(this.t('sharingNoNfs'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .width('100%')
          Button() {
            Row() {
              ThemeIcon({ iconKey: 'nav.download', iconSize: 14, iconColor: ThemeColor.token('onPrimary') })
              Text(this.t('sharingInstallNfs'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontColor(ThemeColor.token('onPrimary'))
                .margin({ left: 4 })
            }
          }
          .height(36)
          .fontSize(12)
          .backgroundColor(ThemeColor.token('primary'))
          .margin({ top: 10 })
          .onClick((): void => { this.confirmInstallNfs(); })
        }
        .padding(14)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .width('100%')
      } else {

      Row() {
        Text(this.t('managedByApp') + ' · ' + this.managedNfs().length.toString())
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
        Row() {
          ThemeIcon({ iconKey: 'nav.add', iconSize: 14, iconColor: ThemeColor.token('primary') })
          Text(this.t('sharingAddNfs'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('primary'))
            .margin({ left: 4 })
        }
        .onClick((): void => { this.openNfsAdd(); })
      }
      .width('100%')
      .margin({ top: 12, bottom: 6 })

      if (this.managedNfs().length === 0) {
        this.emptyState('nav.net', this.t('sharingNoExports'))
      }
      ForEach(this.managedNfs(), (e: NfsExport) => {
        this.nfsCard(e, true)
      }, (e: NfsExport) => e.path + '_' + e.clients.length.toString())

      if (this.otherNfs().length > 0) {
        Text(this.t('sharingOtherShares'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 12, bottom: 6 })
        ForEach(this.otherNfs(), (e: NfsExport) => {
          this.nfsCard(e, false)
        }, (e: NfsExport) => e.path + '_other')
      }

      Row() {
        Text(this.t('sharingConnectedNow'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
        Blank()
        ThemeIcon({ iconKey: 'nav.refresh', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
          .onClick((): void => { this.reload(); })
      }
      .width('100%')
      .margin({ top: 14, bottom: 6 })
      if (this.conns !== null && this.conns.nfs.length > 0) {
        ForEach(this.conns.nfs, (host: string) => {
          Text(host)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurface'))
            .padding(10)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .borderRadius(12)
            .width('100%')
            .margin({ bottom: 6 })
        }, (host: string) => host)
      } else {
        Text(this.t('sharingNobodyConnected'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .padding(8)
      }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  smbCard(s: SmbShare, managed: boolean) {
    Column() {
      Row() {
        Column() {
          Row() {
            Text(s.name)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (!managed) {
              Text(this.t('sharingNotManaged'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(9)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(ThemeColor.token('surfaceContainer'))
                .margin({ left: 8 })
            }
          }
          .alignItems(VerticalAlign.Center)
          .width('100%')
          if (s.path.length > 0) {
            Text(s.path)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 3 })
          }
          if (this.smbSubline(s).length > 0) {
            Text(this.smbSubline(s))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 2 })
          }
          if (s.comment.length > 0) {
            Text(s.comment)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 2 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (managed) {
          Row({ space: 10 }) {
            ThemeIcon({ iconKey: 'nav.edit', iconSize: 15, iconColor: ThemeColor.token('onSurfaceVariant') })
              .onClick((): void => { this.openSmbEdit(s); })
            ThemeIcon({ iconKey: 'nav.delete', iconSize: 15, iconColor: ThemeColor.token('error') })
              .onClick((): void => { this.deleteSmb(s); })
          }
          .margin({ left: 8 })
        }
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
  nfsCard(e: NfsExport, managed: boolean) {
    Column() {
      Row() {
        Text(e.path)
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (!managed) {
          Text(this.t('sharingNotManaged'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(9)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(8)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .margin({ left: 8 })
        }
      }
      .alignItems(VerticalAlign.Center)
      .width('100%')
      ForEach(e.clients, (c: NfsClient) => {
        Text(this.clientText(c))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(10)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 3 })
      }, (c: NfsClient) => c.host + '_' + c.readOnly.toString() + '_' + c.squash + '_' + c.options.join(','))
      if (managed) {
        Row({ space: 10 }) {
          ThemeIcon({ iconKey: 'nav.edit', iconSize: 15, iconColor: ThemeColor.token('onSurfaceVariant') })
            .onClick((): void => { this.openNfsEdit(e); })
          ThemeIcon({ iconKey: 'nav.delete', iconSize: 15, iconColor: ThemeColor.token('error') })
            .onClick((): void => { this.deleteNfs(e); })
        }
        .margin({ top: 6 })
      }
    }
    .padding(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .margin({ bottom: 6 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  smbEditorOverlay() {
    Column() {
      Scroll() {
        Column({ space: 8 }) {
          Text(this.smbEdIndex >= 0 ? this.t('edit') : this.t('sharingAddSmb'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .width('100%')

          TextInput({ text: this.edName, placeholder: this.t('sharingShareName') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edName = v; })
          TextInput({ text: this.edPath, placeholder: this.t('sharingPath') + ' /srv/share' })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edPath = v; })
          TextInput({ text: this.edComment, placeholder: this.t('sharingComment') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edComment = v; })
          TextInput({ text: this.edUsers, placeholder: this.t('sharingUsers') })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.edUsers = v; })

          Row() {
            Text(this.t('readOnly'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.edReadOnly })
              .onChange((on: boolean) => { this.edReadOnly = on; })
          }
          .width('100%')
          Row() {
            Text(this.t('sharingGuest'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.edGuest })
              .onChange((on: boolean) => { this.edGuest = on; })
          }
          .width('100%')
          Row() {
            Text(this.t('sharingTimeMachine'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.edTimeMachine })
              .onChange((on: boolean) => { this.edTimeMachine = on; })
          }
          .width('100%')
          Row() {
            Text(this.t('sharingRecycle'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.edRecycle })
              .onChange((on: boolean) => { this.edRecycle = on; })
          }
          .width('100%')

          Row() {
            Button(this.t('cancel'))
              .layoutWeight(1)
              .height(34)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick((): void => { this.showSmbEditor = false; })
            Button(this.t('save'))
              .layoutWeight(1)
              .height(34)
              .margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick((): void => { this.submitSmbEditor(); })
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
  nfsEditorOverlay() {
    Column() {
      Scroll() {
        Column({ space: 8 }) {
          Text(this.nfsEdIndex >= 0 ? this.t('edit') : this.t('sharingAddNfs'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .width('100%')

          TextInput({ text: this.nfsEdPath, placeholder: this.t('sharingPath') + ' /srv/export' })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .height(36)
            .fontSize(13)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(10)
            .onChange((v: string) => { this.nfsEdPath = v; })

          Text(this.t('sharingClients'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 4 })
          Text(this.t('sharingClientsHint'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')

          ForEach(this.nfsEdClients, (c: EdClient, i: number) => {
            Column({ space: 6 }) {
              Row() {
                TextInput({ text: c.host, placeholder: this.t('sharingClientHost') + ' * / 192.168.1.0/24' })
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .height(34)
                  .fontSize(12)
                  .backgroundColor(ThemeColor.token('surfaceContainer'))
                  .borderRadius(10)
                  .layoutWeight(1)
                  .onChange((v: string) => { this.updateEditorClient(i, v); })
                ThemeIcon({ iconKey: 'nav.delete', iconSize: 16, iconColor: ThemeColor.token('error') })
                  .margin({ left: 8 })
                  .onClick((): void => { this.removeEditorClient(i); })
              }
              .width('100%')
              Row({ space: 6 }) {
                this.mChip(this.t('readOnly'), c.readOnly, (): void => { this.toggleEditorClient(i, 'readOnly', 'ro'); })
                this.mChip(this.t('writable'), !c.readOnly, (): void => { this.toggleEditorClient(i, 'readOnly', 'rw'); })
              }
              .width('100%')
              Row({ space: 6 }) {
                this.mChip(this.squashLabel('root'), c.squash === 'root', (): void => { this.toggleEditorClient(i, 'squash', 'root'); })
                this.mChip(this.squashLabel('all'), c.squash === 'all', (): void => { this.toggleEditorClient(i, 'squash', 'all'); })
                this.mChip(this.squashLabel('none'), c.squash === 'none', (): void => { this.toggleEditorClient(i, 'squash', 'none'); })
              }
              .width('100%')
            }
            .padding(10)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .borderRadius(12)
            .width('100%')
          }, (c: EdClient, i: number) => i.toString() + '_' + c.host + '_' + c.readOnly.toString() + '_' + c.squash)

          Row() {
            ThemeIcon({ iconKey: 'nav.add', iconSize: 14, iconColor: ThemeColor.token('primary') })
            Text(this.t('sharingAddClient'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('primary'))
              .margin({ left: 4 })
          }
          .width('100%')
          .onClick((): void => { this.addEditorClient(); })

          Row() {
            Button(this.t('cancel'))
              .layoutWeight(1)
              .height(34)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick((): void => { this.showNfsEditor = false; })
            Button(this.t('save'))
              .layoutWeight(1)
              .height(34)
              .margin({ left: 10 })
              .backgroundColor(ThemeColor.token('primary'))
              .onClick((): void => { this.submitNfsEditor(); })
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
  stateChip(label: string, active: boolean) {
    Row() {
      Circle({ width: 7, height: 7 })
        .fill(active ? ThemeColor.token('tertiary') : ThemeColor.token('outline'))
      Text(label + ' ' + (active ? this.t('sharingRunning') : this.t('sharingStopped')))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ left: 5 })
    }
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .margin({ left: 6 })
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
  tabChip(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .layoutWeight(1)
      .textAlign(TextAlign.Center)
      .onClick(action)
  }

  @Builder
  mChip(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 10, right: 10, top: 3, bottom: 3 })
      .borderRadius(12)
      .onClick(action)
  }

  @Builder
  emptyState(iconKey: string, label: string) {
    Column() {
      ThemeIcon({ iconKey: iconKey, iconSize: 30, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(label)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .margin({ top: 6 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .margin({ top: 8, bottom: 8 })
  }
}
