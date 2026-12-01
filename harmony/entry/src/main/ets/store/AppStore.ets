import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { ServerInfo, Snippet, PrivateKeyInfo } from '../model/ServerInfo';
import { I18n } from '../service/I18n';

export { ServerInfo, Snippet, PrivateKeyInfo } from '../model/ServerInfo';

const PREF_NAME: string = 'serverbox_store';

export class AppStore {
  private static prefs: preferences.Preferences | null = null;
  private static initPromise: Promise<preferences.Preferences> | null = null;

  static init(context: common.Context): void {
    if (AppStore.initPromise === null) {
      AppStore.initPromise = preferences.getPreferences(context, PREF_NAME).then((pref: preferences.Preferences) => {
        AppStore.prefs = pref;
        return pref;
      });
    }
  }

  private static async ensure(): Promise<preferences.Preferences> {
    if (AppStore.initPromise === null) {
      throw new Error('AppStore not initialized, call init() first');
    }
    await AppStore.initPromise;
    if (AppStore.prefs === null) {
      throw new Error('AppStore init failed');
    }
    return AppStore.prefs;
  }

  static async getString(key: string, defVal: string): Promise<string> {
    const pref = await AppStore.ensure();
    const v: preferences.ValueType = await pref.get(key, defVal);
    return v as string;
  }

  static async putString(key: string, value: string): Promise<void> {
    const pref = await AppStore.ensure();
    await pref.put(key, value);
    await pref.flush();
  }

  static async getBool(key: string, defVal: boolean): Promise<boolean> {
    const pref = await AppStore.ensure();
    const v: preferences.ValueType = await pref.get(key, defVal);
    return v as boolean;
  }

  static async putBool(key: string, value: boolean): Promise<void> {
    const pref = await AppStore.ensure();
    await pref.put(key, value);
    await pref.flush();
  }

  static async removeKey(key: string): Promise<void> {
    const pref = await AppStore.ensure();
    await pref.delete(key);
    await pref.flush();
  }

  static async getServers(): Promise<ServerInfo[]> {
    const raw = await AppStore.getString('servers', '[]');
    const list = JSON.parse(raw) as ServerInfo[];
    for (const s of list) {
      if (s.altUrl === undefined) {
        s.altUrl = '';
      }
      if (s.envs === undefined) {
        s.envs = {};
      }
      if (s.logoUrl === undefined) {
        s.logoUrl = '';
      }
      if (s.geo === undefined) {
        s.geo = '';
      }
      if (s.jumpIds === undefined) {
        s.jumpIds = [];
      }
      if (s.disabledCmdTypes === undefined) {
        s.disabledCmdTypes = [];
      }
    }
    return list;
  }

  static async saveServers(list: ServerInfo[]): Promise<void> {
    await AppStore.putString('servers', JSON.stringify(list));
  }

