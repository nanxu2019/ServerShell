import { display } from '@kit.ArkUI';
import { ThemeColor } from '../service/ThemeColor';

class AxisScale {
  bottom: number = 0;
  top: number = 1;
  interval: number = 0.25;

  constructor(bottom: number, top: number, interval: number) {
    this.bottom = bottom;
    this.top = top;
    this.interval = interval;
  }
}

@Component
export struct SparkLine {
  @Prop @Watch('onValues') values: number[] = [];
  @Prop @Watch('onValues') values2: number[] = [];
  @Prop color: string = ThemeColor.token('primary');
  @Prop color2: string = ThemeColor.token('secondary');
  @Prop fillColor: string = ThemeColor.token('primaryContainer');
  @Prop chartHeight: number = 46;
  @Prop showGrid: boolean = false;
  @Prop showAxisLabels: boolean = false;
  @Prop axisMode: string = 'percent';
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private cw: number = 0;
  private densityCache: number = 0;

  private onValues(): void {
    this.draw();
  }

  private density(): number {
    if (this.densityCache > 0) {
      return this.densityCache;
    }
    try {
      this.densityCache = display.getDefaultDisplaySync().densityPixels;
    } catch (error) {
      this.densityCache = 3;
    }
    if (this.densityCache <= 0) {
      this.densityCache = 3;
    }
    return this.densityCache;
  }

  private formatBytes(v: number, rate: boolean): string {
    if (v < 0 || Number.isNaN(v)) {
      v = 0;
    }
    let unit = rate ? ' B/s' : ' B';
    let n = v;
    if (n >= 1024 * 1024 * 1024) {
      n = n / (1024 * 1024 * 1024);
      unit = rate ? ' GB/s' : ' GB';
    } else if (n >= 1024 * 1024) {
      n = n / (1024 * 1024);
      unit = rate ? ' MB/s' : ' MB';
    } else if (n >= 1024) {
      n = n / 1024;
      unit = rate ? ' KB/s' : ' KB';
    }
    return (n >= 100 ? n.toFixed(0) : (n >= 10 ? n.toFixed(1) : n.toFixed(2))) + unit;
  }

  private axisText(v: number): string {
    if (this.axisMode === 'rate') {
      return this.formatBytes(v, true);
    }
    if (this.axisMode === 'bytes') {
      return this.formatBytes(v, false);
    }
    const r: number = Math.round(v);
    return (Math.abs(v - r) < 0.05 ? r.toString() : v.toFixed(1)) + '%';
  }

  private niceAxis(trough: number, peak: number, binary: boolean, ceiling: number): AxisScale {
    const minInterval: number = binary ? 1 : 0.1;
    if (!Number.isFinite(peak) || !Number.isFinite(trough)) {
      return binary ? new AxisScale(0, 1024, 256) : new AxisScale(0, 1, 0.25);
    }
    const targetTicks: number = 4;
    let lo: number = trough;
    let hi: number = peak;
    if (hi - lo <= 0) {
      const pad: number = Math.max(Math.abs(hi) * 0.05, minInterval * targetTicks / 2);
      lo -= pad;
      hi += pad;
      if (ceiling > 0 && peak <= ceiling && hi > ceiling) {
        lo -= hi - ceiling;
        hi = ceiling;
      }
    }
    const raw: number = (hi - lo) / targetTicks;
    let interval: number = 0;
    if (binary) {
      let unit: number = 1;
      while (unit * 1024 <= raw) {
        unit *= 1024;
      }
      const steps: number[] = [1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024];
      const norm: number = raw / unit;
      const found: number = steps.find((s: number): boolean => s >= norm) ?? 1024;
      interval = found * unit;
    } else {
      const mag: number = Math.pow(10, Math.floor(Math.log(raw) / Math.log(10)));
      const steps: number[] = [1, 2, 2.5, 5, 10];
      const norm: number = raw / mag;
      const found: number = steps.find((s: number): boolean => s >= norm) ?? 10;
      interval = found * mag;
    }
    if (interval < minInterval) {
      interval = minInterval;
    }
    let bottom: number = Math.floor(lo / interval) * interval;
    if (trough >= 0 && bottom < 0) {
      bottom = 0;
    }
    let top: number = Math.ceil(hi / interval) * interval;
    if (ceiling > 0 && peak <= ceiling && top > ceiling) {
      top = ceiling;
    }
    if (top <= bottom) {
      top = bottom + interval;
    }
    return new AxisScale(bottom, top, interval);
  }

