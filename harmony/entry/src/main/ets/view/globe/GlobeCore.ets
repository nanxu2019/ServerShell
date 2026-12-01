const RAD: number = Math.PI / 180;
export const GLOBE_HORIZON_FADE: number = 0.12;

export function horizonFadeAt(depth: number): number {
  const v: number = depth / GLOBE_HORIZON_FADE;
  return v < 0 ? 0 : (v > 1 ? 1 : v);
}

export function wrapLon(lon: number): number {
  let wrapped: number = (lon + 180) % 360;
  if (wrapped < 0) {
    wrapped += 360;
  }
  return wrapped - 180;
}

export class GlobeLand {
  readonly rings: number[][];

  private constructor(rings: number[][]) {
    this.rings = rings;
  }

  static parse(bytes: Uint8Array): GlobeLand | null {
    if (bytes.length < 7) {
      return null;
    }
    if (bytes[0] !== 0x53 || bytes[1] !== 0x42 || bytes[2] !== 0x47 || bytes[3] !== 0x4c) {
      return null;
    }
    if (bytes[4] !== 1) {
      return null;
    }
    const view: DataView = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const ringCount: number = view.getUint16(5, false);
    let at: number = 7;
    const rings: number[][] = [];
    for (let r = 0; r < ringCount; r++) {
      if (at + 2 > bytes.length) {
        return null;
      }
      const points: number = view.getUint16(at, false);
      at += 2;
      if (at + points * 4 > bytes.length) {
        return null;
      }
      const vectors: number[] = new Array<number>(points * 3);
      for (let p = 0; p < points; p++) {
        const lat: number = view.getInt16(at, false) / 32767 * 90 * RAD;
        const lon: number = view.getInt16(at + 2, false) / 32767 * 180 * RAD;
        at += 4;
        const cosLat: number = Math.cos(lat);
        vectors[p * 3] = cosLat * Math.cos(lon);
        vectors[p * 3 + 1] = cosLat * Math.sin(lon);
        vectors[p * 3 + 2] = Math.sin(lat);
      }
      rings.push(vectors);
    }
    return new GlobeLand(rings);
  }

  static vectorsOf(latLonPairs: number[][]): number[] {
    const out: number[] = new Array<number>(latLonPairs.length * 3);
    for (let i = 0; i < latLonPairs.length; i++) {
      const lat: number = latLonPairs[i][0] * RAD;
      const lon: number = latLonPairs[i][1] * RAD;
      const cosLat: number = Math.cos(lat);
      out[i * 3] = cosLat * Math.cos(lon);
      out[i * 3 + 1] = cosLat * Math.sin(lon);
      out[i * 3 + 2] = Math.sin(lat);
    }
    return out;
  }
}

export class GlobeCamera {
  lat: number = 20;
  lon: number = 0;
  centerX: number = 0;
  centerY: number = 0;
  radius: number = 0;

  constructor(lat: number, lon: number, centerX: number, centerY: number, radius: number) {
    this.lat = lat;
    this.lon = lon;
    this.centerX = centerX;
    this.centerY = centerY;
    this.radius = radius;
  }

  drag(dx: number, dy: number): GlobeCamera {
    if (this.radius <= 0) {
      return this;
    }
    const perRadian: number = 180 / Math.PI;
    let lat: number = this.lat + dy / this.radius * perRadian;
    if (lat > 90) {
      lat = 90;
    }
    if (lat < -90) {
      lat = -90;
    }
    return new GlobeCamera(lat, wrapLon(this.lon - dx / this.radius * perRadian),
      this.centerX, this.centerY, this.radius);
  }
}

export class GlobePoint {
  x: number = 0;
  y: number = 0;
  depth: number = 0;

  constructor(x: number, y: number, depth: number) {
    this.x = x;
    this.y = y;
    this.depth = depth;
  }

  get visible(): boolean {
    return this.depth > 1e-9;
  }
}

export class GlobeProjection {
  readonly camera: GlobeCamera;
  private readonly lonRad: number;
  private readonly sinLat: number;
  private readonly cosLat: number;
  private readonly xa: number;
  private readonly xb: number;
  private readonly ya: number;
  private readonly yb: number;
  private readonly yc: number;
  private readonly za: number;
  private readonly zb: number;
  private readonly zc: number;

