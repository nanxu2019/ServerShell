import { util } from '@kit.ArkTS';

export const SMB_FILE: string = '/etc/samba/serverbox.conf';
export const NFS_FILE: string = '/etc/exports.d/serverbox.exports';
const SMB_INCLUDE: string = 'include = /etc/samba/serverbox.conf';

export const EXIT_NOT_A_FOLDER: number = 3;
export const EXIT_REFUSED: number = 4;

export class SmbShare {
  name: string = '';
  path: string = '';
  comment: string = '';
  readOnly: boolean = true;
  guest: boolean = false;
  users: string[] = [];
  timeMachine: boolean = false;
  recycle: boolean = false;
  managed: boolean = false;
}

export class NfsClient {
  host: string = '*';
  readOnly: boolean = true;
  squash: string = 'root';
  options: string[] = [];
}

export class NfsExport {
  path: string = '';
  clients: NfsClient[] = [];
  managed: boolean = false;
}

export class SharesSnapshot {
  tools: string[] = [];
  smbActive: boolean = false;
  nfsActive: boolean = false;
  smb: SmbShare[] = [];
  nfs: NfsExport[] = [];
  isRoot: boolean = false;
}

export class SmbConnection {
  share: string = '';
  user: string = '';
  machine: string = '';
  since: string = '';
}

export class ConnectionsSnapshot {
  smb: SmbConnection[] = [];
  nfs: string[] = [];
}

export function sharesReadScript(): string {
  return "printf 'SrvBoxShares.Root %s\\n' \"$(id -u 2>/dev/null)\"; " +
    "echo '### uname'; uname -s; " +
    "echo '### tools'; for t in smbd testparm smbpasswd exportfs; do command -v $t >/dev/null 2>&1 && echo $t; done; " +
    "echo '### active'; for s in smbd smb nfs-server nfs-kernel-server; do [ \"$(systemctl is-active $s 2>/dev/null)\" = active ] && echo $s; done; " +
    "echo '### smb'; command -v testparm >/dev/null 2>&1 && testparm -s 2>/dev/null; " +
    "echo '### smbManaged'; cat /etc/samba/serverbox.conf 2>/dev/null; " +
    "echo '### nfs'; cat /etc/exports 2>/dev/null; for f in /etc/exports.d/*.exports; do [ \"$f\" = /etc/exports.d/serverbox.exports ] || cat \"$f\" 2>/dev/null; done; " +
    "echo '### nfsManaged'; cat /etc/exports.d/serverbox.exports 2>/dev/null; " +
    'true';
}

export function sharesConnectionsScript(): string {
  return "echo '### smb'; command -v smbstatus >/dev/null 2>&1 && smbstatus -j 2>/dev/null; " +
    "echo '### nfs'; ss -Htn state established '( sport = :2049 )' 2>/dev/null; " +
    'true';
}

export function sharesParse(stdout: string): SharesSnapshot {
  const snap: SharesSnapshot = new SharesSnapshot();
  const sections: Record<string, string> = {};
  let current: string = '';
  const order: string[] = [];
  for (const rawLine of stdout.split('\n')) {
    const line: string = rawLine.replace(/\r$/, '');
    if (line.startsWith('### ')) {
      current = line.substring(4).trim();
      if (sections[current] === undefined) {
        sections[current] = '';
        order.push(current);
      }
      continue;
    }
    if (current.length > 0 && order.indexOf(current) >= 0) {
      sections[current] += line + '\n';
    }
  }
  const rootLine: string = stdout.split('\n')[0];
  if (rootLine.indexOf('SrvBoxShares.Root ') === 0) {
    snap.isRoot = rootLine.substring('SrvBoxShares.Root '.length).trim() === '0';
  }
  const section = (name: string): string => sections[name] !== undefined ? sections[name] : '';
  const activeLines: string[] = [];
  for (const rawLine of section('active').split('\n')) {
    const l: string = rawLine.trim();
    if (l.length > 0) {
      activeLines.push(l);
    }
  }
  const managedSmb: string[] = [];
  for (const s of parseSmb(section('smbManaged'))) {
    managedSmb.push(s.name);
  }
  const smb: SmbShare[] = parseSmb(section('smb'));
  for (const s of smb) {
    s.managed = managedSmb.some((m: string) => m.toLowerCase() === s.name.toLowerCase());
  }
  const nfs: NfsExport[] = parseExports(section('nfs'));
  for (const e of parseExports(section('nfsManaged'))) {
    e.managed = true;
    nfs.push(e);
  }
  for (const rawLine of section('tools').split('\n')) {
    const l: string = rawLine.trim();
    if (l.length > 0) {
      snap.tools.push(l);
    }
  }
  snap.smbActive = activeLines.some((s: string) => s === 'smbd' || s === 'smb');
  snap.nfsActive = activeLines.some((s: string) => s === 'nfs-server' || s === 'nfs-kernel-server');
  snap.smb = smb;
  snap.nfs = nfs;
  return snap;
}

