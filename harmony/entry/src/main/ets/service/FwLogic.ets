import { util } from '@kit.ArkTS';

export const ENV_LINE: string = 'export LC_ALL=C PATH="$PATH:/usr/sbin:/sbin"';

export function shellQuote(v: string): string {
  return "'" + v.split("'").join("'\\''") + "'";
}

export function toB64(text: string): string {
  const bytes: Uint8Array = util.TextEncoder.create('utf-8').encodeInto(text);
  return new util.Base64Helper().encodeToStringSync(bytes);
}

export function fwScript(commands: string[]): string {
  const lines: string[] = [ENV_LINE, '(', 'set -e'];
  for (const c of commands) {
    lines.push(c);
  }
  lines.push(')');
  lines.push('rc=$?');
  lines.push('[ "$rc" -ne 2 ] || rc=1');
  lines.push('echo "SrvBoxFw.Done $rc"');
  lines.push('exit "$rc"');
  return lines.join('\n');
}

export const REACH_OPEN: string = 'open';
export const REACH_LIMITED: string = 'limited';
export const REACH_UNKNOWN: string = 'unknown';
export const REACH_BLOCKED: string = 'blocked';
const REACH_RANK: Record<string, number> = { 'open': 0, 'limited': 1, 'unknown': 2, 'blocked': 3 };

export function reachAdmits(r: string): boolean {
  return r === REACH_OPEN || r === REACH_LIMITED;
}

export function reachWorse(after: string, before: string): boolean {
  return REACH_RANK[after] > REACH_RANK[before];
}

export class Judged {
  verdict: string = REACH_OPEN;
  sure: boolean = true;
}

export function decideChecks(checks: Judged[], fallback: string): string {
  const maybes: string[] = [];
  let decided: string | null = null;
  for (const check of checks) {
    if (!check.sure) {
      maybes.push(check.verdict);
      continue;
    }
    decided = check.verdict;
    break;
  }
  const verdict: string = decided !== null ? decided : fallback;
  for (const m of maybes) {
    if (reachAdmits(m) !== reachAdmits(verdict)) {
      return REACH_UNKNOWN;
    }
  }
  return verdict;
}

export function portSpecCovers(spec: string | null, port: number): boolean {
  if (spec === null) {
    return true;
  }
  const parts: string[] = spec.split(',');
  for (const part of parts) {
    const range: string[] = part.trim().split(/[:\-]/);
    if (range.length === 0) {
      continue;
    }
    const start: number = Number(range[0]);
    const end: number = Number(range[range.length - 1]);
    if (isNaN(start) || isNaN(end)) {
      continue;
    }
    if (port >= start && port <= end) {
      return true;
    }
  }
  return false;
}

export class IpBytes {
  bytes: number[] = [];
  v6: boolean = false;
}

const V4_RE: RegExp = /^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$/;

function v4Bytes(v: string): number[] | null {
  const m: RegExpMatchArray | null = v.match(V4_RE);
  if (m === null) {
    return null;
  }
  const out: number[] = [];
  for (let i = 1; i <= 4; i++) {
    const n: number = Number(m[i]);
    if (n > 255) {
      return null;
    }
    out.push(n);
  }
  return out;
}

function v6Bytes(v: string): number[] | null {
  let s: string = v;
  if (s.startsWith('[') && s.endsWith(']')) {
    s = s.substring(1, s.length - 1);
  }
  const dual: number = s.indexOf('::');
  let headStr: string = s;
  let tailStr: string = '';
  if (dual >= 0) {
    if (s.indexOf('::', dual + 1) >= 0) {
      return null;
    }
    headStr = s.substring(0, dual);
    tailStr = s.substring(dual + 2);
  }
  const parseSide = (side: string): number[][] => {
    const groups: number[][] = [];
    if (side.length === 0) {
      return groups;
    }
    const parts: string[] = side.split(':');
    for (const part of parts) {
      const v4: number[] | null = v4Bytes(part);
      if (v4 !== null) {
        groups.push([v4[0], v4[1]]);
        groups.push([v4[2], v4[3]]);
        continue;
      }
      if (part.length === 0 || part.length > 4 || !/^[0-9A-Fa-f]+$/.test(part)) {
        groups.push([]);
        continue;
      }
      const n: number = parseInt(part, 16);
      groups.push([(n >> 8) & 0xff, n & 0xff]);
    }
    return groups;
  };
  const head: number[][] = parseSide(headStr);
  const tail: number[][] = parseSide(tailStr);
  if (head.some((g: number[]): boolean => g.length === 0) ||
    tail.some((g: number[]): boolean => g.length === 0)) {
    return null;
  }
  const total: number = head.length + tail.length;
  if (total > 8) {
    return null;
  }
  const out: number[] = [];
  for (const g of head) {
    out.push(g[0]);
    out.push(g[1]);
  }
  if (dual >= 0) {
    const fill: number = 8 - total;
    for (let i = 0; i < fill; i++) {
      out.push(0);
      out.push(0);
    }
  }
  for (const g of tail) {
    out.push(g[0]);
    out.push(g[1]);
  }
  if (out.length !== 16) {
    return null;
  }
  return out;
}

export function parseAddress(value: string): IpBytes | null {
  const unscoped: string = value.split('%')[0];
  const v4: number[] | null = v4Bytes(unscoped);
  if (v4 !== null) {
    const r: IpBytes = new IpBytes();
    r.bytes = v4;
    r.v6 = false;
    return r;
  }
  const v6: number[] | null = v6Bytes(unscoped);
  if (v6 !== null) {
    const r: IpBytes = new IpBytes();
    r.bytes = v6;
    r.v6 = true;
    return r;
  }
  return null;
}

export function networkContains(network: string, address: IpBytes): boolean | null {
  const slash: number = network.indexOf('/');
  const baseStr: string = slash >= 0 ? network.substring(0, slash) : network;
  const base: IpBytes | null = parseAddress(baseStr);
  if (base === null) {
    return null;
  }
  if (base.v6 !== address.v6) {
    return false;
  }
  const bits: number = base.bytes.length * 8;
  let prefix: number = bits;
  if (slash >= 0) {
    const p: number = Number(network.substring(slash + 1));
    if (isNaN(p) || p < 0 || p > bits) {
      return null;
    }
    prefix = p;
  }
  for (let bit = 0; bit < prefix; bit++) {
    const mask: number = 0x80 >> (bit % 8);
    if ((base.bytes[Math.floor(bit / 8)] & mask) !== (address.bytes[Math.floor(bit / 8)] & mask)) {
      return false;
    }
  }
  return true;
}

function holds(network: string, client: IpBytes | null): boolean | null {
  if (client === null) {
    return null;
  }
  return networkContains(network, client);
}

export function familyOf(value: string): boolean | null {
  const slash: number = value.indexOf('/');
  const host: string = slash >= 0 ? value.substring(0, slash) : value;
  const addr: IpBytes | null = parseAddress(host);
  if (addr === null) {
    return null;
  }
  if (slash >= 0) {
    const bits: number = addr.v6 ? 128 : 32;
    const p: number = Number(value.substring(slash + 1));
    if (isNaN(p) || p < 0 || p > bits) {
      return null;
    }
  }
  return addr.v6;
}

export function validInterface(name: string): boolean {
  if (name.length < 1 || name.length > 15) {
    return false;
  }
  return /^[0-9A-Za-z_.+-]+$/.test(name);
}

export function hasControl(value: string): boolean {
  for (const c of value) {
    const code: number = c.charCodeAt(0);
    if (code < 0x80 && (code < 0x20 || code === 0x7f)) {
      return true;
    }
  }
  return false;
}

export class FwAccess {
  port: number = 22;
  client: string | null = null;
  server: string | null = null;
  iface: string | null = null;
}

export function accessFromSshConnection(value: string): FwAccess | null {
  const fields: string[] = value.trim().split(/\s+/).filter((s: string): boolean => s.length > 0);
  if (fields.length < 4) {
    return null;
  }
  const client: IpBytes | null = parseAddress(fields[0].split('%')[0]);
  const server: IpBytes | null = parseAddress(fields[2].split('%')[0]);
  const port: number = Number(fields[3]);
  if (client === null || server === null || port < 1) {
    return null;
  }
  const a: FwAccess = new FwAccess();
  a.port = port;
  a.client = fields[0].split('%')[0];
  a.server = fields[2].split('%')[0];
  return a;
}

export class FwProbe {
  ufwOn: boolean | null = null;
  fwdOn: boolean | null = null;
  root: boolean = false;
  ssh: FwAccess | null = null;
  preferred: string = '';
}

export function probeScript(): string {
  return ENV_LINE + '\n' +
    'if command -v ufw >/dev/null 2>&1; then\n' +
    "  printf 'SrvBoxFw.Ufw\\t%s\\n' \"$(grep -E '^ENABLED=' /etc/ufw/ufw.conf 2>/dev/null | cut -d= -f2)\"\n" +
    'fi\n' +
    'if command -v firewall-cmd >/dev/null 2>&1; then\n' +
    '  s=$(systemctl is-active firewalld 2>/dev/null)\n' +
    '  [ -n "$s" ] || s=$(firewall-cmd --state 2>&1)\n' +
    "  printf 'SrvBoxFw.Firewalld\\t%s\\n' \"$s\"\n" +
    'fi\n' +
    "printf 'SrvBoxFw.Uid\\t%s\\n' \"$(id -u)\"\n" +
    "printf 'SrvBoxFw.Ssh\\t%s\\n' \"$SSH_CONNECTION\"\n" +
    'if [ -n "$SSH_CONNECTION" ]; then\n' +
    '  set -- $SSH_CONNECTION\n' +
    '  printf \'SrvBoxFw.Iface\\t%s\\n\' "$(ip -o addr show to "${3%%\\%*}" 2>/dev/null | awk \'{ print $2; exit }\')"\n' +
    'fi\n';
}

