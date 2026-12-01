import { ENV_LINE, shellQuote } from './FwLogic';

export const LSBLK_COMMAND: string =
  'lsblk -J -b -o NAME,PATH,TYPE,SIZE,MODEL,SERIAL,ROTA,TRAN,RM,RO,PARTTYPE,FSTYPE,LABEL,UUID,MOUNTPOINTS,FSSIZE,FSAVAIL,FSUSED';
export const TOOLS_COMMAND: string =
  'for t in mdadm zpool smartctl mkfs.ext4 mkfs.xfs mkfs.btrfs sfdisk wipefs cryptsetup; do command -v $t >/dev/null 2>&1 && echo $t; done; true';
export const ZPOOL_LIST_COMMAND: string = 'zpool list -Hp -o name,size,alloc,free,health';
export const ZPOOL_STATUS_COMMAND: string = 'zpool status -P';
export const HEALTH_COMMAND: string =
  'command -v smartctl >/dev/null || exit 0; S=; [ "$(id -u)" = 0 ] || S="sudo -n"; ' +
  'for d in $(lsblk -dn -o PATH,TYPE | awk \'{ $2 == "disk" && $1 !~ /zram/ { print $1 } }\'); do ' +
  'echo "### $d"; $S smartctl -n standby -a -j "$d"; done; true';

const SETTLE: string = '{ partprobe 2>/dev/null; udevadm trigger --action=change --subsystem-match=block; udevadm settle; }';
const MDADM_CONF: string = 'conf=/etc/mdadm/mdadm.conf; [ -d /etc/mdadm ] || conf=/etc/mdadm.conf';

const SYSTEM_PART_TYPES: string[] = [
  'c12a7328-f81f-11d2-ba4b-00a0c93ec93b',
  '21686148-6449-6e6f-744e-656564454649',
  'e3c9e316-0b5c-4db8-817d-f92df00215ae',
  'de94bba4-06d1-4d40-a16a-bfd50179d6ac',
  '0xef',
  '0xee'
];
const SYSTEM_DIRS: string[] = [
  '/', '/bin', '/boot', '/dev', '/etc', '/home', '/lib', '/lib32', '/lib64', '/opt', '/proc', '/root', '/run',
  '/sbin', '/srv', '/sys', '/tmp', '/usr', '/var'
];
const SYSTEM_TREES: string[] = [
  '/bin/', '/boot/', '/dev/', '/etc/', '/lib/', '/lib32/', '/lib64/', '/proc/', '/run/', '/sbin/', '/sys/', '/usr/'
];
const REMOVABLE_MEDIA: string = '/run/media/';

export const FILESYSTEMS: string[] = ['ext4', 'xfs', 'btrfs'];
export const RAID_LEVELS: number[] = [0, 1, 5, 6, 10];
export const POOL_LAYOUTS: string[] = ['stripe', 'mirror', 'raidz1', 'raidz2', 'raidz3'];
const RAID_ACTIONS: string[] = ['resync', 'recovery', 'check', 'reshape', 'repair'];
const ZPOOL_SECTIONS: string[] = ['spares', 'logs', 'cache', 'special', 'dedup'];

export function raidMinimum(level: number): number {
  if (level === 5) {
    return 3;
  }
  if (level === 6 || level === 10) {
    return 4;
  }
  return 2;
}

export function poolMinimum(layout: string): number {
  if (layout === 'stripe') {
    return 1;
  }
  if (layout === 'mirror') {
    return 2;
  }
  if (layout === 'raidz1') {
    return 3;
  }
  if (layout === 'raidz2') {
    return 4;
  }
  return 5;
}

export function raidGrowable(level: string | null): boolean {
  return level === 'raid1' || level === 'raid5' || level === 'raid6';
}

export function passphraseOk(p: string): boolean {
  if (p.length < 8 || p.length > 512) {
    return false;
  }
  return p.indexOf('\n') < 0 && p.indexOf('\r') < 0 && p.indexOf('\0') < 0;
}

interface LsblkNodeRaw {
  name?: string;
  path?: string;
  type?: string;
  size?: number | string | null;
  model?: string | null;
  serial?: string | null;
  rota?: boolean | string | number | null;
  tran?: string | null;
  rm?: boolean | string | number | null;
  ro?: boolean | string | number | null;
  parttype?: string | null;
  fstype?: string | null;
  label?: string | null;
  uuid?: string | null;
  mountpoints?: (string | null)[] | null;
  mountpoint?: string | null;
  fssize?: number | string | null;
  fsavail?: number | string | null;
  fsused?: number | string | null;
  children?: LsblkNodeRaw[] | null;
}

interface LsblkRaw {
  blockdevices?: LsblkNodeRaw[] | null;
}

export class BlockDevice {
  name: string = '';
  path: string = '';
  kind: string = '';
  size: number = 0;
  model: string | null = null;
  serial: string | null = null;
  rotational: boolean = false;
  transport: string | null = null;
  removable: boolean = false;
  read_only: boolean = false;
  part_type: string | null = null;
  fstype: string | null = null;
  label: string | null = null;
  uuid: string | null = null;
  mountpoints: string[] = [];
  mounted: boolean = false;
  mountable: boolean = false;
  expandable: boolean = false;
  fs_size: number | null = null;
  available: number | null = null;
  used: number | null = null;
  children: BlockDevice[] = [];

  walk(): BlockDevice[] {
    const out: BlockDevice[] = [this];
    for (const c of this.children) {
      const sub: BlockDevice[] = c.walk();
      for (const s of sub) {
        out.push(s);
      }
    }
    return out;
  }
}

export function isMemberFs(fsType: string): boolean {
  return fsType === 'LVM2_member' || fsType === 'linux_raid_member' || fsType === 'crypto_LUKS' ||
    fsType === 'zfs_member' || fsType === 'ceph_bluestore' || fsType === 'bcache' || fsType === 'drbd';
}

export function fsGrowable(dev: BlockDevice): boolean {
  if (dev.fstype !== 'ext2' && dev.fstype !== 'ext3' && dev.fstype !== 'ext4' &&
    dev.fstype !== 'xfs' && dev.fstype !== 'btrfs') {
    return false;
  }
  for (const m of dev.mountpoints) {
    if (m.startsWith('/')) {
      return true;
    }
  }
  return false;
}

export function systemMounted(dev: BlockDevice): boolean {
  for (const m of dev.mountpoints) {
    if (m !== '[SWAP]' && !mountpointOk(m)) {
      return true;
    }
  }
  return false;
}

export function findDevice(devices: BlockDevice[], path: string): BlockDevice | null {
  for (const d of devices) {
    const all: BlockDevice[] = d.walk();
    for (const x of all) {
      if (x.path === path) {
        return x;
      }
    }
  }
  return null;
}

export class Held {
  md_members: string[] = [];
  pool_devices: string[] = [];
}

export function overlappingPaths(devices: BlockDevice[], paths: string[]): boolean {
  for (const p of paths) {
    const d: BlockDevice | null = findDevice(devices, p);
    if (d === null) {
      continue;
    }
    const below: BlockDevice[] = d.walk();
    for (let i = 1; i < below.length; i++) {
      if (paths.indexOf(below[i].path) >= 0) {
        return true;
      }
    }
  }
  return false;
}

export function unmountRefusal(devices: BlockDevice[], mountpoint: string): string | null {
  let mp: string = mountpoint;
  while (mp.length > 1 && mp.endsWith('/')) {
    mp = mp.substring(0, mp.length - 1);
  }
  if (mp.length === 0) {
    mp = '/';
  }
  for (const d of devices) {
    const all: BlockDevice[] = d.walk();
    for (const x of all) {
      for (const m of x.mountpoints) {
        if (m === mp) {
          return systemMounted(x) ? 'systemMount' : null;
        }
      }
    }
  }
  return 'notMounted';
}

