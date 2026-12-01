import { TomlDoc, TomlParser } from './ThemeParser';

export class ThemeVariant {
  key: string = '';
  name: string = '';
  seed: string = '#C2185B';
  light: Map<string, string> = new Map();
  dark: Map<string, string> = new Map();
  background: string = '';
  splashLogo: string = '';
}

export class ThemeTokens {
  id: string = '';
  name: string = '';
  version: string = '1.0.0';
  schemaMin: number = 3;
  schemaMax: number = 3;
  modes: string[] = [];
  mode: string = 'auto';
  seed: string = '#C2185B';
  radiusCard: number = 12;
  radiusButton: number = 12;
  radiusTile: number = 0;
  density: string = 'standard';
  backgroundType: string = '';
  backgroundImage: string = '';
  backgroundOpacity: number = 0;
  backgroundTile: number = 0;
  backgroundBlur: number = 0;
  splashColor: string = 'surface';
  splashLogo: string = '';
  splashDuration: number = 0;
  light: Map<string, string> = new Map();
  dark: Map<string, string> = new Map();
  components: Map<string, string> = new Map();
  icons: Map<string, string> = new Map();
  iconColors: Map<string, string> = new Map();
  variants: ThemeVariant[] = [];

  private static mapToRecord(map: Map<string, string>): Record<string, string> {
    const obj: Record<string, string> = {};
    map.forEach((v: string, k: string) => {
      obj[k] = v;
    });
    return obj;
  }

  private static recordToMap(obj: Record<string, string> | undefined): Map<string, string> {
    const map: Map<string, string> = new Map();
    if (obj !== undefined) {
      for (const key of Object.keys(obj)) {
        map.set(key, obj[key]);
      }
    }
    return map;
  }

  toJson(): string {
    return JSON.stringify({
      id: this.id,
      name: this.name,
      version: this.version,
      schemaMin: this.schemaMin,
      schemaMax: this.schemaMax,
      modes: this.modes,
      mode: this.mode,
      seed: this.seed,
      radiusCard: this.radiusCard,
      radiusButton: this.radiusButton,
      radiusTile: this.radiusTile,
      density: this.density,
      backgroundType: this.backgroundType,
      backgroundImage: this.backgroundImage,
      backgroundOpacity: this.backgroundOpacity,
      backgroundTile: this.backgroundTile,
      backgroundBlur: this.backgroundBlur,
      splashColor: this.splashColor,
      splashLogo: this.splashLogo,
      splashDuration: this.splashDuration,
      light: ThemeTokens.mapToRecord(this.light),
      dark: ThemeTokens.mapToRecord(this.dark),
      components: ThemeTokens.mapToRecord(this.components),
      icons: ThemeTokens.mapToRecord(this.icons),
      iconColors: ThemeTokens.mapToRecord(this.iconColors),
      variants: this.variants
    });
  }