export function parseProbe(output: string): FwProbe {
  const result: FwProbe = new FwProbe();
  let iface: string | null = null;
  const lines: string[] = output.replace(/\r/g, '').split('\n');
  for (const raw of lines) {
    const line: string = raw.trimEnd();
    if (line.startsWith('SrvBoxFw.Ufw\t')) {
      const v: string = line.substring('SrvBoxFw.Ufw\t'.length).trim();
      result.ufwOn = v.split('"').join('').toLowerCase() === 'yes';
    } else if (line.startsWith('SrvBoxFw.Firewalld\t')) {
      const v: string = line.substring('SrvBoxFw.Firewalld\t'.length).trim();
      result.fwdOn = v === 'active' || v === 'running';
    } else if (line.startsWith('SrvBoxFw.Uid\t')) {
      result.root = line.substring('SrvBoxFw.Uid\t'.length).trim() === '0';
    } else if (line.startsWith('SrvBoxFw.Ssh\t')) {
      result.ssh = accessFromSshConnection(line.substring('SrvBoxFw.Ssh\t'.length));
    } else if (line.startsWith('SrvBoxFw.Iface\t')) {
      const v: string = line.substring('SrvBoxFw.Iface\t'.length).trim();
      if (v.length > 0) {
        iface = v;
      }
    }
  }
  if (result.ssh !== null && iface !== null) {
    result.ssh.iface = iface;
  }
  if (result.ufwOn === null && result.fwdOn === null) {
    result.preferred = '';
  } else if (result.fwdOn === null) {
    result.preferred = 'ufw';
  } else if (result.ufwOn === null) {
    result.preferred = 'firewalld';
  } else if (result.fwdOn) {
    result.preferred = 'firewalld';
  } else {
    result.preferred = 'ufw';
  }
  return result;
}

export class UfwEndpoint {
  address: string | null = null;
  port: string | null = null;
  app: string | null = null;
}

export class UfwRule {
  action: string = 'allow';
  direction: string = 'in';
  routed: boolean = false;
  log: string | null = null;
  protocol: string | null = null;
  to: UfwEndpoint = new UfwEndpoint();
  from: UfwEndpoint = new UfwEndpoint();
  interfaceIn: string | null = null;
  interfaceOut: string | null = null;
  comment: string | null = null;
  ipVersion: string = 'both';
  tuples: string[] = [];
}

export class UfwAppPort {
  port: string = '';
  protocol: string | null = null;
}

export class UfwApp {
  name: string = '';
  ports: UfwAppPort[] = [];
}

export class UfwSnapshot {
  active: boolean | null = null;
  statusLine: string = '';
  version: string | null = null;
  logLevel: string | null = null;
  ipv6: boolean = true;
  incoming: string | null = null;
  outgoing: string | null = null;
  routed: string | null = null;
  rules: UfwRule[] = [];
  apps: UfwApp[] = [];
}

export class UfwRuleDraft {
  action: string = 'allow';
  direction: string = 'in';
  routed: boolean = false;
  protocol: string | null = null;
  port: string = '';
  sourcePort: string = '';
  app: string | null = null;
  from: string = '';
  to: string = '';
  interfaceIn: string = '';
  interfaceOut: string = '';
  log: string | null = null;
  comment: string = '';
  prepend: boolean = false;
}

export function draftIfaceIn(d: UfwRuleDraft): string {
  if (d.routed || d.direction === 'in') {
    return d.interfaceIn.trim();
  }
  return '';
}

export function draftIfaceOut(d: UfwRuleDraft): string {
  if (d.routed || d.direction === 'out') {
    return d.interfaceOut.trim();
  }
  return '';
}

const TUPLE_PREFIX: string = '### tuple ### ';
const ANY4: string = '0.0.0.0/0';
const ANY6: string = '::/0';
const RULES4: string = '/etc/ufw/user.rules';
const RULES6: string = '/etc/ufw/user6.rules';
const UFW_PROTOCOLS: string[] = ['tcp', 'udp', 'ah', 'esp', 'gre', 'ipv6', 'igmp', 'vrrp'];
const PORT_ITEM_RE: RegExp = /^([0-9]{1,5})(?::([0-9]{1,5}))?$/;

export function ufwReadScript(): string {
  return ENV_LINE + '\n' +
    "[ -r " + RULES4 + " ] || { echo 'Cannot read " + RULES4 + "' >&2; exit 1; }\n" +
    'v=$(ufw version 2>/dev/null | head -n 1)\n' +
    "s=$(ufw status 2>&1 | grep -v '^WARN' | head -n 1)\n" +
    "printf 'SrvBoxUfw.Version\\t%s\\n' \"$v\"\n" +
    "printf 'SrvBoxUfw.Status\\t%s\\n' \"$s\"\n" +
    'echo SrvBoxUfw.Defaults\n' +
    "grep -E '^(IPV6|DEFAULT_[A-Z]+_POLICY)=' /etc/default/ufw 2>/dev/null\n" +
    'echo SrvBoxUfw.Conf\n' +
    "grep -E '^LOGLEVEL=' /etc/ufw/ufw.conf 2>/dev/null\n" +
    'echo SrvBoxUfw.V4\n' +
    "grep '^" + TUPLE_PREFIX + "' " + RULES4 + " 2>/dev/null\n" +
    'echo SrvBoxUfw.V6\n' +
    "grep '^" + TUPLE_PREFIX + "' " + RULES6 + " 2>/dev/null; [ $? -le 1 ] || echo SrvBoxUfw.V6Unreadable\n" +
    'echo SrvBoxUfw.Apps\n' +
    'ufw app info all 2>/dev/null\n' +
    'exit 0\n';
}

function keyValues(lines: string[]): Record<string, string> {
  const map: Record<string, string> = {};
  for (const line of lines) {
    const eq: number = line.indexOf('=');
    if (eq <= 0) {
      continue;
    }
    let v: string = line.substring(eq + 1).trim();
    if (v.startsWith('"') || v.startsWith("'")) {
      v = v.substring(1);
    }
    if (v.endsWith('"') || v.endsWith("'")) {
      v = v.substring(0, v.length - 1);
    }
    map[line.substring(0, eq).trim()] = v;
  }
  return map;
}

function policyFromTarget(v: string): string | null {
  const up: string = v.toUpperCase();
  if (up === 'ACCEPT') {
    return 'allow';
  }
  if (up === 'DROP') {
    return 'deny';
  }
  if (up === 'REJECT') {
    return 'reject';
  }
  return null;
}

function decodeComment(hex: string): string | null {
  if (hex.length === 0 || hex.length % 2 !== 0 || !/^[0-9A-Fa-f]*$/.test(hex)) {
    return null;
  }
  const bytes: Uint8Array = new Uint8Array(hex.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = parseInt(hex.substring(i * 2, i * 2 + 2), 16);
  }
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}

function ufwActionFromName(v: string): string | null {
  if (v === 'allow' || v === 'deny' || v === 'reject' || v === 'limit') {
    return v;
  }
  return null;
}

function ufwDirectionFromToken(v: string): string | null {
  if (v === 'in' || v === 'out') {
    return v;
  }
  return null;
}

function parseTuple(tuples: string[], ipVersion: string): UfwRule | null {
  const line: string = tuples[0];
  const rest: string = line.substring(TUPLE_PREFIX.length);
  let fields: string[] = rest.trim().split(' ').filter((s: string): boolean => s.length > 0);
  let comment: string | null = null;
  const last: string = fields[fields.length - 1];
  if (last !== undefined && last.startsWith('comment=')) {
    comment = decodeComment(last.substring('comment='.length));
    fields = fields.slice(0, fields.length - 1);
  }
  if (fields.length !== 7 && fields.length !== 9) {
    return null;
  }
  let routed: boolean = false;
  let head: string = fields[0];
  if (head.startsWith('route:')) {
    routed = true;
    head = head.substring('route:'.length);
  }
  let actionName: string = head;
  let log: string | null = null;
  const us: number = head.indexOf('_');
  if (us >= 0) {
    actionName = head.substring(0, us);
    const logToken: string = head.substring(us + 1);
    if (logToken !== 'log' && logToken !== 'log-all') {
      return null;
    }
    log = logToken;
  }
  const action: string | null = ufwActionFromName(actionName);
  if (action === null) {
    return null;
  }
  let direction: string | null = null;
  let interfaceIn: string | null = null;
  let interfaceOut: string | null = null;
  const dirParts: string[] = fields[fields.length - 1].split('!');
  for (const part of dirParts) {
    const us2: number = part.indexOf('_');
    const dir: string = us2 >= 0 ? part.substring(0, us2) : part;
    const iface: string | null = us2 >= 0 ? part.substring(us2 + 1) : null;
    const d: string | null = ufwDirectionFromToken(dir);
    if (d === null) {
      return null;
    }
    if (direction === null) {
      direction = d;
    }
    if (d === 'in') {
      interfaceIn = iface;
    } else {
      interfaceOut = iface;
    }
  }
  const hasApps: boolean = fields.length === 9;
  const orNone = (v: string): string | null => v !== 'any' ? v : null;
  const addressOf = (v: string): string | null => (v !== ANY4 && v !== ANY6) ? v : null;
  const appOf = (v: string): string | null => v !== '-' ? v.split('%20').join(' ') : null;
  const rule: UfwRule = new UfwRule();
  rule.action = action;
  rule.log = log;
  rule.routed = routed;
  rule.direction = direction !== null ? direction : 'in';
  rule.protocol = orNone(fields[1]);
  rule.to.port = orNone(fields[2]);
  rule.to.address = addressOf(fields[3]);
  rule.from.port = orNone(fields[4]);
  rule.from.address = addressOf(fields[5]);
  if (hasApps) {
    rule.to.app = appOf(fields[6]);
    rule.from.app = appOf(fields[7]);
  }
  rule.interfaceIn = interfaceIn;
  rule.interfaceOut = interfaceOut;
  rule.comment = comment;
  rule.ipVersion = ipVersion;
  rule.tuples = tuples.slice();
  return rule;
}

function v4Twin(v6Tuple: string): string {
  if (!v6Tuple.startsWith(TUPLE_PREFIX)) {
    return v6Tuple;
  }
  const fields: string[] = v6Tuple.substring(TUPLE_PREFIX.length).split(' ');
  if (fields.length < 7) {
    return v6Tuple;
  }
  if (fields[3] === ANY6) {
    fields[3] = ANY4;
  }
  if (fields[5] === ANY6) {
    fields[5] = ANY4;
  }
  return TUPLE_PREFIX + fields.join(' ');
}

export function mergeUfwRules(v4: string[], v6: string[]): UfwRule[] {
  const twins: Record<string, string> = {};
  for (const t of v6) {
    twins[v4Twin(t)] = t;
  }
  const merged: Record<string, boolean> = {};
  const rules: UfwRule[] = [];
  for (const tuple of v4) {
    const twin: string | undefined = twins[tuple];
    const tuples: string[] = twin !== undefined ? [tuple, twin] : [tuple];
    const rule: UfwRule | null = parseTuple(tuples, twin !== undefined ? 'both' : 'v4');
    if (rule === null) {
      continue;
    }
    if (twin !== undefined) {
      merged[twin] = true;
    }
    rules.push(rule);
  }
  for (const tuple of v6) {
    if (merged[tuple] === true) {
      continue;
    }
    const rule: UfwRule | null = parseTuple([tuple], 'v6');
    if (rule !== null) {
      rules.push(rule);
    }
  }
  return rules;
}