  private axisGutter(scale: AxisScale): number {
    let longest: number = 0;
    const stop: number = scale.top + scale.interval / 2;
    for (let v: number = scale.bottom; v <= stop; v += scale.interval) {
      const len: number = this.axisText(v).length;
      if (len > longest) {
        longest = len;
      }
    }
    const gutter: number = longest * 7 + 10;
    return gutter < 32 ? 32 : (gutter > 72 ? 72 : gutter);
  }

  private draw(): void {
    const w: number = this.cw;
    const h: number = this.chartHeight;
    if (w <= 1 || h <= 1) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    ctx.clearRect(0, 0, w, h);
    const n: number = this.values.length;
    if (n < 2) {
      return;
    }
    let max: number = this.values[0];
    let min: number = this.values[0];
    for (const v of this.values) {
      if (v > max) {
        max = v;
      }
      if (v < min) {
        min = v;
      }
    }
    for (const v of this.values2) {
      if (v > max) {
        max = v;
      }
      if (v < min) {
        min = v;
      }
    }

    const binary: boolean = this.axisMode === 'rate' || this.axisMode === 'bytes';
    const ceiling: number = this.axisMode === 'percent' ? 100 : 0;
    const scale: AxisScale = this.niceAxis(min, max, binary, ceiling);
    const lo: number = scale.bottom;
    const hi: number = scale.top;

    const leftPad: number = this.showAxisLabels ? this.axisGutter(scale) : 2;
    const px = (i: number): number => {
      if (n <= 1) {
        return leftPad;
      }
      return leftPad + (w - leftPad - 2) * i / (n - 1);
    };
    const range: number = hi - lo;
    const py = (v: number): number => {
      if (range <= 0) {
        return h / 2;
      }
      const ratio: number = (v - lo) / range;
      const clamped: number = ratio > 1 ? 1 : (ratio < 0 ? 0 : ratio);
      return h - 6 - clamped * (h - 12);
    };

    if (this.showGrid || this.showAxisLabels) {
      ctx.strokeStyle = ThemeColor.token('outlineVariant');
      ctx.lineWidth = 1;
      ctx.fillStyle = ThemeColor.token('onSurfaceVariant');
      ctx.font = Math.round(12 * this.density()) + 'px sans-serif';
      ctx.textAlign = this.showAxisLabels ? 'right' : 'left';
      ctx.textBaseline = 'middle';
      const stop: number = scale.top + scale.interval / 2;
      for (let v: number = scale.bottom; v <= stop; v += scale.interval) {
        const y: number = py(v);
        ctx.beginPath();
        ctx.moveTo(leftPad, y);
        ctx.lineTo(w - 2, y);
        ctx.stroke();
        if (this.showAxisLabels) {
          ctx.fillText(this.axisText(v), leftPad - 6, y);
        }
      }
    }

    ctx.beginPath();
    ctx.moveTo(px(0), h);
    ctx.lineTo(px(0), py(this.values[0]));
    for (let i = 1; i < n; i++) {
      ctx.lineTo(px(i), py(this.values[i]));
    }
    ctx.lineTo(px(n - 1), h);
    ctx.closePath();
    ctx.fillStyle = this.fillColor;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(px(0), py(this.values[0]));
    for (let i = 1; i < n; i++) {
      ctx.lineTo(px(i), py(this.values[i]));
    }
    ctx.strokeStyle = this.color;
    ctx.lineWidth = 1.5;
    ctx.lineJoin = 'round';
    ctx.stroke();

    if (this.values2.length > 1) {
      const n2: number = this.values2.length;
      ctx.beginPath();
      ctx.moveTo(px(0), py(this.values2[0]));
      for (let i = 1; i < n2; i++) {
        ctx.lineTo(px(i), py(this.values2[i]));
      }
      ctx.strokeStyle = this.color2;
      ctx.lineWidth = 1.5;
      ctx.stroke();
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(this.chartHeight)
      .onReady(() => {
        this.draw();
      })
      .onAreaChange((oldArea: Area, newArea: Area) => {
        this.cw = Number(newArea.width);
        this.draw();
      })
  }
}
