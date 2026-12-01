import nativeSsh from 'libsbmssh.so';
import { ServerInfo } from '../store/AppStore';
import { SshAuth } from './SshAuth';
import { SshDest } from './SshSession';
import { hilog } from '@kit.PerformanceAnalysisKit';

export class ServerStatusSnapshot {
  online: boolean = false;
  latencyMs: number = 0;
  connectMs: number = 0;
  hasMetrics: boolean = false;
  cpu: number = 0;
  mem: number = 0;
  disk: number = 0;
  netIn: number = 0;
  netOut: number = 0;
  swap: number = 0;
  traffic: number = 0;
  diskRead: number = 0;
  diskWrite: number = 0;
  cpuModel: string = '';
  cpuCores: number = 0;
  perCpu: number[] = [];
  memTotalKb: number = 0;
  memAvailableKb: number = 0;
  swapTotalKb: number = 0;
  diskTotalKb: number = 0;
  diskUsedKb: number = 0;
  netRx: number = 0;
  netTx: number = 0;
  hostName: string = '';
  osInfo: string = '';
  uptime: string = '';
  ips: string[] = [];
  hasCpu: boolean = false;
  cpuUser: number = 0;
  cpuSys: number = 0;
  cpuIdle: number = 0;
  cpuIo: number = 0;
  hasMem: boolean = false;
  hasSwap: boolean = false;
  hasDisk: boolean = false;
  hasNet: boolean = false;
  hasSys: boolean = false;
  updatedAt: number = 0;
}

export class ThreadInfo {
  tid: string = '';
  command: string = '';
  cpu: number = 0;
  mem: number = 0;
}

interface CpuTimes {
  total: number;
  idle: number;
  iowait: number;
  user: number;
  system: number;
  irq: number;
  softirq: number;
}

export class ServerStatusService {
  private static sessions: Map<number, number> = new Map();
  private static lastNet: Map<string, number> = new Map();
  private static lastNetTime: Map<string, number> = new Map();
  private static lastDiskRead: Map<string, number> = new Map();
  private static lastDiskWrite: Map<string, number> = new Map();
  private static lastDiskTime: Map<string, number> = new Map();
  private static lastCpuTimes: Map<string, CpuTimes> = new Map();
  private static lastPerCpuTimes: Map<string, CpuTimes[]> = new Map();
  private static cache: Map<number, ServerStatusSnapshot> = new Map();
  private static histories: Map<number, ServerStatusSnapshot[]> = new Map();

  static cached(serverId: number): ServerStatusSnapshot | null {
    const snap = ServerStatusService.cache.get(serverId);
    return snap !== undefined ? snap : null;
  }

  static history(serverId: number): ServerStatusSnapshot[] {
    const list = ServerStatusService.histories.get(serverId);
    if (list === undefined) {
      return [];
    }
    return list;
  }

  static parseUptime(raw: string): string {
    const idx: number = raw.indexOf('up ');
    if (idx < 0) {
      return '';
    }
    const rest: string = raw.substring(idx + 3);
    if (rest.includes('up ')) {
      return '';
    }
    const segments: string[] = rest.split(', ');
    const first: string = segments.length > 0 ? segments[0].trim() : '';
    if (first.length === 0) {
      return '';
    }
    if (first.includes('day')) {
      if (segments.length > 1) {
        const timePart: string = segments[1].trim();
        if (ServerStatusService.isUptimeRemainder(timePart)) {
          return first + ', ' + timePart;
        }
      }
      return first;
    }
    return first;
  }

  private static isUptimeRemainder(part: string): boolean {
    if (part.includes(':')) {
      return !part.includes('user') && !part.includes('load');
    }
    const sp: number = part.indexOf(' ');
    if (sp <= 0) {
      return false;
    }
    const count: string = part.substring(0, sp);
    if (!ServerStatusService.allDigits(count)) {
      return false;
    }
    const unit: string = part.substring(sp + 1).trim();
    return unit === 'min' || unit === 'mins' || unit === 'hr' || unit === 'hrs' || unit === 'sec' || unit === 'secs';
  }

  private static allDigits(s: string): boolean {
    if (s.length === 0) {
      return false;
    }
    for (let i = 0; i < s.length; i++) {
      const c: number = s.charCodeAt(i);
      if (c < 48 || c > 57) {
        return false;
      }
    }
    return true;
  }