export function parseUfwApps(lines: string[]): UfwApp[] {
  const apps: UfwApp[] = [];
  let current: UfwApp | null = null;
  let inPorts: boolean = false;
  for (const line of lines) {
    if (line.startsWith('Profile: ')) {
      if (current !== null) {
        apps.push(current);
      }
      current = new UfwApp();
      current.name = line.substring('Profile: '.length).trim();
      inPorts = false;
    } else if (line === 'Ports:' || line === 'Port:') {
      inPorts = true;
    } else if (inPorts && line.startsWith(' ')) {
      const v: string = line.trim();
      if (v.length > 0 && current !== null) {
        const p: UfwAppPort = new UfwAppPort();
        const slash: number = v.indexOf('/');
        if (slash >= 0) {
          p.port = v.substring(0, slash);
          p.protocol = v.substring(slash + 1);
        } else {
          p.port = v;
        }
        current.ports.push(p);
      }
    } else {
      inPorts = false;
    }
  }
  if (current !== null) {
    apps.push(current);
  }
  return apps;
}

export function ufwParse(output: string): UfwSnapshot | string {
  const sections: Record<string, string[]> = {};
  let section: string | null = null;
  let version: string | null = null;
  let status: string | null = null;
  let v6Unreadable: boolean = false;
  const lines: string[] = output.replace(/\r/g, '').split('\n');
  for (const raw of lines) {
    const line: string = raw.trimEnd();
    if (line.startsWith('SrvBoxUfw.Version\t')) {
      version = line.substring('SrvBoxUfw.Version\t'.length).trim();
      continue;
    }
    if (line.startsWith('SrvBoxUfw.Status\t')) {
      status = line.substring('SrvBoxUfw.Status\t'.length).trim();
      continue;
    }
    if (line === 'SrvBoxUfw.V6Unreadable') {
      v6Unreadable = true;
      continue;
    }
    if (line === 'SrvBoxUfw.Defaults' || line === 'SrvBoxUfw.Conf' || line === 'SrvBoxUfw.V4' ||
      line === 'SrvBoxUfw.V6' || line === 'SrvBoxUfw.Apps') {
      section = line;
      sections[line] = [];
      continue;
    }
    if (section !== null && line.length > 0) {
      sections[section].push(line);
    }
  }
  if (status === null) {
    return 'Unable to read the ufw status';
  }
  const defaults: Record<string, string> = keyValues(sections['SrvBoxUfw.Defaults'] ?? []);
  const conf: Record<string, string> = keyValues(sections['SrvBoxUfw.Conf'] ?? []);
  const ipv6Str: string | undefined = defaults['IPV6'];
  const ipv6: boolean = ipv6Str === undefined || ipv6Str.toLowerCase() !== 'no';
  if (ipv6 && v6Unreadable) {
    return 'Cannot read ' + RULES6;
  }
  const s: UfwSnapshot = new UfwSnapshot();
  s.statusLine = status;
  if (status === 'Status: active') {
    s.active = true;
  } else if (status === 'Status: inactive') {
    s.active = false;
  }
  if (version !== null) {
    s.version = version.startsWith('ufw') && version.length > 3 && version[3] === ' '
      ? version.substring(4).trim() : version;
  }
  const level: string | undefined = conf['LOGLEVEL'];
  if (level !== undefined) {
    const low: string = level.toLowerCase();
    if (low === 'off' || low === 'low' || low === 'medium' || low === 'high' || low === 'full') {
      s.logLevel = low;
    }
  }
  s.ipv6 = ipv6;
  const inc: string | undefined = defaults['DEFAULT_INPUT_POLICY'];
  s.incoming = inc === undefined ? null : policyFromTarget(inc);
  const out: string | undefined = defaults['DEFAULT_OUTPUT_POLICY'];
  s.outgoing = out === undefined ? null : policyFromTarget(out);
  const fwd: string | undefined = defaults['DEFAULT_FORWARD_POLICY'];
  s.routed = fwd === undefined ? null : policyFromTarget(fwd);
  s.rules = mergeUfwRules(sections['SrvBoxUfw.V4'] ?? [],
    ipv6 ? sections['SrvBoxUfw.V6'] ?? [] : []);
  s.apps = parseUfwApps(sections['SrvBoxUfw.Apps'] ?? []);
  return s;
}

function ruleJudge(r: UfwRule, a: FwAccess): Judged | null {
  if (r.routed || r.direction !== 'in') {
    return null;
  }
  if (r.protocol !== null && r.protocol !== 'tcp') {
    return null;
  }
  if (!portSpecCovers(r.to.port, a.port)) {
    return null;
  }
  const client: IpBytes | null = a.client !== null ? parseAddress(a.client) : null;
  if (client !== null) {
    const other: string = client.v6 ? 'v4' : 'v6';
    if (r.ipVersion === other) {
      return null;
    }
  }
  let sure: boolean = r.interfaceIn === null && r.from.port === null;
  const server: IpBytes | null = a.server !== null ? parseAddress(a.server) : null;
  const pairs: Array<Array<Object | null>> = [[r.from.address, client], [r.to.address, server]];
  for (const pair of pairs) {
    const network: string | null = pair[0] as string | null;
    if (network === null) {
      continue;
    }
    const h: boolean | null = holds(network, pair[1] as IpBytes | null);
    if (h === false) {
      return null;
    }
    if (h === null) {
      sure = false;
    }
  }
  const j: Judged = new Judged();
  j.sure = sure;
  j.verdict = r.action === 'allow' ? REACH_OPEN : r.action === 'limit' ? REACH_LIMITED : REACH_BLOCKED;
  return j;
}

export function ufwReach(s: UfwSnapshot, access: FwAccess, active: boolean | null,
  rules: UfwRule[] | null, incoming: string | null): string {
  const isActive: boolean | null = active !== null ? active : s.active;
  if (isActive === false) {
    return REACH_OPEN;
  }
  const client: IpBytes | null = access.client !== null ? parseAddress(access.client) : null;
  if (!s.ipv6 && client !== null && client.v6) {
    return REACH_OPEN;
  }
  const list: UfwRule[] = rules !== null ? rules : s.rules;
  const policy: string | null = incoming !== null ? incoming : s.incoming;
  const fallback: string = policy === 'allow' ? REACH_OPEN :
    policy === 'deny' || policy === 'reject' ? REACH_BLOCKED : REACH_UNKNOWN;
  const checks: Judged[] = [];
  for (const r of list) {
    const j: Judged | null = ruleJudge(r, access);
    if (j !== null) {
      checks.push(j);
    }
  }
  return decideChecks(checks, fallback);
}

export function draftAsRules(d: UfwRuleDraft, apps: UfwApp[]): UfwRule[] {
  const orNone = (v: string): string | null => v.trim().length > 0 ? v.trim() : null;
  let ports: UfwAppPort[] = [];
  if (d.app === null) {
    const p: UfwAppPort = new UfwAppPort();
    p.port = d.port.trim();
    p.protocol = d.protocol;
    ports = [p];
  } else {
    for (const a of apps) {
      if (a.name === d.app) {
        ports = a.ports;
        break;
      }
    }
  }
  const family: string = (d.from.indexOf(':') >= 0 || d.to.indexOf(':') >= 0) ? 'v6'
    : (d.from.trim().length > 0 || d.to.trim().length > 0) ? 'v4' : 'both';
  const rules: UfwRule[] = [];
  for (const spec of ports) {
    const r: UfwRule = new UfwRule();
    r.action = d.action;
    r.direction = d.direction;
    r.routed = d.routed;
    r.protocol = spec.protocol;
    r.to.address = orNone(d.to);
    r.to.port = orNone(spec.port);
    r.to.app = d.app;
    r.from.address = orNone(d.from);
    r.from.port = orNone(d.sourcePort);
    r.interfaceIn = orNone(draftIfaceIn(d));
    r.interfaceOut = orNone(draftIfaceOut(d));
    r.ipVersion = family;
    rules.push(r);
  }
  return rules;
}

export function ufwWithRules(s: UfwSnapshot, added: UfwRule[], prepend: boolean): UfwRule[] {
  const out: UfwRule[] = [];
  if (prepend) {
    for (const r of added) {
      out.push(r);
    }
    for (const r of s.rules) {
      out.push(r);
    }
  } else {
    for (const r of s.rules) {
      out.push(r);
    }
    for (const r of added) {
      out.push(r);
    }
  }
  return out;
}

function portIssue(spec: string, protocol: string | null): string | null {
  let weight: number = 0;
  for (const part of spec.split(',')) {
    const m: RegExpMatchArray | null = part.match(PORT_ITEM_RE);
    if (m === null) {
      return 'invalidPort';
    }
    const start: number = Number(m[1]);
    const end: number = m[2] !== undefined ? Number(m[2]) : -1;
    if (start < 1 || start > 65535) {
      return 'invalidPort';
    }
    if (end !== -1 && (end <= start || end > 65535)) {
      return 'invalidPort';
    }
    weight += end === -1 ? 1 : 2;
  }
  if (weight > 15) {
    return 'tooManyPorts';
  }
  if (weight > 1 && protocol === null) {
    return 'portsNeedProtocol';
  }
  return null;
}

export function ufwValidateDraft(d: UfwRuleDraft): string | null {
  const port: string = d.app === null ? d.port.trim() : '';
  const sourcePort: string = d.sourcePort.trim();
  const from: string = d.from.trim();
  const to: string = d.to.trim();
  if (d.app === null && port.length === 0 && sourcePort.length === 0 && from.length === 0 &&
    to.length === 0 && draftIfaceIn(d).length === 0 && draftIfaceOut(d).length === 0) {
    return 'nothingMatched';
  }
  const protocol: string | null = d.app === null ? d.protocol : null;
  if (protocol !== null && UFW_PROTOCOLS.indexOf(protocol) < 0) {
    return 'invalidProtocol';
  }
  const specs: string[] = port.length > 0 ? [port, sourcePort] : [sourcePort];
  for (const spec of specs) {
    if (spec.length === 0) {
      continue;
    }
    const issue: string | null = portIssue(spec, protocol);
    if (issue !== null) {
      return issue;
    }
  }
  let fromFamily: boolean | null | undefined = from.length > 0 ? familyOf(from) : undefined;
  let toFamily: boolean | null | undefined = to.length > 0 ? familyOf(to) : undefined;
  if (fromFamily === null || toFamily === null) {
    return 'invalidAddress';
  }
  if (fromFamily !== undefined && toFamily !== undefined && fromFamily !== toFamily) {
    return 'mixedIpVersions';
  }
  const ifaces: string[] = [draftIfaceIn(d), draftIfaceOut(d)];
  for (const name of ifaces) {
    if (name.length > 0 && !validInterface(name)) {
      return 'invalidInterface';
    }
  }
  if (d.comment.indexOf("'") >= 0 || hasControl(d.comment)) {
    return 'invalidComment';
  }
  return null;
}