export function inUse(devices: BlockDevice[], path: string, held: Held): string | null {
  const dev: BlockDevice | null = findDevice(devices, path);
  if (dev === null) {
    return 'notFound';
  }
  if (dev.read_only) {
    return 'readOnly';
  }
  const all: BlockDevice[] = dev.walk();
  for (const d of all) {
    if (d.mountpoints.indexOf('[SWAP]') >= 0) {
      return 'swap';
    }
    if (d.mountpoints.length > 0) {
      return 'mounted';
    }
    if (held.md_members.indexOf(d.name) >= 0) {
      return 'raidMember';
    }
    if (held.pool_devices.indexOf(d.path) >= 0) {
      return 'poolMember';
    }
    if (d.part_type !== null && SYSTEM_PART_TYPES.indexOf(d.part_type) >= 0) {
      return 'systemPartition';
    }
    if (d.fstype === 'LVM2_member') {
      return 'lvmMember';
    }
    if (d.path !== dev.path && d.kind !== 'part') {
      return 'holdsVolume';
    }
  }
  return null;
}

export function growablePartition(devices: BlockDevice[], path: string): boolean {
  for (const disk of devices) {
    if (disk.kind === 'rom' || disk.size <= 0) {
      continue;
    }
    const parts: BlockDevice[] = [];
    for (const c of disk.children) {
      if (c.kind === 'part') {
        parts.push(c);
      }
    }
    if (parts.length === 0) {
      continue;
    }
    const last: BlockDevice = parts[parts.length - 1];
    if (last.path !== path) {
      continue;
    }
    let used: number = 0;
    for (const p of parts) {
      used += p.size;
    }
    const room: number = disk.size - used > 0 ? disk.size - used : 0;
    const min: number = Math.max(Math.floor(disk.size / 100), 64 << 20);
    if (room > min) {
      return true;
    }
  }
  return false;
}

function textOrNull(v: string | null | undefined): string | null {
  if (v === null || v === undefined) {
    return null;
  }
  const t: string = v.trim();
  return t.length > 0 ? t : null;
}

function numOrNull(v: number | string | null | undefined): number | null {
  if (typeof v === 'number') {
    return isNaN(v) ? null : Math.floor(v);
  }
  if (typeof v === 'string') {
    const n: number = Number(v.trim());
    return isNaN(n) ? null : Math.floor(n);
  }
  return null;
}

function flagOf(v: boolean | string | number | null | undefined): boolean {
  if (typeof v === 'boolean') {
    return v;
  }
  if (typeof v === 'number') {
    return v === 1;
  }
  if (typeof v === 'string') {
    return v.trim() === '1';
  }
  return false;
}

function lsblkDevice(v: LsblkNodeRaw): BlockDevice | null {
  if (v.name === undefined || v.name === null) {
    return null;
  }
  const name: string = v.name;
  const mountpoints: string[] = [];
  if (v.mountpoints !== undefined && v.mountpoints !== null) {
    for (const m of v.mountpoints) {
      const t: string | null = textOrNull(m);
      if (t !== null) {
        mountpoints.push(t);
      }
    }
  } else {
    const t: string | null = textOrNull(v.mountpoint);
    if (t !== null) {
      mountpoints.push(t);
    }
  }
  const fstype: string | null = textOrNull(v.fstype);
  let mounted: boolean = false;
  for (const m of mountpoints) {
    if (m.startsWith('/')) {
      mounted = true;
    }
  }
  const mountable: boolean = !mounted && fstype !== null && fstype !== 'swap' && !isMemberFs(fstype);
  const dev: BlockDevice = new BlockDevice();
  dev.path = textOrNull(v.path) ?? '/dev/' + name;
  dev.name = name;
  dev.kind = textOrNull(v.type) ?? '';
  dev.size = numOrNull(v.size) ?? 0;
  dev.model = textOrNull(v.model);
  dev.serial = textOrNull(v.serial);
  dev.rotational = flagOf(v.rota);
  dev.transport = textOrNull(v.tran);
  dev.removable = flagOf(v.rm);
  dev.read_only = flagOf(v.ro);
  const pt: string | null = textOrNull(v.parttype);
  dev.part_type = pt !== null ? pt.toLowerCase() : null;
  dev.fstype = fstype;
  dev.label = textOrNull(v.label);
  dev.uuid = textOrNull(v.uuid);
  dev.mountpoints = mountpoints;
  dev.mounted = mounted;
  dev.mountable = mountable;
  dev.expandable = false;
  dev.fs_size = numOrNull(v.fssize);
  dev.available = numOrNull(v.fsavail);
  dev.used = numOrNull(v.fsused);
  if (v.children !== undefined && v.children !== null) {
    for (const c of v.children) {
      const child: BlockDevice | null = lsblkDevice(c);
      if (child !== null) {
        dev.children.push(child);
      }
    }
  }
  if (fsGrowable(dev) && dev.fs_size !== null) {
    const slack: number = dev.size - dev.fs_size > 0 ? dev.size - dev.fs_size : 0;
    const min: number = Math.max(Math.floor(dev.size / 10), 256 << 20);
    dev.expandable = slack > min;
  }
  return dev;
}

export function parseLsblk(stdout: string): BlockDevice[] {
  let raw: LsblkRaw;
  try {
    raw = JSON.parse(stdout) as LsblkRaw;
  } catch (err) {
    return [];
  }
  const out: BlockDevice[] = [];
  if (raw.blockdevices !== undefined && raw.blockdevices !== null) {
    for (const n of raw.blockdevices) {
      const d: BlockDevice | null = lsblkDevice(n);
      if (d !== null) {
        out.push(d);
      }
    }
  }
  return out;
}

export class MdMember {
  name: string = '';
  faulty: boolean = false;
  spare: boolean = false;
}

export class MdSync {
  action: string = '';
  permille: number = 0;
  finish: string | null = null;
}

export class MdArray {
  name: string = '';
  state: string = '';
  level: string | null = null;
  members: MdMember[] = [];
  raid_disks: number | null = null;
  working_disks: number | null = null;
  sync: MdSync | null = null;
  growable: boolean = false;

  degraded(): boolean {
    return this.raid_disks !== null && this.working_disks !== null && this.working_disks < this.raid_disks;
  }
}

export function nextMd(taken: string[]): string {
  for (let i: number = 0; i < 1000; i++) {
    if (taken.indexOf('md' + i) < 0) {
      return 'md' + i;
    }
  }
  return 'md999';
}

export function parseMdstat(text: string): MdArray[] {
  const out: MdArray[] = [];
  for (const rawLine of text.split('\n')) {
    const line: string = rawLine.replace(/\r$/, '');
    const sep: number = line.indexOf(' : ');
    if (sep >= 0) {
      const name: string = line.substring(0, sep);
      if (name.startsWith('md') && name.indexOf(' ') < 0) {
        const rest: string = line.substring(sep + 3);
        const words: string[] = rest.split(/\s+/).filter((w: string) => w.length > 0);
        let state: string = words.length > 0 ? words[0] : '';
        let i: number = 1;
        if (words.length > 1 && words[1].startsWith('(')) {
          state = state + ' ' + words[1];
          i = 2;
        }
        let level: string | null = null;
        if (i < words.length && (words[i].startsWith('raid') || words[i] === 'linear')) {
          level = words[i];
          i += 1;
        }
        const members: MdMember[] = [];
        for (; i < words.length; i++) {
          const at: number = words[i].indexOf('[');
          if (at <= 0) {
            continue;
          }
          const m: MdMember = new MdMember();
          m.name = words[i].substring(0, at);
          m.faulty = words[i].endsWith('(F)');
          m.spare = words[i].endsWith('(S)');
          members.push(m);
        }
        const arr: MdArray = new MdArray();
        arr.name = name;
        arr.state = state;
        arr.level = level;
        arr.members = members;
        arr.growable = raidGrowable(level);
        out.push(arr);
        continue;
      }
    }
    if (out.length === 0) {
      continue;
    }
    const array: MdArray = out[out.length - 1];
    const trimmed: string = line.trim();
    for (const w of trimmed.split(/\s+/)) {
      if (w.startsWith('[') && w.indexOf('/') > 0 && w.endsWith(']')) {
        const inner: string = w.substring(1, w.length - 1);
        const slash: number = inner.indexOf('/');
        if (slash > 0) {
          const n: number = Number(inner.substring(0, slash));
          const wk: number = Number(inner.substring(slash + 1));
          if (!isNaN(n)) {
            array.raid_disks = n;
          }
          if (!isNaN(wk)) {
            array.working_disks = wk;
          }
        }
      }
    }
    for (const action of RAID_ACTIONS) {
      const marker: string = action + ' =';
      const at: number = trimmed.indexOf(marker);
      if (at >= 0) {
        const after: string = trimmed.substring(at + marker.length).trim();
        const pctEnd: number = after.indexOf('%');
        const pctStr: string = pctEnd > 0 ? after.substring(0, pctEnd).trim() : '';
        const percent: number = Number(pctStr);
        const s: MdSync = new MdSync();
        s.action = action;
        s.permille = isNaN(percent) ? 0 : Math.round(percent * 10);
        for (const w of after.split(/\s+/)) {
          if (w.startsWith('finish=')) {
            s.finish = w.substring('finish='.length);
          }
        }
        array.sync = s;
      }
    }
  }
  return out;
}

