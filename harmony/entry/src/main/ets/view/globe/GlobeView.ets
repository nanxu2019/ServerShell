import { common } from '@kit.AbilityKit';
import { AppFont } from '../../service/AppFont';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { GlobeCamera, GlobeLand, GlobeGraticule, GlobePoint, GlobeProjection,
  horizonFadeAt, layoutGlobeCards, wrapLon,
  GlobeAnchorData, GlobePlacementData, GlobeRect2 } from './GlobeCore';

export interface GlobeItemData {
  id: number;
  name: string;
  lat: number;
  lon: number;
  dotColor: string;
  statusText: string;
}

export interface GlobeUnplacedData {
  id: number;
  name: string;
}

interface GlobeCardData {
  item: GlobeItemData;
  placement: GlobePlacementData;
}

const CARD_W: number = 136;
const CARD_H: number = 46;
const LABEL_LIMIT: number = 14;
const MIN_ZOOM: number = 1.0;
const MAX_ZOOM: number = 3.5;
const AUTO_DEG_PER_SEC: number = 12;
const COAST_DECAY_PER_SEC: number = 0.06;
const STRIP_H: number = 88;

let g_landCache: GlobeLand | null = null;
let g_landTried: boolean = false;

function globeRgba(hex: string, alpha: number): string {
  let c: string = hex;
  if (c.startsWith('#')) {
    c = c.substring(1);
  }
  if (c.length === 8) {
    c = c.substring(2);
  }
  if (c.length < 6) {
    return hex;
  }
  const r: number = parseInt(c.substring(0, 2), 16);
  const g: number = parseInt(c.substring(2, 4), 16);
  const b: number = parseInt(c.substring(4, 6), 16);
  return 'rgba(' + r.toString() + ',' + g.toString() + ',' + b.toString() + ',' + alpha.toString() + ')';
}

@Component
export struct GlobeView {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @Prop @Watch('onDataChange') items: GlobeItemData[] = [];
  @Prop @Watch('onDataChange') unplaced: GlobeUnplacedData[] = [];
  @State @Watch('onSceneChange') viewLat: number = 20;
  @State @Watch('onSceneChange') viewLon: number = 0;
  @State @Watch('onSceneChange') zoomRatio: number = 1;
  @State @Watch('onSceneChange') selectedId: number = -1;
  @State @Watch('onSceneChange') areaW: number = 0;
  @State @Watch('onSceneChange') areaH: number = 0;
  onTapItem: (id: number) => void = (id: number) => {};
  onEditUnplaced: (id: number) => void = (id: number) => {};
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private autoRotate: boolean = true;
  private spinX: number = 0;
  private spinY: number = 0;
  private lastPanX: number = 0;
  private lastPanY: number = 0;
  private pinchStartZoom: number = 1;
  private animTimer: number = -1;
  private lastTickMs: number = 0;

  aboutToAppear(): void {
    if (this.items.length > 0) {
      this.viewLat = this.items[0].lat;
      this.viewLon = this.items[0].lon;
    }
    this.loadLand();
    this.ensureAnim();
  }

  aboutToDisappear(): void {
    this.stopAnim();
  }

  private t(key: string): string {
    return I18n.t(key);
  }

  private loadLand(): void {
    if (g_landCache !== null) {
      return;
    }
    if (g_landTried) {
      return;
    }
    g_landTried = true;
    try {
      const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const bytes: Uint8Array = abilityCtx.resourceManager.getRawFileContentSync('geo/land_110m.bin');
      g_landCache = GlobeLand.parse(bytes);
    } catch (err) {
      g_landCache = null;
    }
  }

  private stripHeight(): number {
    return this.unplaced.length > 0 ? STRIP_H : 0;
  }

  private globeRadius(): number {
    const usableH: number = this.areaH - this.stripHeight();
    return Math.max(4, Math.min(this.areaW, usableH) / 2 * 0.62 * this.zoomRatio);
  }

  private currentProjection(): GlobeProjection | null {
    if (this.areaW <= 4 || this.areaH <= 4) {
      return null;
    }
    const usableH: number = this.areaH - this.stripHeight();
    const cam: GlobeCamera = new GlobeCamera(this.viewLat, this.viewLon,
      this.areaW / 2, usableH / 2, this.globeRadius());
    return new GlobeProjection(cam);
  }

