import nativeSsh from 'libsbmssh.so';

export class VncStateCode {
  static readonly CONNECTING: number = 0;
  static readonly CONNECTED: number = 1;
  static readonly ENDED: number = 2;
  static readonly ERROR: number = 3;
}

export class VncButton {
  static readonly LEFT: number = 1;
  static readonly MIDDLE: number = 2;
  static readonly RIGHT: number = 4;
}

export class VncKeysym {
  static readonly BACKSPACE: number = 0xFF08;
  static readonly TAB: number = 0xFF09;
  static readonly ENTER: number = 0xFF0D;
  static readonly ESCAPE: number = 0xFF1B;
  static readonly LEFT: number = 0xFF51;
  static readonly UP: number = 0xFF52;
  static readonly RIGHT: number = 0xFF53;
  static readonly DOWN: number = 0xFF54;
  static readonly SHIFT_L: number = 0xFFE1;
  static readonly CTRL_L: number = 0xFFE3;
  static readonly ALT_L: number = 0xFFE9;
}

export interface RemoteDesktopSession {
  readonly id: number;
  state(): number;
  errorText(): string;
  width(): number;
  height(): number;
  frame(buf: ArrayBuffer): number;
  pointer(x: number, y: number, buttons: number): boolean;
  key(keysym: number, down: boolean): boolean;
  text(t: string): boolean;
  wheel(x: number, y: number, dx: number, dy: number): boolean;
  refresh(): boolean;
  close(): void;
}

export class VncSession implements RemoteDesktopSession {
  readonly id: number;

  private constructor(id: number) {
    this.id = id;
  }

  static open(sid: number, host: string, port: number, password: string, shared: boolean): VncSession | null {
    try {
      const id: number = nativeSsh.vncOpen(sid, host, port, password, shared);
      if (id < 0) {
        return null;
      }
      return new VncSession(id);
    } catch (err) {
      return null;
    }
  }

  state(): number {
    try {
      return nativeSsh.vncState(this.id);
    } catch (err) {
      return VncStateCode.ERROR;
    }
  }

  errorText(): string {
    try {
      return nativeSsh.vncError(this.id);
    } catch (err) {
      return '';
    }
  }

  width(): number {
    try {
      return nativeSsh.vncWidth(this.id);
    } catch (err) {
      return 0;
    }
  }

  height(): number {
    try {
      return nativeSsh.vncHeight(this.id);
    } catch (err) {
      return 0;
    }
  }

  frame(buf: ArrayBuffer): number {
    try {
      return nativeSsh.vncFrame(this.id, buf);
    } catch (err) {
      return -1;
    }
  }

  pointer(x: number, y: number, buttons: number): boolean {
    try {
      return nativeSsh.vncPointer(this.id, x, y, buttons);
    } catch (err) {
      return false;
    }
  }

  key(keysym: number, down: boolean): boolean {
    try {
      return nativeSsh.vncKey(this.id, keysym, down);
    } catch (err) {
      return false;
    }
  }

  text(t: string): boolean {
    if (t.length === 0) {
      return true;
    }
    try {
      return nativeSsh.vncText(this.id, t);
    } catch (err) {
      return false;
    }
  }

  wheel(x: number, y: number, dx: number, dy: number): boolean {
    try {
      return nativeSsh.vncWheel(this.id, x, y, dx, dy);
    } catch (err) {
      return false;
    }
  }

  refresh(): boolean {
    try {
      return nativeSsh.vncRefresh(this.id);
    } catch (err) {
      return false;
    }
  }

  close(): void {
    try {
      nativeSsh.vncClose(this.id);
    } catch (err) {
    }
  }
}