export const UFW_ENABLE: string = 'ufw --force enable';
export const UFW_DISABLE: string = 'ufw disable';
export const UFW_RELOAD: string = 'ufw reload';

export function ufwPolicyCommand(chain: string, policy: string): string {
  return 'ufw default ' + policy + ' ' + chain;
}

export function ufwLoggingCommand(level: string): string {
  return 'ufw logging ' + level;
}

export function ufwAllowTcpCommand(port: number): string {
  return 'ufw prepend allow in proto tcp from any to any port ' + port.toString();
}

export function ufwAddCommand(d: UfwRuleDraft): string {
  const port: string = d.port.trim();
  const sourcePort: string = d.sourcePort.trim();
  const from: string = d.from.trim();
  const to: string = d.to.trim();
  const ifaceIn: string = draftIfaceIn(d);
  const ifaceOut: string = draftIfaceOut(d);
  const iface: string = ifaceIn.length === 0 ? ifaceOut : ifaceIn;
  const comment: string = d.comment.trim();
  const words: string[] = ['ufw'];
  if (d.routed) {
    words.push('route');
  }
  if (d.prepend) {
    words.push('prepend');
  }
  words.push(d.action);
  if (d.routed) {
    if (ifaceIn.length > 0) {
      words.push('in');
      words.push('on');
      words.push(shellQuote(ifaceIn));
    }
    if (ifaceOut.length > 0) {
      words.push('out');
      words.push('on');
      words.push(shellQuote(ifaceOut));
    }
  } else {
    words.push(d.direction);
    if (iface.length > 0) {
      words.push('on');
      words.push(shellQuote(iface));
    }
  }
  if (d.log !== null) {
    words.push(d.log);
  }
  if (d.app === null && d.protocol !== null) {
    words.push('proto');
    words.push(d.protocol);
  }
  words.push('from');
  words.push(from.length === 0 ? 'any' : shellQuote(from));
  if (sourcePort.length > 0) {
    words.push('port');
    words.push(sourcePort);
  }
  words.push('to');
  words.push(to.length === 0 ? 'any' : shellQuote(to));
  if (d.app !== null) {
    words.push('app');
    words.push(shellQuote(d.app));
  } else if (port.length > 0) {
    words.push('port');
    words.push(port);
  }
  if (comment.length > 0) {
    words.push('comment');
    words.push(shellQuote(comment));
  }
  return words.join(' ');
}

export function ufwDeleteCommands(rule: UfwRule): string[] {
  const out: string[] = [];
  for (const tuple of rule.tuples) {
    out.push('t=' + shellQuote(tuple));
    out.push('n=$(grep -h "^' + TUPLE_PREFIX + '" ' + RULES4 + ' ' + RULES6 +
      ' 2>/dev/null | grep -nxF -e "$t" | head -n 1 | cut -d: -f1)');
    out.push('[ -n "$n" ] || { echo "Rule not found: $t" >&2; exit 3; }');
    out.push('ufw --force delete "$n"');
  }
  return out;
}

export class FwdPort {
  port: string = '';
  protocol: string = '';
}

export class FwdRichRule {
  raw: string = '';
  priority: number = 0;
  family: string | null = null;
  source: string | null = null;
  sourceNot: boolean = false;
  sourceOther: boolean = false;
  destination: string | null = null;
  destinationNot: boolean = false;
  element: string | null = null;
  service: string | null = null;
  port: string | null = null;
  protocol: string | null = null;
  action: string | null = null;
  limited: boolean = false;
}

const FWD_ELEMENTS: string[] = ['service', 'port', 'protocol', 'icmp-block', 'icmp-type',
  'masquerade', 'forward-port', 'source-port', 'tcp-mss-clamp'];
const FWD_ACTIONS: string[] = ['accept', 'reject', 'drop', 'mark'];

export function parseFwdRichRule(raw: string): FwdRichRule {
  const rule: FwdRichRule = new FwdRichRule();
  rule.raw = raw;
  const re: RegExp = /([A-Za-z0-9_-]+)="([^"]*)"|(\S+)/g;
  let context: string | null = null;
  let m: RegExpExecArray | null = re.exec(raw);
  while (m !== null) {
    const word: string | null = m[3] !== undefined ? m[3] : null;
    if (word !== null) {
      if (word === 'not') {
        if (context === 'source') {
          rule.sourceNot = true;
        } else if (context === 'destination') {
          rule.destinationNot = true;
        }
      } else if (word === 'limit') {
        if (context !== null && FWD_ACTIONS.indexOf(context) >= 0) {
          rule.limited = true;
        }
        context = 'limit';
      } else {
        context = word;
        if (FWD_ELEMENTS.indexOf(word) >= 0) {
          rule.element = word;
        }
        if (FWD_ACTIONS.indexOf(word) >= 0) {
          rule.action = word;
        }
      }
      m = re.exec(raw);
      continue;
    }
    const key: string = m[1];
    const value: string = m[2];
    if (context === 'rule' && key === 'priority') {
      rule.priority = Number(value) || 0;
    } else if (context === 'rule' && key === 'family') {
      rule.family = value;
    } else if (context === 'source' && key === 'address') {
      rule.source = value;
    } else if (context === 'source' && (key === 'ipset' || key === 'mac')) {
      rule.sourceOther = true;
    } else if (context === 'destination' && key === 'address') {
      rule.destination = value;
    } else if (context === 'service' && key === 'name') {
      rule.service = value;
    } else if (context === 'port' && key === 'port') {
      rule.port = value;
    } else if ((context === 'port' && key === 'protocol') || (context === 'protocol' && key === 'value')) {
      rule.protocol = value;
    }
    m = re.exec(raw);
  }
  return rule;
}

export class FwdZone {
  name: string = '';
  target: string = 'default';
  active: boolean = false;
  interfaces: string[] = [];
  sources: string[] = [];
  services: string[] = [];
  ports: FwdPort[] = [];
  protocols: string[] = [];
  sourcePorts: FwdPort[] = [];
  forwardPorts: string[] = [];
  richRules: FwdRichRule[] = [];
  masquerade: boolean = false;
}

export function cloneFwdZone(z: FwdZone): FwdZone {
  const c: FwdZone = new FwdZone();
  c.name = z.name;
  c.target = z.target;
  c.active = z.active;
  c.interfaces = z.interfaces.slice();
  c.sources = z.sources.slice();
  c.services = z.services.slice();
  c.ports = z.ports.slice();
  c.protocols = z.protocols.slice();
  c.sourcePorts = z.sourcePorts.slice();
  c.forwardPorts = z.forwardPorts.slice();
  c.richRules = z.richRules.slice();
  c.masquerade = z.masquerade;
  return c;
}

export class FwdPolicy {
  name: string = '';
  target: string = 'CONTINUE';
  egressHost: boolean = false;
  decides: boolean = false;
}

export class FwdSnapshot {
  running: boolean = false;
  version: string | null = null;
  defaultZone: string | null = null;
  panic: boolean = false;
  runtime: FwdZone[] | null = null;
  permanent: FwdZone[] = [];
  services: Record<string, FwdPort[]> = {};
  serviceNames: string[] = [];
  policies: FwdPolicy[] = [];
}

export function fwdZones(s: FwdSnapshot): FwdZone[] {
  return s.runtime !== null ? s.runtime : s.permanent;
}

export function fwdFindZone(s: FwdSnapshot, name: string, permanent: boolean): FwdZone | null {
  const list: FwdZone[] = permanent ? s.permanent : fwdZones(s);
  for (const z of list) {
    if (z.name === name) {
      return z;
    }
  }
  return null;
}

function fwdPortCovers(p: FwdPort, port: number, protocol: string): boolean {
  return p.protocol === protocol && portSpecCovers(p.port, port);
}

function fwdTargetFromToken(v: string): string | null {
  if (v === 'REJECT') {
    return '%%REJECT%%';
  }
  if (v === 'default' || v === 'ACCEPT' || v === 'DROP' || v === '%%REJECT%%') {
    return v;
  }
  return null;
}

function richJudge(r: FwdRichRule, a: FwAccess, services: Record<string, FwdPort[]>): Judged | null {
  let verdict: string;
  if (r.action === 'accept' && r.limited) {
    verdict = REACH_LIMITED;
  } else if (r.action === 'accept') {
    verdict = REACH_OPEN;
  } else if (r.action === 'reject' || r.action === 'drop') {
    verdict = REACH_BLOCKED;
  } else {
    return null;
  }
  let sure: boolean = true;
  const client: IpBytes | null = a.client !== null ? parseAddress(a.client) : null;
  if (client !== null && r.family !== null) {
    if (r.family !== (client.v6 ? 'ipv6' : 'ipv4')) {
      return null;
    }
  } else if (client === null && r.family !== null) {
    sure = false;
  }
  if (r.sourceOther) {
    sure = false;
  }
  const server: IpBytes | null = a.server !== null ? parseAddress(a.server) : null;
  const checks: Array<Array<Object | null>> = [[r.source, client, r.sourceNot],
    [r.destination, server, r.destinationNot]];
  for (const check of checks) {
    const network: string | null = check[0] as string | null;
    if (network === null) {
      continue;
    }
    const h: boolean | null = holds(network, check[1] as IpBytes | null);
    if (h === null) {
      sure = false;
    } else if (h === (check[2] as boolean)) {
      return null;
    }
  }
  if (r.element !== null) {
    if (r.element === 'service') {
      const ports: FwdPort[] | undefined = r.service !== null ? services[r.service] : undefined;
      if (ports === undefined) {
        sure = false;
      } else {
        let covered: boolean = false;
        for (const p of ports) {
          if (fwdPortCovers(p, a.port, 'tcp')) {
            covered = true;
            break;
          }
        }
        if (!covered) {
          return null;
        }
      }
    } else if (r.element === 'port') {
      if (r.protocol !== 'tcp' || !portSpecCovers(r.port, a.port)) {
        return null;
      }
    } else if (r.element === 'protocol') {
      if (r.protocol !== 'tcp') {
        return null;
      }
    } else if (r.element === 'source-port') {
      sure = false;
    } else {
      return null;
    }
  }
  const j: Judged = new Judged();
  j.verdict = verdict;
  j.sure = sure;
  return j;
}

