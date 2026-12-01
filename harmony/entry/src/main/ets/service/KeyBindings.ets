import { AppStore } from '../store/AppStore';
import { I18n } from './I18n';

export class KbCommandDef {
  readonly id: string;
  readonly scope: string;
  readonly pc: string;
  readonly fixed: boolean;
  readonly unavailable: boolean;
  readonly titleKey: string;

  constructor(id: string, scope: string, pc: string, fixed: boolean,
    unavailable: boolean, titleKey: string) {
    this.id = id;
    this.scope = scope;
    this.pc = pc;
    this.fixed = fixed;
    this.unavailable = unavailable;
    this.titleKey = titleKey;
  }
}

export const KB_COMMANDS: KbCommandDef[] = [
  new KbCommandDef('ws.splitRight', 'workspace', 'Ctrl+Alt+\\', false, true, 'kbWsSplitRight'),
  new KbCommandDef('ws.splitDown', 'workspace', 'Ctrl+Alt+-', false, true, 'kbWsSplitDown'),
  new KbCommandDef('ws.focusLeft', 'workspace', 'Ctrl+Alt+←', false, true, 'kbWsFocusLeft'),
  new KbCommandDef('ws.focusRight', 'workspace', 'Ctrl+Alt+→', false, true, 'kbWsFocusRight'),
  new KbCommandDef('ws.focusUp', 'workspace', 'Ctrl+Alt+↑', false, true, 'kbWsFocusUp'),
  new KbCommandDef('ws.focusDown', 'workspace', 'Ctrl+Alt+↓', false, true, 'kbWsFocusDown'),
  new KbCommandDef('ws.newTab', 'workspace', 'Ctrl+Alt+N', false, true, 'kbWsNewTab'),
  new KbCommandDef('ws.closeTab', 'workspace', 'Ctrl+Alt+W', false, true, 'kbWsCloseTab'),
  new KbCommandDef('ws.nextTab', 'workspace', 'Ctrl+Alt+]', false, true, 'kbWsNextTab'),
  new KbCommandDef('ws.prevTab', 'workspace', 'Ctrl+Alt+[', false, true, 'kbWsPrevTab'),
  new KbCommandDef('ws.tabs', 'workspace', 'Ctrl+Alt+O', false, true, 'kbWsTabs'),
  new KbCommandDef('ws.reopenTab', 'workspace', 'Ctrl+Alt+Shift+T', false, true, 'kbWsReopenTab'),
  new KbCommandDef('ws.maximize', 'workspace', 'Ctrl+Alt+M', false, true, 'kbWsMaximize'),
  new KbCommandDef('ws.sync', 'workspace', 'Ctrl+Alt+I', false, true, 'kbWsSync'),
  new KbCommandDef('ws.quickOpen', 'workspace', 'Ctrl+Alt+P', false, true, 'kbWsQuickOpen'),
  new KbCommandDef('ws.switcher', 'workspace', 'Ctrl+Alt+S', false, true, 'kbWsSwitcher'),
  new KbCommandDef('home.tab', 'global', 'Ctrl+1…9', true, false, 'kbHomeTab'),
  new KbCommandDef('app.settings', 'global', 'Ctrl+,', false, false, 'kbAppSettings'),
  new KbCommandDef('settings.search', 'settings', 'Ctrl+F', false, false, 'kbSettingsSearch'),
  new KbCommandDef('server.prev', 'serverTab', 'Ctrl+[', false, false, 'kbServerPrev'),
  new KbCommandDef('server.next', 'serverTab', 'Ctrl+]', false, false, 'kbServerNext'),
  new KbCommandDef('server.list', 'serverTab', 'Ctrl+K', false, false, 'kbServerList'),
  new KbCommandDef('server.close', 'serverTab', 'Escape', false, false, 'kbServerClose')
];

export class KeyBindings {
  private static overrides: Record<string, string> = {};
  private static loaded: boolean = false;
  private static ctrlDown: boolean = false;
  private static altDown: boolean = false;
  private static shiftDown: boolean = false;
  private static metaDown: boolean = false;

