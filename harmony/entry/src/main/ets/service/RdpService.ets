import nativeSsh from 'libsbmssh.so';
import { RemoteDesktopSession, VncStateCode } from './VncService';

export class RdpSession implements RemoteDesktopSession {
  readonly id: number;

  private constructor(id: number) {
    this.id = id;
  }

  static open(sid: number, host: string, port: number, username: string, domain: string,
    password: string, width: number, height: number, scale: number): RdpSession | null {
    try {
      const id: number = nativeSsh.rdpOpen(sid, host, port, username, domain, password,
        width, height, scale);
      if (id < 0) {
        return null;
      }
      return new RdpSession(id);
    } catch (err) {
      return null;
    }
  }

  state(): number {
    try {
      return nativeSsh.rdpState(this.id);
    } catch (err) {
      return VncStateCode.ERROR;
    }
  }

  errorText(): string {
    try {
      return nativeSsh.rdpError(this.id);
    } catch (err) {
      return '';
    }
  }

  width(): number {
    try {
      return nativeSsh.rdpWidth(this.id);
    } catch (err) {
      return 0;
    }
  }

  height(): number {
    try {
      return nativeSsh.rdpHeight(this.id);
    } catch (err) {
      return 0;
    }
  }

  frame(buf: ArrayBuffer): number {
    try {
      return nativeSsh.rdpFrame(this.id, buf);
    } catch (err) {
      return -1;
    }
  }

  pointer(x: number, y: number, buttons: number): boolean {
    try {
      return nativeSsh.rdpPointer(this.id, x, y, buttons);
    } catch (err) {
      return false;
    }
  }

  key(keysym: number, down: boolean): boolean {
    try {
      return nativeSsh.rdpKey(this.id, keysym, down);
    } catch (err) {
      return false;
    }
  }

  text(t: string): boolean {
    if (t.length === 0) {
      return true;
    }
    try {
      return nativeSsh.rdpText(this.id, t);
    } catch (err) {
      return false;
    }
  }

  wheel(x: number, y: number, dx: number, dy: number): boolean {
    try {
      return nativeSsh.rdpWheel(this.id, x, y, dx, dy);
    } catch (err) {
      return false;
    }
  }

  refresh(): boolean {
    return true;
  }

  close(): void {
    try {
      nativeSsh.rdpClose(this.id);
    } catch (err) {
    }
  }
}
