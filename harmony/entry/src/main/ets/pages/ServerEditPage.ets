import { AppStore, ServerInfo, PrivateKeyInfo } from '../store/AppStore';
import { AppFont } from '../service/AppFont';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from '../view/ThemeIcon';
import { I18n } from '../service/I18n';
import { EditWindowService } from '../service/EditWindowService';
import { BackIntercept } from '../service/BackIntercept';

import { window } from '@kit.ArkUI';

@Component
struct LabeledInput {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @Link value: string;
  @Prop iconKey: string = '';
  @Prop label: string = '';
  @Prop hint: string = '';
  @Prop autoFocus: boolean = false;
  inputType: InputType = InputType.Normal;
  onSubmitted: () => void = () => {
  };

  build() {
    Row() {
      ThemeIcon({ iconKey: this.iconKey, iconSize: 18, iconColor: ThemeColor.token('onSurfaceVariant') })
      Column() {
        Text(this.label).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ bottom: 2 })
        TextInput({ text: this.value, placeholder: this.hint }).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .type(this.inputType)
          .fontSize(15)
          .fontColor(ThemeColor.token('onSurface'))
          .placeholderColor(ThemeColor.token('onSurfaceVariant'))
          .backgroundColor(Color.Transparent)
          .padding(0)
          .height(36)
          .width('100%')
          .caretColor(ThemeColor.token('primary'))
          .defaultFocus(this.autoFocus)
          .onChange((v: string) => {
            this.value = v;
          })
          .onSubmit(() => {
            this.onSubmitted();
          })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 11 })
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 13, right: 13, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }
}

class KvRow {
  k: string = '';
  v: string = '';
}