  static fromJson(text: string): ThemeTokens | null {
    try {
      const o = JSON.parse(text) as Record<string, Object>;
      const t = new ThemeTokens();
      t.id = o['id'] !== undefined ? o['id'] as string : '';
      t.name = o['name'] !== undefined ? o['name'] as string : '';
      t.version = o['version'] !== undefined ? o['version'] as string : '1.0.0';
      t.schemaMin = o['schemaMin'] !== undefined ? o['schemaMin'] as number : 3;
      t.schemaMax = o['schemaMax'] !== undefined ? o['schemaMax'] as number : 3;
      t.modes = o['modes'] !== undefined ? o['modes'] as string[] : [];
      t.mode = o['mode'] !== undefined ? o['mode'] as string : 'auto';
      t.seed = o['seed'] !== undefined ? o['seed'] as string : '#C2185B';
      t.radiusCard = o['radiusCard'] !== undefined ? o['radiusCard'] as number : 12;
      t.radiusButton = o['radiusButton'] !== undefined ? o['radiusButton'] as number : 12;
      t.radiusTile = o['radiusTile'] !== undefined ? o['radiusTile'] as number : 0;
      t.density = o['density'] !== undefined ? o['density'] as string : 'standard';
      t.backgroundType = o['backgroundType'] !== undefined ? o['backgroundType'] as string : '';
      t.backgroundImage = o['backgroundImage'] !== undefined ? o['backgroundImage'] as string : '';
      t.backgroundOpacity = o['backgroundOpacity'] !== undefined ? o['backgroundOpacity'] as number : 0;
      t.backgroundTile = o['backgroundTile'] !== undefined ? o['backgroundTile'] as number : 0;
      t.backgroundBlur = o['backgroundBlur'] !== undefined ? o['backgroundBlur'] as number : 0;
      t.splashColor = o['splashColor'] !== undefined ? o['splashColor'] as string : 'surface';
      t.splashLogo = o['splashLogo'] !== undefined ? o['splashLogo'] as string : '';
      t.splashDuration = o['splashDuration'] !== undefined ? o['splashDuration'] as number : 0;
      t.light = ThemeTokens.recordToMap(o['light'] as Record<string, string>);
      t.dark = ThemeTokens.recordToMap(o['dark'] as Record<string, string>);
      t.components = ThemeTokens.recordToMap(o['components'] as Record<string, string>);
      t.icons = ThemeTokens.recordToMap(o['icons'] as Record<string, string>);
      t.iconColors = ThemeTokens.recordToMap(o['iconColors'] as Record<string, string>);
      const vs = o['variants'];
      if (vs !== undefined && Array.isArray(vs)) {
        for (const raw of vs as Record<string, Object>[]) {
          const v = new ThemeVariant();
          v.key = raw['key'] !== undefined ? raw['key'] as string : '';
          v.name = raw['name'] !== undefined ? raw['name'] as string : '';
          v.seed = raw['seed'] !== undefined ? raw['seed'] as string : t.seed;
          v.background = raw['background'] !== undefined ? raw['background'] as string : '';
          v.splashLogo = raw['splashLogo'] !== undefined ? raw['splashLogo'] as string : '';
          v.light = ThemeTokens.recordToMap(raw['light'] as Record<string, string>);
          v.dark = ThemeTokens.recordToMap(raw['dark'] as Record<string, string>);
          t.variants.push(v);
        }
      }
      return t;
    } catch (err) {
      return null;
    }
  }

  static withVariant(base: ThemeTokens, v: ThemeVariant): ThemeTokens {
    const t = new ThemeTokens();
    t.id = base.id + '.' + v.key;
    t.name = base.name + ' · ' + v.name;
    t.version = base.version;
    t.schemaMin = base.schemaMin;
    t.schemaMax = base.schemaMax;
    t.modes = base.modes;
    t.mode = base.mode;
    t.seed = v.seed;
    t.radiusCard = base.radiusCard;
    t.radiusButton = base.radiusButton;
    t.density = base.density;
    t.backgroundType = v.background.length > 0 ? 'image' : base.backgroundType;
    t.backgroundImage = v.background.length > 0 ? v.background : base.backgroundImage;
    t.backgroundOpacity = base.backgroundOpacity;
    t.backgroundTile = base.backgroundTile;
    t.splashColor = base.splashColor;
    t.splashLogo = v.splashLogo.length > 0 ? v.splashLogo : base.splashLogo;
    t.splashDuration = base.splashDuration;
    t.light = v.light.size > 0 ? v.light : base.light;
    t.dark = v.dark.size > 0 ? v.dark : base.dark;
    t.components = base.components;
    t.icons = base.icons;
    t.iconColors = base.iconColors;
    return t;
  }

  palette(key: string, mode: string): string {
    const map = mode === 'dark' ? this.dark : this.light;
    const v = map.get(key);
    if (v !== undefined && v.startsWith('#')) {
      return v;
    }
    if (v !== undefined) {
      return this.palette(v, mode);
    }
    const other: Map<string, string> = mode === 'dark' ? this.light : this.dark;
    const alt: string | undefined = other.get(key);
    if (alt !== undefined && alt.startsWith('#')) {
      return alt;
    }
    return '#C2185B';
  }

  component(section: string, key: string, mode: string): string {
    const prefix = mode === 'dark' ? 'dark.' : '';
    const full = prefix + section + '.' + key;
    let v = this.components.get(full);
    if (v === undefined) {
      v = this.components.get(section + '.' + key);
    }
    if (v !== undefined) {
      if (v.startsWith('#')) {
        return v;
      }
      return this.palette(v, mode);
    }
    return this.palette('surface', mode);
  }