  private placementsFor(proj: GlobeProjection): GlobePlacementData[] {
    const showAll: boolean = this.items.length <= LABEL_LIMIT;
    const anchors: GlobeAnchorData[] = [];
    for (const item of this.items) {
      if (!showAll && item.id !== this.selectedId) {
        continue;
      }
      const p: GlobePoint = proj.project(item.lat, item.lon);
      if (!p.visible) {
        continue;
      }
      anchors.push({ id: item.id, x: p.x, y: p.y, depth: p.depth, w: CARD_W, h: CARD_H });
    }
    const usableH: number = this.areaH - this.stripHeight();
    const bounds: GlobeRect2 = {
      left: 6,
      top: 6,
      width: Math.max(10, this.areaW - 12),
      height: Math.max(10, usableH - 12)
    };
    return layoutGlobeCards(anchors, bounds, proj.camera.centerX, proj.camera.centerY);
  }

  private cardList(): GlobeCardData[] {
    const proj: GlobeProjection | null = this.currentProjection();
    if (proj === null) {
      return [];
    }
    const placements: GlobePlacementData[] = this.placementsFor(proj);
    const out: GlobeCardData[] = [];
    for (const pl of placements) {
      for (const item of this.items) {
        if (item.id === pl.id) {
          out.push({ item: item, placement: pl });
          break;
        }
      }
    }
    return out;
  }

  private anyItemHidden(): boolean {
    const proj: GlobeProjection = new GlobeProjection(new GlobeCamera(this.viewLat, this.viewLon, 0, 0, 1));
    for (const item of this.items) {
      if (!proj.project(item.lat, item.lon).visible) {
        return true;
      }
    }
    return false;
  }

  private ensureAnim(): void {
    if (this.animTimer >= 0) {
      return;
    }
    const needCoast: boolean = this.spinX !== 0 || this.spinY !== 0;
    const needAuto: boolean = this.autoRotate && this.anyItemHidden();
    if (!needCoast && !needAuto) {
      return;
    }
    this.lastTickMs = Date.now();
    this.animTimer = setInterval(() => {
      this.tick();
    }, 16);
  }

  private stopAnim(): void {
    if (this.animTimer >= 0) {
      clearInterval(this.animTimer);
      this.animTimer = -1;
    }
  }

  private tick(): void {
    const now: number = Date.now();
    const dt: number = (now - this.lastTickMs) / 1000;
    this.lastTickMs = now;
    if (dt <= 0 || dt > 0.25) {
      return;
    }
    let dirty: boolean = false;
    if (this.spinX !== 0 || this.spinY !== 0) {
      const cam: GlobeCamera = new GlobeCamera(this.viewLat, this.viewLon, 0, 0, this.globeRadius());
      const next: GlobeCamera = cam.drag(this.spinX * dt, this.spinY * dt);
      this.viewLat = next.lat;
      this.viewLon = next.lon;
      const decay: number = Math.pow(COAST_DECAY_PER_SEC, dt);
      this.spinX *= decay;
      this.spinY *= decay;
      if (Math.abs(this.spinX) < 1 && Math.abs(this.spinY) < 1) {
        this.spinX = 0;
        this.spinY = 0;
      }
      dirty = true;
    }
    if (this.autoRotate && this.anyItemHidden()) {
      this.viewLon = wrapLon(this.viewLon + AUTO_DEG_PER_SEC * dt);
      dirty = true;
    }
    if (!dirty) {
      this.stopAnim();
    }
  }

  private onCanvasTap(x: number, y: number): void {
    this.autoRotate = false;
    const proj: GlobeProjection | null = this.currentProjection();
    if (proj === null) {
      return;
    }
    let hitId: number = -1;
    let best: number = 14;
    for (const item of this.items) {
      const p: GlobePoint = proj.project(item.lat, item.lon);
      if (!p.visible) {
        continue;
      }
      const d: number = Math.sqrt((p.x - x) * (p.x - x) + (p.y - y) * (p.y - y));
      if (d <= best) {
        best = d;
        hitId = item.id;
      }
    }
    if (hitId < 0) {
      this.selectedId = -1;
      return;
    }
    if (this.items.length <= LABEL_LIMIT) {
      this.onTapItem(hitId);
      return;
    }
    if (this.selectedId === hitId) {
      this.selectedId = -1;
      this.onTapItem(hitId);
    } else {
      this.selectedId = hitId;
    }
  }

  private onSceneChange(): void {
    this.paint();
  }

  private onDataChange(): void {
    this.paint();
    this.ensureAnim();
  }