export function parseSmb(text: string): SmbShare[] {
  const out: SmbShare[] = [];
  let current: SmbShare | null = null;
  for (const rawLine of text.split('\n')) {
    const line: string = rawLine.trim();
    if (line.length === 0 || line.startsWith('#') || line.startsWith(';')) {
      continue;
    }
    if (line.startsWith('[') && line.endsWith(']')) {
      if (current !== null) {
        out.push(current);
        current = null;
      }
      const name: string = line.substring(1, line.length - 1);
      const reserved: string[] = ['global', 'homes', 'printers', 'print$'];
      const isReserved: boolean = reserved.some((r: string) => r.toLowerCase() === name.toLowerCase());
      if (!isReserved) {
        current = new SmbShare();
        current.name = name;
      }
      continue;
    }
    if (current === null) {
      continue;
    }
    const eq: number = line.indexOf('=');
    if (eq < 0) {
      continue;
    }
    const key: string = line.substring(0, eq).trim().toLowerCase().replace(/ /g, '');
    const value: string = line.substring(eq + 1).trim();
    const yes: boolean = value.toLowerCase() === 'yes' || value.toLowerCase() === 'true' || value === '1';
    if (key === 'path') {
      current.path = value;
    } else if (key === 'comment') {
      current.comment = value;
    } else if (key === 'readonly') {
      current.readOnly = yes;
    } else if (key === 'writeable' || key === 'writable') {
      current.readOnly = !yes;
    } else if (key === 'guestok' || key === 'public') {
      current.guest = yes;
    } else if (key === 'validusers') {
      const users: string[] = [];
      for (const u of value.split(/[, ]/)) {
        if (u.length > 0) {
          users.push(u);
        }
      }
      current.users = users;
    } else if (key === 'fruit:timemachine') {
      current.timeMachine = yes;
    } else if (key === 'vfsobjects') {
      current.recycle = value.split(/\s+/).some((o: string) => o === 'recycle');
    }
  }
  if (current !== null) {
    out.push(current);
  }
  return out;
}

export function parseExports(text: string): NfsExport[] {
  const joined: string = text.replace(/\\\n/g, ' ');
  const out: NfsExport[] = [];
  for (const rawLine of joined.split('\n')) {
    let line: string = rawLine;
    const hash: number = line.indexOf('#');
    if (hash >= 0) {
      line = line.substring(0, hash);
    }
    line = line.trim();
    if (line.length === 0) {
      continue;
    }
    let path: string = '';
    let rest: string = '';
    if (line.startsWith('"')) {
      const close: number = line.indexOf('"', 1);
      if (close < 0) {
        continue;
      }
      path = line.substring(1, close);
      rest = line.substring(close + 1);
    } else {
      const ws: number = line.search(/\s/);
      if (ws < 0) {
        path = line;
      } else {
        path = line.substring(0, ws);
        rest = line.substring(ws);
      }
    }
    const clients: NfsClient[] = [];
    for (const token of rest.split(/\s+/)) {
      if (token.length === 0) {
        continue;
      }
      const client: NfsClient = new NfsClient();
      const open: number = token.indexOf('(');
      let host: string = token;
      let opts: string = '';
      if (open >= 0) {
        host = token.substring(0, open);
        opts = token.substring(open + 1).replace(/\)+$/, '');
      }
      client.host = host.length === 0 ? '*' : host;
      for (const o of opts.split(',')) {
        if (o.length === 0) {
          continue;
        }
        if (o === 'rw') {
          client.readOnly = false;
        } else if (o === 'ro') {
          client.readOnly = true;
        } else if (o === 'root_squash') {
          client.squash = 'root';
        } else if (o === 'all_squash') {
          client.squash = 'all';
        } else if (o === 'no_root_squash') {
          client.squash = 'none';
        } else if (o !== 'sync' && o !== 'no_subtree_check') {
          client.options.push(o);
        }
      }
      clients.push(client);
    }
    const e: NfsExport = new NfsExport();
    e.path = path;
    e.clients = clients;
    out.push(e);
  }
  return out;
}