  static load(): void {
    if (KeyBindings.loaded) {
      return;
    }
    KeyBindings.loaded = true;
    AppStore.getString('kbOverrides', '{}').then((raw: string) => {
      try {
        const parsed = JSON.parse(raw) as Record<string, string>;
        const clean: Record<string, string> = {};
        for (const cmd of KB_COMMANDS) {
          const v: string = parsed[cmd.id];
          if (typeof v === 'string' && v.length > 0) {
            clean[cmd.id] = v;
          }
        }
        KeyBindings.overrides = clean;
      } catch (err) {
        KeyBindings.overrides = {};
      }
      AppStorage.setOrCreate('kbEpoch', Date.now());
    });
  }

  static commandById(id: string): KbCommandDef | null {
    for (const cmd of KB_COMMANDS) {
      if (cmd.id === id) {
        return cmd;
      }
    }
    return null;
  }

  static chordOf(cmd: KbCommandDef): string {
    const v: string = KeyBindings.overrides[cmd.id];
    if (v !== undefined) {
      return v;
    }
    return cmd.pc;
  }

  static isModified(cmd: KbCommandDef): boolean {
    if (cmd.fixed) {
      return false;
    }
    return KeyBindings.chordOf(cmd) !== cmd.pc;
  }

  static scopeLabel(cmd: KbCommandDef): string {
    if (cmd.scope === 'global') {
      return I18n.t('kbScopeGlobal');
    }
    if (cmd.scope === 'settings') {
      return I18n.t('kbScopeSettings');
    }
    if (cmd.scope === 'serverTab') {
      return I18n.t('kbScopeServerTab');
    }
    return I18n.t('workspace');
  }

  static capsOf(chord: string): string[] {
    const caps: string[] = [];
    if (chord.length === 0) {
      return caps;
    }
    const parts: string[] = chord.split('+');
    for (const p of parts) {
      if (p === 'Meta') {
        caps.push('Win');
      } else if (p === 'Escape') {
        caps.push('Esc');
      } else {
        caps.push(p);
      }
    }
    return caps;
  }

  static labelOf(chord: string): string {
    return KeyBindings.capsOf(chord).join('+');
  }

  static keyNameFromCode(code: number): string {
    if (code >= 2000 && code <= 2009) {
      return String.fromCharCode(0x30 + (code - 2000));
    }
    if (code >= 2017 && code <= 2042) {
      return String.fromCharCode(0x41 + (code - 2017));
    }
    if (code === 2012) {
      return '↑';
    }
    if (code === 2013) {
      return '↓';
    }
    if (code === 2014) {
      return '←';
    }
    if (code === 2015) {
      return '→';
    }
    if (code === 2043) {
      return ',';
    }
    if (code === 2044) {
      return '.';
    }
    if (code === 2049) {
      return 'Tab';
    }
    if (code === 2050) {
      return 'Space';
    }
    if (code === 2054) {
      return 'Enter';
    }
    if (code === 2056) {
      return '`';
    }
    if (code === 2057) {
      return '-';
    }
    if (code === 2058) {
      return '=';
    }
    if (code === 2059) {
      return '[';
    }
    if (code === 2060) {
      return ']';
    }
    if (code === 2061) {
      return '\\';
    }
    if (code === 2062) {
      return ';';
    }
    if (code === 2063) {
      return "'";
    }
    if (code === 2064) {
      return '/';
    }
    if (code === 2068) {
      return 'PageUp';
    }
    if (code === 2069) {
      return 'PageDown';
    }
    if (code === 2070) {
      return 'Escape';
    }
    if (code === 2071) {
      return 'Delete';
    }
    if (code === 2081) {
      return 'Home';
    }
    if (code === 2082) {
      return 'End';
    }
    if (code >= 2090 && code <= 2101) {
      return 'F' + (code - 2090 + 1).toString();
    }
    return '';
  }

  static isModifierCode(code: number): boolean {
    return code === 2045 || code === 2046 || code === 2047 || code === 2048 ||
      code === 2072 || code === 2073 || code === 2076 || code === 2077;
  }