  private paint(): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const w: number = this.areaW;
    const h: number = this.areaH;
    if (w <= 4 || h <= 4) {
      return;
    }
    const rawW: number = ctx.width;
    const rawH: number = ctx.height;
    if (rawW <= 0 || rawH <= 0) {
      return;
    }
    const k: number = rawW / w;
    ctx.clearRect(0, 0, rawW, rawH);
    ctx.save();
    ctx.scale(k, k);

    const proj: GlobeProjection | null = this.currentProjection();
    if (proj === null) {
      ctx.restore();
      return;
    }
    const cx: number = proj.camera.centerX;
    const cy: number = proj.camera.centerY;
    const radius: number = proj.camera.radius;

    const lit: string = ThemeColor.mix(ThemeColor.token('surface'), ThemeColor.token('primary'), 0.22);
    const shadow: string = ThemeColor.token('surfaceContainerHighest');
    const grad: CanvasGradient = ctx.createRadialGradient(
      cx - radius * 0.35, cy - radius * 0.35, radius * 0.12, cx, cy, radius);
    grad.addColorStop(0, lit);
    grad.addColorStop(1, shadow);
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(cx, cy, radius, 0, Math.PI * 2);
    ctx.fill();
    ctx.lineWidth = 1.2;
    ctx.strokeStyle = globeRgba(ThemeColor.token('primary'), 0.45);
    ctx.stroke();

    ctx.lineWidth = 0.7;
    ctx.strokeStyle = globeRgba(ThemeColor.token('onSurfaceVariant'), 0.18);
    const grat: number[][] = GlobeGraticule.get();
    for (const ring of grat) {
      const runs: number[][] = proj.projectRing(ring);
      for (const run of runs) {
        ctx.beginPath();
        ctx.moveTo(run[0], run[1]);
        for (let i = 1; i * 2 < run.length; i++) {
          ctx.lineTo(run[i * 2], run[i * 2 + 1]);
        }
        ctx.stroke();
      }
    }

    if (g_landCache !== null) {
      ctx.lineWidth = 1.1;
      ctx.strokeStyle = globeRgba(ThemeColor.token('primary'), 0.5);
      for (const ring of g_landCache.rings) {
        const runs: number[][] = proj.projectRing(ring);
        for (const run of runs) {
          ctx.beginPath();
          ctx.moveTo(run[0], run[1]);
          for (let i = 1; i * 2 < run.length; i++) {
            ctx.lineTo(run[i * 2], run[i * 2 + 1]);
          }
          ctx.stroke();
        }
      }
    }

    const placements: GlobePlacementData[] = this.placementsFor(proj);
    ctx.lineWidth = 1;
    for (const pl of placements) {
      const fade: number = horizonFadeAt(pl.depth);
      if (fade <= 0) {
        continue;
      }
      const ex: number = pl.left + pl.width / 2;
      const ey: number = pl.top + pl.height / 2;
      const dx: number = ex - pl.anchorX;
      const dy: number = ey - pl.anchorY;
      const dist: number = Math.sqrt(dx * dx + dy * dy);
      const nx: number = dist > 0.001 ? -dy / dist : 0;
      const ny: number = dist > 0.001 ? dx / dist : 0;
      const bow: number = Math.min(14, dist * 0.18);
      ctx.strokeStyle = globeRgba(ThemeColor.token('onSurfaceVariant'), 0.5 * fade);
      ctx.beginPath();
      ctx.moveTo(pl.anchorX, pl.anchorY);
      ctx.quadraticCurveTo((pl.anchorX + ex) / 2 + nx * bow, (pl.anchorY + ey) / 2 + ny * bow, ex, ey);
      ctx.stroke();
    }

    for (const item of this.items) {
      const p: GlobePoint = proj.project(item.lat, item.lon);
      if (!p.visible) {
        continue;
      }
      const fade: number = horizonFadeAt(p.depth);
      if (fade <= 0) {
        continue;
      }
      ctx.beginPath();
      ctx.arc(p.x, p.y, 7, 0, Math.PI * 2);
      ctx.fillStyle = globeRgba(item.dotColor, 0.22 * fade);
      ctx.fill();
      ctx.beginPath();
      ctx.arc(p.x, p.y, 3.2, 0, Math.PI * 2);
      ctx.fillStyle = globeRgba(item.dotColor, 0.95 * fade);
      ctx.fill();
      if (item.id === this.selectedId) {
        ctx.beginPath();
        ctx.arc(p.x, p.y, 10, 0, Math.PI * 2);
        ctx.lineWidth = 1.2;
        ctx.strokeStyle = globeRgba(item.dotColor, fade);
        ctx.stroke();
      }
    }