  static parse(doc: TomlDoc, id: string, name: string, version: string, basePath: string): ThemeTokens {
    const t = new ThemeTokens();
    t.id = id;
    t.name = name;
    t.version = version;
    t.schemaMin = TomlParser.number(doc.get('schema', 'min', '3'), 3);
    t.schemaMax = TomlParser.number(doc.get('schema', 'max', '3'), 3);
    t.modes = TomlParser.stringArray(doc.get('', 'modes', '[]'));
    t.mode = t.modes.length === 1 ? t.modes[0] : 'auto';
    t.seed = TomlParser.toColor(doc.get('colors', 'seed', '0xFFC2185B'), '#C2185B');
    t.radiusCard = Math.round(TomlParser.number(doc.get('shapes', 'card', '12'), 12));
    t.radiusButton = Math.round(TomlParser.number(doc.get('shapes', 'button', '12'), 12));
    t.radiusTile = Math.round(TomlParser.number(doc.get('shapes', 'tile', '0'), 0));
    t.density = TomlParser.unquote(doc.get('layout', 'density', 'standard'));
    t.backgroundType = TomlParser.unquote(doc.get('background', 'type', ''));
    const bgImage = TomlParser.unquote(doc.get('background', 'image', ''));
    t.backgroundImage = bgImage.length > 0 && !bgImage.startsWith('/') && !bgImage.startsWith('file://')
      ? basePath + '/' + bgImage : bgImage;
    t.backgroundOpacity = TomlParser.number(doc.get('background', 'opacity', '0'), 0);
    t.backgroundTile = TomlParser.number(doc.get('background', 'tile', '0'), 0);
    t.backgroundBlur = TomlParser.number(doc.get('background', 'blur', '0'), 0);
    t.splashColor = TomlParser.unquote(doc.get('splash', 'color', 'surface'));
    const splashLogo = TomlParser.unquote(doc.get('splash', 'logo', ''));
    t.splashLogo = splashLogo.length > 0 && !splashLogo.startsWith('/') && !splashLogo.startsWith('file://')
      ? basePath + '/' + splashLogo : splashLogo;
    t.splashDuration = TomlParser.number(doc.get('splash', 'duration', '0'), 0);

    t.light = ThemeTokens.readPalette(doc, 'colors.palette.light');
    t.dark = ThemeTokens.readPalette(doc, 'colors.palette.dark');

    doc.sections.forEach((table, section: string) => {
      if (section.startsWith('components.')) {
        const comp = section.substring('components.'.length);
        table.values.forEach((value, key: string) => {
          t.components.set(comp + '.' + key, TomlParser.toColor(value, value));
        });
      } else if (section === 'icons.images') {
        table.values.forEach((value, key: string) => {
          t.icons.set(key, basePath + '/' + TomlParser.unquote(value));
        });
      } else if (section === 'icons.colors') {
        table.values.forEach((value, key: string) => {
          t.iconColors.set(key, TomlParser.toColor(value, value));
        });
      }
    });

    const variantKeys: string[] = [];
    doc.sections.forEach((table, section: string) => {
      if (section.startsWith('variants.')) {
        const parts: string[] = section.split('.');
        if (parts.length >= 2 && variantKeys.indexOf(parts[1]) < 0) {
          variantKeys.push(parts[1]);
        }
      }
    });
    for (const key of variantKeys) {
      const v = new ThemeVariant();
      v.key = key;
      v.name = TomlParser.unquote(doc.get('variants.' + key, 'name', key));
      v.seed = TomlParser.toColor(doc.get('variants.' + key + '.colors', 'seed', t.seed), t.seed);
      v.light = ThemeTokens.readPalette(doc, 'variants.' + key + '.colors.palette.light');
      v.dark = ThemeTokens.readPalette(doc, 'variants.' + key + '.colors.palette.dark');
      v.background = basePath + '/variants/' + key + '/background.png';
      v.splashLogo = basePath + '/variants/' + key + '/splash_logo.svg';
      t.variants.push(v);
    }
    return t;
  }

  private static readPalette(doc: TomlDoc, section: string): Map<string, string> {
    const map: Map<string, string> = new Map();
    const table = doc.sections.get(section);
    if (table !== undefined) {
      table.values.forEach((value, key: string) => {
        map.set(key, TomlParser.toColor(value, value));
      });
    }
    return map;
  }
}