  static trackKey(code: number, isDown: boolean): void {
    if (code === 2072 || code === 2073) {
      KeyBindings.ctrlDown = isDown;
    } else if (code === 2045 || code === 2046) {
      KeyBindings.altDown = isDown;
    } else if (code === 2047 || code === 2048) {
      KeyBindings.shiftDown = isDown;
    } else if (code === 2076 || code === 2077) {
      KeyBindings.metaDown = isDown;
    }
  }

  static clearModifiers(): void {
    KeyBindings.ctrlDown = false;
    KeyBindings.altDown = false;
    KeyBindings.shiftDown = false;
    KeyBindings.metaDown = false;
  }

  static noModifiersDown(): boolean {
    return !KeyBindings.ctrlDown && !KeyBindings.altDown &&
      !KeyBindings.shiftDown && !KeyBindings.metaDown;
  }

  static chordFromEvent(code: number): string {
    const name: string = KeyBindings.keyNameFromCode(code);
    if (name.length === 0) {
      return '';
    }
    const parts: string[] = [];
    if (KeyBindings.ctrlDown) {
      parts.push('Ctrl');
    }
    if (KeyBindings.metaDown) {
      parts.push('Meta');
    }
    if (KeyBindings.altDown) {
      parts.push('Alt');
    }
    if (KeyBindings.shiftDown) {
      parts.push('Shift');
    }
    parts.push(name);
    return parts.join('+');
  }

  static homeTabDigit(code: number): number {
    if (KeyBindings.ctrlDown && !KeyBindings.metaDown && !KeyBindings.altDown &&
      code >= 2000 && code <= 2009) {
      return code - 2000;
    }
    return -1;
  }

  private static save(): void {
    AppStore.putString('kbOverrides', JSON.stringify(KeyBindings.overrides));
    AppStorage.setOrCreate('kbEpoch', Date.now());
  }

  private static putOverride(id: string, chord: string): void {
    const next: Record<string, string> = {};
    for (const cmd of KB_COMMANDS) {
      const old: string = KeyBindings.overrides[cmd.id];
      if (old !== undefined && cmd.id !== id) {
        next[cmd.id] = old;
      }
    }
    next[id] = chord;
    KeyBindings.overrides = next;
  }

  private static removeOverride(id: string): void {
    const next: Record<string, string> = {};
    for (const cmd of KB_COMMANDS) {
      const old: string = KeyBindings.overrides[cmd.id];
      if (old !== undefined && cmd.id !== id) {
        next[cmd.id] = old;
      }
    }
    KeyBindings.overrides = next;
  }

  static bind(cmdId: string, chord: string): void {
    const cmd: KbCommandDef | null = KeyBindings.commandById(cmdId);
    if (cmd === null || cmd.fixed) {
      return;
    }
    if (chord.length > 0) {
      for (const other of KB_COMMANDS) {
        if (other.id === cmd.id || other.fixed) {
          continue;
        }
        if (KeyBindings.sharesScope(cmd, other) && KeyBindings.chordOf(other) === chord) {
          KeyBindings.putOverride(other.id, '');
        }
      }
    }
    if (chord === cmd.pc) {
      KeyBindings.removeOverride(cmdId);
    } else {
      KeyBindings.putOverride(cmdId, chord);
    }
    KeyBindings.save();
  }

  static resetOne(cmdId: string): void {
    KeyBindings.removeOverride(cmdId);
    KeyBindings.save();
  }

  static resetAll(): void {
    KeyBindings.overrides = {};
    KeyBindings.save();
  }

  static sharesScope(a: KbCommandDef, b: KbCommandDef): boolean {
    return a.scope === b.scope || a.scope === 'global' || b.scope === 'global';
  }

  static conflictsOf(cmd: KbCommandDef, chord: string): KbCommandDef[] {
    const list: KbCommandDef[] = [];
    if (chord.length === 0) {
      return list;
    }
    for (const other of KB_COMMANDS) {
      if (other.id === cmd.id || other.fixed) {
        continue;
      }
      if (KeyBindings.sharesScope(cmd, other) && KeyBindings.chordOf(other) === chord) {
        list.push(other);
      }
    }
    return list;
  }
}