  constructor(camera: GlobeCamera) {
    this.camera = camera;
    const sinLat: number = Math.sin(camera.lat * RAD);
    const cosLat: number = Math.cos(camera.lat * RAD);
    const sinLon: number = Math.sin(camera.lon * RAD);
    const cosLon: number = Math.cos(camera.lon * RAD);
    this.lonRad = camera.lon * RAD;
    this.sinLat = sinLat;
    this.cosLat = cosLat;
    this.xa = -sinLon;
    this.xb = cosLon;
    this.ya = -sinLat * cosLon;
    this.yb = -sinLat * sinLon;
    this.yc = cosLat;
    this.za = cosLat * cosLon;
    this.zb = cosLat * sinLon;
    this.zc = sinLat;
  }

  projectVector(vx: number, vy: number, vz: number): GlobePoint {
    const x: number = this.xa * vx + this.xb * vy;
    const y: number = this.ya * vx + this.yb * vy + this.yc * vz;
    const z: number = this.za * vx + this.zb * vy + this.zc * vz;
    return new GlobePoint(
      this.camera.centerX + x * this.camera.radius,
      this.camera.centerY - y * this.camera.radius,
      z
    );
  }

  project(lat: number, lon: number): GlobePoint {
    const latR: number = lat * RAD;
    const lonR: number = lon * RAD;
    const cosLat: number = Math.cos(latR);
    return this.projectVector(cosLat * Math.cos(lonR), cosLat * Math.sin(lonR), Math.sin(latR));
  }

  projectRing(ring: number[]): number[][] {
    const count: number = Math.floor(ring.length / 3);
    const runs: number[][] = [];
    let current: number[] = [];
    let buildingFromFirst: boolean = false;
    let keptFirst: boolean = false;
    let keptLast: boolean = false;
    for (let i = 0; i < count; i++) {
      const point: GlobePoint = this.projectVector(ring[i * 3], ring[i * 3 + 1], ring[i * 3 + 2]);
      if (point.visible) {
        if (i === 0) {
          buildingFromFirst = true;
        }
        current.push(point.x);
        current.push(point.y);
      } else if (current.length > 0) {
        if (current.length > 2) {
          runs.push(current);
          if (buildingFromFirst) {
            keptFirst = true;
          }
        }
        buildingFromFirst = false;
        current = [];
      }
    }
    if (current.length > 2) {
      runs.push(current);
      if (buildingFromFirst) {
        keptFirst = true;
      }
      keptLast = true;
    }
    if (keptFirst && keptLast && runs.length > 0) {
      runs[runs.length - 1].push(runs[0][0]);
      runs[runs.length - 1].push(runs[0][1]);
    }
    return runs;
  }
}

export class GlobeGraticule {
  private static rings: number[][] | null = null;

  static get(): number[][] {
    if (GlobeGraticule.rings !== null) {
      return GlobeGraticule.rings as number[][];
    }
    const out: number[][] = [];
    for (let lon = -180; lon < 180; lon += 30) {
      const pairs: number[][] = [];
      for (let lat = -90; lat <= 90; lat += 3) {
        pairs.push([lat, lon]);
      }
      out.push(GlobeLand.vectorsOf(pairs));
    }
    for (let lat = -60; lat <= 60; lat += 30) {
      const pairs: number[][] = [];
      for (let lon = -180; lon <= 180; lon += 3) {
        pairs.push([lat, lon]);
      }
      out.push(GlobeLand.vectorsOf(pairs));
    }
    GlobeGraticule.rings = out;
    return out;
  }
}

export interface GlobeAnchorData {
  id: number;
  x: number;
  y: number;
  depth: number;
  w: number;
  h: number;
}

export interface GlobePlacementData {
  id: number;
  left: number;
  top: number;
  width: number;
  height: number;
  anchorX: number;
  anchorY: number;
  depth: number;
}

interface GlobeRect {
  left: number;
  top: number;
  width: number;
  height: number;
}

