import { ThemeTokens } from './ThemeTokens';

export class ThemeColor {
  private static read(key: string, fallback: string): string {
    const json: string = AppStorage.get<string>('themeTokens') ?? '';
    if (json.length === 0) {
      return fallback;
    }
    const tokens: ThemeTokens | null = ThemeTokens.fromJson(json);
    if (tokens === null) {
      return ThemeColor.derived(key, fallback);
    }
    let mode: string = AppStorage.get<string>('themeMode') ?? 'auto';
    if (tokens.modes.length === 1) {
      mode = tokens.modes[0];
    }
    if (mode === 'auto') {
      mode = AppStorage.get<string>('systemColorMode') ?? 'light';
    }
    const target: string = mode === 'dark' ? 'dark' : 'light';
    const map: Map<string, string> = mode === 'dark' ? tokens.dark : tokens.light;
    if (!map.has(key)) {
      return fallback;
    }
    return tokens.palette(key, target);
  }

  static bg(fallback: string): string {
    const key: string = ThemeColor.bgKey(fallback);
    return key.length > 0 ? ThemeColor.read(key, fallback) : fallback;
  }

  static fg(fallback: string): string {
    const key: string = ThemeColor.fgKey(fallback);
    return key.length > 0 ? ThemeColor.read(key, fallback) : fallback;
  }

  static line(fallback: string): string {
    const key: string = ThemeColor.lineKey(fallback);
    return key.length > 0 ? ThemeColor.read(key, fallback) : fallback;
  }

  static token(key: string): string {
    return ThemeColor.read(key, ThemeColor.fallbackFor(key));
  }

  static menuColor(): string {
    const mode: string = AppStorage.get<string>('systemColorMode') ?? 'light';
    return mode === 'dark' ? '#FFFFFF' : '#1D1B20';
  }

  private static fallbackFor(key: string): string {
    switch (key) {
      case 'scrim': return '#66000000';
      case 'surface': return '#FFFFFF';
      case 'surfaceContainer': return '#F1F3F5';
      case 'surfaceContainerLow': return '#FFF7F7';
      case 'surfaceContainerHighest': return '#E6E0E7';
      case 'secondaryContainer': return '#E8DEF8';
      case 'onSecondaryContainer': return '#1D192B';
      case 'onSurface': return '#2D2D2D';
      case 'onSurfaceVariant': return '#8C6B6B';
      case 'outline': return '#9E9E9E';
      case 'outlineVariant': return '#E8D5DC';
      case 'primary': return '#C2185B';
      case 'primaryContainer': return '#F7DDE6';
      case 'onPrimary': return '#FFFFFF';
      case 'secondary': return '#7C4DFF';
      case 'tertiary': return '#4CAF50';
      case 'error': return '#F44336';
      default: return '#C2185B';
    }
  }

  private static parseHex(color: string): number[] {
    let c: string = color.trim();
    if (c.startsWith('#')) {
      c = c.substring(1);
    }
    if (c.length === 8) {
      c = c.substring(2);
    }
    if (c.length < 6) {
      return [194, 24, 91];
    }
    return [parseInt(c.substring(0, 2), 16), parseInt(c.substring(2, 4), 16), parseInt(c.substring(4, 6), 16)];
  }

  private static toHex(rgb: number[]): string {
    const r: number = Math.min(255, Math.max(0, Math.round(rgb[0])));
    const g: number = Math.min(255, Math.max(0, Math.round(rgb[1])));
    const b: number = Math.min(255, Math.max(0, Math.round(rgb[2])));
    return '#' + r.toString(16).padStart(2, '0') + g.toString(16).padStart(2, '0') +
      b.toString(16).padStart(2, '0');
  }

  static mix(a: string, b: string, t: number): string {
    const ca: number[] = ThemeColor.parseHex(a);
    const cb: number[] = ThemeColor.parseHex(b);
    return ThemeColor.toHex([
      ca[0] + (cb[0] - ca[0]) * t,
      ca[1] + (cb[1] - ca[1]) * t,
      ca[2] + (cb[2] - ca[2]) * t
    ]);
  }

  private static isLight(color: string): boolean {
    const c: number[] = ThemeColor.parseHex(color);
    return (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) / 255 > 0.6;
  }