  static uptimeToSeconds(formatted: string): number {
    if (formatted.length === 0) {
      return -1;
    }
    let total: number = 0;
    let rest: string = formatted;
    const dayIdx: number = rest.indexOf('day');
    if (dayIdx > 0) {
      const days: number = parseInt(rest.substring(0, dayIdx).trim(), 10);
      if (Number.isNaN(days)) {
        return -1;
      }
      total += days * 86400;
      const comma: number = rest.indexOf(',');
      rest = comma >= 0 ? rest.substring(comma + 1).trim() : '';
    }
    if (rest.length > 0) {
      if (rest.includes(':')) {
        const parts: string[] = rest.split(':');
        if (parts.length === 2) {
          const h: number = parseInt(parts[0], 10);
          const m: number = parseInt(parts[1], 10);
          if (!Number.isNaN(h) && !Number.isNaN(m)) {
            return total + h * 3600 + m * 60;
          }
        }
        return -1;
      }
      const sp: number = rest.indexOf(' ');
      if (sp > 0) {
        const n: number = parseInt(rest.substring(0, sp).trim(), 10);
        const unit: string = rest.substring(sp + 1).trim();
        if (Number.isNaN(n)) {
          return -1;
        }
        if (unit.startsWith('min')) {
          return total + n * 60;
        }
        if (unit.startsWith('hr')) {
          return total + n * 3600;
        }
        if (unit.startsWith('sec')) {
          return total + n;
        }
        if (unit.startsWith('day')) {
          return total + n * 86400;
        }
      }
    }
    return total > 0 ? total : -1;
  }

  static uptimeSecondsOf(serverId: number): number {
    const snap: ServerStatusSnapshot | null = ServerStatusService.cached(serverId);
    if (snap === null || snap.uptime.length === 0) {
      return -1;
    }
    return ServerStatusService.uptimeToSeconds(snap.uptime);
  }

  static pickPublicIp(ips: string[]): string {
    for (const raw of ips) {
      const ip: string = raw.trim();
      if (ip.length > 0 && ServerStatusService.isPublicIp(ip)) {
        return ip;
      }
    }
    return '';
  }

  private static isPublicIp(ip: string): boolean {
    const lower: string = ip.toLowerCase();
    if (lower.includes(':')) {
      if (lower === '::1' || lower === '::' || lower.startsWith('fe80:') ||
        lower.startsWith('fc') || lower.startsWith('fd')) {
        return false;
      }
      return true;
    }
    const parts: string[] = lower.split('.');
    if (parts.length !== 4) {
      return false;
    }
    const nums: number[] = [];
    for (const part of parts) {
      if (part.length === 0 || part.length > 3) {
        return false;
      }
      for (let i = 0; i < part.length; i++) {
        const c: number = part.charCodeAt(i);
        if (c < 48 || c > 57) {
          return false;
        }
      }
      const n: number = Number(part);
      if (n > 255) {
        return false;
      }
      nums.push(n);
    }
    const a: number = nums[0];
    const b: number = nums[1];
    if (a === 0 || a === 10 || a === 127) {
      return false;
    }
    if (a === 172 && b >= 16 && b <= 31) {
      return false;
    }
    if (a === 192 && b === 168) {
      return false;
    }
    if (a === 169 && b === 254) {
      return false;
    }
    if (a === 100 && b >= 64 && b <= 127) {
      return false;
    }
    return true;
  }