    ctx.restore();
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Canvas(this.ctx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.paint();
        })
        .gesture(
          GestureGroup(GestureMode.Exclusive,
            PinchGesture({ fingers: 2, distance: 3 })
              .onActionStart(() => {
                this.autoRotate = false;
                this.pinchStartZoom = this.zoomRatio;
                this.spinX = 0;
                this.spinY = 0;
              })
              .onActionUpdate((e: GestureEvent) => {
                let next: number = this.pinchStartZoom * (e.scale > 0 ? e.scale : 1);
                if (next < MIN_ZOOM) {
                  next = MIN_ZOOM;
                }
                if (next > MAX_ZOOM) {
                  next = MAX_ZOOM;
                }
                this.zoomRatio = next;
              }),
            PanGesture({ fingers: 1, distance: 3 })
              .onActionStart((e: GestureEvent) => {
                this.autoRotate = false;
                this.spinX = 0;
                this.spinY = 0;
                this.lastPanX = e.offsetX;
                this.lastPanY = e.offsetY;
              })
              .onActionUpdate((e: GestureEvent) => {
                const dx: number = e.offsetX - this.lastPanX;
                const dy: number = e.offsetY - this.lastPanY;
                this.lastPanX = e.offsetX;
                this.lastPanY = e.offsetY;
                const cam: GlobeCamera = new GlobeCamera(this.viewLat, this.viewLon, 0, 0, this.globeRadius());
                const next: GlobeCamera = cam.drag(dx, dy);
                this.viewLat = next.lat;
                this.viewLon = next.lon;
              })
              .onActionEnd((e: GestureEvent) => {
                this.spinX = e.velocityX;
                this.spinY = e.velocityY;
                if (Math.sqrt(e.velocityX * e.velocityX + e.velocityY * e.velocityY) < 30) {
                  this.spinX = 0;
                  this.spinY = 0;
                }
                if (Math.abs(this.spinX) > 900) {
                  this.spinX = 900 * (this.spinX > 0 ? 1 : -1);
                }
                if (Math.abs(this.spinY) > 900) {
                  this.spinY = 900 * (this.spinY > 0 ? 1 : -1);
                }
                this.ensureAnim();
              })
          )
        )
        .onClick((e: ClickEvent) => {
          this.onCanvasTap(e.x, e.y);
        })

      ForEach(this.cardList(), (cd: GlobeCardData) => {
        Column() {
          Text(cd.item.name)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
            .maxLines(1)
          Text(cd.item.statusText)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(1)
            .margin({ top: 2 })
        }
        .width(CARD_W)
        .height(CARD_H)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(10)
        .backgroundColor(ThemeColor.token('surfaceContainerHighest'))
        .border({ width: 1, color: ThemeColor.token('outlineVariant') })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Start)
        .position({ x: cd.placement.left, y: cd.placement.top })
        .opacity(horizonFadeAt(cd.placement.depth))
        .onClick(() => {
          this.onTapItem(cd.item.id);
        })
      }, (cd: GlobeCardData) => cd.item.id.toString() + '_' +
        Math.round(cd.placement.left).toString() + '_' + Math.round(cd.placement.top).toString() + '_' +
        cd.item.name + '_' + cd.item.statusText + '_' + cd.item.dotColor)

      if (this.unplaced.length > 0) {
        Scroll() {
          Row({ space: 8 }) {
            Text(this.t('globeNoCoord'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
            ForEach(this.unplaced, (u: GlobeUnplacedData) => {
              Text(u.name)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.token('onSurface'))
                .maxLines(1)
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .borderRadius(14)
                .backgroundColor(ThemeColor.token('surfaceContainerHighest'))
                .onClick(() => {
                  this.onEditUnplaced(u.id);
                })
            }, (u: GlobeUnplacedData) => u.id.toString() + '_' + u.name)
          }
          .padding({ left: 16, right: 16 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(STRIP_H)
        .align(Alignment.Center)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((o: Area, n: Area) => {
      const w: number = typeof n.width === 'number' ? n.width : 0;
      const h: number = typeof n.height === 'number' ? n.height : 0;
      if (w > 4 && h > 4 && (Math.abs(w - this.areaW) > 0.5 || Math.abs(h - this.areaH) > 0.5)) {
        this.areaW = w;
        this.areaH = h;
      }
    })
  }
}
