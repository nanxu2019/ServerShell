export const connect: (host: string, port: number, user: string, password: string,
  cols: number, rows: number) => number;
export const write: (id: number, text: string) => boolean;
export const readBase64: (id: number, maxLen: number) => string;
export const resize: (id: number, cols: number, rows: number) => boolean;
export const state: (id: number) => number;
export const lastError: (id: number) => string;
export const close: (id: number) => void;

export const sftpList: (host: string, port: number, user: string, password: string, path: string) => string;
export const sftpRead: (host: string, port: number, user: string, password: string, path: string) => string;
export const sftpRemove: (host: string, port: number, user: string, password: string, path: string,
  isDir: number) => boolean;
export const sftpMkdir: (host: string, port: number, user: string, password: string, path: string) => boolean;
export const sftpWrite: (host: string, port: number, user: string, password: string, path: string,
  data: ArrayBuffer) => boolean;
export const sftpRename: (host: string, port: number, user: string, password: string,
  oldPath: string, newPath: string) => boolean;
export const sftpLastError: () => string;
export const sshExec: (host: string, port: number, user: string, password: string, command: string) => string;
export const sessionOpen: (host: string, port: number, user: string, password: string) => number;
export const sessionExec: (id: number, command: string) => string;
export const sessionClose: (id: number) => void;
export const sftpListS: (sessionId: number, path: string) => string;
export const sftpReadS: (sessionId: number, path: string) => string;
export const sftpRemoveS: (sessionId: number, path: string, isDir: number) => boolean;
export const sftpMkdirS: (sessionId: number, path: string) => boolean;

export const openAsync: (host: string, port: number, user: string, password: string) => number;
export const asyncState: (req: number) => number;
export const asyncSid: (req: number) => number;
export const asyncError: (req: number) => string;
export const execAsync: (sessionId: number, command: string) => number;
export const execResult: () => string;
export const asyncResult: (req: number) => string;

export const vncOpen: (sessionId: number, host: string, port: number, password: string,
  shared: boolean) => number;
export const vncState: (id: number) => number;
export const vncError: (id: number) => string;
export const vncWidth: (id: number) => number;
export const vncHeight: (id: number) => number;
export const vncFrame: (id: number, buf: ArrayBuffer) => number;
export const vncPointer: (id: number, x: number, y: number, buttons: number) => boolean;
export const vncKey: (id: number, keysym: number, down: boolean) => boolean;
export const vncText: (id: number, text: string) => boolean;
export const vncWheel: (id: number, x: number, y: number, dx: number, dy: number) => boolean;
export const vncRefresh: (id: number) => boolean;
export const vncClose: (id: number) => void;

export const rdpOpen: (sessionId: number, host: string, port: number, username: string,
  domain: string, password: string, width: number, height: number, scale: number) => number;
export const rdpState: (id: number) => number;
export const rdpError: (id: number) => string;
export const rdpWidth: (id: number) => number;
export const rdpHeight: (id: number) => number;
export const rdpFrame: (id: number, buf: ArrayBuffer) => number;
export const rdpPointer: (id: number, x: number, y: number, buttons: number) => boolean;
export const rdpKey: (id: number, keysym: number, down: boolean) => boolean;
export const rdpText: (id: number, text: string) => boolean;
export const rdpWheel: (id: number, x: number, y: number, dx: number, dy: number) => boolean;
export const rdpClose: (id: number) => void;

export const fwdStart: (sessionId: number, kind: number, localHost: string, localPort: number,
  remoteHost: string, remotePort: number) => number;
export const fwdState: (id: number) => number;
export const fwdError: (id: number) => string;
export const fwdStop: (id: number) => void;