function plain(value: string): boolean {
  for (let i: number = 0; i < value.length; i++) {
    const code: number = value.charCodeAt(i);
    if (code < 32 || code === 127) {
      return false;
    }
  }
  return true;
}

function pathOk(path: string): boolean {
  if (!path.startsWith('/') || path.length <= 1 || path.length > 4096 || !plain(path)) {
    return false;
  }
  if (path.indexOf('"') >= 0 || path.indexOf('\\') >= 0) {
    return false;
  }
  return !path.split('/').some((p: string) => p === '..');
}

export function smbUserOk(user: string): boolean {
  if (user.length === 0 || user.length > 32) {
    return false;
  }
  if (!/^[a-zA-Z_][a-zA-Z0-9_.-]*$/.test(user)) {
    return false;
  }
  return !user.endsWith('$');
}

const RESERVED_SHARES: string[] = ['global', 'homes', 'printers', 'ipc$'];

export function renderSmb(shares: SmbShare[]): string[] {
  const seen: string[] = [];
  let out: string = '# Shares made in ServerBox. Rewritten by it: changes here are lost.\n';
  for (const s of shares) {
    const nameOk: boolean = s.name.length >= 1 && s.name.length <= 32 &&
      /^[a-zA-Z0-9_.-]+$/.test(s.name) &&
      !RESERVED_SHARES.some((r: string) => r.toLowerCase() === s.name.toLowerCase());
    if (!nameOk) {
      return ['invalidName', ''];
    }
    if (seen.some((n: string) => n.toLowerCase() === s.name.toLowerCase())) {
      return ['duplicate', ''];
    }
    seen.push(s.name);
    if (!pathOk(s.path)) {
      return ['invalidPath', ''];
    }
    if (s.comment.length > 128 || !plain(s.comment)) {
      return ['invalidComment', ''];
    }
    if (!s.users.every((u: string) => smbUserOk(u))) {
      return ['invalidUser', ''];
    }
    out += '\n[' + s.name + ']\n   path = ' + s.path + '\n';
    const comment: string = s.comment.trim();
    if (comment.length > 0) {
      out += '   comment = ' + comment + '\n';
    }
    out += '   read only = ' + (s.readOnly ? 'yes' : 'no') + '\n';
    out += '   guest ok = ' + (s.guest ? 'yes' : 'no') + '\n';
    if (s.users.length > 0) {
      out += '   valid users = ' + s.users.join(' ') + '\n';
    }
    const vfs: string[] = [];
    if (s.timeMachine) {
      vfs.push('catia', 'fruit', 'streams_xattr');
    }
    if (s.recycle) {
      vfs.push('recycle');
    }
    if (vfs.length > 0) {
      out += '   vfs objects = ' + vfs.join(' ') + '\n';
    }
    if (s.timeMachine) {
      out += '   fruit:time machine = yes\n   fruit:metadata = stream\n';
    }
    if (s.recycle) {
      out += '   recycle:repository = .recycle\n   recycle:keeptree = yes\n   recycle:versions = yes\n';
    }
    out += '   browseable = yes\n';
  }
  return ['', out];
}