  static async upsertServer(server: ServerInfo): Promise<void> {
    const list = await AppStore.getServers();
    let found = false;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === server.id) {
        list[i] = server;
        found = true;
        break;
      }
    }
    if (!found) {
      let maxId = 0;
      for (const s of list) {
        if (s.id > maxId) {
          maxId = s.id;
        }
      }
      server.id = maxId + 1;
      list.push(server);
    }
    await AppStore.saveServers(list);
  }

  static async deleteServer(id: number): Promise<void> {
    const list = await AppStore.getServers();
    const next: ServerInfo[] = [];
    for (const s of list) {
      if (s.id !== id) {
        next.push(s);
      }
    }
    await AppStore.saveServers(next);
  }

  static async getSnippets(): Promise<Snippet[]> {
    const raw = await AppStore.getString('snippets', '[]');
    return JSON.parse(raw) as Snippet[];
  }

  static async saveSnippets(list: Snippet[]): Promise<void> {
    await AppStore.putString('snippets', JSON.stringify(list));
  }

  static async upsertSnippet(snippet: Snippet): Promise<void> {
    const list = await AppStore.getSnippets();
    let found = false;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === snippet.id) {
        list[i] = snippet;
        found = true;
        break;
      }
    }
    if (!found) {
      let maxId = 0;
      for (const s of list) {
        if (s.id > maxId) {
          maxId = s.id;
        }
      }
      snippet.id = maxId + 1;
      list.push(snippet);
    }
    await AppStore.saveSnippets(list);
  }

  static async deleteSnippet(id: number): Promise<void> {
    const list = await AppStore.getSnippets();
    const next: Snippet[] = [];
    for (const s of list) {
      if (s.id !== id) {
        next.push(s);
      }
    }
    await AppStore.saveSnippets(next);
  }

  static async getPrivateKeys(): Promise<PrivateKeyInfo[]> {
    const raw = await AppStore.getString('private_keys', '[]');
    return JSON.parse(raw) as PrivateKeyInfo[];
  }

  static async savePrivateKeys(list: PrivateKeyInfo[]): Promise<void> {
    await AppStore.putString('private_keys', JSON.stringify(list));
  }

  static async getKeepAliveInBackground(): Promise<boolean> {
    return AppStore.getBool('keepAliveInBackground', true);
  }

  static async setKeepAliveInBackground(value: boolean): Promise<void> {
    await AppStore.putBool('keepAliveInBackground', value);
  }

  static async getTerminalRenderMode(): Promise<string> {
    const v = await AppStore.getString('terminalRenderMode', 'web');
    return v.length > 0 ? v : 'web';
  }

  static async setTerminalRenderMode(value: string): Promise<void> {
    await AppStore.putString('terminalRenderMode', value);
    AppStorage.setOrCreate('terminalRenderMode', value);
  }

  static async getTerminalFontSize(): Promise<number> {
    const v = await AppStore.getString('terminalFontSize', '13');
    const n = Number(v);
    return Number.isNaN(n) || n < 8 || n > 28 ? 13 : n;
  }

  static async setTerminalFontSize(value: number): Promise<void> {
    const n = value < 8 ? 8 : (value > 28 ? 28 : value);
    await AppStore.putString('terminalFontSize', n.toString());
    AppStorage.setOrCreate('terminalFontSize', n);
  }

  static async getTerminalLineHeight(): Promise<number> {
    const v = await AppStore.getString('terminalLineHeight', '1.2');
    const n = Number(v);
    return Number.isNaN(n) || n < 1 || n > 2.5 ? 1.2 : n;
  }

  static async setTerminalLineHeight(value: number): Promise<void> {
    const n = value < 1 ? 1 : (value > 2.5 ? 2.5 : value);
    await AppStore.putString('terminalLineHeight', n.toString());
    AppStorage.setOrCreate('terminalLineHeight', n);
  }

  static async getTerminalTheme(): Promise<string> {
    const v = await AppStore.getString('terminalTheme', 'pink');
    return v.length > 0 ? v : 'pink';
  }

  static async setTerminalTheme(value: string): Promise<void> {
    await AppStore.putString('terminalTheme', value);
    AppStorage.setOrCreate('terminalTheme', value);
  }

  static async getTerminalSoftInput(): Promise<boolean> {
    return AppStore.getBool('terminalSoftInput', true);
  }

  static async setTerminalSoftInput(value: boolean): Promise<void> {
    await AppStore.putBool('terminalSoftInput', value);
    AppStorage.setOrCreate('terminalSoftInput', value);
  }

  static async getLanguage(): Promise<string> {
    const v = await AppStore.getString('appLanguage', 'system');
    return v.length > 0 ? I18n.normalize(v) : 'system';
  }

  static async setLanguage(value: string): Promise<void> {
    const lang = I18n.normalize(value);
    await AppStore.putString('appLanguage', lang);
    AppStorage.setOrCreate('appLanguage', lang);
  }

  static async getUiCollapse(): Promise<boolean> {
    return AppStore.getBool('uiCollapse', true);
  }

  static async setUiCollapse(value: boolean): Promise<void> {
    await AppStore.putBool('uiCollapse', value);
    AppStorage.setOrCreate('uiCollapse', value);
  }

  static async getBiometricEnabled(): Promise<boolean> {
    return AppStore.getBool('biometricEnabled', false);
  }

  static async setBiometricEnabled(value: boolean): Promise<void> {
    await AppStore.putBool('biometricEnabled', value);
    AppStorage.setOrCreate('biometricEnabled', value);
  }

  static async getDelaySeconds(): Promise<number> {
    const v = await AppStore.getString('delaySeconds', '0');
    const n = Number(v);
    return Number.isNaN(n) || n < 0 || n > 60 ? 0 : n;
  }

  static async setDelaySeconds(value: number): Promise<void> {
    const n = value < 0 ? 0 : (value > 60 ? 60 : value);
    await AppStore.putString('delaySeconds', n.toString());
    AppStorage.setOrCreate('delaySeconds', n);
  }

  static async getBackgroundRun(): Promise<boolean> {
    return AppStore.getBool('backgroundRun', true);
  }

  static async setBackgroundRun(value: boolean): Promise<void> {
    await AppStore.putBool('backgroundRun', value);
    AppStorage.setOrCreate('backgroundRun', value);
  }

  static async getReduceAnimation(): Promise<boolean> {
    return AppStore.getBool('reduceAnimation', false);
  }

  static async setReduceAnimation(value: boolean): Promise<void> {
    await AppStore.putBool('reduceAnimation', value);
    AppStorage.setOrCreate('reduceAnimation', value);
  }

  static async getThemeMode(): Promise<string> {
    const v = await AppStore.getString('themeMode', 'auto');
    return v === 'light' || v === 'dark' ? v : 'auto';
  }

  static async setThemeMode(value: string): Promise<void> {
    const mode = value === 'light' || value === 'dark' ? value : 'auto';
    await AppStore.putString('themeMode', mode);
    AppStorage.setOrCreate('themeMode', mode);
  }

  static async getThemeSeed(): Promise<string> {
    const v = await AppStore.getString('themeSeed', '#C2185B');
    return v.length > 0 ? v : '#C2185B';
  }

  static async setThemeSeed(value: string): Promise<void> {
    let seed = '#C2185B';
    if (value.match(/^#[0-9A-Fa-f]{6}$/) !== null) {
      seed = value;
    } else if (value.match(/^#[0-9A-Fa-f]{8}$/) !== null) {
      seed = '#' + value.substring(3);
    }
    await AppStore.putString('themeSeed', seed);
    AppStorage.setOrCreate('themeSeed', seed);
  }

  static async getThemeScheme(): Promise<string> {
    const v = await AppStore.getString('themeScheme', 'default');
    return v.length > 0 ? v : 'default';
  }

  static async setThemeScheme(value: string): Promise<void> {
    await AppStore.putString('themeScheme', value);
    AppStorage.setOrCreate('themeScheme', value);
  }

  static async getIconPack(): Promise<string> {
    const v = await AppStore.getString('iconPack', 'Devicons');
    return v.length > 0 ? v : 'Devicons';
  }

  static async setIconPack(value: string): Promise<void> {
    await AppStore.putString('iconPack', value);
    AppStorage.setOrCreate('iconPack', value);
  }

  static async getUiFont(): Promise<string> {
    const v = await AppStore.getString('uiFont', '系统');
    return v.length > 0 ? v : '系统';
  }

  static async setUiFont(value: string): Promise<void> {
    await AppStore.putString('uiFont', value);
    AppStorage.setOrCreate('uiFont', value);
  }

  static async getFileShowHidden(): Promise<boolean> {
    return AppStore.getBool('fileShowHidden', false);
  }

  static async setFileShowHidden(value: boolean): Promise<void> {
    await AppStore.putBool('fileShowHidden', value);
    AppStorage.setOrCreate('fileShowHidden', value);
  }

  static async getFileConfirmDelete(): Promise<boolean> {
    return AppStore.getBool('fileConfirmDelete', true);
  }

  static async setFileConfirmDelete(value: boolean): Promise<void> {
    await AppStore.putBool('fileConfirmDelete', value);
    AppStorage.setOrCreate('fileConfirmDelete', value);
  }

  static async getFileEditor(): Promise<string> {
    const v = await AppStore.getString('fileEditor', '内置');
    return v.length > 0 ? v : '内置';
  }

  static async setFileEditor(value: string): Promise<void> {
    await AppStore.putString('fileEditor', value);
    AppStorage.setOrCreate('fileEditor', value);
  }

  static async getFileRmRf(): Promise<boolean> {
    return AppStore.getBool('fileRmRf', false);
  }

  static async setFileRmRf(value: boolean): Promise<void> {
    await AppStore.putBool('fileRmRf', value);
    AppStorage.setOrCreate('fileRmRf', value);
  }

  static async getFileRememberPath(): Promise<boolean> {
    return AppStore.getBool('fileRememberPath', true);
  }

  static async setFileRememberPath(value: boolean): Promise<void> {
    await AppStore.putBool('fileRememberPath', value);
    AppStorage.setOrCreate('fileRememberPath', value);
  }

  static async getFileFoldersFirst(): Promise<boolean> {
    return AppStore.getBool('fileFoldersFirst', true);
  }

  static async setFileFoldersFirst(value: boolean): Promise<void> {
    await AppStore.putBool('fileFoldersFirst', value);
    AppStorage.setOrCreate('fileFoldersFirst', value);
  }

  static async getLastPath(serverId: number): Promise<string> {
    return AppStore.getString('lastPath_' + serverId.toString(), '/root');
  }

  static async setLastPath(serverId: number, path: string): Promise<void> {
    await AppStore.putString('lastPath_' + serverId.toString(), path);
  }

  static async getEditorAutoWrap(): Promise<boolean> {
    return AppStore.getBool('editorAutoWrap', false);
  }

  static async setEditorAutoWrap(value: boolean): Promise<void> {
    await AppStore.putBool('editorAutoWrap', value);
    AppStorage.setOrCreate('editorAutoWrap', value);
  }

  static async getEditorHighlight(): Promise<boolean> {
    return AppStore.getBool('editorHighlight', true);
  }

  static async setEditorHighlight(value: boolean): Promise<void> {
    await AppStore.putBool('editorHighlight', value);
    AppStorage.setOrCreate('editorHighlight', value);
  }

  static async getEditorSaveClose(): Promise<boolean> {
    return AppStore.getBool('editorSaveClose', false);
  }

  static async setEditorSaveClose(value: boolean): Promise<void> {
    await AppStore.putBool('editorSaveClose', value);
    AppStorage.setOrCreate('editorSaveClose', value);
  }

  static async getEditorFont(): Promise<string> {
    const v = await AppStore.getString('editorFont', '自动');
    return v.length > 0 ? v : '自动';
  }

  static async setEditorFont(value: string): Promise<void> {
    await AppStore.putString('editorFont', value);
    AppStorage.setOrCreate('editorFont', value);
  }

  static async getEditorFontSize(): Promise<number> {
    const v = await AppStore.getString('editorFontSize', '12.5');
    const n = Number(v);
    return Number.isNaN(n) || n < 8 || n > 28 ? 12.5 : n;
  }

  static async setEditorFontSize(value: number): Promise<void> {
    const n = value < 8 ? 8 : (value > 28 ? 28 : value);
    await AppStore.putString('editorFontSize', n.toString());
    AppStorage.setOrCreate('editorFontSize', n);
  }

  static async getEditorLightTheme(): Promise<string> {
    const v = await AppStore.getString('editorLightTheme', 'a11y-light');
    return v.length > 0 ? v : 'a11y-light';
  }

  static async setEditorLightTheme(value: string): Promise<void> {
    await AppStore.putString('editorLightTheme', value);
    AppStorage.setOrCreate('editorLightTheme', value);
  }

  static async getEditorDarkTheme(): Promise<string> {
    const v = await AppStore.getString('editorDarkTheme', 'monokai');
    return v.length > 0 ? v : 'monokai';
  }

  static async setEditorDarkTheme(value: string): Promise<void> {
    await AppStore.putString('editorDarkTheme', value);
    AppStorage.setOrCreate('editorDarkTheme', value);
  }

  static async getContainerBackend(): Promise<string> {
    const v = await AppStore.getString('containerBackend', 'docker');
    return v === 'podman' ? 'podman' : 'docker';
  }

  static async setContainerBackend(value: string): Promise<void> {
    const backend = value === 'podman' ? 'podman' : 'docker';
    await AppStore.putString('containerBackend', backend);
    AppStorage.setOrCreate('containerBackend', backend);
  }
}