export class VdevActions {
  replace: boolean = false;
  attach: boolean = false;
  remove: boolean = false;
  online: boolean = false;
}

export class Vdev {
  name: string = '';
  state: string = '';
  depth: number = 0;
  errors: number = 0;
  section: string | null = null;
  actions: VdevActions = new VdevActions();
}

export class Pool {
  name: string = '';
  size: number = 0;
  allocated: number = 0;
  free: number = 0;
  health: string = '';
  scan: string | null = null;
  scanning: boolean = false;
  vdevs: Vdev[] = [];
}

export function vdevActions(vdevs: Vdev[], index: number): VdevActions {
  const acts: VdevActions = new VdevActions();
  if (index < 0 || index >= vdevs.length) {
    return acts;
  }
  const v: Vdev = vdevs[index];
  if (!v.name.startsWith('/')) {
    return acts;
  }
  acts.online = v.state === 'OFFLINE';
  if (v.section !== null) {
    acts.remove = v.section === 'spares' || v.section === 'cache';
    return acts;
  }
  let parent: Vdev | null = null;
  if (v.depth > 0) {
    for (let i: number = index - 1; i >= 0; i--) {
      const p: Vdev = vdevs[i];
      if (p.depth < v.depth && p.section === null) {
        parent = p;
        break;
      }
    }
  }
  acts.replace = true;
  acts.attach = v.depth === 0 || (parent !== null && parent.name.startsWith('mirror'));
  return acts;
}

export function parseZpoolList(stdout: string): Pool[] {
  const out: Pool[] = [];
  for (const rawLine of stdout.split('\n')) {
    const line: string = rawLine.replace(/\r$/, '');
    if (line.length === 0) {
      continue;
    }
    const f: string[] = line.split('\t');
    if (f.length < 5) {
      continue;
    }
    const p: Pool = new Pool();
    p.name = f[0];
    p.size = Number(f[1]) || 0;
    p.allocated = Number(f[2]) || 0;
    p.free = Number(f[3]) || 0;
    p.health = f[4];
    out.push(p);
  }
  return out;
}

export function mergeZpoolStatus(pools: Pool[], stdout: string): void {
  let current: number = -1;
  let inConfig: boolean = false;
  let baseIndent: number = 0;
  let section: string | null = null;
  for (const rawLine of stdout.split('\n')) {
    const line: string = rawLine.replace(/\r$/, '');
    const trimmed: string = line.trim();
    if (trimmed.startsWith('pool: ')) {
      const name: string = trimmed.substring('pool: '.length);
      current = -1;
      for (let i: number = 0; i < pools.length; i++) {
        if (pools[i].name === name) {
          current = i;
          break;
        }
      }
      inConfig = false;
      section = null;
      continue;
    }
    if (current < 0) {
      continue;
    }
    const pool: Pool = pools[current];
    if (trimmed.startsWith('scan: ')) {
      const scan: string = trimmed.substring('scan: '.length);
      pool.scanning = scan.indexOf(' in progress') >= 0;
      pool.scan = scan;
    } else if (trimmed.startsWith('NAME') && trimmed.indexOf('STATE') >= 0) {
      inConfig = true;
      baseIndent = line.length - line.trimStart().length;
    } else if (trimmed.startsWith('errors:') || (trimmed.length === 0 && inConfig && pool.vdevs.length > 0)) {
      inConfig = false;
    } else if (inConfig && trimmed.length > 0) {
      const indent: number = line.length - line.trimStart().length;
      const f: string[] = trimmed.split(/\s+/);
      if (f.length === 1 && indent === baseIndent && ZPOOL_SECTIONS.indexOf(f[0]) >= 0) {
        section = f[0];
        continue;
      }
      if (f.length < 2 || f[0] === pool.name) {
        continue;
      }
      const rel: number = indent - (baseIndent + 2);
      const relSafe: number = rel > 0 ? rel : 0;
      let errors: number = 0;
      for (let i: number = 2; i < 5 && i < f.length; i++) {
        const e: number = Number(f[i]);
        if (!isNaN(e)) {
          errors += e;
        }
      }
      const v: Vdev = new Vdev();
      v.name = f[0];
      v.state = f[1];
      v.depth = Math.floor(relSafe / 2);
      v.errors = errors;
      v.section = section;
      pool.vdevs.push(v);
    }
  }
  for (const pool of pools) {
    for (let i: number = 0; i < pool.vdevs.length; i++) {
      pool.vdevs[i].actions = vdevActions(pool.vdevs, i);
    }
  }
}

export class SelfTest {
  long: boolean = false;
  outcome: string = '';
  hours: number | null = null;
}

export class SmartAttribute {
  id: number | null = null;
  name: string = '';
  value: number | null = null;
  worst: number | null = null;
  thresh: number | null = null;
  raw: string = '';
  failing: boolean = false;
}

export class DiskHealth {
  device: string = '';
  supported: boolean = false;
  asleep: boolean = false;
  passed: boolean | null = null;
  temperature: number | null = null;
  power_on_hours: number | null = null;
  bad_sectors: number | null = null;
  testing: number | null = null;
  last_test: SelfTest | null = null;
  attributes: SmartAttribute[] = [];
  tests: SelfTest[] = [];
  verdict: string = 'unsupported';

  failingNow(): boolean {
    return this.passed === false || (this.last_test !== null && this.last_test.outcome === 'failed');
  }
}

interface SmartMsgRaw {
  string?: string;
}

interface SmartRawValue {
  value?: number | string;
  string?: string;
}

interface SmartAttrRaw {
  id?: number;
  name?: string;
  value?: number;
  worst?: number;
  thresh?: number;
  when_failed?: string;
  raw?: SmartRawValue | null;
}

interface IdValueRaw {
  value?: number;
}

interface AtaStatusRaw {
  value?: number;
  passed?: boolean;
}

interface AtaSelfTestEntryRaw {
  status?: AtaStatusRaw | null;
  type?: IdValueRaw | null;
  lifetime_hours?: number;
}

interface NvmeTestEntryRaw {
  self_test_result?: IdValueRaw | null;
  self_test_code?: IdValueRaw | null;
  power_on_hours?: number;
}

interface ScsiPowerTimeRaw {
  hours?: number;
}

interface ScsiSelfTestRaw {
  result?: IdValueRaw | null;
  remaining_percent?: number;
  code?: IdValueRaw | null;
  power_on_time?: ScsiPowerTimeRaw | null;
}

interface SmartCtlRaw {
  exit_status?: number;
  messages?: SmartMsgRaw[] | null;
}

interface SmartSupportRaw {
  available?: boolean;
}

interface SmartStatusRaw {
  passed?: boolean;
}