function pickRichByPriority(rich: FwdRichRule[], mode: string, a: FwAccess,
  services: Record<string, FwdPort[]>): Judged[] {
  const out: Judged[] = [];
  for (const r of rich) {
    let match: boolean = false;
    if (mode === 'below') {
      match = r.priority < 0;
    } else if (mode === 'zero') {
      match = r.priority === 0;
    } else if (mode === 'above') {
      match = r.priority > 0;
    }
    if (match) {
      const j: Judged | null = richJudge(r, a, services);
      if (j !== null) {
        out.push(j);
      }
    }
  }
  return out;
}

function zoneReach(z: FwdZone, a: FwAccess, services: Record<string, FwdPort[]>): string {
  const checks: Judged[] = [];
  for (const spec of z.forwardPorts) {
    let proto: string | null = null;
    let port: string | null = null;
    for (const part of spec.split(':')) {
      const eq: number = part.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const k: string = part.substring(0, eq);
      const v: string = part.substring(eq + 1);
      if (k === 'proto') {
        proto = v;
      } else if (k === 'port') {
        port = v;
      }
    }
    if (proto === 'tcp' && portSpecCovers(port, a.port)) {
      const j: Judged = new Judged();
      j.verdict = REACH_BLOCKED;
      j.sure = false;
      checks.push(j);
    }
  }
  const rich: FwdRichRule[] = z.richRules.slice().sort((x: FwdRichRule, y: FwdRichRule): number => x.priority - y.priority);
  const below: Judged[] = pickRichByPriority(rich, 'below', a, services);
  for (const j of below) {
    checks.push(j);
  }
  const atZero: Judged[] = pickRichByPriority(rich, 'zero', a, services);
  for (const j of atZero) {
    if (j.verdict === REACH_BLOCKED) {
      checks.push(j);
    }
  }
  let admitted: boolean = z.protocols.indexOf('tcp') >= 0;
  if (!admitted) {
    for (const p of z.ports) {
      if (fwdPortCovers(p, a.port, 'tcp')) {
        admitted = true;
        break;
      }
    }
  }
  if (!admitted) {
    for (const name of z.services) {
      const ports: FwdPort[] | undefined = services[name];
      if (ports === undefined) {
        continue;
      }
      for (const p of ports) {
        if (fwdPortCovers(p, a.port, 'tcp')) {
          admitted = true;
          break;
        }
      }
      if (admitted) {
        break;
      }
    }
  }
  if (admitted) {
    const j: Judged = new Judged();
    j.verdict = REACH_OPEN;
    j.sure = true;
    checks.push(j);
  }
  for (const name of z.services) {
    if (services[name] === undefined) {
      const j: Judged = new Judged();
      j.verdict = REACH_OPEN;
      j.sure = false;
      checks.push(j);
      break;
    }
  }
  for (const p of z.sourcePorts) {
    if (p.protocol === 'tcp') {
      const j: Judged = new Judged();
      j.verdict = REACH_OPEN;
      j.sure = false;
      checks.push(j);
      break;
    }
  }
  for (const j of atZero) {
    if (j.verdict !== REACH_BLOCKED) {
      checks.push(j);
    }
  }
  const above: Judged[] = pickRichByPriority(rich, 'above', a, services);
  for (const j of above) {
    checks.push(j);
  }
  const fallback: string = z.target === 'ACCEPT' ? REACH_OPEN : REACH_BLOCKED;
  return decideChecks(checks, fallback);
}

export function fwdZonesFor(s: FwdSnapshot, a: FwAccess, zones: FwdZone[] | null,
  defaultZone: string | null): FwdZone[] {
  const list: FwdZone[] = zones !== null ? zones : fwdZones(s);
  const defZone: string | null = defaultZone !== null ? defaultZone : s.defaultZone;
  const client: IpBytes | null = a.client !== null ? parseAddress(a.client) : null;
  const bySource: number[] = [];
  let sourceUnknown: boolean = false;
  for (let i = 0; i < list.length; i++) {
    for (const source of list[i].sources) {
      const h: boolean | null = holds(source, client);
      if (h === true) {
        bySource.push(i);
      } else if (h === null) {
        sourceUnknown = true;
      }
    }
  }
  const candidates: number[] = [];
  const add = (i: number): void => {
    if (candidates.indexOf(i) < 0) {
      candidates.push(i);
    }
  };
  if (bySource.length > 0 && !sourceUnknown) {
    for (const i of bySource) {
      add(i);
    }
    const out: FwdZone[] = [];
    for (const i of candidates) {
      out.push(list[i]);
    }
    return out;
  }
  const byInterface: number[] = [];
  for (let i = 0; i < list.length; i++) {
    if (a.iface === null) {
      if (list[i].interfaces.length > 0) {
        byInterface.push(i);
      }
    } else if (list[i].interfaces.indexOf(a.iface) >= 0) {
      byInterface.push(i);
    }
  }
  for (const i of bySource) {
    add(i);
  }
  if (sourceUnknown) {
    for (let i = 0; i < list.length; i++) {
      if (list[i].sources.length > 0) {
        add(i);
      }
    }
  }
  for (const i of byInterface) {
    add(i);
  }
  if (defZone !== null) {
    for (let i = 0; i < list.length; i++) {
      if (list[i].name === defZone) {
        if (a.iface === null || byInterface.length === 0) {
          add(i);
        }
        break;
      }
    }
  }
  const out: FwdZone[] = [];
  for (const i of candidates) {
    out.push(list[i]);
  }
  return out;
}

export function fwdReach(s: FwdSnapshot, a: FwAccess, running: boolean | null,
  panic: boolean | null, zones: FwdZone[] | null, defaultZone: string | null): string {
  const isRunning: boolean = running !== null ? running : s.running;
  if (!isRunning) {
    return REACH_OPEN;
  }
  const isPanic: boolean = panic !== null ? panic : s.panic;
  if (isPanic) {
    return REACH_BLOCKED;
  }
  const candidates: FwdZone[] = fwdZonesFor(s, a, zones, defaultZone);
  if (candidates.length === 0) {
    return REACH_UNKNOWN;
  }
  const seen: string[] = [];
  for (const z of candidates) {
    const r: string = zoneReach(z, a, s.services);
    if (seen.indexOf(r) < 0) {
      seen.push(r);
    }
  }
  let reach: string;
  if (seen.length === 1) {
    reach = seen[0];
  } else {
    let allAdmit: boolean = true;
    for (const r of seen) {
      if (!reachAdmits(r)) {
        allAdmit = false;
        break;
      }
    }
    reach = allAdmit ? REACH_LIMITED : REACH_UNKNOWN;
  }
  if (reachAdmits(reach)) {
    for (const p of s.policies) {
      if (p.egressHost && p.decides) {
        return REACH_UNKNOWN;
      }
    }
  }
  return reach;
}

export function fwdZoneDigest(z: FwdZone): string {
  const sorted = (items: string[]): string => {
    const copy: string[] = items.slice();
    copy.sort();
    return copy.join(' ');
  };
  const specs = (ports: FwdPort[]): string[] => {
    const out: string[] = [];
    for (const p of ports) {
      out.push(p.port + '/' + p.protocol);
    }
    return out;
  };
  return [
    z.target,
    z.masquerade.toString(),
    sorted(z.sources),
    sorted(z.services),
    sorted(specs(z.ports)),
    sorted(z.protocols),
    sorted(specs(z.sourcePorts)),
    sorted(z.forwardPorts),
    sorted(z.richRules.map((r: FwdRichRule): string => r.raw))
  ].join(' | ');
}

export function fwdDrifted(s: FwdSnapshot): boolean {
  if (s.runtime === null) {
    return false;
  }
  const saved: Record<string, string> = {};
  for (const z of s.permanent) {
    saved[z.name] = fwdZoneDigest(z);
  }
  const loaded: Record<string, boolean> = {};
  for (const z of s.runtime) {
    loaded[z.name] = true;
    const digest: string | undefined = saved[z.name];
    if (digest === undefined || digest !== fwdZoneDigest(z)) {
      return true;
    }
  }
  for (const z of s.permanent) {
    if (loaded[z.name] !== true) {
      return true;
    }
  }
  return false;
}

export function fwdShutByReload(s: FwdSnapshot, accesses: FwAccess[]): FwAccess[] {
  const out: FwAccess[] = [];
  for (const a of accesses) {
    const nowReach: string = fwdReach(s, a, null, null, s.runtime, null);
    const savedReach: string = fwdReach(s, a, true, null, s.permanent, null);
    if (reachAdmits(nowReach) && !reachAdmits(savedReach)) {
      out.push(a);
    }
  }
  return out;
}

export function fwdReadScript(): string {
  return ENV_LINE + '\n' +
    'if firewall-cmd --state >/dev/null 2>&1; then\n' +
    '  echo SrvBoxFwd.Running\n' +
    '  printf \'SrvBoxFwd.Version\\t%s\\n\' "$(firewall-cmd --version 2>/dev/null)"\n' +
    '  printf \'SrvBoxFwd.Default\\t%s\\n\' "$(firewall-cmd --get-default-zone 2>/dev/null)"\n' +
    '  printf \'SrvBoxFwd.Panic\\t%s\\n\' "$(firewall-cmd --query-panic 2>/dev/null)"\n' +
    '  echo SrvBoxFwd.Runtime\n' +
    '  firewall-cmd --list-all-zones 2>/dev/null || echo SrvBoxFwd.Incomplete\n' +
    '  echo SrvBoxFwd.Permanent\n' +
    '  firewall-cmd --permanent --list-all-zones 2>/dev/null || echo SrvBoxFwd.Incomplete\n' +
    '  echo SrvBoxFwd.Policies\n' +
    '  firewall-cmd --list-all-policies 2>/dev/null || echo SrvBoxFwd.Incomplete\n' +
    'else\n' +
    '  printf \'SrvBoxFwd.Version\\t%s\\n\' "$(firewall-offline-cmd --version 2>/dev/null)"\n' +
    '  printf \'SrvBoxFwd.Default\\t%s\\n\' "$(firewall-offline-cmd --get-default-zone 2>/dev/null)"\n' +
    '  echo SrvBoxFwd.Permanent\n' +
    '  firewall-offline-cmd --list-all-zones 2>/dev/null || echo SrvBoxFwd.Incomplete\n' +
    'fi\n' +
    'echo SrvBoxFwd.Services\n' +
    'grep -H -o -E \'<(port|include) [^>]*>\' $(for d in /usr/lib/firewalld/services /etc/firewalld/services; do ls -d "$d"/*.xml 2>/dev/null; done) 2>/dev/null\n' +
    'echo SrvBoxFwd.ServiceNames\n' +
    'for d in /usr/lib/firewalld/services /etc/firewalld/services; do ls "$d" 2>/dev/null; done\n' +
    'exit 0\n';
}

class FwdBlock {
  header: string = '';
  fields: Record<string, string[]> = {};
  items: Record<string, string[]> = {};
}