  private static merge(serverId: number, snap: ServerStatusSnapshot): void {
    const prev = ServerStatusService.cache.get(serverId);
    if (prev !== undefined) {
      if (!snap.hasCpu && prev.hasCpu) {
        snap.cpu = prev.cpu;
        snap.cpuUser = prev.cpuUser;
        snap.cpuSys = prev.cpuSys;
        snap.cpuIdle = prev.cpuIdle;
        snap.cpuIo = prev.cpuIo;
        snap.hasCpu = true;
      }
      if (!snap.hasMem && prev.hasMem) {
        snap.mem = prev.mem;
        snap.memTotalKb = prev.memTotalKb;
        snap.memAvailableKb = prev.memAvailableKb;
        snap.hasMem = true;
      }
      if (!snap.hasSwap && prev.hasSwap) {
        snap.swap = prev.swap;
        snap.swapTotalKb = prev.swapTotalKb;
        snap.hasSwap = true;
      }
      if (!snap.hasDisk && prev.hasDisk) {
        snap.disk = prev.disk;
        snap.diskTotalKb = prev.diskTotalKb;
        snap.diskUsedKb = prev.diskUsedKb;
        snap.hasDisk = true;
      }
      if (!snap.hasNet && prev.hasNet) {
        snap.netIn = prev.netIn;
        snap.netOut = prev.netOut;
        snap.traffic = prev.traffic;
        snap.netRx = prev.netRx;
        snap.netTx = prev.netTx;
        snap.hasNet = true;
      }
      if (!snap.hasSys && prev.hasSys) {
        snap.hostName = prev.hostName;
        snap.osInfo = prev.osInfo;
        snap.uptime = prev.uptime;
        snap.hasSys = true;
      }
      if (snap.ips.length === 0 && prev.ips.length > 0) {
        snap.ips = prev.ips;
      }
      if (prev.cpuModel.length > 0 && snap.cpuModel.length === 0) {
        snap.cpuModel = prev.cpuModel;
      }
      if (prev.cpuCores > 0 && snap.cpuCores === 0) {
        snap.cpuCores = prev.cpuCores;
      }
      if (prev.diskRead > 0 && snap.diskRead === 0) {
        snap.diskRead = prev.diskRead;
        snap.diskWrite = prev.diskWrite;
      }
      if (!snap.online && (prev.hasCpu || prev.hasMem || prev.hasDisk || prev.hasNet)) {
        snap.online = true;
        snap.updatedAt = prev.updatedAt;
        snap.latencyMs = prev.latencyMs;
      }
    }
    snap.hasMetrics = snap.hasCpu || snap.hasMem || snap.hasSwap || snap.hasDisk || snap.hasNet;
    ServerStatusService.cache.set(serverId, snap);
    if (snap.hasMetrics) {
      let list = ServerStatusService.histories.get(serverId);
      if (list === undefined) {
        list = [];
        ServerStatusService.histories.set(serverId, list);
      }
      if (list.length === 0 || list[list.length - 1].updatedAt !== snap.updatedAt) {
        list.push(snap);
      }
      const keepFrom: number = Date.now() - 30 * 24 * 60 * 60 * 1000;
      while (list.length > 0 && list[0].updatedAt < keepFrom) {
        list.shift();
      }
      if (list.length > 6000) {
        list.splice(0, list.length - 6000);
      }
    }
  }