interface AtaAttrsRaw {
  table?: SmartAttrRaw[] | null;
}

interface AtaSelfTestStatusRaw {
  remaining_percent?: number;
}

interface AtaSelfTestRaw {
  status?: AtaSelfTestStatusRaw | null;
}

interface AtaDataRaw {
  self_test?: AtaSelfTestRaw | null;
}

interface AtaStdRaw {
  table?: AtaSelfTestEntryRaw[] | null;
}

interface AtaSelfTestLogRaw {
  standard?: AtaStdRaw | null;
}

interface NvmeSelfTestLogRaw {
  table?: NvmeTestEntryRaw[] | null;
  current_self_test_operation?: IdValueRaw | null;
  current_self_test_completion_percent?: number;
}

interface TempCurrentRaw {
  current?: number;
}

interface HoursRaw {
  hours?: number;
}

interface SmartJsonRaw {
  smartctl?: SmartCtlRaw | null;
  smart_support?: SmartSupportRaw | null;
  smart_status?: SmartStatusRaw | null;
  temperature?: TempCurrentRaw | null;
  power_on_time?: HoursRaw | null;
  ata_smart_attributes?: AtaAttrsRaw | null;
  ata_smart_data?: AtaDataRaw | null;
  ata_smart_self_test_log?: AtaSelfTestLogRaw | null;
  nvme_smart_health_information_log?: Record<string, number | number[] | string | null> | null;
  nvme_self_test_log?: NvmeSelfTestLogRaw | null;
  scsi_self_test_0?: ScsiSelfTestRaw | null;
  scsi_grown_defect_list?: number | null;
}

function optNum(v: number | undefined | null): number | null {
  return typeof v === 'number' && !isNaN(v) ? v : null;
}

function numAt(rec: Record<string, number | number[] | string | null> | null, key: string): number | null {
  if (rec === null) {
    return null;
  }
  const v: number | number[] | string | null = rec[key];
  return typeof v === 'number' && !isNaN(v) ? v : null;
}

function rawValueOf(attrs: SmartAttrRaw[] | null, id: number): number | null {
  if (attrs === null) {
    return null;
  }
  for (const a of attrs) {
    if (a.id === id && a.raw !== undefined && a.raw !== null && typeof a.raw.value === 'number') {
      return a.raw.value;
    }
  }
  return null;
}

function attributesOf(d: SmartJsonRaw): SmartAttribute[] {
  const out: SmartAttribute[] = [];
  const ataRoot = d.ata_smart_attributes;
  const table: SmartAttrRaw[] | null = ataRoot !== undefined && ataRoot !== null && ataRoot.table !== undefined && ataRoot.table !== null ? ataRoot.table : null;
  if (table !== null) {
    for (const a of table) {
      if (a.name === undefined || a.name === null) {
        continue;
      }
      const value: number | null = optNum(a.value);
      const thresh: number | null = optNum(a.thresh);
      const failedBefore: boolean = a.when_failed !== undefined && a.when_failed !== null &&
        a.when_failed.length > 0 && a.when_failed !== 'never';
      let raw: string = 'null';
      if (a.raw !== undefined && a.raw !== null) {
        if (a.raw.string !== undefined && a.raw.string !== null) {
          raw = a.raw.string;
        } else if (typeof a.raw.value === 'number') {
          raw = String(a.raw.value);
        } else if (typeof a.raw.value === 'string') {
          raw = a.raw.value;
        }
      }
      const sa: SmartAttribute = new SmartAttribute();
      sa.id = optNum(a.id);
      sa.name = a.name;
      sa.value = value;
      sa.worst = optNum(a.worst);
      sa.thresh = thresh;
      sa.raw = raw;
      sa.failing = failedBefore || (thresh !== null && thresh > 0 && value !== null && value <= thresh);
      out.push(sa);
    }
    return out;
  }
  const log: Record<string, number | number[] | string | null> | null =
    d.nvme_smart_health_information_log !== undefined && d.nvme_smart_health_information_log !== null ?
      d.nvme_smart_health_information_log : null;
  if (log === null) {
    return out;
  }
  const keys: string[] = Object.keys(log).sort();
  for (const k of keys) {
    if (k === 'nsid') {
      continue;
    }
    const v: number | number[] | string | null = log[k];
    let raw: string = '';
    if (typeof v === 'number') {
      raw = String(v);
    } else if (Array.isArray(v)) {
      raw = '[' + v.join(',') + ']';
    } else {
      continue;
    }
    const sa: SmartAttribute = new SmartAttribute();
    sa.id = null;
    sa.name = k;
    sa.raw = raw;
    sa.failing = (k === 'critical_warning' || k === 'media_errors') && typeof v === 'number' && v > 0;
    out.push(sa);
  }
  return out;
}

function testingOf(d: SmartJsonRaw): number | null {
  const ataRoot = d.ata_smart_data;
  const stRoot = ataRoot !== undefined && ataRoot !== null && ataRoot.self_test !== undefined && ataRoot.self_test !== null ? ataRoot.self_test : null;
  const statusRoot = stRoot !== null && stRoot.status !== undefined && stRoot.status !== null ? stRoot.status : null;
  if (statusRoot !== null && statusRoot.remaining_percent !== undefined && !isNaN(statusRoot.remaining_percent)) {
    return Math.min(statusRoot.remaining_percent, 100);
  }
  const nvme = d.nvme_self_test_log;
  if (nvme !== undefined && nvme !== null) {
    const op = nvme.current_self_test_operation;
    if (op !== undefined && op !== null && op.value !== undefined && op.value !== 0) {
      const done: number = nvme.current_self_test_completion_percent !== undefined && !isNaN(nvme.current_self_test_completion_percent) ?
        Math.min(nvme.current_self_test_completion_percent, 100) : 0;
      return 100 - done;
    }
  }
  const scsi = d.scsi_self_test_0;
  if (scsi !== undefined && scsi !== null && scsi.result !== undefined && scsi.result !== null &&
    scsi.result.value === 15) {
    const left: number = scsi.remaining_percent !== undefined && !isNaN(scsi.remaining_percent) ?
      Math.min(scsi.remaining_percent, 100) : 100;
    return left;
  }
  return null;
}

function selfTestsOf(d: SmartJsonRaw): SelfTest[] {
  const out: SelfTest[] = [];
  const ataRoot = d.ata_smart_self_test_log;
  const stdRoot = ataRoot !== undefined && ataRoot !== null && ataRoot.standard !== undefined && ataRoot.standard !== null ? ataRoot.standard : null;
  const ataTable: AtaSelfTestEntryRaw[] | null = stdRoot !== null && stdRoot.table !== undefined && stdRoot.table !== null ? stdRoot.table : null;
  if (ataTable !== null) {
    for (const t of ataTable) {
      const status: number = t.status !== undefined && t.status !== null && t.status.value !== undefined ? t.status.value : 0;
      if (status === 15) {
        continue;
      }
      const passed: boolean | undefined = t.status !== undefined && t.status !== null ? t.status.passed : undefined;
      let outcome: string;
      if (status === 1 || status === 2) {
        outcome = 'aborted';
      } else if (passed === true) {
        outcome = 'passed';
      } else if (status === 0 && passed === undefined) {
        outcome = 'passed';
      } else {
        outcome = 'failed';
      }
      const st: SelfTest = new SelfTest();
      st.long = t.type !== undefined && t.type !== null && t.type.value !== undefined && (t.type.value & 0x7f) === 2;
      st.outcome = outcome;
      st.hours = optNum(t.lifetime_hours);
      out.push(st);
    }
    return out;
  }
  const nvmeRoot = d.nvme_self_test_log;
  const nvmeTable: NvmeTestEntryRaw[] | null = nvmeRoot !== undefined && nvmeRoot !== null && nvmeRoot.table !== undefined && nvmeRoot.table !== null ? nvmeRoot.table : null;
  if (nvmeTable !== null) {
    for (const t of nvmeTable) {
      const result: number = t.self_test_result !== undefined && t.self_test_result !== null && t.self_test_result.value !== undefined ?
        t.self_test_result.value : 0;
      let outcome: string;
      if (result === 0) {
        outcome = 'passed';
      } else if (result >= 5 && result <= 7) {
        outcome = 'failed';
      } else {
        outcome = 'aborted';
      }
      const st: SelfTest = new SelfTest();
      st.long = t.self_test_code !== undefined && t.self_test_code !== null && t.self_test_code.value === 2;
      st.outcome = outcome;
      st.hours = optNum(t.power_on_hours);
      out.push(st);
    }
    return out;
  }
  const t = d.scsi_self_test_0;
  if (t !== undefined && t !== null && t.result !== undefined && t.result !== null && t.result.value !== undefined) {
    const result: number = t.result.value;
    if (result === 15) {
      return out;
    }
    let outcome: string;
    if (result === 0) {
      outcome = 'passed';
    } else if (result === 1 || result === 2) {
      outcome = 'aborted';
    } else {
      outcome = 'failed';
    }
    const st: SelfTest = new SelfTest();
    st.long = t.code !== undefined && t.code !== null && (t.code.value === 2 || t.code.value === 6);
    st.outcome = outcome;
    st.hours = t.power_on_time !== undefined && t.power_on_time !== null ? optNum(t.power_on_time.hours) : null;
    out.push(st);
  }
  return out;
}