function fwdBlocks(lines: string[]): FwdBlock[] {
  const blocks: FwdBlock[] = [];
  let key: string | null = null;
  for (const raw of lines) {
    if (raw.trim().length === 0) {
      continue;
    }
    if (raw.startsWith('\t')) {
      const block: FwdBlock | undefined = blocks[blocks.length - 1];
      if (block !== undefined && key !== null) {
        if (block.items[key] === undefined) {
          block.items[key] = [];
        }
        block.items[key].push(raw.trim());
      }
    } else if (raw.startsWith(' ')) {
      const block: FwdBlock | undefined = blocks[blocks.length - 1];
      const colon: number = raw.indexOf(':');
      if (block === undefined || colon < 0) {
        continue;
      }
      const k: string = raw.substring(0, colon).trim();
      const words: string[] = raw.substring(colon + 1).trim().split(' ')
        .filter((w: string): boolean => w.length > 0);
      block.fields[k] = words;
      key = k;
    } else {
      key = null;
      const b: FwdBlock = new FwdBlock();
      b.header = raw.trim();
      blocks.push(b);
    }
  }
  return blocks;
}

function blockFirst(b: FwdBlock, key: string): string | null {
  const f: string[] | undefined = b.fields[key];
  if (f !== undefined && f.length > 0) {
    return f[0];
  }
  return null;
}

function blockFlags(b: FwdBlock): string[] {
  const m: RegExpMatchArray | null = b.header.match(/^\S+\s+\(([^)]*)\)$/);
  if (m === null) {
    return [];
  }
  return m[1].split(',').map((s: string): string => s.trim()).filter((s: string): boolean => s.length > 0);
}

function parseFwdPortSpec(spec: string): FwdPort | null {
  const slash: number = spec.indexOf('/');
  if (slash <= 0 || slash >= spec.length - 1) {
    return null;
  }
  const p: FwdPort = new FwdPort();
  p.port = spec.substring(0, slash);
  p.protocol = spec.substring(slash + 1);
  return p;
}

function parseZones(lines: string[]): FwdZone[] {
  const out: FwdZone[] = [];
  for (const block of fwdBlocks(lines)) {
    const name: string = block.header.split(' ')[0];
    if (name.length === 0) {
      continue;
    }
    const z: FwdZone = new FwdZone();
    z.name = name;
    z.active = blockFlags(block).indexOf('active') >= 0;
    const target: string | null = blockFirst(block, 'target');
    z.target = target !== null ? (fwdTargetFromToken(target) ?? 'default') : 'default';
    z.interfaces = block.fields['interfaces'] !== undefined ? block.fields['interfaces'].slice() : [];
    z.sources = block.fields['sources'] !== undefined ? block.fields['sources'].slice() : [];
    z.services = block.fields['services'] !== undefined ? block.fields['services'].slice() : [];
    const portsOf = (k: string): FwdPort[] => {
      const specs: string[] | undefined = block.fields[k];
      const list: FwdPort[] = [];
      if (specs !== undefined) {
        for (const spec of specs) {
          const p: FwdPort | null = parseFwdPortSpec(spec);
          if (p !== null) {
            list.push(p);
          }
        }
      }
      return list;
    };
    z.ports = portsOf('ports');
    z.protocols = block.fields['protocols'] !== undefined ? block.fields['protocols'].slice() : [];
    z.sourcePorts = portsOf('source-ports');
    z.forwardPorts = block.items['forward-ports'] !== undefined ? block.items['forward-ports'].slice() : [];
    const rich: string[] | undefined = block.items['rich rules'];
    if (rich !== undefined) {
      for (const r of rich) {
        z.richRules.push(parseFwdRichRule(r));
      }
    }
    z.masquerade = blockFirst(block, 'masquerade') === 'yes';
    out.push(z);
  }
  return out;
}

function parsePolicies(lines: string[]): FwdPolicy[] {
  const out: FwdPolicy[] = [];
  for (const block of fwdBlocks(lines)) {
    if (blockFlags(block).indexOf('active') < 0) {
      continue;
    }
    const p: FwdPolicy = new FwdPolicy();
    p.name = block.header.split(' ')[0];
    p.target = blockFirst(block, 'target') ?? 'CONTINUE';
    p.decides = p.target !== 'CONTINUE';
    if (!p.decides) {
      const keys: string[] = ['services', 'ports', 'protocols', 'forward-ports'];
      for (const k of keys) {
        const f: string[] | undefined = block.fields[k];
        if (f !== undefined && f.length > 0) {
          p.decides = true;
          break;
        }
      }
    }
    if (!p.decides) {
      const rich: string[] | undefined = block.items['rich rules'];
      if (rich !== undefined) {
        for (const r of rich) {
          if (r.indexOf('icmp-type') < 0) {
            p.decides = true;
            break;
          }
        }
      }
    }
    const egress: string[] | undefined = block.fields['egress-zones'];
    p.egressHost = egress !== undefined && egress.indexOf('HOST') >= 0;
    out.push(p);
  }
  return out;
}

function parseServices(lines: string[]): Record<string, FwdPort[]> {
  const paths: string[] = [];
  const ownPorts: Record<string, FwdPort[]> = {};
  const ownIncludes: Record<string, string[]> = {};
  for (const line of lines) {
    const tag: number = line.indexOf(':<');
    if (tag < 0) {
      continue;
    }
    const path: string = line.substring(0, tag);
    if (paths.indexOf(path) < 0) {
      paths.push(path);
    }
    const element: string = line.substring(tag + 1);
    const name: string = path.substring(path.lastIndexOf('/') + 1).replace(/\.xml$/, '');
    if (element.startsWith('<include')) {
      const m: RegExpMatchArray | null = element.match(/service="([^"]*)"/);
      if (m !== null) {
        if (ownIncludes[name] === undefined) {
          ownIncludes[name] = [];
        }
        ownIncludes[name].push(m[1]);
      }
      continue;
    }
    const protoM: RegExpMatchArray | null = element.match(/protocol="([^"]*)"/);
    const portM: RegExpMatchArray | null = element.match(/port="([^"]*)"/);
    if (protoM !== null && portM !== null && portM[1].length > 0) {
      if (ownPorts[name] === undefined) {
        ownPorts[name] = [];
      }
      const p: FwdPort = new FwdPort();
      p.port = portM[1];
      p.protocol = protoM[1];
      ownPorts[name].push(p);
    }
  }
  paths.sort((a: string, b: string): number => {
    const ae: number = a.startsWith('/etc/') ? 1 : 0;
    const be: number = b.startsWith('/etc/') ? 1 : 0;
    return ae - be;
  });
  const merged: Record<string, FwdPort[]> = {};
  const mergedInc: Record<string, string[]> = {};
  for (const path of paths) {
    const name: string = path.substring(path.lastIndexOf('/') + 1).replace(/\.xml$/, '');
    merged[name] = ownPorts[name] !== undefined ? ownPorts[name] : [];
    mergedInc[name] = ownIncludes[name] !== undefined ? ownIncludes[name] : [];
  }
  const resolve = (name: string, seen: string[]): FwdPort[] => {
    if (seen.indexOf(name) >= 0) {
      return [];
    }
    seen.push(name);
    const ports: FwdPort[] = merged[name] !== undefined ? merged[name] : [];
    const out: FwdPort[] = ports.slice();
    const includes: string[] = mergedInc[name] !== undefined ? mergedInc[name] : [];
    for (const inc of includes) {
      const sub: FwdPort[] = resolve(inc, seen);
      for (const p of sub) {
        out.push(p);
      }
    }
    return out;
  };
  const result: Record<string, FwdPort[]> = {};
  const names: string[] = Object.keys(merged);
  for (const name of names) {
    result[name] = resolve(name, []);
  }
  return result;
}

export function fwdParse(output: string): FwdSnapshot | string {
  const sections: Record<string, string[]> = {};
  let section: string | null = null;
  let running: boolean = false;
  let version: string | null = null;
  let defaultZone: string | null = null;
  let panic: boolean = false;
  const lines: string[] = output.split('\n');
  for (const raw of lines) {
    const line: string = raw.trimEnd();
    if (line === 'SrvBoxFwd.Incomplete') {
      return 'firewalld did not list its zones and policies';
    }
    if (line === 'SrvBoxFwd.Running') {
      running = true;
    } else if (line.startsWith('SrvBoxFwd.Version\t')) {
      version = line.substring('SrvBoxFwd.Version\t'.length).trim();
    } else if (line.startsWith('SrvBoxFwd.Default\t')) {
      defaultZone = line.substring('SrvBoxFwd.Default\t'.length).trim();
    } else if (line.startsWith('SrvBoxFwd.Panic\t')) {
      panic = line.substring('SrvBoxFwd.Panic\t'.length).trim() === 'yes';
    } else if (line === 'SrvBoxFwd.Runtime' || line === 'SrvBoxFwd.Permanent' ||
      line === 'SrvBoxFwd.Policies' || line === 'SrvBoxFwd.Services' ||
      line === 'SrvBoxFwd.ServiceNames') {
      section = line;
      sections[line] = [];
    } else if (section !== null) {
      sections[section].push(raw.split('\r').join(''));
    }
  }
  const permanentLines: string[] | undefined = sections['SrvBoxFwd.Permanent'];
  if (permanentLines === undefined) {
    return 'Unable to read firewalld zones';
  }
  const s: FwdSnapshot = new FwdSnapshot();
  s.running = running;
  s.version = version !== null && version.length > 0 ? version : null;
  s.defaultZone = defaultZone !== null && defaultZone.length > 0 ? defaultZone : null;
  s.panic = panic;
  s.permanent = parseZones(permanentLines);
  const runtimeLines: string[] | undefined = sections['SrvBoxFwd.Runtime'];
  s.runtime = running && runtimeLines !== undefined ? parseZones(runtimeLines) : null;
  if (s.permanent.length === 0 || (s.runtime !== null && s.runtime.length === 0)) {
    return 'Unable to read firewalld zones';
  }
  s.policies = parsePolicies(sections['SrvBoxFwd.Policies'] ?? []);
  s.services = parseServices(sections['SrvBoxFwd.Services'] ?? []);
  const nameSet: string[] = [];
  const rawNames: string[] = sections['SrvBoxFwd.ServiceNames'] ?? [];
  for (const line of rawNames) {
    const n: string = line.trim().replace(/\.xml$/, '');
    if (n.length > 0 && nameSet.indexOf(n) < 0) {
      nameSet.push(n);
    }
  }
  s.serviceNames = nameSet.sort();
  return s;
}

