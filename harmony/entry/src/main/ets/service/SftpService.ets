import nativeSsh from 'libsbmssh.so';
import { util, taskpool } from '@kit.ArkTS';
import { ServerInfo } from '../store/AppStore';
import { SshAuth } from './SshAuth';

export interface SftpEntry {
  name: string;
  dir: boolean;
  size: number;
  mtime: number;
  mode?: number;
}

export class SftpResult {
  ok: boolean = false;
  message: string = '';
}

@Concurrent
function sftpListTask(host: string, port: number, user: string, pwd: string, path: string): string {
  try {
    return nativeSsh.sftpList(host, port, user, pwd, path);
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function sftpReadTask(host: string, port: number, user: string, pwd: string, path: string): string {
  try {
    return nativeSsh.sftpRead(host, port, user, pwd, path);
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function sftpRemoveTask(host: string, port: number, user: string, pwd: string, path: string, isDir: number): string {
  try {
    const ok: boolean = nativeSsh.sftpRemove(host, port, user, pwd, path, isDir);
    return ok ? 'OK' : 'ERR:' + nativeSsh.sftpLastError();
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function sftpMkdirTask(host: string, port: number, user: string, pwd: string, path: string): string {
  try {
    const ok: boolean = nativeSsh.sftpMkdir(host, port, user, pwd, path);
    return ok ? 'OK' : 'ERR:' + nativeSsh.sftpLastError();
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

interface SftpWritePayload {
  host: string;
  port: number;
  user: string;
  pwd: string;
  path: string;
  b64: string;
}

interface SftpRenamePayload {
  host: string;
  port: number;
  user: string;
  pwd: string;
  oldPath: string;
  newPath: string;
}

@Concurrent
function sftpWriteTask(payloadJson: string): string {
  try {
    const p = JSON.parse(payloadJson) as SftpWritePayload;
    const bytes: Uint8Array = p.b64 === 'EMPTY' ? new Uint8Array(0) : new util.Base64Helper().decodeSync(p.b64);
    const ok: boolean = nativeSsh.sftpWrite(p.host, p.port, p.user, p.pwd, p.path, bytes.buffer as ArrayBuffer);
    return ok ? 'OK' : 'ERR:' + nativeSsh.sftpLastError();
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function sftpRenameTask(payloadJson: string): string {
  try {
    const p = JSON.parse(payloadJson) as SftpRenamePayload;
    const ok: boolean = nativeSsh.sftpRename(p.host, p.port, p.user, p.pwd, p.oldPath, p.newPath);
    return ok ? 'OK' : 'ERR:' + nativeSsh.sftpLastError();
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function sftpOpenTask(host: string, port: number, user: string, pwd: string): number {
  try {
    return nativeSsh.sessionOpen(host, port, user, pwd);
  } catch (err) {
    return -1;
  }
}

@Concurrent
function sftpCloseTask(sid: number): void {
  try {
    nativeSsh.sessionClose(sid);
  } catch (err) {
  }
}

@Concurrent
function listSTask(sid: number, path: string): string {
  try {
    return nativeSsh.sftpListS(sid, path);
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function readSTask(sid: number, path: string): string {
  try {
    return nativeSsh.sftpReadS(sid, path);
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function removeSTask(sid: number, path: string, isDir: number): string {
  try {
    return nativeSsh.sftpRemoveS(sid, path, isDir) ? 'OK' : 'ERR:' + nativeSsh.sftpLastError();
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

@Concurrent
function mkdirSTask(sid: number, path: string): string {
  try {
    return nativeSsh.sftpMkdirS(sid, path) ? 'OK' : 'ERR:' + nativeSsh.sftpLastError();
  } catch (err) {
    const e = err as Error;
    return 'ERR:' + (e.message !== undefined ? e.message : '未知错误');
  }
}

export class SftpService {
  private static lastErrorText: string = '';
  private static sessions: Map<number, number> = new Map();

  static async ensureSession(server: ServerInfo): Promise<number> {
    const cached: number | undefined = SftpService.sessions.get(server.id);
    if (cached !== undefined && cached >= 0) {
      return cached;
    }
    let sid = -1;
    try {
      const cred: string = await SshAuth.credential(server);
      const req: number = nativeSsh.openAsync(server.ip.trim(), server.port, server.user, cred);
      if (req >= 0) {
        const deadline: number = Date.now() + 8000;
        while (Date.now() < deadline) {
          const st: number = nativeSsh.asyncState(req);
          if (st !== 0) {
            if (st === 1) {
              sid = nativeSsh.asyncSid(req);
            }
            break;
          }
          await new Promise<void>((resolve) => {
            setTimeout(() => {
              resolve();
            }, 80);
          });
        }
      }
    } catch (err) {
      sid = -1;
    }
    if (sid >= 0) {
      SftpService.sessions.set(server.id, sid);
    }
    return sid;
  }

  static closeSession(serverId: number): void {
    const sid: number | undefined = SftpService.sessions.get(serverId);
    if (sid !== undefined && sid >= 0) {
      try {
        taskpool.execute(new taskpool.Task(sftpCloseTask, sid));
      } catch (err) {
      }
    }
    SftpService.sessions.delete(serverId);
  }

  private static async reopen(server: ServerInfo): Promise<number> {
    SftpService.closeSession(server.id);
    return SftpService.ensureSession(server);
  }

  static lastError(): string {
    return SftpService.lastErrorText;
  }

  private static consumeError(raw: string): void {
    if (raw.startsWith('ERR:')) {
      SftpService.lastErrorText = raw.substring(4);
    } else {
      SftpService.lastErrorText = '';
    }
  }

  private static fill(out: SftpEntry[], json: string): boolean {
    if (json.length === 0 || json.startsWith('ERR:')) {
      SftpService.consumeError(json);
      return false;
    }
    try {
      const parsed = JSON.parse(json) as SftpEntry[];
      for (const e of parsed) {
        out.push(e);
      }
      return true;
    } catch (err) {
      return false;
    }
  }

  static async listS(server: ServerInfo, path: string): Promise<SftpEntry[]> {
    const out: SftpEntry[] = [];
    const sid: number = await SftpService.ensureSession(server);
    if (sid < 0) {
      return SftpService.list(server, path);
    }
    try {
      const json: string = await taskpool.execute(new taskpool.Task(listSTask, sid, path)) as string;
      if (SftpService.fill(out, json)) {
        return out;
      }
      const sid2: number = await SftpService.reopen(server);
      if (sid2 >= 0) {
        const json2: string = await taskpool.execute(new taskpool.Task(listSTask, sid2, path)) as string;
        if (SftpService.fill(out, json2)) {
          return out;
        }
      }
    } catch (err) {
    }
    out.length = 0;
    return SftpService.list(server, path);
  }

  static async readTextS(server: ServerInfo, path: string): Promise<string> {
    const sid: number = await SftpService.ensureSession(server);
    if (sid < 0) {
      return SftpService.readText(server, path);
    }
    let b64: string = '';
    try {
      b64 = await taskpool.execute(new taskpool.Task(readSTask, sid, path)) as string;
      if (b64.startsWith('ERR:')) {
        const sid2: number = await SftpService.reopen(server);
        if (sid2 < 0) {
          return SftpService.readText(server, path);
        }
        b64 = await taskpool.execute(new taskpool.Task(readSTask, sid2, path)) as string;
      }
    } catch (err) {
      return SftpService.readText(server, path);
    }
    SftpService.consumeError(b64);
    if (b64.startsWith('ERR:') || b64.length === 0) {
      return '';
    }
    return SftpService.decode(b64);
  }

  private static decode(b64: string): string {
    try {
      const bytes: Uint8Array = new util.Base64Helper().decodeSync(b64);
      let binary = false;
      const limit: number = bytes.length < 4096 ? bytes.length : 4096;
      for (let i = 0; i < limit; i++) {
        if (bytes[i] === 0) {
          binary = true;
          break;
        }
      }
      if (binary) {
        SftpService.lastErrorText = '二进制文件';
        return '';
      }
      const text: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      if (text.length > 120000) {
        return text.substring(0, 120000) + '\n…（内容过长，已截断显示）';
      }
      return text;
    } catch (err) {
      return '';
    }
  }

  static async removeS(server: ServerInfo, path: string, isDir: boolean): Promise<SftpResult> {
    const sid: number = await SftpService.ensureSession(server);
    if (sid < 0) {
      return SftpService.remove(server, path, isDir);
    }
    const r = new SftpResult();
    try {
      const raw: string = await taskpool.execute(
        new taskpool.Task(removeSTask, sid, path, isDir ? 1 : 0)) as string;
      SftpService.consumeError(raw);
      r.ok = raw === 'OK';
      if (!r.ok) {
        r.message = SftpService.lastErrorText;
      }
    } catch (err) {
      const e = err as Error;
      r.message = e.message !== undefined ? e.message : '任务执行失败';
    }
    return r;
  }

  static async mkdirS(server: ServerInfo, path: string): Promise<SftpResult> {
    const sid: number = await SftpService.ensureSession(server);
    if (sid < 0) {
      return SftpService.mkdir(server, path);
    }
    const r = new SftpResult();
    try {
      const raw: string = await taskpool.execute(new taskpool.Task(mkdirSTask, sid, path)) as string;
      SftpService.consumeError(raw);
      r.ok = raw === 'OK';
      if (!r.ok) {
        r.message = SftpService.lastErrorText;
      }
    } catch (err) {
      const e = err as Error;
      r.message = e.message !== undefined ? e.message : '任务执行失败';
    }
    return r;
  }

  static async list(server: ServerInfo, path: string): Promise<SftpEntry[]> {
    const out: SftpEntry[] = [];
    try {
      const cred: string = await SshAuth.credential(server);
      const task: taskpool.Task =
        new taskpool.Task(sftpListTask, server.ip, server.port, server.user, cred, path);
      const json: string = await taskpool.execute(task) as string;
      SftpService.consumeError(json);
      if (json.startsWith('ERR:') || json.length === 0) {
        return out;
      }
      const parsed = JSON.parse(json) as SftpEntry[];
      for (const e of parsed) {
        out.push(e);
      }
    } catch (err) {
      const e = err as Error;
      SftpService.lastErrorText = e.message !== undefined ? e.message : '任务执行失败';
    }
    return out;
  }

  static async readText(server: ServerInfo, path: string): Promise<string> {
    try {
      const cred: string = await SshAuth.credential(server);
      const task: taskpool.Task =
        new taskpool.Task(sftpReadTask, server.ip, server.port, server.user, cred, path);
      const b64: string = await taskpool.execute(task) as string;
      SftpService.consumeError(b64);
      if (b64.startsWith('ERR:') || b64.length === 0) {
        return '';
      }
      const helper = new util.Base64Helper();
      const bytes: Uint8Array = helper.decodeSync(b64);
      let binary = false;
      const limit: number = bytes.length < 4096 ? bytes.length : 4096;
      for (let i = 0; i < limit; i++) {
        if (bytes[i] === 0) {
          binary = true;
          break;
        }
      }
      if (binary) {
        SftpService.lastErrorText = '二进制文件';
        return '';
      }
      const decoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(bytes);
      if (text.length > 120000) {
        return text.substring(0, 120000) + '\n…（内容过长，已截断显示）';
      }
      return text;
    } catch (err) {
      const e = err as Error;
      SftpService.lastErrorText = e.message !== undefined ? e.message : '任务执行失败';
      return '';
    }
  }

  static async writeText(server: ServerInfo, path: string, text: string): Promise<SftpResult> {
    const bytes: Uint8Array = text.length > 0 ? new util.TextEncoder().encodeInto(text) : new Uint8Array(0);
    return SftpService.writeBytes(server, path, bytes);
  }

  static async writeBytes(server: ServerInfo, path: string, bytes: Uint8Array): Promise<SftpResult> {
    const r = new SftpResult();
    try {
      const cred: string = await SshAuth.credential(server);
      const b64: string = bytes.length > 0 ? new util.Base64Helper().encodeToStringSync(bytes) : 'EMPTY';
      const payload: SftpWritePayload = {
        host: server.ip,
        port: server.port,
        user: server.user,
        pwd: cred,
        path: path,
        b64: b64
      };
      const task: taskpool.Task = new taskpool.Task(sftpWriteTask, JSON.stringify(payload));
      const raw: string = await taskpool.execute(task) as string;
      SftpService.consumeError(raw);
      r.ok = raw === 'OK';
      if (!r.ok) {
        r.message = SftpService.lastErrorText;
      }
    } catch (err) {
      const e = err as Error;
      r.message = e.message !== undefined ? e.message : '任务执行失败';
    }
    return r;
  }

  static async rename(server: ServerInfo, oldPath: string, newPath: string): Promise<SftpResult> {
    const r = new SftpResult();
    try {
      const cred: string = await SshAuth.credential(server);
      const payload: SftpRenamePayload = {
        host: server.ip,
        port: server.port,
        user: server.user,
        pwd: cred,
        oldPath: oldPath,
        newPath: newPath
      };
      const task: taskpool.Task = new taskpool.Task(sftpRenameTask, JSON.stringify(payload));
      const raw: string = await taskpool.execute(task) as string;
      SftpService.consumeError(raw);
      r.ok = raw === 'OK';
      if (!r.ok) {
        r.message = SftpService.lastErrorText;
      }
    } catch (err) {
      const e = err as Error;
      r.message = e.message !== undefined ? e.message : '任务执行失败';
    }
    return r;
  }

  static async remove(server: ServerInfo, path: string, isDir: boolean): Promise<SftpResult> {
    const r = new SftpResult();
    try {
      const cred: string = await SshAuth.credential(server);
      const task: taskpool.Task =
        new taskpool.Task(sftpRemoveTask, server.ip, server.port, server.user, cred, path, isDir ? 1 : 0);
      const raw: string = await taskpool.execute(task) as string;
      SftpService.consumeError(raw);
      r.ok = raw === 'OK';
      if (!r.ok) {
        r.message = SftpService.lastErrorText;
      }
    } catch (err) {
      const e = err as Error;
      r.message = e.message !== undefined ? e.message : '任务执行失败';
    }
    return r;
  }

  static async mkdir(server: ServerInfo, path: string): Promise<SftpResult> {
    const r = new SftpResult();
    try {
      const cred: string = await SshAuth.credential(server);
      const task: taskpool.Task =
        new taskpool.Task(sftpMkdirTask, server.ip, server.port, server.user, cred, path);
      const raw: string = await taskpool.execute(task) as string;
      SftpService.consumeError(raw);
      r.ok = raw === 'OK';
      if (!r.ok) {
        r.message = SftpService.lastErrorText;
      }
    } catch (err) {
      const e = err as Error;
      r.message = e.message !== undefined ? e.message : '任务执行失败';
    }
    return r;
  }

  static join(base: string, name: string): string {
    if (base.length === 0 || base === '/') {
      return '/' + name;
    }
    if (base.charAt(base.length - 1) === '/') {
      return base + name;
    }
    return base + '/' + name;
  }

  static parent(path: string): string {
    if (path === '/' || path.length === 0) {
      return '/';
    }
    const idx: number = path.lastIndexOf('/');
    if (idx <= 0) {
      return '/';
    }
    return path.substring(0, idx);
  }

  static formatSize(bytes: number): string {
    if (bytes < 1024) {
      return bytes.toString() + ' B';
    }
    const kb = bytes / 1024;
    if (kb < 1024) {
      return kb.toFixed(1) + ' KB';
    }
    return (kb / 1024).toFixed(1) + ' MB';
  }
}