function clampRect(rect: GlobeRect, bounds: GlobeRect): GlobeRect {
  let dx: number = 0;
  let dy: number = 0;
  const bw: number = bounds.left + bounds.width;
  const bh: number = bounds.top + bounds.height;
  if (rect.width <= bounds.width) {
    if (rect.left < bounds.left) {
      dx = bounds.left - rect.left;
    }
    if (rect.left + rect.width > bw) {
      dx = bw - (rect.left + rect.width);
    }
  } else {
    dx = bounds.left - rect.left;
  }
  if (rect.height <= bounds.height) {
    if (rect.top < bounds.top) {
      dy = bounds.top - rect.top;
    }
    if (rect.top + rect.height > bh) {
      dy = bh - (rect.top + rect.height);
    }
  } else {
    dy = bounds.top - rect.top;
  }
  return { left: rect.left + dx, top: rect.top + dy, width: rect.width, height: rect.height };
}

function overlapArea(candidate: GlobeRect, placed: GlobeRect[], gap: number): number {
  let total: number = 0;
  const half: number = gap / 2;
  const cl: number = candidate.left - half;
  const ct: number = candidate.top - half;
  const cr: number = candidate.left + candidate.width + half;
  const cb: number = candidate.top + candidate.height + half;
  for (const other of placed) {
    const ol: number = other.left - half;
    const ot: number = other.top - half;
    const or: number = other.left + other.width + half;
    const ob: number = other.top + other.height + half;
    const w: number = Math.min(cr, or) - Math.max(cl, ol);
    const h: number = Math.min(cb, ob) - Math.max(ct, ot);
    if (w > 0 && h > 0) {
      total += w * h;
    }
  }
  return total;
}

export function layoutGlobeCards(anchors: GlobeAnchorData[], bounds: GlobeRect2,
  globeCenterX: number, globeCenterY: number): GlobePlacementData[] {
  if (anchors.length === 0) {
    return [];
  }
  const gap: number = 6;
  const ordered: GlobeAnchorData[] = anchors.slice();
  ordered.sort((a: GlobeAnchorData, b: GlobeAnchorData): number => {
    const byDepth: number = b.depth - a.depth;
    return byDepth !== 0 ? byDepth : a.id - b.id;
  });
  const boundsRect: GlobeRect = { left: bounds.left, top: bounds.top, width: bounds.width, height: bounds.height };
  const placed: GlobeRect[] = [];
  const result: GlobePlacementData[] = [];
  for (const anchor of ordered) {
    let awayX: number = anchor.x - globeCenterX;
    let awayY: number = anchor.y - globeCenterY;
    const distance: number = Math.sqrt(awayX * awayX + awayY * awayY);
    let dirX: number = 0;
    let dirY: number = -1;
    if (distance >= 0.001) {
      dirX = awayX / distance;
      dirY = awayY / distance;
    }
    const reach: number = Math.max(anchor.w, anchor.h) / 2 + gap * 2;
    const cx: number = anchor.x + dirX * reach;
    const cy: number = anchor.y + dirY * reach;
    let ideal: GlobeRect = { left: cx - anchor.w / 2, top: cy - anchor.h / 2, width: anchor.w, height: anchor.h };
    const stride: number = Math.min(anchor.w, anchor.h) + gap;
    let best: GlobeRect = clampRect(ideal, boundsRect);
    let bestScore: number = Number.POSITIVE_INFINITY;
    const goldenAngle: number = 2.39996322972865332;
    for (let step = 0; step < 96; step++) {
      let candidate: GlobeRect = ideal;
      if (step > 0) {
        const angle: number = step * goldenAngle;
        const radius: number = stride * Math.sqrt(step) * 0.9;
        candidate = {
          left: ideal.left + Math.cos(angle) * radius,
          top: ideal.top + Math.sin(angle) * radius,
          width: anchor.w,
          height: anchor.h
        };
      }
      const clamped: GlobeRect = clampRect(candidate, boundsRect);
      const score: number = overlapArea(clamped, placed, gap);
      if (score <= 0) {
        best = clamped;
        bestScore = 0;
        break;
      }
      if (score < bestScore) {
        bestScore = score;
        best = clamped;
      }
    }
    placed.push(best);
    result.push({
      id: anchor.id,
      left: best.left,
      top: best.top,
      width: best.width,
      height: best.height,
      anchorX: anchor.x,
      anchorY: anchor.y,
      depth: anchor.depth
    });
  }
  return result;
}

export interface GlobeRect2 {
  left: number;
  top: number;
  width: number;
  height: number;
}