export const FWD_RELOAD: string = 'firewall-cmd --reload';
export const FWD_RUNTIME_TO_PERMANENT: string = 'firewall-cmd --runtime-to-permanent';
export const FWD_PANIC_OFF: string = 'firewall-cmd --panic-off';
export const FWD_START: string =
  'if [ -d /run/systemd/system ]; then systemctl enable --now firewalld; else rc-update add firewalld default && rc-service firewalld start; fi';
export const FWD_STOP: string =
  'if [ -d /run/systemd/system ]; then systemctl disable --now firewalld; else rc-update del firewalld default >/dev/null 2>&1 || true; rc-service firewalld stop; fi';

function fwdBoth(running: boolean, args: string): string[] {
  if (running) {
    return ['firewall-cmd ' + args, 'firewall-cmd --permanent ' + args];
  }
  return ['firewall-offline-cmd ' + args];
}

function fwdItemArgs(zone: string, add: boolean, kind: string, value: string): string {
  return '--zone=' + shellQuote(zone) + ' --' + (add ? 'add' : 'remove') + '-' + kind + '=' + shellQuote(value);
}

export function fwdItemCommands(running: boolean, zone: string, kind: string, value: string, add: boolean): string[] {
  return fwdBoth(running, fwdItemArgs(zone, add, kind, value));
}

export function fwdItemCommandIn(running: boolean, permanent: boolean, zone: string,
  kind: string, value: string): string {
  const args: string = fwdItemArgs(zone, true, kind, value);
  if (!running) {
    return 'firewall-offline-cmd ' + args;
  }
  if (permanent) {
    return 'firewall-cmd --permanent ' + args;
  }
  return 'firewall-cmd ' + args;
}

export function fwdKeepOpenRule(port: number): string {
  return 'rule priority="-32768" port port="' + port.toString() + '" protocol="tcp" accept';
}

export function fwdChangeInterface(running: boolean, zone: string, iface: string): string[] {
  return fwdBoth(running, '--zone=' + shellQuote(zone) + ' --change-interface=' + shellQuote(iface));
}

export function fwdRemoveInterface(running: boolean, zone: string, iface: string): string[] {
  return fwdBoth(running, fwdItemArgs(zone, false, 'interface', iface));
}

export function fwdMasquerade(running: boolean, zone: string, add: boolean): string[] {
  return fwdBoth(running, '--zone=' + shellQuote(zone) + ' --' + (add ? 'add' : 'remove') + '-masquerade');
}

export function fwdTargetCommands(running: boolean, zone: string, target: string): string[] {
  const set: string = '--zone=' + shellQuote(zone) + ' --set-target=' + shellQuote(target);
  if (running) {
    return ['firewall-cmd --permanent ' + set, FWD_RELOAD];
  }
  return ['firewall-offline-cmd ' + set];
}

export function fwdDefaultZoneCommand(running: boolean, zone: string): string {
  return (running ? 'firewall-cmd' : 'firewall-offline-cmd') + ' --set-default-zone=' + shellQuote(zone);
}

export function fwdParsePort(value: string): FwdPort | null {
  const m: RegExpMatchArray | null = value.trim().match(/^([0-9]{1,5})(?:-([0-9]{1,5}))?\/(tcp|udp|sctp|dccp)$/);
  if (m === null) {
    return null;
  }
  const start: number = Number(m[1]);
  const end: number = m[2] !== undefined ? Number(m[2]) : -1;
  if (start < 1 || start > 65535) {
    return null;
  }
  if (end !== -1 && (end <= start || end > 65535)) {
    return null;
  }
  const p: FwdPort = new FwdPort();
  p.port = end === -1 ? start.toString() : start.toString() + '-' + end.toString();
  p.protocol = m[3];
  return p;
}

export function fwdCheckSource(value: string): string | null {
  const v: string = value.trim();
  const ok: boolean = /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(v) ||
    /^ipset:[A-Za-z0-9_.-]+$/.test(v) || familyOf(v) !== null;
  return ok ? null : 'invalidSource';
}

export function fwdCheckInterface(value: string): string | null {
  return validInterface(value.trim()) ? null : 'invalidInterface';
}

export function fwdCheckRichRule(value: string): string | null {
  const v: string = value.trim();
  return v.startsWith('rule') && !hasControl(v) ? null : 'invalidRichRule';
}

export function fwdCheckForwardPort(value: string): string | null {
  const v: string = value.trim();
  const re: RegExp = /^port=[0-9]{1,5}(-[0-9]{1,5})?:proto=(tcp|udp|sctp|dccp)(:toport=([0-9]{1,5}(-[0-9]{1,5})?)?)?(:toaddr=[0-9A-Fa-f.:]*)?$/;
  const somewhere: boolean = v.indexOf(':toport=') >= 0 || v.indexOf(':toaddr=') >= 0;
  return re.test(v) && somewhere ? null : 'invalidForwardPort';
}

export class FwEffect {
  access: FwAccess = new FwAccess();
  before: string = REACH_OPEN;
  after: string = REACH_OPEN;
  later: boolean = false;
  worse: boolean = false;
}

export class FwPlan {
  commands: string[] = [];
  effects: FwEffect[] = [];
  notes: string[] = [];
  destructive: boolean = false;
  confirm: boolean = false;
  keepOpen: string[] = [];
  keepOpenDefault: boolean = false;
  countdown: boolean = false;
}

export function planScriptCommands(p: FwPlan, keepOpen: boolean): string[] {
  const out: string[] = [];
  if (keepOpen) {
    for (const c of p.keepOpen) {
      out.push(c);
    }
  }
  for (const c of p.commands) {
    out.push(c);
  }
  return out;
}

function accessEquals(a: FwAccess, b: FwAccess): boolean {
  return a.port === b.port && a.client === b.client && a.server === b.server && a.iface === b.iface;
}

function effectsOf(accesses: FwAccess[], before: (a: FwAccess) => string,
  after: (a: FwAccess) => string, later: boolean): FwEffect[] {
  const out: FwEffect[] = [];
  for (const a of accesses) {
    const e: FwEffect = new FwEffect();
    e.access = a;
    e.before = before(a);
    e.after = after(a);
    e.later = later;
    e.worse = reachWorse(e.after, e.before);
    out.push(e);
  }
  return out;
}

function makePlan(commands: string[], effects: FwEffect[], notes: string[], destructive: boolean,
  alwaysConfirm: boolean, keepOpenFn: (shut: FwAccess[]) => string[]): FwPlan {
  const shut: FwAccess[] = [];
  for (const e of effects) {
    if (e.worse && !reachAdmits(e.after)) {
      let known: boolean = false;
      for (const s of shut) {
        if (accessEquals(s, e.access)) {
          known = true;
          break;
        }
      }
      if (!known) {
        shut.push(e.access);
      }
    }
  }
  const rescue: string[] = shut.length === 0 ? [] : keepOpenFn(shut);
  let countdown: boolean = false;
  let anyWorse: boolean = false;
  for (const e of effects) {
    if (e.worse) {
      anyWorse = true;
      if (e.after === REACH_BLOCKED) {
        countdown = true;
      }
    }
  }
  const p: FwPlan = new FwPlan();
  p.commands = commands;
  p.effects = effects;
  p.notes = notes;
  p.confirm = alwaysConfirm || anyWorse;
  p.destructive = destructive || (!alwaysConfirm && anyWorse);
  p.keepOpen = rescue;
  p.keepOpenDefault = rescue.length > 0 && countdown;
  p.countdown = countdown;
  return p;
}

function ufwKeepOpen(accesses: FwAccess[]): string[] {
  const ports: number[] = [];
  for (const a of accesses) {
    if (ports.indexOf(a.port) < 0) {
      ports.push(a.port);
    }
  }
  const out: string[] = [];
  for (const port of ports) {
    out.push(ufwAllowTcpCommand(port));
  }
  return out;
}

export class UfwChange {
  kind: string = 'enable';
  chain: string = 'incoming';
  policy: string = 'deny';
  level: string = 'low';
  draft: UfwRuleDraft | null = null;
  rule: UfwRule | null = null;
}

export function buildUfwPlan(s: UfwSnapshot, change: UfwChange, accesses: FwAccess[]): FwPlan | string {
  const now = (a: FwAccess): string => ufwReach(s, a, null, null, null);
  if (change.kind === 'enable') {
    const e: FwEffect[] = effectsOf(accesses,
      (a: FwAccess): string => ufwReach(s, a, false, null, null),
      (a: FwAccess): string => ufwReach(s, a, true, null, null), false);
    return makePlan([UFW_ENABLE], e, [], true, true, ufwKeepOpen);
  }
  if (change.kind === 'disable') {
    return makePlan([UFW_DISABLE], [], [], true, true, ufwKeepOpen);
  }
  if (change.kind === 'reload') {
    return makePlan([UFW_RELOAD], [], [], false, false, ufwKeepOpen);
  }
  if (change.kind === 'logging') {
    return makePlan([ufwLoggingCommand(change.level)], [], [], false, false, ufwKeepOpen);
  }
  if (change.kind === 'policy') {
    const current: string | null = change.chain === 'incoming' ? s.incoming :
      change.chain === 'outgoing' ? s.outgoing : s.routed;
    if (current === change.policy) {
      return 'unchanged';
    }
    const e: FwEffect[] = change.chain === 'incoming'
      ? effectsOf(accesses, now, (a: FwAccess): string => ufwReach(s, a, null, null, change.policy), false)
      : [];
    return makePlan([ufwPolicyCommand(change.chain, change.policy)], e, [],
      change.policy !== 'allow', true, ufwKeepOpen);
  }
  if (change.kind === 'deleteRule') {
    const rule: UfwRule | null = change.rule;
    if (rule === null) {
      return 'noSuchRule';
    }
    const key: string = rule.tuples.join('\n');
    let found: UfwRule | null = null;
    for (const r of s.rules) {
      if (r.tuples.join('\n') === key) {
        found = r;
        break;
      }
    }
    if (found === null) {
      return 'noSuchRule';
    }
    const rest: UfwRule[] = [];
    for (const r of s.rules) {
      if (r !== found) {
        rest.push(r);
      }
    }
    const e: FwEffect[] = effectsOf(accesses, now,
      (a: FwAccess): string => ufwReach(s, a, null, rest, null), false);
    return makePlan(ufwDeleteCommands(found), e, [], true, true, ufwKeepOpen);
  }
  if (change.kind === 'addRule') {
    const draft: UfwRuleDraft | null = change.draft;
    if (draft === null) {
      return 'nothingMatched';
    }
    const issue: string | null = ufwValidateDraft(draft);
    if (issue !== null) {
      return issue;
    }
    const rules: UfwRule[] = ufwWithRules(s, draftAsRules(draft, s.apps), draft.prepend);
    const e: FwEffect[] = effectsOf(accesses, now,
      (a: FwAccess): string => ufwReach(s, a, null, rules, null), false);
    return makePlan([ufwAddCommand(draft)], e, [], false, false, ufwKeepOpen);
  }
  return 'unchanged';
}