export function renderNfs(exports: NfsExport[]): string[] {
  let out: string = '# Exports made in ServerBox. Rewritten by it: changes here are lost.\n';
  const seen: string[] = [];
  for (const e of exports) {
    if (!pathOk(e.path)) {
      return ['invalidPath', ''];
    }
    if (seen.indexOf(e.path) >= 0) {
      return ['duplicate', ''];
    }
    seen.push(e.path);
    if (e.clients.length === 0) {
      return ['invalidClient', ''];
    }
    let line: string = '"' + e.path + '"';
    for (const c of e.clients) {
      const hostOk: boolean = c.host.length >= 1 && c.host.length <= 253 &&
        /^[a-zA-Z0-9.*:/_\-\[\]]+$/.test(c.host);
      if (!hostOk) {
        return ['invalidClient', ''];
      }
      let squash: string = '';
      if (c.squash === 'root') {
        squash = 'root_squash';
      } else if (c.squash === 'all') {
        squash = 'all_squash';
      } else if (c.squash === 'none') {
        squash = 'no_root_squash';
      } else {
        return ['invalidSquash', ''];
      }
      line += ' ' + c.host + '(' + (c.readOnly ? 'ro' : 'rw') + ',sync,no_subtree_check,' + squash + ')';
    }
    out += line + '\n';
  }
  return ['', out];
}

export function toB64(text: string): string {
  const bytes: Uint8Array = util.TextEncoder.create('utf-8').encodeInto(text);
  return new util.Base64Helper().encodeToStringSync(bytes);
}