function healthOf(device: string, d: SmartJsonRaw | null): DiskHealth {
  const h: DiskHealth = new DiskHealth();
  h.device = device;
  if (d === null) {
    h.supported = false;
    h.verdict = 'unsupported';
    return h;
  }
  const exit: number = d.smartctl !== undefined && d.smartctl !== null && d.smartctl.exit_status !== undefined ?
    d.smartctl.exit_status : 0;
  let saidStandby: boolean = false;
  if (d.smartctl !== undefined && d.smartctl !== null && d.smartctl.messages !== undefined && d.smartctl.messages !== null) {
    for (const m of d.smartctl.messages) {
      if (m.string !== undefined && m.string.toUpperCase().indexOf('STANDBY') >= 0) {
        saidStandby = true;
      }
    }
  }
  const asleep: boolean = (exit & 2) !== 0 && saidStandby;
  const nvme: Record<string, number | number[] | string | null> | null =
    d.nvme_smart_health_information_log !== undefined && d.nvme_smart_health_information_log !== null ?
      d.nvme_smart_health_information_log : null;
  const supported: boolean = (exit & 2) === 0 &&
    ((d.smart_support !== undefined && d.smart_support !== null && d.smart_support.available === true) || nvme !== null);
  h.asleep = asleep;
  if (!supported) {
    h.supported = false;
    h.verdict = asleep ? 'asleep' : 'unsupported';
    return h;
  }
  h.supported = true;
  const ataRoot = d.ata_smart_attributes;
  const attrs: SmartAttrRaw[] | null = ataRoot !== undefined && ataRoot !== null && ataRoot.table !== undefined && ataRoot.table !== null ? ataRoot.table : null;
  let badSectors: number | null = null;
  if (attrs !== null) {
    const r5: number | null = rawValueOf(attrs, 5);
    const r197: number | null = rawValueOf(attrs, 197);
    const r198: number | null = rawValueOf(attrs, 198);
    if (r5 !== null || r197 !== null || r198 !== null) {
      badSectors = (r5 ?? 0) + (r197 ?? 0) + (r198 ?? 0);
    }
  } else {
    const mediaErrors: number | null = numAt(nvme, 'media_errors');
    badSectors = mediaErrors !== null ? mediaErrors : optNum(d.scsi_grown_defect_list !== undefined ? d.scsi_grown_defect_list : null);
  }
  h.passed = d.smart_status !== undefined && d.smart_status !== null ? (d.smart_status.passed === true ? true : (d.smart_status.passed === false ? false : null)) : null;
  const tempCurrent: number | null = d.temperature !== undefined && d.temperature !== null ? optNum(d.temperature.current) : null;
  const tempRaw: number | null = rawValueOf(attrs, 194);
  h.temperature = tempCurrent !== null ? tempCurrent : (tempRaw !== null ? (tempRaw & 0xff) : null);
  const hoursRoot: number | null = d.power_on_time !== undefined && d.power_on_time !== null ? optNum(d.power_on_time.hours) : null;
  h.power_on_hours = hoursRoot !== null ? hoursRoot : numAt(nvme, 'power_on_hours');
  h.bad_sectors = badSectors;
  h.testing = testingOf(d);
  h.tests = selfTestsOf(d);
  h.last_test = h.tests.length > 0 ? h.tests[0] : null;
  h.attributes = attributesOf(d);
  if (h.asleep) {
    h.verdict = 'asleep';
  } else if (h.failingNow()) {
    h.verdict = 'failing';
  } else if (h.bad_sectors !== null && h.bad_sectors > 0) {
    h.verdict = 'wearing';
  } else {
    h.verdict = 'healthy';
  }
  return h;
}

export function parseHealth(stdout: string): DiskHealth[] {
  const out: DiskHealth[] = [];
  let device: string | null = null;
  let json: string = '';
  for (const rawLine of stdout.split('\n')) {
    const line: string = rawLine.replace(/\r$/, '');
    if (line.startsWith('### ')) {
      if (device !== null) {
        out.push(healthOf(device, parseSmartJson(json)));
      }
      device = line.substring(4).trim();
      json = '';
    } else {
      json = json + line + '\n';
    }
  }
  if (device !== null) {
    out.push(healthOf(device, parseSmartJson(json)));
  }
  return out;
}

function parseSmartJson(json: string): SmartJsonRaw | null {
  try {
    const parsed: SmartJsonRaw = JSON.parse(json) as SmartJsonRaw;
    return parsed;
  } catch (err) {
    return null;
  }
}

function isAlnum(c: string): boolean {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
}

function charsOk(s: string, extra: string): boolean {
  for (let i: number = 0; i < s.length; i++) {
    const c: string = s.charAt(i);
    if (!isAlnum(c) && extra.indexOf(c) < 0) {
      return false;
    }
  }
  return true;
}

export function deviceOk(path: string): boolean {
  if (!path.startsWith('/dev/')) {
    return false;
  }
  const rest: string = path.substring('/dev/'.length);
  if (rest.length === 0 || rest.length > 128) {
    return false;
  }
  for (const p of rest.split('/')) {
    if (p === '' || p === '.' || p === '..') {
      return false;
    }
  }
  return charsOk(rest, '/_.-:');
}