  private static derived(key: string, fallback: string): string {
    const seed: string = AppStorage.get<string>('themeSeed') ?? '#C2185B';
    let mode: string = AppStorage.get<string>('themeMode') ?? 'auto';
    if (mode === 'auto') {
      mode = AppStorage.get<string>('systemColorMode') ?? 'light';
    }
    const dark: boolean = mode === 'dark';
    switch (key) {
      case 'primary': return seed;
      case 'onPrimary': return ThemeColor.isLight(seed) ? '#1A1B20' : '#FFFFFF';
      case 'primaryContainer':
        return dark ? ThemeColor.mix(seed, '#141218', 0.7) : ThemeColor.mix(seed, '#FFFFFF', 0.78);
      case 'onPrimaryContainer':
        return dark ? ThemeColor.mix(seed, '#FFFFFF', 0.35) : ThemeColor.mix(seed, '#000000', 0.45);
      case 'surface': return dark ? '#151218' : '#FFFBFE';
      case 'surfaceContainerLowest': return dark ? '#0D0B0E' : '#FFFFFF';
      case 'surfaceContainerLow': return dark ? '#1D1B20' : '#F7F2F7';
      case 'surfaceContainer': return dark ? '#211F26' : '#F1ECF1';
      case 'surfaceContainerHigh': return dark ? '#2B2930' : '#ECE6EC';
      case 'surfaceContainerHighest': return dark ? '#36343B' : '#E6E0E7';
      case 'secondaryContainer': return dark ? '#4A4458' : '#E8DEF8';
      case 'onSecondaryContainer': return dark ? '#E8DEF8' : '#1D192B';
      case 'onSurface': return dark ? '#E7E0E5' : '#1D1B20';
      case 'onSurfaceVariant': return dark ? '#CAC4D0' : '#49454F';
      case 'outline': return dark ? '#948F99' : '#79747E';
      case 'outlineVariant': return dark ? '#49454F' : '#CAC4D0';
      case 'secondary': return ThemeColor.mix(seed, dark ? '#9E9E9E' : '#5F637A', 0.5);
      case 'tertiary': return ThemeColor.mix(seed, dark ? '#81C784' : '#4CAF50', 0.5);
      case 'error': return dark ? '#F2B8B5' : '#B3261E';
      case 'scrim': return '#66000000';
      default: return fallback;
    }
  }

  static of(fallback: string): string {
    const bgKey: string = ThemeColor.bgKey(fallback);
    if (bgKey.length > 0) {
      return ThemeColor.read(bgKey, fallback);
    }
    return ThemeColor.fg(fallback);
  }

  private static norm(value: string): string {
    return value.trim().toLowerCase();
  }

  private static bgKey(value: string): string {
    switch (ThemeColor.norm(value)) {
      case '#ffffff': return 'surface';
      case '#fff7f7': return 'surfaceContainerLow';
      case '#fff0f0': return 'surfaceContainer';
      case '#fdf1f5': return 'surfaceContainer';
      case '#f8dce8': return 'primaryContainer';
      case '#f7dde6': return 'primaryContainer';
      case '#c2185b': return 'primary';
      case '#8c2f4a': return 'primary';
      case '#00897b': return 'secondary';
      case '#4caf50': return 'tertiary';
      case '#f44336': return 'error';
      case '#e6e6e6': return 'outlineVariant';
      case '#e8d5dc': return 'outlineVariant';
      case '#f1f3f5': return 'surfaceContainer';
      case '#fff5f5': return 'surfaceContainer';
      case '#fffdf7': return 'surface';
      case '#fffafa': return 'surface';
      case '#f7f0f2': return 'surfaceContainer';
      case '#fff9f9': return 'surfaceContainerLow';
      case '#f7f7f7': return 'surfaceContainer';
      case '#272822': return 'surface';
      case '#0b0f14': return 'surface';
      case '#66000000': return 'scrim';
      case '#007dff': return 'primary';
      case '#1565c0': return 'primary';
      case '#ad1457': return 'primary';
      case '#e75480': return 'primary';
      case '#33c2185b': return 'primaryContainer';
      case '#55c2185b': return 'primaryContainer';
      case '#22c2185b': return 'primaryContainer';
      case '#33007dff': return 'primaryContainer';
      case '#1a007dff': return 'primaryContainer';
      case '#9e9e9e': return 'outline';
      case '#607d8b': return 'secondary';
      case '#ef6c00': return 'tertiary';
      case '#f0e2e7': return 'outlineVariant';
      case '#d8c4c4': return 'outlineVariant';
      default: return '';
    }
  }

  private static fgKey(value: string): string {
    switch (ThemeColor.norm(value)) {
      case '#ffffff': return 'onPrimary';
      case '#c2185b': return 'primary';
      case '#8c2f4a': return 'primary';
      case '#8c6b6b': return 'onSurfaceVariant';
      case '#99182431': return 'onSurfaceVariant';
      case '#5c2b3a': return 'onSurfaceVariant';
      case '#3b2b2b': return 'onSurface';
      case '#2b1b20': return 'onSurface';
      case '#182431': return 'onSurface';
      case '#333333': return 'onSurface';
      case '#f44336': return 'error';
      case '#00897b': return 'secondary';
      case '#61afef': return 'primary';
      case '#2d2d2d': return 'onSurface';
      case '#9a8a8a': return 'onSurfaceVariant';
      case '#b08a98': return 'onSurfaceVariant';
      case '#9e9e9e': return 'outline';
      case '#8bc34a': return 'tertiary';
      case '#ff9800': return 'tertiary';
      case '#6a9955': return 'tertiary';
      case '#f8f8f2': return 'onSurface';
      case '#7c4dff': return 'secondary';
      case '#607d8b': return 'secondary';
      case '#8e24aa': return 'secondary';
      case '#c586c0': return 'secondary';
      case '#7b1fa2': return 'secondary';
      case '#9c27b0': return 'secondary';
      case '#f48fb1': return 'primaryContainer';
      default: return '';
    }
  }

  private static lineKey(value: string): string {
    switch (ThemeColor.norm(value)) {
      case '#e8d5dc': return 'outlineVariant';
      case '#e6e6e6': return 'outlineVariant';
      case '#f0e2e7': return 'outlineVariant';
      case '#f7dde6': return 'primaryContainer';
      case '#d8c4c4': return 'outlineVariant';
      case '#1a182431': return 'outlineVariant';
      default: return '';
    }
  }
}
