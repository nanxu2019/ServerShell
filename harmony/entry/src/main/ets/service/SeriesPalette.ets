export class OklchColor {
  readonly l: number;
  readonly c: number;
  readonly h: number;

  constructor(l: number, c: number, h: number) {
    this.l = l;
    this.c = c;
    this.h = h;
  }

  static of(hex: string): OklchColor {
    let s: string = hex.startsWith('#') ? hex.substring(1) : hex;
    if (s.length === 8) {
      s = s.substring(2);
    }
    const r8: number = parseInt(s.substring(0, 2), 16) / 255.0;
    const g8: number = parseInt(s.substring(2, 4), 16) / 255.0;
    const b8: number = parseInt(s.substring(4, 6), 16) / 255.0;
    const r: number = OklchColor.toLinear(r8);
    const g: number = OklchColor.toLinear(g8);
    const b: number = OklchColor.toLinear(b8);
    const l: number = OklchColor.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m: number = OklchColor.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const ss: number = OklchColor.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    const lightness: number = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * ss;
    const a: number = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * ss;
    const bb: number = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * ss;
    let hue: number = Math.atan2(bb, a) * 180 / Math.PI;
    if (hue < 0) {
      hue += 360;
    }
    return new OklchColor(lightness, Math.sqrt(a * a + bb * bb), hue);
  }

  fitted(): OklchColor {
    let c: number = this.c;
    for (let i = 0; i < 60; i++) {
      const rgb: number[] = OklchColor.toLinearRgb(this.l, c, this.h);
      if (rgb[0] >= -0.001 && rgb[0] <= 1.001 &&
        rgb[1] >= -0.001 && rgb[1] <= 1.001 &&
        rgb[2] >= -0.001 && rgb[2] <= 1.001) {
        break;
      }
      c -= 0.004;
      if (c <= 0) {
        c = 0;
        break;
      }
    }
    return new OklchColor(this.l, c, this.h);
  }

  toHex(): string {
    const rgb: number[] = OklchColor.toLinearRgb(this.l, this.c, this.h);
    return '#' + OklchColor.toByte(rgb[0]) + OklchColor.toByte(rgb[1]) + OklchColor.toByte(rgb[2]);
  }

  private static toLinear(v: number): number {
    return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
  }

  private static toLinearRgb(L: number, C: number, h: number): number[] {
    const a: number = C * Math.cos(h * Math.PI / 180);
    const b: number = C * Math.sin(h * Math.PI / 180);
    const l: number = Math.pow(L + 0.3963377774 * a + 0.2158037573 * b, 3);
    const m: number = Math.pow(L - 0.1055613458 * a - 0.0638541728 * b, 3);
    const s: number = Math.pow(L - 0.0894841775 * a - 1.2914855480 * b, 3);
    return [
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    ];
  }

  private static toByte(linear: number): string {
    const v: number = linear <= 0.0031308
      ? linear * 12.92
      : 1.055 * Math.pow(linear, 1 / 2.4) - 0.055;
    const clamped: number = Math.min(1, Math.max(0, v));
    const b: number = Math.round(clamped * 255);
    const hex: string = b.toString(16).toUpperCase();
    return b < 16 ? '0' + hex : hex;
  }

  private static cbrt(x: number): number {
    return x < 0 ? -Math.pow(-x, 1 / 3) : Math.pow(x, 1 / 3);
  }
}

const MIN_CHROMA: number = 0.10;
const MAX_CHROMA: number = 0.17;

export class SeriesPalette {
  private static cacheKey: string = '';
  private static cacheColors: string[] = [];

  static fan(seedHex: string, dark: boolean): string[] {
    const key: string = seedHex + (dark ? '|d' : '|l');
    if (key === SeriesPalette.cacheKey && SeriesPalette.cacheColors.length === 6) {
      return SeriesPalette.cacheColors;
    }
    const s: OklchColor = OklchColor.of(seedHex);
    const asked: number = Math.min(MAX_CHROMA, Math.max(MIN_CHROMA, s.c * 1.15));
    const anchor: OklchColor = new OklchColor(dark ? 0.82 : 0.50, asked, s.h).fitted();
    const steps: number[] = dark ? [0.70, 0.60] : [0.58, 0.46];
    const out: string[] = [anchor.toHex()];
    for (let i = 1; i < 6; i++) {
      const hue: number = (s.h + i * 60) % 360;
      const lightness: number = steps[i % 2];
      out.push(new OklchColor(lightness, anchor.c * 0.72, hue).fitted().toHex());
    }
    SeriesPalette.cacheKey = key;
    SeriesPalette.cacheColors = out;
    return out;
  }

  static seriesColor(index: number, seedHex: string, dark: boolean): string {
    const all: string[] = SeriesPalette.fan(seedHex, dark);
    const i: number = Math.min(5, Math.max(0, index));
    return all[i];
  }

  static readingColor(kind: string, over: boolean, stale: boolean, seedHex: string, dark: boolean): string {
    if (stale) {
      return '#9E9E9E';
    }
    if (over) {
      return '#F59E0B';
    }
    if (kind === 'mem') {
      return SeriesPalette.seriesColor(1, seedHex, dark);
    }
    if (kind === 'disk') {
      return SeriesPalette.seriesColor(2, seedHex, dark);
    }
    return SeriesPalette.seriesColor(0, seedHex, dark);
  }
}