export function shellQuote(s: string): string {
  return "'" + s.replace(/'/g, "'\\''") + "'";
}

function foldersCheck(paths: string[]): string {
  if (paths.length === 0) {
    return '';
  }
  const quoted: string[] = [];
  for (const p of paths) {
    quoted.push(shellQuote(p));
  }
  return 'for p in ' + quoted.join(' ') +
    '; do [ -d "$p" ] || { echo "$p" >&2; exit ' + EXIT_NOT_A_FOLDER.toString() + '; }; done\n';
}

function replaceFileScript(file: string, content: string, check: string): string {
  const tag: string = 'SrvBoxShares';
  return 'set -e; f=' + shellQuote(file) +
    '; mkdir -p "$(dirname "$f")"; [ -f "$f" ] && cp "$f" "$f.sbm-bak" || rm -f "$f.sbm-bak"; ' +
    'cat > "$f.new" <<\'' + tag + '\'\n' + content + tag + '\n' +
    'chmod 644 "$f.new"; mv "$f.new" "$f"; ' +
    'if ! { ' + check + '; }; then if [ -f "$f.sbm-bak" ]; then mv "$f.sbm-bak" "$f"; else rm -f "$f"; fi; ' +
    "echo 'the new configuration was refused; the previous one is back' >&2; exit " + EXIT_REFUSED.toString() + '; fi';
}

export function smbScript(shares: SmbShare[]): string[] {
  const rendered: string[] = renderSmb(shares);
  if (rendered[0].length > 0) {
    return [rendered[0], ''];
  }
  const check: string = 'testparm -s >/dev/null 2>&1';
  const paths: string[] = [];
  for (const s of shares) {
    paths.push(s.path);
  }
  const script: string = foldersCheck(paths) + replaceFileScript(SMB_FILE, rendered[1], check) +
    '\nconf=/etc/samba/smb.conf; grep -qxF \'' + SMB_INCLUDE + '\' "$conf" || ' +
    'printf \'\\n# ServerBox shares (%s)\\n' + SMB_INCLUDE + '\\n\' ' + SMB_FILE + ' >> "$conf"; ' +
    '{ ' + check + '; } || { echo \'smb.conf does not check\' >&2; exit 1; }; ' +
    'for s in smbd smb; do systemctl list-unit-files "$s.service" >/dev/null 2>&1 || continue; ' +
    'if systemctl is-active -q "$s"; then systemctl reload "$s" || systemctl restart "$s"; else systemctl enable --now "$s"; fi; break; done';
  return ['', script];
}

export function nfsScript(exports: NfsExport[]): string[] {
  const rendered: string[] = renderNfs(exports);
  if (rendered[0].length > 0) {
    return [rendered[0], ''];
  }
  const paths: string[] = [];
  for (const e of exports) {
    paths.push(e.path);
  }
  const script: string = 'for s in nfs-server nfs-kernel-server; do systemctl list-unit-files "$s.service" >/dev/null 2>&1 || continue; ' +
    'systemctl is-active -q "$s" || systemctl enable --now "$s"; break; done\n' +
    foldersCheck(paths) + replaceFileScript(NFS_FILE, rendered[1], 'exportfs -ra');
  return ['', script];
}

export function smbPasswordScript(user: string, password: string): string[] {
  if (!smbUserOk(user)) {
    return ['invalidUser', ''];
  }
  if (password.length === 0 || password.length > 256 || !plain(password) || password === 'SrvBoxSmbPassword') {
    return ['invalidPassword', ''];
  }
  const u: string = shellQuote(user);
  return ['', 'set -e; id -u ' + u + ' >/dev/null; smbpasswd -s -a ' + u + " <<'SrvBoxSmbPassword'\n" +
    password + '\n' + password + '\nSrvBoxSmbPassword'];
}

export function installScript(nfs: boolean): string {
  const pkg: string = nfs ? 'nfs-kernel-server' : 'samba';
  const dnf: string = nfs ? 'nfs-utils' : 'samba';
  return 'if command -v apt-get >/dev/null; then DEBIAN_FRONTEND=noninteractive apt-get install -y ' + pkg +
    '; elif command -v dnf >/dev/null; then dnf install -y ' + dnf +
    '; elif command -v apk >/dev/null; then apk add ' + dnf +
    "; else echo 'no package manager this knows (apt, dnf, apk)' >&2; exit 1; fi";
}

export function parseConnections(stdout: string): ConnectionsSnapshot {
  const out: ConnectionsSnapshot = new ConnectionsSnapshot();
  let smbText: string = stdout;
  let nfsText: string = '';
  const split: number = stdout.indexOf('### nfs');
  if (split >= 0) {
    smbText = stdout.substring(0, split);
    nfsText = stdout.substring(split + '### nfs'.length);
  }
  if (smbText.startsWith('### smb')) {
    smbText = smbText.substring('### smb'.length);
  }
  smbText = smbText.trim();
  if (smbText.length > 0) {
    try {
      const v: Record<string, object> = JSON.parse(smbText) as Record<string, object>;
      const sessions: Record<string, object> = v['sessions'] as Record<string, object>;
      const tcons: Record<string, object> = v['tcons'] as Record<string, object>;
      const keys: string[] = Object.keys(tcons);
      for (const key of keys) {
        const tcon: Record<string, string> = tcons[key] as Record<string, string>;
        const share: string = tcon['service'] !== undefined ? tcon['service'] : '';
        if (share.length === 0 || share.toLowerCase() === 'ipc$') {
          continue;
        }
        const conn: SmbConnection = new SmbConnection();
        conn.share = share;
        const sessionId: string = tcon['session_id'] !== undefined ? tcon['session_id'] : '';
        const session: Record<string, string> = sessionId.length > 0 && sessions !== undefined && sessions[sessionId] !== undefined
          ? sessions[sessionId] as Record<string, string> : {};
        conn.user = session['username'] !== undefined ? session['username'] : '';
        conn.machine = tcon['machine'] !== undefined && tcon['machine'].length > 0
          ? tcon['machine'] : (session['remote_machine'] !== undefined ? session['remote_machine'] : '');
        conn.since = tcon['connected_at'] !== undefined ? tcon['connected_at'] : '';
        out.smb.push(conn);
      }
    } catch (err) {
    }
  }
  for (const rawLine of nfsText.split('\n')) {
    const fields: string[] = rawLine.trim().split(/\s+/);
    if (fields.length === 0 || fields[fields.length - 1].length === 0) {
      continue;
    }
    const peer: string = fields[fields.length - 1];
    let host: string = peer;
    const colon: number = peer.lastIndexOf(':');
    if (colon >= 0) {
      host = peer.substring(0, colon);
    }
    host = host.replace(/[\[\]]/g, '');
    if (host.length > 0 && out.nfs.indexOf(host) < 0) {
      out.nfs.push(host);
    }
  }
  return out;
}
