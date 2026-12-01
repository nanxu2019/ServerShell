import nativeSsh from 'libsbmssh.so';
import { ServerInfo } from '../store/AppStore';

export class SshConnectResult {
  ok: boolean = false;
  sessionId: number = -1;
  message: string = '';
}

export class SshDest {
  host: string = '';
  port: number = 22;
  user: string = '';

  static parse(text: string): SshDest | null {
    let addr: string = text.trim();
    if (addr.length === 0) {
      return null;
    }
    const dest: SshDest = new SshDest();
    const schemeIdx: number = addr.indexOf('://');
    if (schemeIdx >= 0) {
      addr = addr.substring(schemeIdx + 3);
    }
    const atIdx: number = addr.lastIndexOf('@');
    if (atIdx >= 0) {
      dest.user = addr.substring(0, atIdx).trim();
      addr = addr.substring(atIdx + 1);
    }
    const colonIdx: number = addr.lastIndexOf(':');
    if (colonIdx > 0 && colonIdx < addr.length - 1) {
      const maybePort: number = Number(addr.substring(colonIdx + 1));
      if (maybePort > 0 && maybePort < 65536) {
        dest.port = maybePort;
        addr = addr.substring(0, colonIdx);
      }
    }
    dest.host = addr.trim();
    if (dest.host.length === 0) {
      return null;
    }
    return dest;
  }
}

export class SshSession {
  static connect(server: ServerInfo, credential: string, cols: number, rows: number): SshConnectResult {
    const result = new SshConnectResult();
    if (server.ip.length === 0) {
      result.message = '服务器地址为空';
      return result;
    }
    if (credential.length === 0) {
      result.message = '请先填写密码或选择私钥';
      return result;
    }
    try {
      const id: number = nativeSsh.connect(server.ip, server.port, server.user, credential, cols, rows);
      result.ok = id >= 0;
      result.sessionId = id;
      if (!result.ok) {
        result.message = '会话创建失败';
      }
    } catch (err) {
      const e = err as Error;
      result.ok = false;
      result.message = e.message !== undefined ? e.message : 'SSH 内核调用失败';
    }
    return result;
  }

  static write(id: number, text: string): void {
    try {
      nativeSsh.write(id, text);
    } catch (err) {
    }
  }

  static readBase64(id: number, maxLen: number): string {
    try {
      return nativeSsh.readBase64(id, maxLen);
    } catch (err) {
      return '';
    }
  }

  static resize(id: number, cols: number, rows: number): void {
    try {
      nativeSsh.resize(id, cols, rows);
    } catch (err) {
    }
  }

  static state(id: number): number {
    try {
      return nativeSsh.state(id);
    } catch (err) {
      return 6;
    }
  }

  static lastError(id: number): string {
    try {
      return nativeSsh.lastError(id);
    } catch (err) {
      return '';
    }
  }

  static close(id: number): void {
    try {
      nativeSsh.close(id);
    } catch (err) {
    }
  }

  static stateText(st: number): string {
    if (st === 0) {
      return '初始化…';
    }
    if (st === 1) {
      return 'TCP 已连接，握手…';
    }
    if (st === 2) {
      return '密钥交换中…';
    }
    if (st === 3) {
      return '认证中…';
    }
    if (st === 4) {
      return '已连接';
    }
    if (st === 5) {
      return '会话已关闭';
    }
    return '连接失败';
  }
}
