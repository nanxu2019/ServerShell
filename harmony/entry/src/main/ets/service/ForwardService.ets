import nativeSsh from 'libsbmssh.so';

export class FwdKind {
  static readonly LOCAL: number = 0;
  static readonly REMOTE: number = 1;
  static readonly DYNAMIC: number = 2;
}

export class FwdStateCode {
  static readonly STARTING: number = 0;
  static readonly ACTIVE: number = 1;
  static readonly STOPPED: number = 2;
  static readonly ERROR: number = 3;
}

export class ForwardSession {
  readonly id: number;

  private constructor(id: number) {
    this.id = id;
  }

  static start(sid: number, kind: number, localHost: string, localPort: number,
    remoteHost: string, remotePort: number): ForwardSession | null {
    try {
      const id: number =
        nativeSsh.fwdStart(sid, kind, localHost, localPort, remoteHost, remotePort);
      if (id < 0) {
        return null;
      }
      return new ForwardSession(id);
    } catch (err) {
      return null;
    }
  }

  state(): number {
    try {
      return nativeSsh.fwdState(this.id);
    } catch (err) {
      return FwdStateCode.ERROR;
    }
  }

  errorText(): string {
    try {
      return nativeSsh.fwdError(this.id);
    } catch (err) {
      return '';
    }
  }

  stop(): void {
    try {
      nativeSsh.fwdStop(this.id);
    } catch (err) {
    }
  }
}