  private static readonly CMD: string =
    "echo '#CPU'; grep '^cpu ' /proc/stat; grep '^cpu[0-9]' /proc/stat; " +
      "echo '#MEM'; cat /proc/meminfo | head -n 20; " +
      "echo '#DF'; df -k / 2>/dev/null | tail -n 1; grep -m1 'model name' /proc/cpuinfo 2>/dev/null; " +
      "echo '#NET'; cat /proc/net/dev 2>/dev/null; " +
      "echo '#DISK'; cat /proc/diskstats 2>/dev/null; " +
      "echo '#SYS'; hostname 2>/dev/null; uname -srm 2>/dev/null; uptime 2>/dev/null; hostname -I 2>/dev/null; " +
      "echo '#HW'; nproc 2>/dev/null";

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve();
      }, ms);
    });
  }

  private static async waitReq(req: number, timeoutMs: number): Promise<number> {
    const deadline: number = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const st: number = nativeSsh.asyncState(req);
      if (st !== 0) {
        return st;
      }
      await ServerStatusService.sleep(80);
    }
    return -1;
  }

  private static async openOnce(host: string, port: number, user: string, cred: string): Promise<number> {
    try {
      const req: number = nativeSsh.openAsync(host, port, user, cred);
      if (req >= 0) {
        const st: number = await ServerStatusService.waitReq(req, 8000);
        if (st === 1) {
          return nativeSsh.asyncSid(req);
        }
        hilog.error(0x0000, 'sbStatus', 'open failed host=%{public}s st=%{public}d err=%{public}s',
          host, st, nativeSsh.asyncError(req));
      }
    } catch (err) {
      hilog.error(0x0000, 'sbStatus', 'open threw host=%{public}s', host);
    }
    return -1;
  }

  private static async ensureSession(server: ServerInfo, cred: string): Promise<number> {
    const cached: number | undefined = ServerStatusService.sessions.get(server.id);
    if (cached !== undefined && cached >= 0) {
      return cached;
    }
    let sid: number = await ServerStatusService.openOnce(server.ip.trim(), server.port, server.user, cred);
    if (sid < 0) {
      const alt: SshDest | null = SshDest.parse(server.altUrl ?? '');
      if (alt !== null) {
        const altUser: string = alt.user.length > 0 ? alt.user : server.user;
        hilog.info(0x0000, 'sbStatus', 'retry with alt %{public}s:%{public}d', alt.host, alt.port);
        sid = await ServerStatusService.openOnce(alt.host, alt.port, altUser, cred);
      }
    }
    if (sid >= 0) {
      ServerStatusService.sessions.set(server.id, sid);
    }
    return sid;
  }

  private static dropSession(serverId: number): void {
    const sid: number | undefined = ServerStatusService.sessions.get(serverId);
    if (sid !== undefined && sid >= 0) {
      try {
        nativeSsh.sessionClose(sid);
      } catch (err) {
      }
    }
    ServerStatusService.sessions.delete(serverId);
  }

  static closeSession(serverId: number): void {
    ServerStatusService.dropSession(serverId);
  }

  static async refresh(server: ServerInfo): Promise<ServerStatusSnapshot> {
    const snap = new ServerStatusSnapshot();
    const cred: string = await SshAuth.credential(server);
    if (cred.length === 0) {
      return snap;
    }
    const hadSession: boolean = ServerStatusService.sessions.has(server.id);
    const connectStart: number = Date.now();
    let sid: number = await ServerStatusService.ensureSession(server, cred);
    if (sid < 0) {
      return snap;
    }
    if (!hadSession) {
      snap.connectMs = Date.now() - connectStart;
    }
    let execStart: number = Date.now();
    let out: string = await ServerStatusService.execOn(sid, server.envs ?? {});
    if (out.length === 0) {
      ServerStatusService.dropSession(server.id);
      const reconnectStart: number = Date.now();
      sid = await ServerStatusService.ensureSession(server, cred);
      if (sid < 0) {
        return snap;
      }
      snap.connectMs = Date.now() - reconnectStart;
      execStart = Date.now();
      out = await ServerStatusService.execOn(sid, server.envs ?? {});
      if (out.length === 0) {
        ServerStatusService.dropSession(server.id);
        return snap;
      }
    }
    snap.online = true;
    snap.updatedAt = Date.now();
    snap.latencyMs = snap.updatedAt - execStart;
    ServerStatusService.parse(server.ip, out, snap);
    ServerStatusService.merge(server.id, snap);
    return snap;
  }

  private static buildEnvPrefix(envs: Record<string, string>): string {
    const keys: string[] = Object.keys(envs);
    if (keys.length === 0) {
      return '';
    }
    let prefix: string = '';
    for (const k of keys) {
      const v: string = envs[k].replace(/'/g, "'\\''");
      prefix += "export " + k + "='" + v + "'; ";
    }
    return prefix;
  }

  private static async execOn(sid: number, envs: Record<string, string>): Promise<string> {
    try {
      const cmd: string = ServerStatusService.buildEnvPrefix(envs) + ServerStatusService.CMD;
      const req: number = nativeSsh.execAsync(sid, cmd);
      if (req < 0) {
        hilog.error(0x0000, 'sbStatus', 'execAsync rejected sid=%{public}d', sid);
        return '';
      }
      const st: number = await ServerStatusService.waitReq(req, 8000);
      if (st !== 1) {
        hilog.error(0x0000, 'sbStatus',
          'exec failed sid=%{public}d st=%{public}d err=%{public}s',
          sid, st, nativeSsh.asyncError(req));
        return '';
      }
      return nativeSsh.asyncResult(req);
    } catch (err) {
      hilog.error(0x0000, 'sbStatus', 'exec threw sid=%{public}d', sid);
      return '';
    }
  }

  private static parse(host: string, out: string, snap: ServerStatusSnapshot): void {
    const lines: string[] = out.split('\n');
    const cpuLines: string[] = [];
    const perCpuLines: string[] = [];
    let memTotal = 0;
    let memUsed = 0;
    let memAvailable = -1;
    let disk = -1;
    let netTotal = -1;
    let swapTotal = 0;
    let swapFree = -1;
    let memFreeSum = 0;
    let diskReadTotal = -1;
    let diskWriteTotal = -1;
    let sysLine = 0;
    let section: string = '';
    for (const raw of lines) {
      const line: string = raw.trim();
      if (line.startsWith('#')) {
        section = line;
        continue;
      }
      if (line.length === 0) {
        continue;
      }
      if (section.length === 0) {
        section = '#CPU';
      }
      if (section === '#SYS') {
        if (sysLine === 0) {
          snap.hostName = line;
        } else if (sysLine === 1) {
          snap.osInfo = line;
        } else if (sysLine === 2) {
          snap.uptime = ServerStatusService.parseUptime(line);
        } else if (sysLine === 3) {
          const tokens: string[] = line.split(/\s+/);
          for (const token of tokens) {
            let ip: string = token.trim();
            const pct: number = ip.indexOf('%');
            if (pct >= 0) {
              ip = ip.substring(0, pct);
            }
            if (ip.length > 0 && snap.ips.indexOf(ip) < 0) {
              snap.ips.push(ip);
            }
          }
        }
        sysLine++;
        continue;
      }
      if (section === '#HW') {
        const cores = Number(line);
        if (!Number.isNaN(cores) && cores > 0) {
          snap.cpuCores = cores;
        }
        continue;
      }
      if (line.startsWith('cpu ')) {
        cpuLines.push(line);
        continue;
      }
      if (line.startsWith('cpu') && line.length > 3 && line.charCodeAt(3) >= 48 && line.charCodeAt(3) <= 57) {
        perCpuLines.push(line);
        continue;
      }
      if (line.startsWith('model name')) {
        const idxM: number = line.indexOf(':');
        if (idxM > 0) {
          snap.cpuModel = line.substring(idxM + 1).trim();
        }
        continue;
      }
      if (line.startsWith('SwapTotal:')) {
        swapTotal = Number(line.split(/\s+/)[1]);
        continue;
      }
      if (line.startsWith('SwapFree:')) {
        swapFree = Number(line.split(/\s+/)[1]);
        continue;
      }
      if (line.startsWith('MemTotal:')) {
        memTotal = Number(line.split(/\s+/)[1]);
        continue;
      }
      if (line.startsWith('MemAvailable:')) {
        memAvailable = Number(line.split(/\s+/)[1]);
        continue;
      }
      if (line.startsWith('MemFree:') || line.startsWith('Buffers:') || line.startsWith('Cached:')) {
        memFreeSum += Number(line.split(/\s+/)[1]);
        continue;
      }
      if (line.startsWith('Mem:')) {
        const parts: string[] = line.split(/\s+/);
        if (parts.length >= 4) {
          memTotal = Number(parts[1]);
          memUsed = Number(parts[2]);
        }
        continue;
      }
      if (diskReadTotal < 0 && line.indexOf(' ') > 0 && line.split(/\s+/).length >= 14 &&
        line.split(/\s+/)[0].match(/^\d+$/) !== null) {
        const f: string[] = line.split(/\s+/);
        const name: string = f[2];
        if (!name.startsWith('loop') && !name.startsWith('ram') && !name.startsWith('sr')) {
          diskReadTotal = (diskReadTotal < 0 ? 0 : diskReadTotal) + Number(f[5]) * 512;
          diskWriteTotal = (diskWriteTotal < 0 ? 0 : diskWriteTotal) + Number(f[9]) * 512;
        }
        continue;
      }
      if (disk < 0 && line.indexOf('%') >= 0 && line.split(/\s+/).length >= 5) {
        const m = line.match(/(\d+)%/);
        if (m !== null) {
          disk = Number(m[1]);
        }
        const cols: string[] = line.split(/\s+/);
        if (cols.length >= 3) {
          snap.diskTotalKb = Number(cols[1]);
          snap.diskUsedKb = Number(cols[2]);
        }
        continue;
      }
      if (line.indexOf(':') > 0 && line.indexOf('|') < 0) {
        const idx: number = line.indexOf(':');
        const iface: string = line.substring(0, idx).trim();
        if (iface === 'lo' || iface.length === 0) {
          continue;
        }
        const nums: string[] = line.substring(idx + 1).trim().split(/\s+/);
        if (nums.length >= 9) {
          const rx = Number(nums[0]);
          const tx = Number(nums[8]);
          if (!Number.isNaN(rx) && !Number.isNaN(tx)) {
            netTotal = (netTotal < 0 ? 0 : netTotal) + rx + tx;
            snap.netRx += rx;
            snap.netTx += tx;
          }
        }
      }
    }

    if (cpuLines.length >= 1) {
      const cur = ServerStatusService.cpuTimes(cpuLines[0]);
      const prev: CpuTimes | undefined = ServerStatusService.lastCpuTimes.get(host);
      if (prev !== undefined && cur.total > prev.total) {
        const dt = cur.total - prev.total;
        const di = cur.idle - prev.idle + (cur.iowait - prev.iowait);
        snap.cpu = Math.max(0, Math.min(100, (1 - di / dt) * 100));
        snap.cpuIdle = Math.max(0, Math.min(100, (cur.idle - prev.idle) / dt * 100));
        snap.cpuIo = Math.max(0, Math.min(100, (cur.iowait - prev.iowait) / dt * 100));
        const userTicks: number = (cur.user - prev.user);
        const sysTicks: number = (cur.system - prev.system) + (cur.irq - prev.irq) + (cur.softirq - prev.softirq);
        snap.cpuUser = Math.max(0, Math.min(100, userTicks / dt * 100));
        snap.cpuSys = Math.max(0, Math.min(100, sysTicks / dt * 100));
        snap.hasCpu = true;
        snap.hasMetrics = true;
      }
      ServerStatusService.lastCpuTimes.set(host, cur);
    }
    if (perCpuLines.length >= 1) {
      const curList: CpuTimes[] = [];
      for (const line of perCpuLines) {
        curList.push(ServerStatusService.cpuTimes(line));
      }
      const prevList: CpuTimes[] | undefined = ServerStatusService.lastPerCpuTimes.get(host);
      if (prevList !== undefined && prevList.length === curList.length) {
        for (let i = 0; i < curList.length; i++) {
          const dt = curList[i].total - prevList[i].total;
          const di = curList[i].idle - prevList[i].idle + (curList[i].iowait - prevList[i].iowait);
          if (dt > 0) {
            snap.perCpu.push(Math.max(0, Math.min(100, (1 - di / dt) * 100)));
          } else {
            snap.perCpu.push(0);
          }
        }
      }
      ServerStatusService.lastPerCpuTimes.set(host, curList);
      if (snap.perCpu.length > 0 && snap.cpuCores === 0) {
        snap.cpuCores = snap.perCpu.length;
      }
    }
    snap.memTotalKb = memTotal;
    snap.memAvailableKb = memAvailable >= 0 ? memAvailable : memFreeSum;
    snap.swapTotalKb = swapTotal;
    if (memTotal > 0) {
      const available: number = memAvailable >= 0 ? memAvailable : (memFreeSum > 0 ? memFreeSum : memTotal - memUsed);
      const used = memTotal - available;
      snap.mem = Math.max(0, Math.min(100, used / memTotal * 100));
      snap.hasMem = true;
      snap.hasMetrics = true;
    }
    if (swapTotal > 0 && swapFree >= 0) {
      snap.swap = Math.max(0, Math.min(100, (swapTotal - swapFree) / swapTotal * 100));
      snap.hasSwap = true;
      snap.hasMetrics = true;
    }
    if (disk >= 0) {
      snap.disk = disk;
      snap.hasDisk = true;
      snap.hasMetrics = true;
    }
    if (snap.hostName.length > 0 || snap.osInfo.length > 0 || snap.uptime.length > 0) {
      snap.hasSys = true;
    }
    if (diskReadTotal >= 0) {
      const nowD: number = Date.now();
      const prevR: number | undefined = ServerStatusService.lastDiskRead.get(host);
      const prevW: number | undefined = ServerStatusService.lastDiskWrite.get(host);
      const prevT: number | undefined = ServerStatusService.lastDiskTime.get(host);
      if (prevR !== undefined && prevW !== undefined && prevT !== undefined &&
        nowD > prevT && diskReadTotal >= prevR && diskWriteTotal >= prevW) {
        const sec: number = (nowD - prevT) / 1000;
        snap.diskRead = (diskReadTotal - prevR) / sec;
        snap.diskWrite = (diskWriteTotal - prevW) / sec;
      }
      ServerStatusService.lastDiskRead.set(host, diskReadTotal);
      ServerStatusService.lastDiskWrite.set(host, diskWriteTotal);
      ServerStatusService.lastDiskTime.set(host, nowD);
    }
    if (netTotal >= 0) {
      snap.hasNet = true;
      snap.traffic = netTotal;
      const now: number = Date.now();
      const prev: number | undefined = ServerStatusService.lastNet.get(host);
      const prevTime: number | undefined = ServerStatusService.lastNetTime.get(host);
      if (prev !== undefined && prevTime !== undefined && now > prevTime && netTotal >= prev) {
        snap.netIn = (netTotal - prev) * 1000 / (now - prevTime);
      }
      ServerStatusService.lastNet.set(host, netTotal);
      ServerStatusService.lastNetTime.set(host, now);
    }
  }

  private static cpuTimes(line: string): CpuTimes {
    const nums: string[] = line.split(/\s+/);
    let total = 0;
    for (let i = 1; i < nums.length; i++) {
      total += Number(nums[i]);
    }
    const n = (i: number): number => nums.length > i ? Number(nums[i]) : 0;
    return {
      total: total,
      idle: n(4),
      iowait: n(5),
      user: n(1),
      system: n(3),
      irq: n(6),
      softirq: n(7)
    } as CpuTimes;
  }

  static async ping(server: ServerInfo): Promise<number> {
    const cred: string = await SshAuth.credential(server);
    if (cred.length === 0) {
      return -1;
    }
    const sid: number = await ServerStatusService.ensureSession(server, cred);
    if (sid < 0) {
      return -1;
    }
    const start: number = Date.now();
    const out: string = await ServerStatusService.execCommandOn(sid, 'echo sb');
    if (out.length === 0) {
      return -1;
    }
    return Date.now() - start;
  }

  static async runCommand(server: ServerInfo, command: string): Promise<string> {
    const cred: string = await SshAuth.credential(server);
    if (cred.length === 0) {
      return '';
    }
    const sid: number = await ServerStatusService.ensureSession(server, cred);
    if (sid < 0) {
      return '';
    }
    return ServerStatusService.execCommandOn(sid, command);
  }

  static async acquireSession(server: ServerInfo): Promise<number> {
    const cred: string = await SshAuth.credential(server);
    if (cred.length === 0) {
      return -1;
    }
    return ServerStatusService.ensureSession(server, cred);
  }

  private static async execCommandOn(sid: number, command: string): Promise<string> {
    try {
      const req: number = nativeSsh.execAsync(sid, command);
      if (req < 0) {
        return '';
      }
      const st: number = await ServerStatusService.waitReq(req, 15000);
      if (st !== 1) {
        return '';
      }
      return nativeSsh.asyncResult(req);
    } catch (err) {
      return '';
    }
  }

  static async threads(server: ServerInfo): Promise<ThreadInfo[]> {
    const out: string = await ServerStatusService.runCommand(server,
      "ps -eLo tid=,comm=,pcpu=,pmem= --sort=-pcpu 2>/dev/null | head -n 30; " +
        "if [ $? -ne 0 ]; then top -H -b -n 1 2>/dev/null | tail -n +8 | head -n 30; fi");
    const list: ThreadInfo[] = [];
    for (const raw of out.split('\n')) {
      const line: string = raw.trim();
      if (line.length === 0) {
        continue;
      }
      const parts: string[] = line.split(/\s+/);
      if (parts.length < 3) {
        continue;
      }
      const t = new ThreadInfo();
      t.tid = parts[0];
      t.command = parts[1];
      const cpu = Number(parts[2]);
      t.cpu = Number.isNaN(cpu) ? 0 : cpu;
      if (parts.length >= 4) {
        const mem = Number(parts[3]);
        t.mem = Number.isNaN(mem) ? 0 : mem;
      }
      if (!Number.isNaN(Number(t.tid))) {
        list.push(t);
      }
    }
    return list;
  }

  static formatRate(bytes: number): string {
    if (bytes < 1024) {
      return bytes.toFixed(0) + ' B/s';
    }
    const kb: number = bytes / 1024;
    if (kb < 1024) {
      return kb.toFixed(1) + ' KB/s';
    }
    return (kb / 1024).toFixed(1) + ' MB/s';
  }
}