export function mountpointOk(path: string): boolean {
  let trimmed: string = path;
  while (trimmed.endsWith('/')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  if (!trimmed.startsWith('/') || trimmed.length > 256) {
    return false;
  }
  if (SYSTEM_DIRS.indexOf(trimmed) >= 0) {
    return false;
  }
  for (const t of SYSTEM_TREES) {
    if (trimmed.startsWith(t)) {
      return false;
    }
  }
  const segs: string[] = trimmed.split('/').slice(1);
  for (const p of segs) {
    if (p === '' || p === '.' || p === '..') {
      return false;
    }
  }
  return charsOk(trimmed, '/_.-@+');
}

export function mdOk(name: string): boolean {
  if (!name.startsWith('md')) {
    return false;
  }
  const n: string = name.substring(2);
  if (n.length < 1 || n.length > 3) {
    return false;
  }
  for (let i: number = 0; i < n.length; i++) {
    const c: string = n.charAt(i);
    if (c < '0' || c > '9') {
      return false;
    }
  }
  return true;
}

export function poolOk(name: string): boolean {
  if (name.length < 1 || name.length > 64) {
    return false;
  }
  if (!isAlnum(name.charAt(0))) {
    return false;
  }
  if (!charsOk(name, '_-.:')) {
    return false;
  }
  const reserved: string[] = ['mirror', 'raidz', 'spare', 'log', 'cache'];
  for (const r of reserved) {
    if (name.startsWith(r)) {
      return false;
    }
  }
  return true;
}

export function labelOk(l: string): boolean {
  if (l.length < 1 || l.length > 16) {
    return false;
  }
  return charsOk(l, '_-');
}

function hasDuplicates(items: string[]): boolean {
  for (let i: number = 0; i < items.length; i++) {
    if (items.indexOf(items[i]) !== i) {
      return true;
    }
  }
  return false;
}

export function parseTools(stdout: string): string[] {
  const out: string[] = [];
  for (const rawLine of stdout.split('\n')) {
    const t: string = rawLine.replace(/\r$/, '').trim();
    if (t.length > 0) {
      out.push(t);
    }
  }
  return out;
}

export class StorageAction {
  kind: string = 'format';
  device: string = '';
  fstype: string = 'ext4';
  label: string | null = null;
  encrypt: boolean = false;
  mountpoint: string = '';
  persist: boolean = true;
  own: boolean = false;
  name: string = '';
  level: number = 1;
  layout: string = 'mirror';
  devices: string[] = [];
  array: string = '';
  old: string = '';
  existing: string = '';
  newDevice: string = '';
  long: boolean = false;
  passphrase: string | null = null;

  consumes(): string[] {
    if (this.kind === 'partition' || this.kind === 'format') {
      return [this.device];
    }
    if (this.kind === 'createRaid' || this.kind === 'createPool') {
      return this.devices.slice();
    }
    if (this.kind === 'addToRaid' || this.kind === 'growRaid') {
      return [this.device];
    }
    if (this.kind === 'addToPool' || this.kind === 'addSpare') {
      return this.devices.slice();
    }
    if (this.kind === 'replaceInPool' || this.kind === 'attachToPool') {
      return [this.newDevice];
    }
    return [];
  }

  validate(): string | null {
    const k: string = this.kind;
    if (k === 'partition' || k === 'smartTest' || k === 'expandFilesystem' || k === 'growPartition' || k === 'unlock' || k === 'lock') {
      return deviceOk(this.device) ? null : 'invalidDevice';
    }
    if (k === 'replaceInPool' || k === 'attachToPool') {
      if (!poolOk(this.name)) {
        return 'invalidName';
      }
      const a: string = k === 'replaceInPool' ? this.old : this.existing;
      if (!deviceOk(a)) {
        return 'invalidDevice';
      }
      return deviceOk(this.newDevice) ? null : 'invalidDevice';
    }
    if (k === 'addSpare') {
      if (!poolOk(this.name)) {
        return 'invalidName';
      }
      if (this.devices.length === 0 || hasDuplicates(this.devices)) {
        return 'tooFewDevices';
      }
      for (const d of this.devices) {
        if (!deviceOk(d)) {
          return 'invalidDevice';
        }
      }
      return null;
    }
    if (k === 'removeFromPool' || k === 'onlineInPool') {
      if (!poolOk(this.name)) {
        return 'invalidName';
      }
      return deviceOk(this.device) ? null : 'invalidDevice';
    }
    if (k === 'format') {
      if (!deviceOk(this.device)) {
        return 'invalidDevice';
      }
      if (FILESYSTEMS.indexOf(this.fstype) < 0) {
        return 'invalidFilesystem';
      }
      if (this.label !== null && !labelOk(this.label)) {
        return 'invalidLabel';
      }
      return null;
    }
    if (k === 'mount') {
      if (!deviceOk(this.device)) {
        return 'invalidDevice';
      }
      return mountpointOk(this.mountpoint) ? null : 'invalidMountpoint';
    }
    if (k === 'unmount') {
      return mountpointOk(this.mountpoint) ? null : 'invalidMountpoint';
    }
    if (k === 'createRaid') {
      if (!mdOk(this.name)) {
        return 'invalidName';
      }
      if (RAID_LEVELS.indexOf(this.level) < 0) {
        return 'invalidLevel';
      }
      for (const d of this.devices) {
        if (!deviceOk(d)) {
          return 'invalidDevice';
        }
      }
      if (this.devices.length < raidMinimum(this.level) || hasDuplicates(this.devices)) {
        return 'tooFewDevices';
      }
      return null;
    }
    if (k === 'addToRaid' || k === 'removeFromRaid' || k === 'growRaid') {
      if (!mdOk(this.array)) {
        return 'invalidName';
      }
      return deviceOk(this.device) ? null : 'invalidDevice';
    }
    if (k === 'deleteRaid') {
      return mdOk(this.array) ? null : 'invalidName';
    }
    if (k === 'createPool' || k === 'addToPool') {
      if (!poolOk(this.name)) {
        return 'invalidName';
      }
      if (POOL_LAYOUTS.indexOf(this.layout) < 0) {
        return 'invalidLevel';
      }
      for (const d of this.devices) {
        if (!deviceOk(d)) {
          return 'invalidDevice';
        }
      }
      if (this.devices.length < poolMinimum(this.layout) || hasDuplicates(this.devices)) {
        return 'tooFewDevices';
      }
      return null;
    }
    if (k === 'scrubPool' || k === 'destroyPool') {
      return poolOk(this.name) ? null : 'invalidName';
    }
    return null;
  }

  needsKey(): boolean {
    return (this.kind === 'format' && this.encrypt) || this.kind === 'unlock';
  }

  scriptKeyed(key: string | null): string | null {
    const invalid: string | null = this.validate();
    if (invalid !== null) {
      return null;
    }
    let keyText: string = '';
    if (this.needsKey()) {
      if (key === null) {
        return null;
      }
      keyText = key;
    }
    const d: string = shellQuote(this.device);
    const k: string = this.kind;
    if (k === 'partition') {
      return 'wipefs -a ' + d + ' && printf \'label: gpt\\n,,L\\n\' | sfdisk --quiet ' + d + ' && ' + SETTLE;
    }
    if (k === 'format') {
      let labelPart: string = '';
      if (this.label !== null) {
        labelPart = ' -L ' + shellQuote(this.label);
      }
      const force: string = this.fstype === 'ext4' ? ' -F' : ' -f';
      if (this.encrypt) {
        return 'wipefs -a ' + d + ' && cryptsetup luksFormat --batch-mode --type luks2 --key-file ' + keyText + ' ' + d +
          ' && name="luks-$(cryptsetup luksUUID ' + d + ')" && cryptsetup open --key-file ' + keyText + ' ' + d + ' "$name"' +
          ' && mkfs.' + this.fstype + force + labelPart + ' "/dev/mapper/$name" && ' + SETTLE;
      }
      return 'wipefs -a ' + d + ' && mkfs.' + this.fstype + force + labelPart + ' ' + d + ' && ' + SETTLE;
    }
    if (k === 'mount') {
      let mp: string = this.mountpoint;
      while (mp.endsWith('/')) {
        mp = mp.substring(0, mp.length - 1);
      }
      const mpq: string = shellQuote(mp);
      let s: string = 'mkdir -p ' + mpq + ' && mount ' + d + ' ' + mpq;
      if (this.own) {
        s = s + ' && chown "${SUDO_UID:-0}:${SUDO_GID:-0}" ' + mpq;
      }
      if (this.persist) {
        s = s + ' && uuid=$(blkid -s UUID -o value ' + d + ') && fst=$(blkid -s TYPE -o value ' + d + ') && [ -n "$uuid" ]' +
          ' && cp /etc/fstab /etc/fstab.sbm-bak' +
          ' && awk -v u="UUID=$uuid" -v m=' + mpq + ' \'$1 != u && $2 != m\' /etc/fstab > /etc/fstab.sbm' +
          ' && printf \'UUID=%s %s %s defaults,nofail 0 2\\n\' "$uuid" ' + mpq + ' "$fst" >> /etc/fstab.sbm' +
          ' && mv /etc/fstab.sbm /etc/fstab';
      }
      return s;
    }
    if (k === 'unmount') {
      let mp: string = this.mountpoint;
      while (mp.endsWith('/')) {
        mp = mp.substring(0, mp.length - 1);
      }
      const mpq: string = shellQuote(mp);
      return 'umount ' + mpq + ' && cp /etc/fstab /etc/fstab.sbm-bak && awk -v m=' + mpq +
        ' \'$2 != m\' /etc/fstab > /etc/fstab.sbm && mv /etc/fstab.sbm /etc/fstab';
    }
    if (k === 'createRaid') {
      const devs: string[] = [];
      for (const dev of this.devices) {
        devs.push(shellQuote(dev));
      }
      return 'mdadm --create /dev/' + this.name + ' --run --level=' + this.level + ' --raid-devices=' + this.devices.length +
        ' ' + devs.join(' ') + ' && ' + MDADM_CONF + '; mdadm --detail --brief /dev/' + this.name + ' >> "$conf"';
    }
    if (k === 'addToRaid') {
      return 'mdadm --zero-superblock ' + d + ' 2>/dev/null; mdadm --manage /dev/' + this.array + ' --add ' + d;
    }
    if (k === 'removeFromRaid') {
      return 'mdadm --manage /dev/' + this.array + ' --fail ' + d +
        ' && for i in 1 2 3 4 5 6 7 8 9 10; do mdadm --manage /dev/' + this.array + ' --remove ' + d +
        ' && exit 0; sleep 1; done; exit 1';
    }
    if (k === 'deleteRaid') {
      return 'uuid=$(mdadm --detail --export /dev/' + this.array + ' | sed -n \'s/^MD_UUID=//p\')' +
        ' && members=$(mdadm --detail --export /dev/' + this.array + ' | sed -n \'s/^MD_DEVICE_.*_DEV=//p\')' +
        ' && mdadm --stop /dev/' + this.array + ' && for m in $members; do mdadm --zero-superblock "$m"; done' +
        ' && ' + MDADM_CONF + '; [ -f "$conf" ] && [ -n "$uuid" ] && sed -i "/UUID=$uuid/d" "$conf"; true';
    }
    if (k === 'createPool') {
      const devs: string[] = [];
      for (const dev of this.devices) {
        devs.push(shellQuote(dev));
      }
      const vdev: string = this.layout === 'stripe' ? '' : this.layout + ' ';
      return 'zpool create -f -o autoexpand=on ' + shellQuote(this.name) + ' ' + vdev + devs.join(' ');
    }
    if (k === 'scrubPool') {
      return 'zpool scrub ' + shellQuote(this.name);
    }
    if (k === 'destroyPool') {
      return 'zpool destroy ' + shellQuote(this.name);
    }
    if (k === 'smartTest') {
      return 'smartctl -t ' + (this.long ? 'long' : 'short') + ' ' + d;
    }
    if (k === 'growRaid') {
      return 'n=$(mdadm --detail --export /dev/' + this.array + ' | sed -n \'s/^MD_DEVICES=//p\') && [ -n "$n" ]' +
        ' && { mdadm --zero-superblock ' + d + ' 2>/dev/null; true; } && mdadm --manage /dev/' + this.array + ' --add ' + d +
        ' && mdadm --grow /dev/' + this.array + ' --raid-devices=$((n + 1))';
    }
    if (k === 'expandFilesystem') {
      return 'mp=$(findmnt -nro TARGET -S ' + d + ' | head -n 1) && [ -n "$mp" ] || { echo \'not mounted\' >&2; exit 1; };' +
        ' case $(lsblk -dno FSTYPE ' + d + ') in' +
        ' ext2|ext3|ext4) resize2fs ' + d + ' ;;' +
        ' xfs) xfs_growfs "$mp" ;;' +
        ' btrfs) btrfs filesystem resize max "$mp" ;;' +
        ' *) echo \'this filesystem cannot be grown here\' >&2; exit 1 ;; esac';
    }
    if (k === 'replaceInPool') {
      const n: string = shellQuote(this.newDevice);
      return 'wipefs -a ' + n + ' && zpool set autoexpand=on ' + shellQuote(this.name) + ' && zpool replace ' +
        shellQuote(this.name) + ' ' + shellQuote(this.old) + ' ' + n;
    }
    if (k === 'attachToPool') {
      const n: string = shellQuote(this.newDevice);
      return 'wipefs -a ' + n + ' && zpool attach ' + shellQuote(this.name) + ' ' + shellQuote(this.existing) + ' ' + n;
    }
    if (k === 'addSpare') {
      const devs: string[] = [];
      for (const dev of this.devices) {
        devs.push(shellQuote(dev));
      }
      const joined: string = devs.join(' ');
      return 'wipefs -a ' + joined + ' && zpool add ' + shellQuote(this.name) + ' spare ' + joined;
    }
    if (k === 'removeFromPool') {
      return 'zpool remove ' + shellQuote(this.name) + ' ' + d;
    }
    if (k === 'onlineInPool') {
      return 'zpool online -e ' + shellQuote(this.name) + ' ' + d;
    }
    if (k === 'growPartition') {
      return 'd=' + d + '; disk="/dev/$(lsblk -dno PKNAME "$d")"; ' +
        'n=$(cat "/sys/class/block/$(basename "$(readlink -f "$d")")/partition")' +
        ' && [ -n "$n" ] && echo \', +\' | sfdisk --no-reread --force -N "$n" "$disk" && partx -u "$disk"';
    }
    if (k === 'unlock') {
      return 'cryptsetup open --key-file ' + keyText + ' ' + d + ' "luks-$(cryptsetup luksUUID ' + d + ')" && ' + SETTLE;
    }
    if (k === 'lock') {
      return 'cryptsetup close "luks-$(cryptsetup luksUUID ' + d + ')"';
    }
    if (k === 'addToPool') {
      const devs: string[] = [];
      for (const dev of this.devices) {
        devs.push(shellQuote(dev));
      }
      const vdev: string = this.layout === 'stripe' ? '' : this.layout + ' ';
      return 'zpool add ' + shellQuote(this.name) + ' ' + vdev + devs.join(' ');
    }
    return null;
  }

  scriptWithPassphrase(passphrase: string): string | null {
    if (!passphraseOk(passphrase)) {
      return null;
    }
    const inner: string | null = this.scriptKeyed('"$k"');
    if (inner === null) {
      return null;
    }
    return 'k=$(mktemp) && chmod 600 "$k" && trap \'rm -f "$k"\' EXIT && printf %s ' + shellQuote(passphrase) +
      ' > "$k" && { ' + inner + '; }';
  }
}

export class Refusal {
  status: number = 400;
  error: string = '';
  device: string | null = null;
  why: string | null = null;
}

function refusalOf(status: number, error: string): Refusal {
  const r: Refusal = new Refusal();
  r.status = status;
  r.error = error;
  return r;
}

export function heldOf(arrays: MdArray[], pools: Pool[]): Held {
  const held: Held = new Held();
  for (const a of arrays) {
    for (const m of a.members) {
      held.md_members.push(m.name);
    }
  }
  for (const p of pools) {
    for (const v of p.vdevs) {
      if (v.name.startsWith('/')) {
        held.pool_devices.push(v.name);
      }
    }
  }
  return held;
}

export function checkStorage(view: StorageView, action: StorageAction): Refusal | null {
  const invalid: string | null = action.validate();
  if (invalid !== null) {
    return refusalOf(400, invalid);
  }
  const disks: BlockDevice[] = view.disks;
  const kind: string = action.kind;
  if (kind === 'unmount') {
    const why: string | null = unmountRefusal(disks, action.mountpoint);
    if (why !== null) {
      return refusalOf(409, why);
    }
  } else if (kind === 'expandFilesystem') {
    const d: BlockDevice | null = findDevice(disks, action.device);
    if (d === null) {
      return refusalOf(409, 'notFound');
    }
    if (!fsGrowable(d)) {
      return refusalOf(409, 'notGrowable');
    }
  } else if (kind === 'lock') {
    const d: BlockDevice | null = findDevice(disks, action.device);
    if (d === null) {
      return refusalOf(409, 'notFound');
    }
    for (const c of d.walk()) {
      if (c.mountpoints.length > 0) {
        return refusalOf(409, 'mounted');
      }
    }
  } else if (kind === 'growPartition') {
    if (!growablePartition(disks, action.device)) {
      return refusalOf(409, 'notGrowable');
    }
  } else if (kind === 'removeFromPool') {
    let removable: boolean = false;
    for (const p of view.pools) {
      if (p.name !== action.name) {
        continue;
      }
      for (let i: number = 0; i < p.vdevs.length; i++) {
        if (p.vdevs[i].name === action.device && vdevActions(p.vdevs, i).remove) {
          removable = true;
        }
      }
    }
    if (!removable) {
      return refusalOf(409, 'notRemovable');
    }
  } else if (kind === 'growRaid') {
    let level: string | null = null;
    for (const a of view.arrays) {
      if (a.name === action.array) {
        level = a.level;
      }
    }
    if (!raidGrowable(level)) {
      return refusalOf(409, 'notGrowable');
    }
  }
  const consumes: string[] = action.consumes();
  if (overlappingPaths(disks, consumes)) {
    return refusalOf(400, 'overlapping');
  }
  const held: Held = heldOf(view.arrays, view.pools);
  for (const device of consumes) {
    const why: string | null = inUse(disks, device, held);
    if (why !== null) {
      const r: Refusal = new Refusal();
      r.status = 409;
      r.error = 'inUse';
      r.device = device;
      r.why = why;
      return r;
    }
  }
  return null;
}

export class RaidLevelChoice {
  value: number = 0;
  minimum: number = 0;
}

export class PoolLayoutChoice {
  value: string = '';
  minimum: number = 0;
}

export class StorageView {
  disks: BlockDevice[] = [];
  busy: Record<string, string> = {};
  system: string[] = [];
  free: string[] = [];
  overlaps: Record<string, string[]> = {};
  growable_partitions: string[] = [];
  next_md: string = '';
  raid_levels: RaidLevelChoice[] = [];
  pool_layouts: PoolLayoutChoice[] = [];
  arrays: MdArray[] = [];
  pools: Pool[] = [];
  tools: string[] = [];
}

function sectionOf(sections: string[], texts: string[], name: string): string {
  for (let i: number = 0; i < sections.length; i++) {
    if (sections[i] === name) {
      return texts[i];
    }
  }
  return '';
}

function freeDevices(disks: BlockDevice[], busy: Record<string, string>): string[] {
  const out: string[] = [];
  for (const disk of disks) {
    if (disk.kind === 'rom' || disk.size <= 0) {
      continue;
    }
    for (const d of disk.walk()) {
      if ((d.kind === 'disk' || d.kind === 'part' || d.kind === 'loop') && d.size > 0 && busy[d.path] === undefined) {
        out.push(d.path);
      }
    }
  }
  return out;
}

export function parseView(stdout: string): StorageView | null {
  const sections: string[] = [];
  const texts: string[] = [];
  for (const rawLine of stdout.split('\n')) {
    const line: string = rawLine.replace(/\r$/, '');
    if (line.startsWith('### ')) {
      sections.push(line.substring(4).trim());
      texts.push('');
    } else if (sections.length > 0) {
      texts[texts.length - 1] = texts[texts.length - 1] + line + '\n';
    }
  }
  const lsblkText: string = sectionOf(sections, texts, 'lsblk');
  try {
    JSON.parse(lsblkText);
  } catch (err) {
    return null;
  }
  const disks: BlockDevice[] = parseLsblk(lsblkText);
  const view: StorageView = new StorageView();
  view.disks = disks;
  const arrays: MdArray[] = parseMdstat(sectionOf(sections, texts, 'mdstat'));
  const pools: Pool[] = parseZpoolList(sectionOf(sections, texts, 'zpool'));
  if (pools.length > 0) {
    mergeZpoolStatus(pools, sectionOf(sections, texts, 'zstatus'));
  }
  const held: Held = heldOf(arrays, pools);
  const busy: Record<string, string> = {};
  const system: string[] = [];
  for (const disk of disks) {
    for (const d of disk.walk()) {
      const why: string | null = inUse(disks, d.path, held);
      if (why !== null) {
        busy[d.path] = why;
      }
      if (systemMounted(d)) {
        system.push(d.path);
      }
    }
  }
  view.busy = busy;
  view.system = system;
  const free: string[] = freeDevices(disks, busy);
  view.free = free;
  const overlaps: Record<string, string[]> = {};
  for (const a of free) {
    const withs: string[] = [];
    for (const b of free) {
      if (b !== a && overlappingPaths(disks, [a, b])) {
        withs.push(b);
      }
    }
    if (withs.length > 0) {
      overlaps[a] = withs;
    }
  }
  view.overlaps = overlaps;
  const growParts: string[] = [];
  for (const disk of disks) {
    for (const d of disk.walk()) {
      if (growablePartition(disks, d.path)) {
        growParts.push(d.path);
      }
    }
  }
  view.growable_partitions = growParts;
  const taken: string[] = [];
  for (const a of arrays) {
    taken.push(a.name);
  }
  view.next_md = nextMd(taken);
  const rl: RaidLevelChoice[] = [];
  for (const value of RAID_LEVELS) {
    const c: RaidLevelChoice = new RaidLevelChoice();
    c.value = value;
    c.minimum = raidMinimum(value);
    rl.push(c);
  }
  view.raid_levels = rl;
  const pl: PoolLayoutChoice[] = [];
  for (const l of POOL_LAYOUTS) {
    const c: PoolLayoutChoice = new PoolLayoutChoice();
    c.value = l;
    c.minimum = poolMinimum(l);
    pl.push(c);
  }
  view.pool_layouts = pl;
  view.arrays = arrays;
  view.pools = pools;
  view.tools = parseTools(sectionOf(sections, texts, 'tools'));
  return view;
}

export function viewScript(): string {
  return 'echo \'### uname\'; uname -s 2>/dev/null\n' +
    'echo \'### lsblk\'; ' + LSBLK_COMMAND + ' 2>/dev/null\n' +
    'echo \'### mdstat\'; cat /proc/mdstat 2>/dev/null\n' +
    'echo \'### zpool\'; ' + ZPOOL_LIST_COMMAND + ' 2>/dev/null\n' +
    'echo \'### zstatus\'; ' + ZPOOL_STATUS_COMMAND + ' 2>/dev/null\n' +
    'echo \'### tools\'; ' + TOOLS_COMMAND + '\ntrue';
}

export function stScript(script: string): string {
  const lines: string[] = [ENV_LINE, script, 'rc=$?', 'echo "SrvBoxSt.Done $rc"', 'exit "$rc"'];
  return lines.join('\n');
}

export class ActionScript {
  script: string = '';
  error: string = '';
  status: number = 0;
  device: string = '';
  why: string = '';
}

export function buildAction(view: StorageView, action: StorageAction, passphrase: string | null): ActionScript {
  const out: ActionScript = new ActionScript();
  const refusal: Refusal | null = checkStorage(view, action);
  if (refusal !== null) {
    out.error = refusal.error;
    out.status = refusal.status;
    out.device = refusal.device ?? '';
    out.why = refusal.why ?? '';
    return out;
  }
  if (action.needsKey()) {
    if (passphrase === null || passphrase.length === 0) {
      out.error = 'keyRequired';
      out.status = 400;
      return out;
    }
    if (!passphraseOk(passphrase)) {
      out.error = 'invalidPassphrase';
      out.status = 400;
      return out;
    }
    const s: string | null = action.scriptWithPassphrase(passphrase);
    if (s === null) {
      out.error = 'invalidPassphrase';
      out.status = 400;
      return out;
    }
    out.script = stScript(s);
    return out;
  }
  const s: string | null = action.scriptKeyed(null);
  if (s === null) {
    out.error = 'invalidInput';
    out.status = 400;
    return out;
  }
  out.script = stScript(s);
  return out;
}