export class FwdChange {
  kind: string = 'reload';
  zone: string = '';
  target: string = 'default';
  enabled: boolean = false;
  itemKind: string = 'service';
  value: string = '';
  iface: string = '';
}

function appliedTo(zones: FwdZone[], name: string, change: (z: FwdZone) => void): FwdZone[] {
  const out: FwdZone[] = [];
  for (const z of zones) {
    const c: FwdZone = cloneFwdZone(z);
    if (c.name === name) {
      change(c);
    }
    out.push(c);
  }
  return out;
}

export function buildFwdPlan(s: FwdSnapshot, change: FwdChange, accesses: FwAccess[]): FwPlan | string {
  const running: boolean = s.running;
  const zoneKnown = (zone: string): boolean => {
    if (fwdFindZone(s, zone, false) !== null || fwdFindZone(s, zone, true) !== null) {
      return true;
    }
    return false;
  };
  const quiet = (commands: string[]): FwPlan => makePlan(commands, [], [], false, false, (shut: FwAccess[]): string[] => []);
  const now = (a: FwAccess, zones: FwdZone[] | null, defaultZone: string | null, run: boolean | null): string =>
    fwdReach(s, a, run, null, zones, defaultZone);
  const saved = (a: FwAccess, zones: FwdZone[] | null, defaultZone: string | null): string =>
    fwdReach(s, a, true, null, zones !== null ? zones : s.permanent, defaultZone);
  const zoneEffects = (runtime: FwdZone[] | null, permanent: FwdZone[], defaultZone: string | null): FwEffect[] => {
    const out: FwEffect[] = [];
    if (s.running) {
      const e1: FwEffect[] = effectsOf(accesses,
        (a: FwAccess): string => now(a, null, null, null),
        (a: FwAccess): string => now(a, runtime, defaultZone, null), false);
      for (const e of e1) {
        out.push(e);
      }
    }
    const e2: FwEffect[] = effectsOf(accesses,
      (a: FwAccess): string => saved(a, null, null),
      (a: FwAccess): string => saved(a, permanent, defaultZone), true);
    for (const e of e2) {
      out.push(e);
    }
    return out;
  };
  const fwdKeepOpen = (shut: FwAccess[], runtime: FwdZone[] | null, permanent: FwdZone[],
    defaultZone: string | null, run: boolean): string[] => {
    const commands: string[] = [];
    const addFor = (zones: FwdZone[], isPermanent: boolean, port: number): void => {
      for (const zone of zones) {
        const c: string = fwdItemCommandIn(run, isPermanent, zone.name, 'rich-rule', fwdKeepOpenRule(port));
        if (commands.indexOf(c) < 0) {
          commands.push(c);
        }
      }
    };
    for (const a of shut) {
      if (run && runtime !== null) {
        addFor(fwdZonesFor(s, a, runtime, defaultZone), false, a.port);
      }
      addFor(fwdZonesFor(s, a, permanent, defaultZone), true, a.port);
    }
    return commands;
  };
  const zoneChange = (commands: string[], mutate: (zones: FwdZone[]) => FwdZone[], always: boolean): FwPlan => {
    const permanent: FwdZone[] = mutate(s.permanent);
    const runtime: FwdZone[] | null = s.runtime !== null ? mutate(s.runtime) : null;
    const e: FwEffect[] = zoneEffects(runtime, permanent, null);
    return makePlan(commands, e, [], always, always,
      (shut: FwAccess[]): string[] => fwdKeepOpen(shut, runtime, permanent, null, s.running));
  };
  if (change.kind === 'start') {
    const e: FwEffect[] = effectsOf(accesses, (_a: FwAccess): string => REACH_OPEN,
      (a: FwAccess): string => now(a, s.permanent, null, true), false);
    return makePlan([FWD_START], e, [], true, true,
      (shut: FwAccess[]): string[] => fwdKeepOpen(shut, null, s.permanent, null, false));
  }
  if (change.kind === 'stop') {
    return makePlan([FWD_STOP], [], [], true, true, (shut: FwAccess[]): string[] => []);
  }
  if (change.kind === 'panicOff') {
    return quiet([FWD_PANIC_OFF]);
  }
  if (change.kind === 'reload') {
    const e: FwEffect[] = zoneEffects(s.permanent, s.permanent, null);
    return makePlan([FWD_RELOAD], e, [], false, true,
      (shut: FwAccess[]): string[] => fwdKeepOpen(shut, null, s.permanent, null, running));
  }
  if (change.kind === 'runtimeToPermanent') {
    if (s.runtime === null) {
      return 'unchanged';
    }
    const e: FwEffect[] = zoneEffects(s.runtime, s.runtime, null);
    return makePlan([FWD_RUNTIME_TO_PERMANENT], e, [], false, true, (shut: FwAccess[]): string[] => []);
  }
  if (change.kind === 'defaultZone') {
    if (!zoneKnown(change.zone)) {
      return 'noSuchZone';
    }
    if (s.defaultZone === change.zone) {
      return 'unchanged';
    }
    const e: FwEffect[] = zoneEffects(s.runtime, s.permanent, change.zone);
    return makePlan([fwdDefaultZoneCommand(running, change.zone)], e, [], false, true,
      (shut: FwAccess[]): string[] => fwdKeepOpen(shut, s.runtime, s.permanent, change.zone, running));
  }
  if (change.kind === 'target') {
    if (!zoneKnown(change.zone)) {
      return 'noSuchZone';
    }
    const permanent: FwdZone[] = appliedTo(s.permanent, change.zone, (z: FwdZone): void => {
      z.target = change.target;
    });
    const e: FwEffect[] = zoneEffects(permanent, permanent, null);
    return makePlan(fwdTargetCommands(running, change.zone, change.target), e, [], change.target !== 'ACCEPT',
      true, (shut: FwAccess[]): string[] => fwdKeepOpen(shut, null, permanent, null, running));
  }
  if (change.kind === 'masquerade') {
    if (!zoneKnown(change.zone)) {
      return 'noSuchZone';
    }
    return quiet(fwdMasquerade(running, change.zone, change.enabled));
  }
  if (change.kind === 'add') {
    if (!zoneKnown(change.zone)) {
      return 'noSuchZone';
    }
    const value: string = change.value.trim();
    if (change.itemKind === 'service') {
      return quiet(fwdItemCommands(running, change.zone, 'service', value, true));
    }
    if (change.itemKind === 'port') {
      const port: FwdPort | null = fwdParsePort(value);
      if (port === null) {
        return 'invalidPort';
      }
      return quiet(fwdItemCommands(running, change.zone, 'port', port.port + '/' + port.protocol, true));
    }
    if (change.itemKind === 'source') {
      const issue: string | null = fwdCheckSource(value);
      if (issue !== null) {
        return issue;
      }
      return zoneChange(fwdItemCommands(running, change.zone, 'source', value, true),
        (zones: FwdZone[]): FwdZone[] => appliedTo(zones, change.zone, (z: FwdZone): void => {
          z.sources.push(value);
        }), false);
    }
    if (change.itemKind === 'richRule') {
      const issue: string | null = fwdCheckRichRule(value);
      if (issue !== null) {
        return issue;
      }
      return zoneChange(fwdItemCommands(running, change.zone, 'rich-rule', value, true),
        (zones: FwdZone[]): FwdZone[] => appliedTo(zones, change.zone, (z: FwdZone): void => {
          z.richRules.push(parseFwdRichRule(value));
        }), false);
    }
    if (change.itemKind === 'forwardPort') {
      const issue: string | null = fwdCheckForwardPort(value);
      if (issue !== null) {
        return issue;
      }
      return zoneChange(fwdItemCommands(running, change.zone, 'forward-port', value, true),
        (zones: FwdZone[]): FwdZone[] => appliedTo(zones, change.zone, (z: FwdZone): void => {
          z.forwardPorts.push(value);
        }), false);
    }
    return 'unchanged';
  }
  if (change.kind === 'remove') {
    if (!zoneKnown(change.zone)) {
      return 'noSuchZone';
    }
    const commands: string[] = fwdItemCommands(running, change.zone, change.itemKind, change.value, false);
    return zoneChange(commands, (zones: FwdZone[]): FwdZone[] => {
      const itemKind: string = change.itemKind;
      const value: string = change.value;
      if (itemKind === 'service') {
        return appliedTo(zones, change.zone, (z: FwdZone): void => {
          z.services = z.services.filter((v: string): boolean => v !== value);
        });
      }
      if (itemKind === 'source') {
        return appliedTo(zones, change.zone, (z: FwdZone): void => {
          z.sources = z.sources.filter((v: string): boolean => v !== value);
        });
      }
      if (itemKind === 'forwardPort') {
        return appliedTo(zones, change.zone, (z: FwdZone): void => {
          z.forwardPorts = z.forwardPorts.filter((v: string): boolean => v !== value);
        });
      }
      if (itemKind === 'richRule') {
        return appliedTo(zones, change.zone, (z: FwdZone): void => {
          z.richRules = z.richRules.filter((r: FwdRichRule): boolean => r.raw !== value);
        });
      }
      return appliedTo(zones, change.zone, (z: FwdZone): void => {
        z.ports = z.ports.filter((p: FwdPort): boolean => p.port + '/' + p.protocol !== value);
      });
    }, true);
  }
  if (change.kind === 'changeInterface') {
    if (!zoneKnown(change.zone)) {
      return 'noSuchZone';
    }
    const issue: string | null = fwdCheckInterface(change.iface);
    if (issue !== null) {
      return issue;
    }
    const iface: string = change.iface.trim();
    return zoneChange(fwdChangeInterface(running, change.zone, iface),
      (zones: FwdZone[]): FwdZone[] => zones.map((z: FwdZone): FwdZone => {
        const c: FwdZone = cloneFwdZone(z);
        c.interfaces = c.interfaces.filter((i: string): boolean => i !== iface);
        if (c.name === change.zone) {
          c.interfaces.push(iface);
        }
        return c;
      }), false);
  }
  if (change.kind === 'removeInterface') {
    if (!zoneKnown(change.zone)) {
      return 'noSuchZone';
    }
    return zoneChange(fwdRemoveInterface(running, change.zone, change.iface),
      (zones: FwdZone[]): FwdZone[] => appliedTo(zones, change.zone, (z: FwdZone): void => {
        z.interfaces = z.interfaces.filter((i: string): boolean => i !== change.iface);
      }), true);
  }
  return 'unchanged';
}