@Component
export struct ServerEditPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @StorageProp('editWindowId') @Watch('onEditIdChange') editId: number = -1;
  @State name: string = '';
  @State ip: string = '';
  @State port: string = '22';
  @State user: string = 'root';
  @State tags: string[] = [];
  @State keyAuth: boolean = false;
  @State keyIdx: number = -1;
  @State privateKeys: PrivateKeyInfo[] = [];
  @State keyExpanded: boolean = false;
  @State password: string = '';
  @State autoConnect: boolean = true;
  @State useSsh: boolean = true;
  @State tagEditorOpen: boolean = false;
  @State tagEditorText: string = '';
  @State scriptTipOpen: boolean = false;
  @State removeConfirmOpen: boolean = false;
  @State keyAddOpen: boolean = false;
  @State keyEditId: number = -1;
  @State keyAddName: string = '';
  @State keyAddPem: string = '';
  @State altUrl: string = '';
  @State envs: Record<string, string> = {};
  @State logoUrl: string = '';
  @State geo: string = '';
  @State envEditorOpen: boolean = false;
  @State kvRows: KvRow[] = [];
  @State sshAdvExpanded: boolean = false;
  @State appearanceExpanded: boolean = false;
  @State topAvoidVp: number = 0;
  @State sudoPwd: string = '';
  @State sudoEditorOpen: boolean = false;
  @State sudoInput: string = '';
  @State proxyCommand: string = '';
  @State jumpIds: number[] = [];
  @State jumpExpanded: boolean = false;
  @State serverList: ServerInfo[] = [];
  @State fileTransport: string = 'sftp';
  @State allowLegacy: boolean = false;
  @State scriptDir: string = '';
  @State systemType: string = '';
  @State statusExpanded: boolean = false;
  @State diskEnabled: boolean = true;
  @State diskHealthEnabled: boolean = true;
  @State diskCountsNetwork: boolean = false;
  @State preferTempDev: string = '';
  @State tempIsCelsius: boolean = false;
  @State netDev: string = '';
  @State pveExpanded: boolean = false;
  @State pveAddr: string = '';
  @State pveUseToken: boolean = true;
  @State pveTokenId: string = '';
  @State pveTokenSecret: string = '';
  @State pvePwd: string = '';
  @State bmcExpanded: boolean = false;
  @State bmcAddr: string = '';
  @State bmcUser: string = '';
  @State bmcPwd: string = '';
  @State wolExpanded: boolean = false;
  @State wolMac: string = '';
  @State wolIp: string = '';
  @State wolPwd: string = '';

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.loadKeys();
    this.loadServerList();
    if (this.editId >= 0) {
      this.load(this.editId);
    }
    this.applyTopAvoid();
    BackIntercept.register('serverEdit', (): boolean => this.onBackPress());
  }

  aboutToDisappear(): void {
    BackIntercept.unregister('serverEdit');
  }

  private async loadServerList(): Promise<void> {
    try {
      this.serverList = await AppStore.getServers();
    } catch (err) {
      this.serverList = [];
    }
  }

  private applyTopAvoid(): void {
    window.getLastWindow(getContext(this)).then((win: window.Window) => {
      const area: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      this.topAvoidVp = px2vp(area.topRect.top + area.topRect.height);
    }).catch(() => {
    });
  }

  private onEditIdChange(): void {
    this.resetForm();
    this.loadKeys();
    this.loadServerList();
    if (this.editId >= 0) {
      this.load(this.editId);
    }
  }

  private async loadKeys(): Promise<void> {
    try {
      this.privateKeys = await AppStore.getPrivateKeys();
    } catch (err) {
      this.privateKeys = [];
    }
  }

  private resetForm(): void {
    this.name = '';
    this.ip = '';
    this.port = '22';
    this.user = 'root';
    this.tags = [];
    this.keyAuth = false;
    this.keyIdx = -1;
    this.keyExpanded = false;
    this.password = '';
    this.autoConnect = true;
    this.useSsh = true;
    this.tagEditorOpen = false;
    this.tagEditorText = '';
    this.scriptTipOpen = false;
    this.removeConfirmOpen = false;
    this.keyAddOpen = false;
    this.keyEditId = -1;
    this.keyAddName = '';
    this.keyAddPem = '';
    this.altUrl = '';
    this.envs = {};
    this.logoUrl = '';
    this.geo = '';
    this.envEditorOpen = false;
    this.kvRows = [];
    this.sshAdvExpanded = false;
    this.appearanceExpanded = false;
    this.sudoPwd = '';
    this.sudoEditorOpen = false;
    this.sudoInput = '';
    this.proxyCommand = '';
    this.jumpIds = [];
    this.jumpExpanded = false;
    this.fileTransport = 'sftp';
    this.allowLegacy = false;
    this.scriptDir = '';
    this.systemType = '';
    this.statusExpanded = false;
    this.diskEnabled = true;
    this.diskHealthEnabled = true;
    this.diskCountsNetwork = false;
    this.preferTempDev = '';
    this.tempIsCelsius = false;
    this.netDev = '';
    this.pveExpanded = false;
    this.pveAddr = '';
    this.pveUseToken = true;
    this.pveTokenId = '';
    this.pveTokenSecret = '';
    this.pvePwd = '';
    this.bmcExpanded = false;
    this.bmcAddr = '';
    this.bmcUser = '';
    this.bmcPwd = '';
    this.wolExpanded = false;
    this.wolMac = '';
    this.wolIp = '';
    this.wolPwd = '';
  }

  private async load(id: number): Promise<void> {
    const list: ServerInfo[] = await AppStore.getServers();
    for (const s of list) {
      if (s.id === id) {
        this.name = s.name;
        this.ip = s.ip;
        this.port = s.port.toString();
        this.user = s.user;
        this.tags = s.tags;
        this.keyAuth = s.authType === 'privateKey';
        this.keyIdx = s.keyId;
        this.keyExpanded = this.keyAuth && s.keyId >= 0;
        this.password = s.password;
        this.autoConnect = s.autoConnect;
        this.altUrl = s.altUrl ?? '';
        this.envs = s.envs ?? {};
        this.logoUrl = s.logoUrl ?? '';
        this.geo = s.geo ?? '';
        this.proxyCommand = s.proxyCommand ?? '';
        this.jumpIds = s.jumpIds ?? [];
        this.jumpExpanded = this.jumpIds.length > 0;
        this.fileTransport = s.fileTransport === 'scp' ? 'scp' : 'sftp';
        this.allowLegacy = s.allowLegacyAlgorithms ?? false;
        this.scriptDir = s.scriptDir ?? '';
        this.systemType = s.customSystemType ?? '';
        this.sudoPwd = s.sudoPwd ?? '';
        const disabled: string[] = s.disabledCmdTypes ?? [];
        this.diskEnabled = disabled.indexOf('Linux.disk') < 0;
        this.diskHealthEnabled = disabled.indexOf('Linux.diskSmart') < 0;
        this.diskCountsNetwork = s.diskCountsNetwork ?? false;
        this.preferTempDev = s.preferTempDev ?? '';
        this.tempIsCelsius = s.tempIsCelsius ?? false;
        this.netDev = s.netDev ?? '';
        this.pveAddr = s.pveAddr ?? '';
        this.pveUseToken = s.pveUseToken ?? true;
        this.pveTokenId = s.pveTokenId ?? '';
        this.pveTokenSecret = s.pveTokenSecret ?? '';
        this.pvePwd = s.pvePwd ?? '';
        this.bmcAddr = s.bmcAddr ?? '';
        this.bmcUser = s.bmcUser ?? '';
        this.bmcPwd = s.bmcPwd ?? '';
        this.wolMac = s.wolMac ?? '';
        this.wolIp = s.wolIp ?? '';
        this.wolPwd = s.wolPwd ?? '';
        break;
      }
    }
  }

  private normalizeAddress(): void {
    let addr: string = this.ip.trim();
    if (addr.length === 0) {
      return;
    }
    const schemeIdx: number = addr.indexOf('://');
    if (schemeIdx >= 0) {
      addr = addr.substring(schemeIdx + 3);
    }
    const atIdx: number = addr.lastIndexOf('@');
    if (atIdx >= 0) {
      const maybeUser: string = addr.substring(0, atIdx);
      if (maybeUser.length > 0 && this.user === 'root') {
        this.user = maybeUser;
      }
      addr = addr.substring(atIdx + 1);
    }
    const slashIdx: number = addr.indexOf('/');
    if (slashIdx > 0) {
      addr = addr.substring(0, slashIdx);
    }
    const colonIdx: number = addr.lastIndexOf(':');
    if (colonIdx > 0 && colonIdx < addr.length - 1) {
      const maybePort: number = Number(addr.substring(colonIdx + 1));
      if (maybePort > 0 && maybePort < 65536) {
        this.port = maybePort.toString();
        addr = addr.substring(0, colonIdx);
      }
    }
    this.ip = addr.trim();
  }

  private sshSummary(): string {
    if (!this.useSsh) {
      return '';
    }
    const host: string = this.ip.trim();
    if (host.length === 0) {
      return '';
    }
    const u: string = this.user.length > 0 ? this.user : 'root';
    const p: string = this.port.length > 0 ? this.port : '22';
    return u + '@' + host + ':' + p;
  }

  private applyTags(): void {
    const next: string[] = [];
    const parts: string[] = this.tagEditorText.split(',');
    for (const part of parts) {
      const tag: string = part.trim();
      if (tag.length > 0 && next.indexOf(tag) < 0) {
        next.push(tag);
      }
    }
    this.tags = next;
    this.tagEditorOpen = false;
  }

  private envKeysText(): string {
    return Object.keys(this.envs).join(',');
  }

  private openEnvEditor(): void {
    const rows: KvRow[] = [];
    for (const k of Object.keys(this.envs)) {
      rows.push({ k: k, v: this.envs[k] });
    }
    if (rows.length === 0) {
      rows.push({ k: '', v: '' });
    }
    this.kvRows = rows;
    this.envEditorOpen = true;
  }

  private applyEnvEditor(): void {
    const next: Record<string, string> = {};
    for (const row of this.kvRows) {
      const k: string = row.k.trim();
      if (k.length > 0) {
        next[k] = row.v.trim();
      }
    }
    this.envs = next;
    this.envEditorOpen = false;
  }

  private buildDisabledCmdTypes(): string[] {
    const list: string[] = [];
    if (!this.diskEnabled) {
      list.push('Linux.disk');
    }
    if (!this.diskHealthEnabled) {
      list.push('Linux.diskSmart');
    }
    return list;
  }

  private toggleJump(id: number): void {
    const idx: number = this.jumpIds.indexOf(id);
    if (idx >= 0) {
      const next: number[] = this.jumpIds.slice(0);
      next.splice(idx, 1);
      this.jumpIds = next;
      return;
    }
    if (this.jumpIds.length >= 2) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('jumpServer') + ': 2' });
      return;
    }
    const next2: number[] = this.jumpIds.slice(0);
    next2.push(id);
    this.jumpIds = next2;
  }

  private jumpLabel(srv: ServerInfo): string {
    const idx: number = this.jumpIds.indexOf(srv.id);
    return idx < 0 ? srv.name : (idx + 1).toString() + '. ' + srv.name;
  }

  private systemTypeDisplay(): string {
    if (this.systemType === 'linux') {
      return 'Linux';
    }
    if (this.systemType === 'bsd') {
      return 'BSD';
    }
    if (this.systemType === 'windows') {
      return 'Windows';
    }
    return this.t('auto');
  }

  private async save(): Promise<void> {
    if (!this.useSsh) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('transportNoneOn') });
      return;
    }
    this.normalizeAddress();
    if (this.ip.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('hostRequired') });
      return;
    }
    const portNum: number = Number(this.port);
    const finalPort: number = portNum > 0 && portNum < 65536 ? portNum : 22;
    const server: ServerInfo = {
      id: this.editId >= 0 ? this.editId : 0,
      name: this.name.length > 0 ? this.name : this.ip,
      ip: this.ip,
      port: finalPort,
      user: this.user.length > 0 ? this.user : 'root',
      authType: this.keyAuth ? 'privateKey' : 'password',
      password: this.password,
      keyId: this.keyAuth && this.keyIdx >= 0 ? this.keyIdx : 0,
      tags: this.tags,
      autoConnect: this.autoConnect,
      altUrl: this.altUrl.trim(),
      envs: this.envs,
      logoUrl: this.logoUrl.trim(),
      geo: this.geo.trim(),
      proxyCommand: this.proxyCommand.trim(),
      jumpIds: this.jumpIds,
      fileTransport: this.fileTransport,
      allowLegacyAlgorithms: this.allowLegacy,
      scriptDir: this.scriptDir.trim(),
      customSystemType: this.systemType,
      sudoPwd: this.sudoPwd,
      disabledCmdTypes: this.buildDisabledCmdTypes(),
      diskCountsNetwork: this.diskCountsNetwork,
      preferTempDev: this.preferTempDev.trim(),
      tempIsCelsius: this.tempIsCelsius,
      netDev: this.netDev.trim(),
      pveAddr: this.pveAddr.trim(),
      pveUseToken: this.pveUseToken,
      pveTokenId: this.pveTokenId.trim(),
      pveTokenSecret: this.pveTokenSecret.trim(),
      pvePwd: this.pvePwd,
      bmcAddr: this.bmcAddr.trim(),
      bmcUser: this.bmcUser.trim(),
      bmcPwd: this.bmcPwd,
      wolMac: this.wolMac.trim(),
      wolIp: this.wolIp.trim(),
      wolPwd: this.wolPwd
    };
    try {
      await AppStore.upsertServer(server);
      AppStorage.setOrCreate('serverListDirty', Date.now());
      this.getUIContext().getPromptAction().showToast({ message: this.t('saved') });
      EditWindowService.close();
    } catch (err) {
      const e = err as Error;
      this.getUIContext().getPromptAction().showToast({ message: this.t('saveFailedPrefix') + (e.message !== undefined ? e.message : this.t('unknownError')) });
    }
  }

  private openKeyDialog(editId: number): void {
    this.keyEditId = editId;
    this.keyAddName = '';
    this.keyAddPem = '';
    if (editId >= 0) {
      for (const k of this.privateKeys) {
        if (k.id === editId) {
          this.keyAddName = k.name;
          this.keyAddPem = k.pem;
          break;
        }
      }
    }
    this.keyAddOpen = true;
  }

  private selectedKey(): PrivateKeyInfo | undefined {
    if (this.keyIdx < 0) {
      return undefined;
    }
    for (const k of this.privateKeys) {
      if (k.id === this.keyIdx) {
        return k;
      }
    }
    return undefined;
  }

  private async applyKeyDialog(): Promise<void> {
    const pem: string = this.keyAddPem.trim();
    if (pem.indexOf('BEGIN') < 0 || pem.indexOf('PRIVATE KEY') < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '私钥格式无效：需要 -----BEGIN … PRIVATE KEY----- 开头的 PEM' });
      return;
    }
    let type: string = 'ssh';
    if (pem.indexOf('BEGIN RSA PRIVATE KEY') >= 0) {
      type = 'rsa';
    } else if (pem.indexOf('BEGIN EC PRIVATE KEY') >= 0) {
      type = 'ecdsa';
    } else if (pem.indexOf('BEGIN OPENSSH PRIVATE KEY') >= 0) {
      type = 'ed25519';
    }
    const editing: boolean = this.keyEditId >= 0;
    const nameTrimmed: string = this.keyAddName.trim();
    let newId: number = 0;
    try {
      const list: PrivateKeyInfo[] = this.privateKeys.slice(0);
      if (editing) {
        let nextId: number = 1;
        for (const k of list) {
          if (k.id >= nextId) {
            nextId = k.id + 1;
          }
        }
        for (let i = 0; i < list.length; i++) {
          if (list[i].id === this.keyEditId) {
            list[i] = {
              id: list[i].id,
              name: nameTrimmed.length > 0 ? nameTrimmed : list[i].name,
              type: type,
              pem: pem
            };
            break;
          }
        }
        newId = this.keyEditId;
      } else {
        let nextId: number = 1;
        for (const k of list) {
          if (k.id >= nextId) {
            nextId = k.id + 1;
          }
        }
        newId = nextId;
        list.push({
          id: nextId,
          name: nameTrimmed.length > 0 ? nameTrimmed : 'key' + nextId.toString(),
          type: type,
          pem: pem
        });
      }
      await AppStore.savePrivateKeys(list);
      await this.loadKeys();
      this.keyIdx = newId;
      this.keyAddOpen = false;
      this.keyEditId = -1;
      this.keyAddName = '';
      this.keyAddPem = '';
      this.getUIContext().getPromptAction().showToast({ message: editing ? '私钥已更新' : '私钥已添加' });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: '保存失败' });
    }
  }

  private doRemove(): void {
    if (this.editId < 0) {
      return;
    }
    this.removeConfirmOpen = true;
  }

  private async remove(): Promise<void> {
    try {
      await AppStore.deleteServer(this.editId);
      AppStorage.setOrCreate('serverListDirty', Date.now());
      this.getUIContext().getPromptAction().showToast({ message: this.t('deleted') });
      EditWindowService.close();
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('deleteFailed') });
    }
  }

  onBackPress(): boolean {
    EditWindowService.close();
    return true;
  }

  @Builder
  private appBar() {
    Row() {
      ThemeIcon({ iconKey: 'nav.back', iconSize: 22, iconColor: ThemeColor.token('onSurfaceVariant') })
        .onClick(() => {
          EditWindowService.close();
        })
      Text(this.t('edit')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.token('onSurface'))
        .layoutWeight(1)
        .margin({ left: 4 })
      ThemeIcon({ iconKey: 'nav.tipsAndUpdates', iconSize: 22, iconColor: ThemeColor.token('onSurfaceVariant') })
        .onClick(() => {
          this.scriptTipOpen = true;
        })
      if (this.editId >= 0) {
        ThemeIcon({ iconKey: 'nav.delete', iconSize: 22, iconColor: ThemeColor.token('error') })
          .margin({ left: 16, right: 16 })
          .onClick(() => {
            this.doRemove();
          })
      }
      Button(this.t('save')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.token('onPrimary'))
        .backgroundColor(ThemeColor.token('primary'))
        .height(32)
        .borderRadius(16)
        .padding({ left: 16, right: 16 })
        .margin({ left: this.editId >= 0 ? 0 : 16 })
        .onClick(() => {
          this.save();
        })
    }
    .width('100%')
    .height(56)
    .padding({ left: 13, right: 13 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private groupTitle(key: string) {
    Text(this.t(key)).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width('100%')
      .margin({ top: 15, bottom: 7 })
  }

  @Builder
  private groupNote(key: string) {
    Text(this.t(key)).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(13)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .lineHeight(18)
      .width('100%')
      .margin({ bottom: 9 })
  }

  @Builder
  private tagTile() {
    Row() {
      if (this.tags.length === 0) {
        Text(this.t('tags')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
      } else {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.tags, (tag: string) => {
            Text(tag).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSecondaryContainer'))
              .backgroundColor(ThemeColor.token('secondaryContainer'))
              .padding({ left: 9, right: 9, top: 4, bottom: 4 })
              .borderRadius(8)
              .margin({ right: 6, bottom: 6 })
          }, (tag: string) => tag)
        }
        .layoutWeight(1)
      }
      ThemeIcon({ iconKey: 'nav.edit', iconSize: 18, iconColor: ThemeColor.token('onSurfaceVariant') })
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 13, right: 13, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
    .onClick(() => {
      this.tagEditorText = this.tags.join(', ');
      this.tagEditorOpen = true;
    })
  }

  @Builder
  private methodRow() {
    Row() {
      ThemeIcon({ iconKey: 'nav.drag', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(this.useSsh ? '1' : '—').fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.useSsh ? ThemeColor.token('onPrimary') : ThemeColor.token('onSurfaceVariant'))
        .width(19)
        .height(19)
        .textAlign(TextAlign.Center)
        .backgroundColor(this.useSsh ? ThemeColor.token('primary') : ThemeColor.token('surfaceContainerHighest'))
        .borderRadius(5)
        .margin({ left: 9 })
      ThemeIcon({ iconKey: 'nav.terminal', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
        .margin({ left: 9 })
      Column() {
        Text('SSH').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.useSsh ? ThemeColor.token('onSurface') : ThemeColor.token('onSurfaceVariant'))
        if (this.sshSummary().length > 0) {
          Text(this.sshSummary()).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .margin({ top: 1 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 13 })
      .layoutWeight(1)
      Blank()
      Toggle({ type: ToggleType.Switch, isOn: this.useSsh })
        .onChange((on: boolean) => {
          this.useSsh = on;
        })
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 13, right: 13, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private keyAuthRow() {
    Row() {
      Text(this.t('keyAuth')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(15)
        .fontColor(ThemeColor.token('onSurface'))
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.keyAuth })
        .onChange((on: boolean) => {
          this.keyAuth = on;
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private privateKeyCard() {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.key', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
        Text(this.t('privateKey')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .margin({ left: 13 })
          .layoutWeight(1)
        ThemeIcon({
          iconKey: this.keyExpanded ? 'nav.collapse' : 'nav.expand',
          iconSize: 18,
          iconColor: ThemeColor.token('onSurfaceVariant')
        })
      }
      .width('100%')
      .onClick(() => {
        this.keyExpanded = !this.keyExpanded;
      })
      if (this.keyExpanded) {
        Column() {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.privateKeys, (pk: PrivateKeyInfo) => {
              Text(pk.name).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(this.keyIdx === pk.id ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.keyIdx === pk.id ? ThemeColor.token('onSecondaryContainer') : ThemeColor.token('onSurfaceVariant'))
                .backgroundColor(this.keyIdx === pk.id ? ThemeColor.token('secondaryContainer') : ThemeColor.token('surfaceContainerHighest'))
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .borderRadius(10)
                .margin({ right: 7, bottom: 7 })
                .onClick(() => {
                  this.keyIdx = this.keyIdx === pk.id ? -1 : pk.id;
                })
            }, (pk: PrivateKeyInfo) => pk.id.toString() + pk.name)
          }
          .width('100%')
          Row() {
            if (this.selectedKey() !== undefined) {
              Row() {
                ThemeIcon({ iconKey: 'nav.edit', iconSize: 16, iconColor: ThemeColor.token('primary') })
                Text(this.t('edit')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.token('primary'))
                  .margin({ left: 5 })
              }
              .alignItems(VerticalAlign.Center)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .onClick(() => {
                this.openKeyDialog(this.keyIdx);
              })
            }
            Row() {
              ThemeIcon({ iconKey: 'nav.add', iconSize: 16, iconColor: ThemeColor.token('primary') })
              Text(this.t('add')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.token('primary'))
                .margin({ left: 5 })
            }
            .alignItems(VerticalAlign.Center)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .onClick(() => {
              this.openKeyDialog(-1);
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceEvenly)
          .margin({ top: 2 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 13, right: 13, bottom: 6 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private autoConnectRow() {
    Row() {
      ThemeIcon({ iconKey: 'nav.bolt', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(this.t('autoConnect')).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(15)
        .fontColor(ThemeColor.token('onSurface'))
        .layoutWeight(1)
        .margin({ left: 13 })
      Toggle({ type: ToggleType.Switch, isOn: this.autoConnect })
        .onChange((on: boolean) => {
          this.autoConnect = on;
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private envVarsRow() {
    Row() {
      ThemeIcon({ iconKey: 'nav.snippet', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
      Column() {
        Text(this.t('envVars')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontColor(ThemeColor.token('onSurface'))
        if (this.envKeysText().length > 0) {
          Text(this.envKeysText()).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 1 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 13 })
      .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18, iconColor: ThemeColor.token('onSurfaceVariant') })
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 13, right: 13, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
    .onClick(() => {
      this.openEnvEditor();
    })
  }

  @Builder
  private optionalTileHeader(iconKey: string, title: string, summary: string, expanded: boolean) {
    Row() {
      ThemeIcon({ iconKey: iconKey, iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
      Text(title).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.token('onSurface'))
        .margin({ left: 13 })
      Text(summary).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .maxLines(2)
        .textAlign(TextAlign.End)
        .constraintSize({ maxWidth: 150 })
        .layoutWeight(1)
        .margin({ left: 9 })
      ThemeIcon({
        iconKey: expanded ? 'nav.collapse' : 'nav.expand',
        iconSize: 18,
        iconColor: ThemeColor.token('onSurfaceVariant')
      })
    }
    .alignItems(VerticalAlign.Center)
    .width('100%')
  }

  @Builder
  private sshAdvancedTile() {
    Column() {
      Row() {
        this.optionalTileHeader('nav.tune', this.t('sshAdvanced'), this.t('sshAdvancedTip'), this.sshAdvExpanded)
      }
      .width('100%')
      .padding({ left: 13, right: 13, top: 9, bottom: 9 })
      .onClick(() => {
        this.sshAdvExpanded = !this.sshAdvExpanded;
      })
      if (this.sshAdvExpanded) {
        Column() {
          LabeledInput({
            value: this.altUrl,
            iconKey: 'nav.server',
            label: this.t('fallbackSshDest'),
            hint: 'user@ip:port',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          .margin({ top: 10 })
          LabeledInput({
            value: this.proxyCommand,
            iconKey: 'nav.terminal',
            label: 'ProxyCommand',
            hint: 'socat - PROXY:x.x.x.x:%h:%p,proxyport=5002',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          Text(this.t('proxyCommandMobileTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .lineHeight(15)
            .width('100%')
            .margin({ bottom: 9 })
          this.jumpServerCard()
          Row() {
            ThemeIcon({ iconKey: 'nav.transfer', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Column() {
              Text(this.t('file')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(15)
                .fontColor(ThemeColor.token('onSurface'))
              Text(this.t('sshFileTransportTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 13 })
            Text(this.fileTransport === 'scp' ? 'SCP' : 'SFTP')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontColor(ThemeColor.token('primary'))
              .bindMenu([
                {
                  value: 'SFTP',
                  action: () => {
                    this.fileTransport = 'sftp';
                  }
                },
                {
                  value: 'SCP',
                  action: () => {
                    this.fileTransport = 'scp';
                  }
                }
              ])
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 9 })
          Row() {
            ThemeIcon({ iconKey: 'nav.lock', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Column() {
              Text(this.t('sshLegacyAlgorithms')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(15)
                .fontColor(ThemeColor.token('onSurface'))
              Text(this.t('sshLegacyAlgorithmsTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 13 })
            Toggle({ type: ToggleType.Switch, isOn: this.allowLegacy })
              .onChange((on: boolean) => {
                this.allowLegacy = on;
              })
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 9 })
          LabeledInput({
            value: this.scriptDir,
            iconKey: 'nav.folder',
            label: this.t('remotePath') + ' (Shell ' + this.t('install') + ')',
            hint: '~/.config/server_box',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          Row() {
            ThemeIcon({ iconKey: 'nav.desktop', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('system')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(15)
              .fontColor(ThemeColor.token('onSurface'))
              .layoutWeight(1)
              .margin({ left: 13 })
            Text(this.systemTypeDisplay())
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .bindMenu([
                {
                  value: this.t('auto'),
                  action: () => {
                    this.systemType = '';
                  }
                },
                {
                  value: 'Linux',
                  action: () => {
                    this.systemType = 'linux';
                  }
                },
                {
                  value: 'BSD',
                  action: () => {
                    this.systemType = 'bsd';
                  }
                },
                {
                  value: 'Windows',
                  action: () => {
                    this.systemType = 'windows';
                  }
                }
              ])
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 8 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 4, right: 4, bottom: 8 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private jumpServerCard() {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.server', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
        Text(this.t('jumpServer')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .margin({ left: 13 })
          .layoutWeight(1)
        ThemeIcon({
          iconKey: this.jumpExpanded ? 'nav.collapse' : 'nav.expand',
          iconSize: 18,
          iconColor: ThemeColor.token('onSurfaceVariant')
        })
      }
      .width('100%')
      .onClick(() => {
        this.jumpExpanded = !this.jumpExpanded;
      })
      if (this.jumpExpanded) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.serverList, (srv: ServerInfo) => {
            if (srv.id !== this.editId) {
              Text(this.jumpLabel(srv)).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(this.jumpIds.indexOf(srv.id) >= 0 ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.jumpIds.indexOf(srv.id) >= 0 ? ThemeColor.token('onSecondaryContainer') : ThemeColor.token('onSurfaceVariant'))
                .backgroundColor(this.jumpIds.indexOf(srv.id) >= 0 ? ThemeColor.token('secondaryContainer') : ThemeColor.token('surfaceContainerHighest'))
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .borderRadius(10)
                .margin({ right: 7, bottom: 7 })
                .onClick(() => {
                  this.toggleJump(srv.id);
                })
            }
          }, (srv: ServerInfo) => srv.id.toString() + srv.name + this.jumpIds.indexOf(srv.id).toString())
        }
        .width('100%')
        .padding({ left: 13, right: 13, bottom: 6 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private appearanceTile() {
    Column() {
      Row() {
        this.optionalTileHeader('nav.wallpaper', this.t('appearanceAndPlace'), this.t('appearanceAndPlaceTip'), this.appearanceExpanded)
      }
      .width('100%')
      .padding({ left: 13, right: 13, top: 9, bottom: 9 })
      .onClick(() => {
        this.appearanceExpanded = !this.appearanceExpanded;
      })
      if (this.appearanceExpanded) {
        Column() {
          LabeledInput({
            value: this.logoUrl,
            iconKey: 'nav.wallpaper',
            label: this.t('logoUrl'),
            hint: 'https://example.com/logo.png',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          LabeledInput({
            value: this.geo,
            iconKey: 'nav.globe',
            label: this.t('location') + ' (lat, lon)',
            hint: '39.9042, 116.4074',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          Text(this.t('locationTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .lineHeight(15)
            .width('100%')
            .margin({ bottom: 6 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 4, right: 4, bottom: 4 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private sudoPasswordRow() {
    Row() {
      ThemeIcon({ iconKey: 'nav.password', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
      Column() {
        Text(this.t('sudoPassword')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontColor(ThemeColor.token('onSurface'))
        Text(this.sudoPwd.length > 0 ? this.t('configured') : this.t('empty')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ top: 1 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 13 })
      .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18, iconColor: ThemeColor.token('onSurfaceVariant') })
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 13, right: 13, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
    .onClick(() => {
      this.sudoInput = this.sudoPwd;
      this.sudoEditorOpen = true;
    })
  }

  @Builder
  private statusCollectionTile() {
    Column() {
      Row() {
        this.optionalTileHeader('nav.chartBar', this.t('statusCollection'), this.t('statusCollectionTip'), this.statusExpanded)
      }
      .width('100%')
      .padding({ left: 13, right: 13, top: 9, bottom: 9 })
      .onClick(() => {
        this.statusExpanded = !this.statusExpanded;
      })
      if (this.statusExpanded) {
        Column() {
          Row() {
            ThemeIcon({ iconKey: 'nav.disk', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('disk')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(15)
              .fontColor(ThemeColor.token('onSurface'))
              .layoutWeight(1)
              .margin({ left: 13 })
            Toggle({ type: ToggleType.Switch, isOn: this.diskEnabled })
              .onChange((on: boolean) => {
                this.diskEnabled = on;
              })
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 9 })
          Row() {
            ThemeIcon({ iconKey: 'nav.hdd', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('diskHealth')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(15)
              .fontColor(ThemeColor.token('onSurface'))
              .layoutWeight(1)
              .margin({ left: 13 })
            Toggle({ type: ToggleType.Switch, isOn: this.diskHealthEnabled })
              .onChange((on: boolean) => {
                this.diskHealthEnabled = on;
              })
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 9 })
          Row() {
            ThemeIcon({ iconKey: 'nav.network', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Column() {
              Text(this.t('diskCountsNetwork')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(15)
                .fontColor(ThemeColor.token('onSurface'))
              Text(this.t('diskCountsNetworkTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 13 })
            Toggle({ type: ToggleType.Switch, isOn: this.diskCountsNetwork })
              .onChange((on: boolean) => {
                this.diskCountsNetwork = on;
              })
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 9 })
          Text(this.t('specifyDev')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ bottom: 7 })
          Text(this.t('specifyDevTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .lineHeight(15)
            .width('100%')
            .margin({ bottom: 9 })
          LabeledInput({
            value: this.preferTempDev,
            iconKey: 'nav.hdd',
            label: this.t('temperature'),
            hint: 'nvme-pci-0400',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          Row() {
            ThemeIcon({ iconKey: 'nav.hdd', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Column() {
              Text(this.t('temperature') + ' (°C)').fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(15)
                .fontColor(ThemeColor.token('onSurface'))
              Text(this.t('tempIsCelsiusTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 13 })
            Toggle({ type: ToggleType.Switch, isOn: this.tempIsCelsius })
              .onChange((on: boolean) => {
                this.tempIsCelsius = on;
              })
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 9 })
          LabeledInput({
            value: this.netDev,
            iconKey: 'nav.net',
            label: this.t('net'),
            hint: 'eth0',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          .margin({ bottom: 8 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 4, right: 4, bottom: 8 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private pveTile() {
    Column() {
      Row() {
        this.optionalTileHeader('nav.server', 'PVE', 'Proxmox VE', this.pveExpanded)
      }
      .width('100%')
      .padding({ left: 13, right: 13, top: 9, bottom: 9 })
      .onClick(() => {
        this.pveExpanded = !this.pveExpanded;
      })
      if (this.pveExpanded) {
        Column() {
          LabeledInput({
            value: this.pveAddr,
            iconKey: 'nav.globe',
            label: 'URL',
            hint: 'https://127.0.0.1:8006',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          .margin({ top: 10 })
          Row() {
            ThemeIcon({ iconKey: 'nav.key', iconSize: 19, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('login')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(15)
              .fontColor(ThemeColor.token('onSurface'))
              .layoutWeight(1)
              .margin({ left: 13 })
            Text(this.pveUseToken ? this.t('pveAuthToken') : this.t('password'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontColor(ThemeColor.token('primary'))
              .bindMenu([
                {
                  value: this.t('pveAuthToken'),
                  action: () => {
                    this.pveUseToken = true;
                  }
                },
                {
                  value: this.t('password'),
                  action: () => {
                    this.pveUseToken = false;
                  }
                }
              ])
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 13, right: 13, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .width('100%')
          .margin({ bottom: 9 })
          if (this.pveUseToken) {
            LabeledInput({
              value: this.pveTokenId,
              iconKey: 'nav.accountBox',
              label: this.t('pveTokenId'),
              hint: 'root@pam!serverbox',
              inputType: InputType.Normal,
              onSubmitted: () => {
              }
            })
            LabeledInput({
              value: this.pveTokenSecret,
              iconKey: 'nav.lock',
              label: this.t('pveTokenSecret'),
              hint: 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
              inputType: InputType.Password,
              onSubmitted: () => {
              }
            })
          } else {
            LabeledInput({
              value: this.pvePwd,
              iconKey: 'nav.lock',
              label: this.t('pvePassword'),
              hint: '',
              inputType: InputType.Password,
              onSubmitted: () => {
              }
            })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 4, right: 4, bottom: 8 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private bmcTile() {
    Column() {
      Row() {
        this.optionalTileHeader('nav.memory', 'BMC (Redfish)', 'Beta', this.bmcExpanded)
      }
      .width('100%')
      .padding({ left: 13, right: 13, top: 9, bottom: 9 })
      .onClick(() => {
        this.bmcExpanded = !this.bmcExpanded;
      })
      if (this.bmcExpanded) {
        Column() {
          Text(this.t('bmcTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .lineHeight(15)
            .width('100%')
            .margin({ top: 10, bottom: 9 })
          LabeledInput({
            value: this.bmcAddr,
            iconKey: 'nav.globe',
            label: this.t('address'),
            hint: 'https://10.0.0.9',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          LabeledInput({
            value: this.bmcUser,
            iconKey: 'nav.accountBox',
            label: this.t('user'),
            hint: '',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          LabeledInput({
            value: this.bmcPwd,
            iconKey: 'nav.password',
            label: this.t('password'),
            hint: '',
            inputType: InputType.Password,
            onSubmitted: () => {
            }
          })
          .margin({ bottom: 8 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 4, right: 4, bottom: 8 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private wolTile() {
    Column() {
      Row() {
        this.optionalTileHeader('nav.power', 'Wake on LAN', 'Beta', this.wolExpanded)
      }
      .width('100%')
      .padding({ left: 13, right: 13, top: 9, bottom: 9 })
      .onClick(() => {
        this.wolExpanded = !this.wolExpanded;
      })
      if (this.wolExpanded) {
        Column() {
          Text(this.t('wolTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .lineHeight(15)
            .width('100%')
            .margin({ top: 10, bottom: 9 })
          LabeledInput({
            value: this.wolMac,
            iconKey: 'nav.desktop',
            label: 'MAC ' + this.t('address'),
            hint: '00:11:22:33:44:55',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          LabeledInput({
            value: this.wolIp,
            iconKey: 'nav.net',
            label: 'IP ' + this.t('address'),
            hint: '192.168.1.x',
            inputType: InputType.Normal,
            onSubmitted: () => {
            }
          })
          LabeledInput({
            value: this.wolPwd,
            iconKey: 'nav.password',
            label: this.t('password'),
            hint: '',
            inputType: InputType.Password,
            onSubmitted: () => {
            }
          })
          .margin({ bottom: 8 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 4, right: 4, bottom: 8 })
      }
    }
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .margin({ bottom: 9 })
  }

  @Builder
  private sudoEditorOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.token('scrim'))
        .onClick(() => {
          this.sudoEditorOpen = false;
        })
      Column() {
        Text(this.t('sudoPassword')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')
        TextInput({ text: this.sudoInput, placeholder: '******' })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .type(InputType.Password)
          .height(42)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(10)
          .margin({ top: 14 })
          .onChange((v: string) => {
            this.sudoInput = v;
          })
        Row() {
          Button(this.t('cancel')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('outline'))
            .onClick(() => {
              this.sudoEditorOpen = false;
            })
          Button(this.t('save')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onPrimary'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('primary'))
            .margin({ left: 10 })
            .onClick(() => {
              this.sudoPwd = this.sudoInput.trim();
              this.sudoEditorOpen = false;
            })
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .padding(20)
      .width('84%')
      .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
      .borderRadius(18)
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private envEditorOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.token('scrim'))
        .onClick(() => {
          this.envEditorOpen = false;
        })
      Column() {
        Text(this.t('envVars')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')
        Scroll() {
          Column() {
            ForEach(this.kvRows, (row: KvRow, idx: number) => {
              Row() {
                TextInput({ text: row.k, placeholder: 'KEY' })
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(13)
                  .height(38)
                  .backgroundColor(ThemeColor.token('surfaceContainerLow'))
                  .borderRadius(8)
                  .layoutWeight(2)
                  .onChange((v: string) => {
                    this.kvRows[idx] = { k: v, v: row.v };
                  })
                TextInput({ text: row.v, placeholder: 'VALUE' })
                  .fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(13)
                  .height(38)
                  .backgroundColor(ThemeColor.token('surfaceContainerLow'))
                  .borderRadius(8)
                  .margin({ left: 8 })
                  .layoutWeight(3)
                  .onChange((v: string) => {
                    this.kvRows[idx] = { k: row.k, v: v };
                  })
                ThemeIcon({ iconKey: 'nav.delete', iconSize: 17, iconColor: ThemeColor.token('error') })
                  .margin({ left: 8 })
                  .onClick(() => {
                    this.kvRows.splice(idx, 1);
                  })
              }
              .width('100%')
              .margin({ top: 8 })
            }, (row: KvRow, idx: number) => idx.toString())
            Row() {
              ThemeIcon({ iconKey: 'nav.add', iconSize: 16, iconColor: ThemeColor.token('primary') })
              Text(this.t('add')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.token('primary'))
                .margin({ left: 5 })
            }
            .alignItems(VerticalAlign.Center)
            .padding({ left: 10, right: 10, top: 8, bottom: 4 })
            .onClick(() => {
              this.kvRows.push({ k: '', v: '' });
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .constraintSize({ maxHeight: 260 })
        .scrollBar(BarState.Off)
        .margin({ top: 6 })
        Row() {
          Button(this.t('cancel')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('outline'))
            .onClick(() => {
              this.envEditorOpen = false;
            })
          Button(this.t('save')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onPrimary'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('primary'))
            .margin({ left: 10 })
            .onClick(() => {
              this.applyEnvEditor();
            })
        }
        .width('100%')
        .margin({ top: 14 })
      }
      .padding(20)
      .width('88%')
      .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
      .borderRadius(18)
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private tagEditorOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.token('scrim'))
        .onClick(() => {
          this.tagEditorOpen = false;
        })
      Column() {
        Text(this.t('tags')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')
        TextInput({ text: this.tagEditorText, placeholder: 'tag1,tag2' })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .height(42)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(10)
          .margin({ top: 14 })
          .onChange((v: string) => {
            this.tagEditorText = v;
          })
        Row() {
          Button(this.t('cancel')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('outline'))
            .onClick(() => {
              this.tagEditorOpen = false;
            })
          Button(this.t('save')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onPrimary'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('primary'))
            .margin({ left: 10 })
            .onClick(() => {
              this.applyTags();
            })
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .padding(20)
      .width('84%')
      .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
      .borderRadius(18)
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private scriptTipOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.token('scrim'))
        .onClick(() => {
          this.scriptTipOpen = false;
        })
      Column() {
        Row() {
          ThemeIcon({ iconKey: 'nav.tipsAndUpdates', iconSize: 20, iconColor: ThemeColor.token('primary') })
          Text(this.t('attention')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
            .margin({ left: 9 })
        }
        .width('100%')
        Text(this.t('writeScriptTip')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .lineHeight(20)
          .width('100%')
          .margin({ top: 12 })
        Button(this.t('ok')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onPrimary'))
          .width('100%')
          .height(36)
          .backgroundColor(ThemeColor.token('primary'))
          .margin({ top: 16 })
          .onClick(() => {
            this.scriptTipOpen = false;
          })
      }
      .padding(20)
      .width('84%')
      .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
      .borderRadius(18)
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private keyAddOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.token('scrim'))
        .onClick(() => {
          this.keyAddOpen = false;
        })
      Column() {
        Text(this.keyEditId >= 0 ? '编辑私钥' : '新增私钥').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')
        TextInput({ text: this.keyAddName, placeholder: '名称' })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .height(42)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(10)
          .margin({ top: 14 })
          .onChange((v: string) => {
            this.keyAddName = v;
          })
        TextArea({ text: this.keyAddPem, placeholder: '-----BEGIN OPENSSH PRIVATE KEY-----' })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .height(150)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(10)
          .margin({ top: 10 })
          .onChange((v: string) => {
            this.keyAddPem = v;
          })
        Text('粘贴未加密的 PEM 私钥（Ed25519 / RSA / ECDSA）')
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 8 })
        Row() {
          Button(this.t('cancel')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('outline'))
            .onClick(() => {
              this.keyAddOpen = false;
            })
          Button(this.t('save')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onPrimary'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('primary'))
          .margin({ left: 10 })
          .onClick(() => {
            this.applyKeyDialog();
          })
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .padding(20)
      .width('84%')
      .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
      .borderRadius(18)
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private removeConfirmOverlay() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.token('scrim'))
        .onClick(() => {
          this.removeConfirmOpen = false;
        })
      Column() {
        Text(this.t('attention')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')
        Text(this.t('confirmDeleteServer')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .lineHeight(20)
          .width('100%')
          .margin({ top: 12 })
        Row() {
          Button(this.t('cancel')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontColor(ThemeColor.token('onSurface'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('outline'))
            .onClick(() => {
              this.removeConfirmOpen = false;
            })
          Button(this.t('delete')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('error'))
            .layoutWeight(1)
            .height(36)
            .backgroundColor(ThemeColor.token('surfaceContainerHighest'))
            .margin({ left: 10 })
            .onClick(() => {
              this.removeConfirmOpen = false;
              this.remove();
            })
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .padding(20)
      .width('84%')
      .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
      .borderRadius(18)
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      Column() {
        this.appBar()
        Scroll() {
          Column() {
            LabeledInput({
              value: this.name,
              iconKey: 'nav.rename',
              label: this.t('name'),
              hint: this.t('example'),
              autoFocus: this.editId < 0,
              inputType: InputType.Normal,
              onSubmitted: () => {
              }
            })

            this.tagTile()

            this.groupTitle('connection')
            this.groupNote('connectionTip')
            this.methodRow()
            if (!this.useSsh) {
              this.groupNote('transportNoneOn')
            }

            this.groupTitle('SSH')
            if (!this.useSsh) {
              this.groupNote('transportSectionOff')
            }

            LabeledInput({
              value: this.ip,
              iconKey: 'nav.server',
              label: this.t('host'),
              hint: 'example.com',
              inputType: InputType.Normal,
              onSubmitted: () => {
                this.normalizeAddress();
              }
            })

            LabeledInput({
              value: this.port,
              iconKey: 'nav.number123',
              label: this.t('port'),
              hint: '22',
              inputType: InputType.Number,
              onSubmitted: () => {
              }
            })

            LabeledInput({
              value: this.user,
              iconKey: 'nav.accountBox',
              label: this.t('user'),
              hint: 'root',
              inputType: InputType.Normal,
              onSubmitted: () => {
              }
            })

            this.keyAuthRow()
            if (this.keyAuth) {
              this.privateKeyCard()
            }

            LabeledInput({
              value: this.password,
              iconKey: 'nav.password',
              label: this.t('password'),
              hint: '',
              inputType: InputType.Password,
              onSubmitted: () => {
              }
            })

            this.groupTitle('behaviour')
            this.autoConnectRow()
            this.sudoPasswordRow()
            this.envVarsRow()

            this.groupTitle('optional')
            this.sshAdvancedTile()
            this.appearanceTile()
            this.statusCollectionTile()
            this.pveTile()
            this.bmcTile()
            this.wolTile()
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .constraintSize({ maxWidth: 620 })
          .padding({ left: 13, right: 13, top: 7, bottom: 34 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.token('surface'))
      .padding({ top: this.topAvoidVp })

      if (this.tagEditorOpen) {
        this.tagEditorOverlay()
      }
      if (this.scriptTipOpen) {
        this.scriptTipOverlay()
      }
      if (this.removeConfirmOpen) {
        this.removeConfirmOverlay()
      }
      if (this.keyAddOpen) {
        this.keyAddOverlay()
      }
      if (this.envEditorOpen) {
        this.envEditorOverlay()
      }
      if (this.sudoEditorOpen) {
        this.sudoEditorOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }
}
