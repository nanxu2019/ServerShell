import { AppFont } from '../service/AppFont';
import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import fs from '@ohos.file.fs';
import { AppStore, ServerInfo } from '../store/AppStore';
import { SftpService, SftpEntry, SftpResult } from '../service/SftpService';
import { ServerStatusService } from '../service/ServerStatusService';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';
import { Devicon } from './Devicon';

interface FileItem {
  name: string;
  dir: boolean;
  size: number;
  mtime: number;
  mode: number;
}

@Component
export struct FilePage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @State servers: ServerInfo[] = [];
  @State idx: number = 0;
  @State path: string = '/root';
  @State items: FileItem[] = [];
  @State loading: boolean = false;
  @State searchMode: boolean = false;
  @State searchText: string = '';
  @State showHidden: boolean = false;
  @State sortKey: string = 'name';
  @State sortAsc: boolean = true;
  @State showTasks: boolean = false;
  @State tasks: string[] = [];
  @State previewMode: boolean = false;
  @State previewName: string = '';
  @State previewText: string = '';
  @State previewPath: string = '';
  @State previewLoading: boolean = false;
  @State editing: boolean = false;
  @State editText: string = '';
  @StorageProp('fileFoldersFirst') foldersFirst: boolean = true;
  @StorageProp('fileRememberPath') rememberPath: boolean = true;
  @State fileEditor: string = '内置';
  @StorageProp('editorFont') editorFont: string = '自动';
  @StorageProp('editorFontSize') editorFontSize: number = 12.5;
  @StorageProp('editorAutoWrap') editorAutoWrap: boolean = false;
  @StorageProp('editorHighlight') editorHighlight: boolean = true;
  @StorageProp('editorSaveClose') editorSaveClose: boolean = false;
  @StorageProp('editorBg') editorBg: string = ThemeColor.token('surfaceContainerLow');
  @StorageProp('editorFg') editorFg: string = ThemeColor.token('onSurface');
  @StorageProp('iconMap') iconMap: string = '';
  @StorageProp('themeAccent') themeAccent: string = ThemeColor.token('primary');
  @State inputVisible: boolean = false;
  @State inputMode: string = 'create';
  @State inputName: string = '';
  @State inputIsDir: boolean = true;
  @State renameTarget: string = '';
  @State pathInput: string = '';

  aboutToAppear(): void {
    AppStore.getFileShowHidden().then((v: boolean) => {
      this.showHidden = v;
      AppStorage.setOrCreate('fileShowHidden', v);
    });
    AppStore.getFileConfirmDelete().then((v: boolean) => {
      AppStorage.setOrCreate('fileConfirmDelete', v);
    });
    AppStore.getFileFoldersFirst().then((v: boolean) => { AppStorage.setOrCreate('fileFoldersFirst', v); });
    AppStore.getFileRememberPath().then((v: boolean) => { AppStorage.setOrCreate('fileRememberPath', v); });
    AppStore.getFileEditor().then((v: string) => { this.fileEditor = v; });
    AppStore.getEditorFont().then((v: string) => { AppStorage.setOrCreate('editorFont', v); });
    AppStore.getEditorFontSize().then((v: number) => {
      AppStorage.setOrCreate('editorFontSize', v);
      this.loadEditorTheme();
    });
    AppStore.getEditorAutoWrap().then((v: boolean) => { AppStorage.setOrCreate('editorAutoWrap', v); });
    AppStore.getEditorHighlight().then((v: boolean) => { AppStorage.setOrCreate('editorHighlight', v); });
    AppStore.getEditorSaveClose().then((v: boolean) => {
      AppStorage.setOrCreate('editorSaveClose', v);
    });
    AppStore.getString('activeIconMap', '').then((v: string) => {
      AppStorage.setOrCreate('iconMap', v);
    });
    AppStore.getServers().then((list: ServerInfo[]) => {
      this.servers = list;
      if (list.length > 0) {
        this.idx = 0;
        AppStore.getLastPath(list[0].id).then((p: string) => {
          this.path = this.rememberPath && p.length > 0 ? p : '/root';
          this.loadDir();
        });
      }
    });
  }

  private async loadEditorTheme(): Promise<void> {
    const mode: string = await AppStore.getThemeMode();
    const dark: boolean = mode === 'dark';
    const theme: string = dark ? await AppStore.getEditorDarkTheme()
      : await AppStore.getEditorLightTheme();
    const darkThemes: string[] = ['monokai', 'dracula', 'one-dark', 'github-dark', 'solarized-dark'];
    AppStorage.setOrCreate('editorBg', darkThemes.indexOf(theme) >= 0 ? ThemeColor.token('surface') : ThemeColor.token('surface'));
    AppStorage.setOrCreate('editorFg', darkThemes.indexOf(theme) >= 0 ? ThemeColor.token('onSurface') : ThemeColor.token('onSurface'));
  }

  private editorFontFamily(): string {
    if (this.editorFont === '自动' || this.editorFont === 'monospace') {
      return 'monospace';
    }
    return this.editorFont;
  }

  private fileIcon(name: string): string {
    if (this.iconMap.length === 0) {
      return '';
    }
    try {
      const icons = JSON.parse(this.iconMap) as Record<string, Object>[];
      const dot = name.lastIndexOf('.');
      const ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
      for (const icon of icons) {
        const url = icon['url'] as string;
        const exts = icon['extensions'] as string[];
        if (url !== undefined && exts !== undefined) {
          for (const e of exts) {
            if (e.toLowerCase() === ext) {
              return url;
            }
          }
        }
      }
    } catch (err) {
      return '';
    }
    return '';
  }

  private fileExt(name: string): string {
    if (name.toLowerCase() === 'dockerfile') {
      return 'dockerfile';
    }
    const dot = name.lastIndexOf('.');
    if (dot < 0) {
      return 'default';
    }
    return name.substring(dot + 1).toLowerCase();
  }

  private lineColor(line: string): string {
    if (!this.editorHighlight) {
      return this.editorFg;
    }
    const t = line.trim();
    if (t.startsWith('#') || t.startsWith('//') || t.startsWith('/*') || t.startsWith('*')) {
      return ThemeColor.token('tertiary');
    }
    if (t.startsWith('export') || t.startsWith('import') || t.startsWith('function') ||
      t.startsWith('const') || t.startsWith('let') || t.startsWith('def') || t.startsWith('class')) {
      return ThemeColor.token('secondary');
    }
    return this.editorFg;
  }

  private current(): ServerInfo | null {
    if (this.idx < 0 || this.idx >= this.servers.length) {
      return null;
    }
    return this.servers[this.idx];
  }

  private remoteLabel(): string {
    if (this.servers.length === 0) {
      return '远程';
    }
    const s = this.servers[this.idx];
    const name = s !== undefined && s.name.length > 0 ? s.name : (s !== undefined ? s.ip : '远程');
    return (this.idx + 1).toString() + '/' + this.servers.length.toString() + ' ' + name;
  }

  private topLabel(): string {
    return this.remoteLabel();
  }

  private displayPath(): string {
    return this.path.length > 0 ? this.path : '/';
  }

  private makeRemotePath(input: string): string {
    let p: string = input.trim();
    if (p.length === 0) {
      return '/';
    }
    if (!p.startsWith('/')) {
      p = '/' + p;
    }
    return p;
  }

  private joinPath(name: string): string {
    return SftpService.join(this.path, name);
  }

  private parentPath(): string {
    return SftpService.parent(this.path);
  }

  private async loadDir(): Promise<void> {
    this.pathInput = this.displayPath();
    this.loading = true;
    const s = this.current();
    if (s === null) {
      this.items = [];
      this.loading = false;
      return;
    }
    if (this.rememberPath) {
      AppStore.setLastPath(s.id, this.path);
    }
    const list: SftpEntry[] = await SftpService.listS(s, this.path);
    const out: FileItem[] = [];
    for (const e of list) {
      const item: FileItem = {
        name: e.name,
        dir: e.dir,
        size: e.size,
        mtime: e.mtime,
        mode: e.mode !== undefined ? e.mode : 0
      };
      out.push(item);
    }
    this.items = out;
    this.loading = false;
    if (list.length === 0) {
      const err: string = SftpService.lastError();
      if (err.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message: '读取失败：' + err });
      }
    }
  }

  private topMenu(): MenuElement[] {
    const menu: MenuElement[] = [];
    for (let i = 0; i < this.servers.length; i++) {
      const s = this.servers[i];
      const label: string = (i + 1).toString() + '/' + this.servers.length.toString() + ' ' +
        (s.name.length > 0 ? s.name : s.ip);
      menu.push({
        value: this.idx === i ? '✓ ' + label : label,
        action: () => {
          this.idx = i;
          AppStore.getLastPath(this.servers[i].id).then((p: string) => {
            this.path = this.rememberPath && p.length > 0 ? p : '/root';
            this.loadDir();
          });
        }
      });
    }
    return menu;
  }

  private plusMenu(): MenuElement[] {
    return [
      { value: '文件夹', action: () => { this.openCreate(true); } },
      { value: '文件', action: () => { this.openCreate(false); } },
      { value: '上传', action: () => { this.upload(); } }
    ];
  }

  private sortMenu(): MenuElement[] {
    const nameMark: string = this.sortKey === 'name' ? '✓ ' : '';
    const sizeMark: string = this.sortKey === 'size' ? '✓ ' : '';
    const timeMark: string = this.sortKey === 'time' ? '✓ ' : '';
    const dirMark: string = this.sortAsc ? ' ↑' : ' ↓';
    return [
      { value: nameMark + '名称' + (this.sortKey === 'name' ? dirMark : ''), action: () => { this.applySort('name'); } },
      { value: sizeMark + '大小' + (this.sortKey === 'size' ? dirMark : ''), action: () => { this.applySort('size'); } },
      { value: timeMark + '时间' + (this.sortKey === 'time' ? dirMark : ''), action: () => { this.applySort('time'); } },
      {
        value: (this.showHidden ? '✓ ' : '') + '显示隐藏文件',
        action: () => { this.showHidden = !this.showHidden; }
      }
    ];
  }

  private applySort(key: string): void {
    if (this.sortKey === key) {
      this.sortAsc = !this.sortAsc;
    } else {
      this.sortKey = key;
      this.sortAsc = true;
    }
  }

  private filteredItems(): FileItem[] {
    const out: FileItem[] = [];
    const keyword: string = this.searchText.trim().toLowerCase();
    for (const e of this.items) {
      if (!this.showHidden && e.name.startsWith('.')) {
        continue;
      }
      if (keyword.length > 0 && e.name.toLowerCase().indexOf(keyword) < 0) {
        continue;
      }
      out.push(e);
    }
    out.sort((a: FileItem, b: FileItem): number => {
      if (a.dir !== b.dir) {
        return this.foldersFirst ? (a.dir ? -1 : 1) : (a.dir ? 1 : -1);
      }
      let cmp: number = 0;
      if (this.sortKey === 'size') {
        cmp = a.size - b.size;
      } else if (this.sortKey === 'time') {
        cmp = a.mtime - b.mtime;
      } else {
        cmp = a.name.localeCompare(b.name);
      }
      return this.sortAsc ? cmp : -cmp;
    });
    return out;
  }

  private async openEntry(e: FileItem): Promise<void> {
    if (e.dir) {
      this.path = this.joinPath(e.name);
      await this.loadDir();
      return;
    }
    if (e.size > 512 * 1024) {
      this.getUIContext().getPromptAction().showToast({ message: '文件较大，暂仅支持 512KB 内的文本编辑' });
      return;
    }
    this.previewName = e.name;
    this.previewPath = this.joinPath(e.name);
    this.previewText = '';
    this.editText = '';
    this.editing = false;
    this.previewLoading = true;
    this.previewMode = true;

    const s = this.current();
    let text: string = '';
    if (s !== null) {
      text = await SftpService.readTextS(s, this.previewPath);
    }
    this.previewLoading = false;
    const err: string = SftpService.lastError();
    if (text.length === 0 && err.length > 0) {
      this.previewMode = false;
      this.getUIContext().getPromptAction().showToast({ message: '打开失败：' + err });
      return;
    }
    this.previewText = text;
    this.editText = text;
  }

  private closePreview(): void {
    this.previewMode = false;
    this.previewLoading = false;
    this.editing = false;
  }

  private startEdit(): void {
    this.editText = this.previewText;
    this.editing = true;
  }

  private async saveEdit(): Promise<void> {
    if (this.previewPath.length === 0) {
      return;
    }
    const s = this.current();
    if (s === null) {
      return;
    }
    const r: SftpResult = await SftpService.writeText(s, this.previewPath, this.editText);
    if (r.ok) {
      this.previewText = this.editText;
      this.editing = false;
      this.tasks.unshift('已保存 ' + this.previewName);
      this.getUIContext().getPromptAction().showToast({ message: '已保存' });
      await this.loadDir();
      if (AppStorage.get<boolean>('editorSaveClose') ?? false) {
        this.closePreview();
      }
    } else {
      this.getUIContext().getPromptAction().showToast({ message: '保存失败：' + r.message });
    }
  }

  private entryActions(e: FileItem): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: e.name,
      buttons: [
        { text: '重命名', color: ThemeColor.menuColor() },
        { text: '删除', color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      if (res.index === 0) {
        this.openRename(e);
      } else if (res.index === 1) {
        this.removeEntry(e);
      }
    });
  }

  private removeEntry(e: FileItem): void {
    const confirm: boolean = AppStorage.get<boolean>('fileConfirmDelete') ?? true;
    if (!confirm) {
      this.doRemove(e);
      return;
    }
    this.getUIContext().showAlertDialog({
      message: '删除' + (e.dir ? '目录' : '文件') + '「' + e.name + '」？',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: ThemeColor.token('error'),
        action: () => { this.doRemove(e); }
      }
    });
  }

  private async doRemove(e: FileItem): Promise<void> {
    const s = this.current();
    if (s === null) {
      return;
    }
    const full: string = this.joinPath(e.name);
    const rmrf: boolean = AppStorage.get<boolean>('fileRmRf') ?? false;
    if (e.dir && rmrf) {
      const quoted: string = "'" + full.replace(/'/g, "'\\''") + "'";
      const out: string = await ServerStatusService.runCommand(s, 'rm -rf -- ' + quoted + ' 2>&1');
      this.getUIContext().getPromptAction().showToast({ message: out.trim().length === 0 ? '已删除' : '删除失败：' + out });
      await this.loadDir();
      return;
    }
    const r: SftpResult = await SftpService.removeS(s, full, e.dir);
    this.getUIContext().getPromptAction().showToast({ message: r.ok ? '已删除' : '删除失败：' + r.message });
    await this.loadDir();
  }

  private openCreate(isDir: boolean): void {
    this.inputMode = 'create';
    this.inputName = '';
    this.inputIsDir = isDir;
    this.renameTarget = '';
    this.inputVisible = true;
  }

  private openRename(e: FileItem): void {
    this.inputMode = 'rename';
    this.inputName = e.name;
    this.inputIsDir = e.dir;
    this.renameTarget = this.joinPath(e.name);
    this.inputVisible = true;
  }

  private async submitInput(): Promise<void> {
    const name: string = this.inputName.trim();
    if (name.length === 0 || name.indexOf('/') >= 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入合法名称' });
      return;
    }
    const s = this.current();
    if (s === null) {
      this.getUIContext().getPromptAction().showToast({ message: '请先选择服务器' });
      return;
    }
    if (this.inputMode === 'rename') {
      const newPath: string = SftpService.join(this.path, name);
      const r: SftpResult = await SftpService.rename(s, this.renameTarget, newPath);
      if (r.ok) {
        this.getUIContext().getPromptAction().showToast({ message: '已重命名' });
      } else {
        this.getUIContext().getPromptAction().showToast({ message: '重命名失败：' + r.message });
      }
    } else {
      const full: string = SftpService.join(this.path, name);
      let ok: boolean = false;
      let failMsg: string = '创建失败';
      if (this.inputIsDir) {
        const r: SftpResult = await SftpService.mkdirS(s, full);
        ok = r.ok;
        if (!ok) {
          failMsg = '创建失败：' + r.message;
        }
      } else {
        const r: SftpResult = await SftpService.writeText(s, full, '');
        ok = r.ok;
        if (!ok) {
          failMsg = '创建失败：' + r.message;
        }
      }
      this.getUIContext().getPromptAction().showToast({ message: ok ? '已创建' : failMsg, duration: 5000 });
    }
    this.inputVisible = false;
    await this.loadDir();
  }

  private readUriBytes(uri: string): Uint8Array | null {
    try {
      const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = fs.statSync(file.fd);
      const buf = new ArrayBuffer(stat.size);
      const n = fs.readSync(file.fd, buf);
      fs.closeSync(file);
      return new Uint8Array(buf.slice(0, n));
    } catch (err) {
      return null;
    }
  }

  private async upload(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const docPicker = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await docPicker.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      const uri: string = uris[0];
      let name: string = uri.substring(uri.lastIndexOf('/') + 1);
      if (name.length === 0) {
        name = 'upload.bin';
      }
      const bytes = this.readUriBytes(uri);
      if (bytes === null) {
        this.getUIContext().getPromptAction().showToast({ message: '读取所选文件失败' });
        return;
      }
      const s = this.current();
      if (s === null) {
        this.getUIContext().getPromptAction().showToast({ message: '请先选择服务器' });
        return;
      }
      const dest: string = this.joinPath(name);
      const r: SftpResult = await SftpService.writeBytes(s, dest, bytes);
      this.tasks.unshift((r.ok ? '已上传 ' : '上传失败 ') + name);
      this.getUIContext().getPromptAction().showToast({ message: r.ok ? '已上传' : '上传失败：' + r.message });
      if (r.ok) {
        await this.loadDir();
      }
    } catch (err) {
      const e = err as Error;
      this.getUIContext().getPromptAction().showToast({ message: '上传失败：' + (e.message !== undefined ? e.message : '未知错误') });
    }
  }

  private goParent(): void {
    this.path = this.parentPath();
    this.loadDir();
  }

  private goHome(): void {
    this.path = '/root';
    this.loadDir();
  }

  private submitPath(): void {
    this.path = this.makeRemotePath(this.pathInput);
    this.loadDir();
  }

  private formatSize(bytes: number): string {
    if (bytes < 1024) {
      return bytes.toString() + ' B';
    }
    const kb: number = bytes / 1024;
    if (kb < 1024) {
      return kb.toFixed(1) + ' KB';
    }
    return (kb / 1024).toFixed(1) + ' MB';
  }

  private formatDate(seconds: number): string {
    if (seconds <= 0) {
      return '';
    }
    const d = new Date(seconds * 1000);
    const pad = (n: number): string => n < 10 ? '0' + n.toString() : n.toString();
    return d.getFullYear().toString() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + ' ' +
      pad(d.getHours()) + ':' + pad(d.getMinutes());
  }

  private formatMode(mode: number): string {
    if (mode === 0) {
      return '';
    }
    const bits: number = mode & 0x1FF;
    let out: string = '';
    const chars: string[] = ['r', 'w', 'x'];
    for (let i = 8; i >= 0; i--) {
      out += (bits & (1 << i)) !== 0 ? chars[(8 - i) % 3] : '-';
    }
    return out;
  }

  private previewLines(): string[] {
    if (this.previewText.length === 0) {
      return ['（空文件，点击编辑开始输入）'];
    }
    const lines: string[] = this.previewText.split('\n');
    const cap: number = lines.length > 3000 ? 3000 : lines.length;
    const out: string[] = [];
    for (let i = 0; i < cap; i++) {
      out.push(lines[i]);
    }
    if (lines.length > cap) {
      out.push('…（共 ' + lines.length.toString() + ' 行，仅显示前 ' + cap.toString() + ' 行）');
    }
    return out;
  }

  @Builder
  topBar() {
    Row() {
      Row() {
        Text(this.topLabel())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        ThemeIcon({ iconKey: 'nav.collapse', iconSize: 12 })
          .margin({ left: 4 })
      }
      .padding({ left: 12, right: 10, top: 7, bottom: 7 })
      .backgroundColor(ThemeColor.token('surfaceContainer'))
      .borderRadius(16)
      .constraintSize({ maxWidth: '48%' })
      .bindMenu(this.topMenu())

      Blank()

      ThemeIcon({ iconKey: 'nav.download', iconSize: 20, iconColor: ThemeColor.token('onSurface') })
        .onClick(() => { this.showTasks = true; })
      ThemeIcon({ iconKey: 'nav.add', iconSize: 20, iconColor: ThemeColor.token('onSurface') })
        .margin({ left: 14 })
        .bindMenu(this.plusMenu())
      ThemeIcon({ iconKey: 'nav.sort', iconSize: 20, iconColor: ThemeColor.token('onSurface') })
        .margin({ left: 12 })
        .bindMenu(this.sortMenu())
      ThemeIcon({ iconKey: 'nav.search', iconSize: 20, iconColor: ThemeColor.token('onSurface') })
        .margin({ left: 12 })
        .onClick(() => { this.searchMode = !this.searchMode; })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
  }

  @Builder
  searchBar() {
    Row() {
      TextInput({ text: this.searchText, placeholder: '搜索' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(14)
        .height(36)
        .layoutWeight(1)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .onChange((v: string) => { this.searchText = v; })
      ThemeIcon({ iconKey: 'nav.close', iconSize: 18 })
        .margin({ left: 12 })
        .onClick(() => {
          this.searchMode = false;
          this.searchText = '';
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 8 })
  }

  @Builder
  bottomBar() {
    Row() {
      ThemeIcon({ iconKey: 'nav.up', iconSize: 20, iconColor: ThemeColor.token('onSurface') })
        .width(36)
        .onClick(() => { this.goParent(); })
      ThemeIcon({ iconKey: 'nav.home', iconSize: 20, iconColor: ThemeColor.token('onSurface') })
        .width(40)
        .onClick(() => { this.goHome(); })
      TextInput({ text: this.pathInput, placeholder: '/root' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .height(36)
        .layoutWeight(1)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(12)
        .enterKeyType(EnterKeyType.Go)
        .onChange((v: string) => { this.pathInput = v; })
        .onSubmit(() => { this.submitPath(); })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 10 })
    .backgroundColor(ThemeColor.token('surface'))
  }

  @Builder
  taskView() {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.back', iconSize: 22, iconColor: ThemeColor.token('onSurface') })
          .width(40)
          .onClick(() => { this.showTasks = false; })
        Text('任务').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })

      if (this.tasks.length === 0) {
        Column() {
          Text('空').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(15)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(this.tasks, (t: string, i: number) => {
            ListItem() {
              Row() {
                ThemeIcon({ iconKey: 'nav.check', iconSize: 16 })
                  .width(28)
                Text(t).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(13)
                  .fontColor(ThemeColor.token('onSurface'))
                  .layoutWeight(1)
                  .maxLines(2)
              }
              .width('100%')
              .padding(12)
              .backgroundColor(ThemeColor.token('surfaceContainer'))
              .borderRadius(12)
            }
          }, (t: string, i: number) => i.toString() + '_' + t)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })
      }
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  previewView() {
    Column() {
      Row() {
        Text(this.previewName).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.editing && !this.previewLoading) {
          Text('编辑').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('primary'))
            .margin({ right: 14 })
            .onClick(() => { this.startEdit(); })
        }
        if (this.editing) {
          Text('保存').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('primary'))
            .margin({ right: 14 })
            .onClick(() => { this.saveEdit(); })
        }
        Text('关闭').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('primary'))
          .onClick(() => { this.closePreview(); })
      }
      .width('100%')
      .padding({ bottom: 8 })

      if (this.previewLoading) {
        Column() {
          Text('读取中…').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.editing) {
        TextArea({ text: this.editText, placeholder: '输入文件内容' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(this.editorFontSize)
          .fontFamily(this.editorFontFamily())
          .fontColor(this.editorFg)
          .layoutWeight(1)
          .width('100%')
          .backgroundColor(this.editorBg)
          .borderRadius(10)
          .onChange((v: string) => { this.editText = v; })
      } else {
        List() {
          ForEach(this.previewLines(), (line: string, i: number) => {
            ListItem() {
              Text(line.length > 0 ? line : ' ').fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(this.editorFontSize)
                .fontFamily(this.editorFontFamily())
                .fontColor(this.lineColor(line))
                .width('100%')
                .textAlign(TextAlign.Start)
                .maxLines(this.editorAutoWrap ? 3000 : 1)
                .textOverflow({ overflow: this.editorAutoWrap ? TextOverflow.Clip : TextOverflow.Ellipsis })
            }
          }, (line: string, i: number) => i.toString() + ':' + line)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .cachedCount(20)
      }
    }
    .layoutWeight(1)
    .width('100%')
    .padding(12)
    .margin({ left: 16, right: 16, bottom: 8 })
    .borderRadius(12)
    .backgroundColor(this.editorBg)
  }

  @Builder
  listView() {
    if (this.loading) {
      Column() {
        Text('加载中…').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else if (this.filteredItems().length === 0) {
      Column() {
        ThemeIcon({ iconKey: 'nav.folder', iconSize: 18 })
        Text(this.searchText.length > 0 ? '没有匹配的文件' : '空').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ top: 8 })
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      List({ space: 6 }) {
        ForEach(this.filteredItems(), (e: FileItem) => {
          ListItem() {
            Row() {
              if (e.dir) {
                Devicon({ ext: 'dir', iconSize: 24 })
                  .width(34)
              } else {
                Devicon({ ext: this.fileExt(e.name), iconSize: 24 })
                  .width(34)
              }
              Column() {
                Text(e.name).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.token('onSurface'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(e.dir ? '文件夹' : this.formatSize(e.size)).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(11)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .margin({ top: 3 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Column() {
                Text(this.formatDate(e.mtime)).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                Text(this.formatMode(e.mode)).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .margin({ top: 3 })
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .onClick(() => { this.openEntry(e); })
            .gesture(LongPressGesture().onAction(() => { this.entryActions(e); }))
          }
        }, (e: FileItem) => e.name + '_' + e.dir.toString() + '_' + e.size.toString() + '_' + e.mtime.toString())
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 })
    }
  }

  @Builder
  inputPanel() {
    Column() {
      Row() {
        Text(this.inputMode === 'rename' ? '重命名' : (this.inputIsDir ? '新建文件夹' : '新建文件')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
        Blank()
        Text('取消').fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('primary'))
          .onClick(() => {
            this.inputVisible = false;
            this.renameTarget = '';
          })
      }
      .width('100%')
      .padding({ bottom: 6 })

      TextInput({ text: this.inputName, placeholder: '名称' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(36)
        .fontSize(14)
        .onChange((v: string) => { this.inputName = v; })

      Row() {
        Button('确定')
          .layoutWeight(1)
          .height(36)
          .backgroundColor(ThemeColor.token('primary'))
          .onClick(() => { this.submitInput(); })
      }
      .width('100%')
      .margin({ top: 8 })
    }
    .padding(12)
    .margin({ left: 16, right: 16, bottom: 8 })
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .width('auto')
  }

  build() {
    Column() {
      if (!this.showTasks) {
        this.topBar()
      }
      if (this.searchMode && !this.showTasks) {
        this.searchBar()
      }
      if (this.showTasks) {
        this.taskView()
      } else if (this.previewMode) {
        this.previewView()
      } else {
        this.listView()
      }
      if (this.inputVisible && !this.showTasks && !this.previewMode) {
        this.inputPanel()
      }
      if (!this.showTasks) {
        this.bottomBar()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}
