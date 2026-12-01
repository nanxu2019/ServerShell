import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { ServerInfo } from '../store/AppStore';
import { AndroidShare } from '../util/AndroidShare';

export class ShareResult {
  ok: boolean = false;
  message: string = '';
  path: string = '';
}

export class ShareQrResult {
  payload: string = '';
  code: string = '';
  expiresAt: number = 0;
}

interface AndroidSsh {
  ip: string;
  port: number;
  user: string;
  pwd: string;
  pubKeyId?: string;
  keyId?: string;
}

interface AndroidSpi {
  name: string;
  ssh: AndroidSsh;
  tags?: string[];
  autoConnect?: boolean;
  id?: string;
}

interface AndroidShareJson {
  version: number;
  spi: AndroidSpi;
  keys?: Object[];
  pve?: Object | null;
  expiresAt?: number | null;
}

interface LegacyPayload {
  kind?: string;
  exp?: number;
  name?: string;
  ip?: string;
  port?: number;
  user?: string;
  authType?: string;
  password?: string;
  salt?: string;
  data?: string;
  mac?: string;
}

export class ShareService {
  private static readonly LEGACY_PREFIX: string = 'serverbox://share?d=';
  private static readonly QR_TTL_MS: number = 10 * 60 * 1000;

  private static randomHex(len: number): string {
    const out: string[] = [];
    for (let i = 0; i < len; i++) {
      out.push(Math.floor(Math.random() * 256).toString(16).padStart(2, '0'));
    }
    return out.join('');
  }

  static generateCode(): string {
    let code = '';
    for (let i = 0; i < 6; i++) {
      code += Math.floor(Math.random() * 10).toString();
    }
    return code;
  }

  private static toAndroidJson(server: ServerInfo, expiresAt: number | null): string {
    const keyIdText: string | undefined = server.authType === 'privateKey' && server.keyId !== 0
      ? server.keyId.toString() : undefined;
    const ssh: AndroidSsh = {
      ip: server.ip,
      port: server.port > 0 ? server.port : 22,
      user: server.user.length > 0 ? server.user : 'root',
      pwd: server.password,
      pubKeyId: keyIdText,
      keyId: keyIdText
    };
    const spi: AndroidSpi = {
      name: server.name.length > 0 ? server.name : server.ip,
      ssh: ssh,
      tags: server.tags,
      autoConnect: server.autoConnect,
      id: server.id.toString()
    };
    const share: AndroidShareJson = {
      version: 1,
      spi: spi,
      keys: [],
      pve: null,
      expiresAt: expiresAt
    };
    return JSON.stringify(share);
  }

  private static fromAndroidJson(obj: AndroidShareJson): ServerInfo {
    const ssh = obj.spi.ssh;
    const keyText: string = ssh.pubKeyId !== undefined && ssh.pubKeyId !== null
      ? ssh.pubKeyId : (ssh.keyId !== undefined && ssh.keyId !== null ? ssh.keyId : '');
    const server: ServerInfo = {
      id: 0,
      name: obj.spi.name.length > 0 ? obj.spi.name : ssh.ip,
      ip: ssh.ip,
      port: ssh.port > 0 ? ssh.port : 22,
      user: ssh.user.length > 0 ? ssh.user : 'root',
      authType: keyText.length > 0 ? 'privateKey' : 'password',
      password: ssh.pwd !== undefined ? ssh.pwd : '',
      keyId: 0,
      tags: obj.spi.tags !== undefined ? obj.spi.tags : [],
      autoConnect: obj.spi.autoConnect !== undefined ? obj.spi.autoConnect : false
    };
    return server;
  }

  private static async encode(server: ServerInfo, password: string, iterations: number,
    expiresAt: number | null): Promise<string> {
    const json = ShareService.toAndroidJson(server, expiresAt);
    return AndroidShare.encrypt(AndroidShare.pack(json), password, iterations);
  }

  private static async decode(encoded: string, password: string): Promise<ServerInfo | null> {
    const text = encoded.trim();
    try {
      const bytes = await AndroidShare.decrypt(text, password);
      const json = AndroidShare.unpack(bytes);
      const obj = JSON.parse(json) as AndroidShareJson;
      if (obj.expiresAt !== undefined && obj.expiresAt !== null && Date.now() > obj.expiresAt) {
        return null;
      }
      return ShareService.fromAndroidJson(obj);
    } catch (err) {
    }
    try {
      let raw: string = text;
      if (raw.startsWith(ShareService.LEGACY_PREFIX)) {
        const b64url = raw.substring(ShareService.LEGACY_PREFIX.length);
        let t = b64url.replace(/-/g, '+').replace(/_/g, '/');
        while (t.length % 4 !== 0) {
          t += '=';
        }
        raw = util.TextDecoder.create('utf-8').decodeToString(
          new util.Base64Helper().decodeSync(t));
      }
      const legacy = JSON.parse(raw) as LegacyPayload;
      if (legacy.exp !== undefined && legacy.exp > 0 && Date.now() > legacy.exp) {
        return null;
      }
      const helper = new util.Base64Helper();
      const salt = helper.decodeSync(legacy.salt !== undefined ? legacy.salt : '');
      const cipher = helper.decodeSync(legacy.data !== undefined ? legacy.data : '');
      const mac = helper.decodeSync(legacy.mac !== undefined ? legacy.mac : '');
      let keyInput = new Uint8Array(0);
      const pwd = new util.TextEncoder().encodeInto(password);
      const seed = new Uint8Array(pwd.length + salt.length);
      for (let i = 0; i < pwd.length; i++) {
        seed[i] = pwd[i];
      }
      for (let i = 0; i < salt.length; i++) {
        seed[pwd.length + i] = salt[i];
      }
      const md = cryptoFramework.createMd('SHA256');
      await md.update({ data: seed });
      keyInput = (await md.digest()).data;
      const macSeed = new Uint8Array(keyInput.length + cipher.length);
      for (let i = 0; i < keyInput.length; i++) {
        macSeed[i] = keyInput[i];
      }
      for (let i = 0; i < cipher.length; i++) {
        macSeed[keyInput.length + i] = cipher[i];
      }
      const md2 = cryptoFramework.createMd('SHA256');
      await md2.update({ data: macSeed });
      const expect = (await md2.digest()).data;
      let same = expect.length === mac.length;
      if (same) {
        for (let i = 0; i < expect.length; i++) {
          if (expect[i] !== mac[i]) {
            same = false;
            break;
          }
        }
      }
      if (!same) {
        return null;
      }
      const streamOut = new Uint8Array(cipher.length);
      let block: Uint8Array = keyInput;
      let off = 0;
      while (off < cipher.length) {
        for (let i = 0; i < block.length && off < cipher.length; i++) {
          streamOut[off] = cipher[off] ^ block[i];
          off++;
        }
        const next = new Uint8Array(keyInput.length + 1);
        for (let i = 0; i < keyInput.length; i++) {
          next[i] = keyInput[i];
        }
        next[keyInput.length] = 1;
        const md3 = cryptoFramework.createMd('SHA256');
        await md3.update({ data: next });
        block = (await md3.digest()).data;
      }
      const plainText = util.TextDecoder.create('utf-8').decodeToString(streamOut);
      const plain = JSON.parse(plainText) as LegacyPayload;
      const server: ServerInfo = {
        id: 0,
        name: plain.name !== undefined ? plain.name : (plain.ip !== undefined ? plain.ip : ''),
        ip: plain.ip !== undefined ? plain.ip : '',
        port: plain.port !== undefined ? plain.port : 22,
        user: plain.user !== undefined ? plain.user : 'root',
        authType: plain.authType !== undefined ? plain.authType : 'password',
        password: plain.password !== undefined ? plain.password : '',
        keyId: 0,
        tags: [],
        autoConnect: false
      };
      return server.ip.length > 0 ? server : null;
    } catch (err) {
      return null;
    }
  }

  static async exportServer(context: common.UIAbilityContext, server: ServerInfo,
    password: string): Promise<ShareResult> {
    const r = new ShareResult();
    if (password.length === 0) {
      r.message = '口令不能为空';
      return r;
    }
    try {
      const fileName: string = 'ServerBox_' + Date.now().toString() + '.sbxsrv';
      const payload = await ShareService.encode(server, password, AndroidShare.ITER_FILE, null);
      const bytes = new util.TextEncoder().encodeInto(payload);

      let sandboxSaved = false;
      const sandboxPath: string = context.filesDir + '/' + fileName;
      try {
        const file = fs.openSync(sandboxPath,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(file.fd, payload);
        fs.closeSync(file);
        sandboxSaved = true;
      } catch (err) {
        sandboxSaved = false;
      }

      try {
        const docPicker = new picker.DocumentViewPicker(context);
        const uris: string[] = await docPicker.save({ newFileNames: [fileName] });
        if (uris.length === 0) {
          r.ok = sandboxSaved;
          r.path = sandboxSaved ? sandboxPath : '';
          r.message = sandboxSaved ? '已保存到应用沙箱：' + fileName : '已取消导出';
          return r;
        }
        const out = fs.openSync(uris[0],
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(out.fd, payload);
        fs.closeSync(out);
        r.ok = true;
        r.path = uris[0];
        r.message = '已导出安卓兼容配置：' + fileName;
      } catch (err) {
        r.ok = sandboxSaved;
        r.path = sandboxSaved ? sandboxPath : '';
        r.message = sandboxSaved ? '已保存到应用沙箱：' + fileName
          : ('导出失败：' + ((err as Error).message !== undefined ? (err as Error).message : '未知错误'));
      }
    } catch (err) {
      const e = err as Error;
      r.message = e.message !== undefined ? e.message : '导出失败';
    }
    return r;
  }

  static async importServer(context: common.UIAbilityContext, password: string): Promise<ServerInfo | null> {
    try {
      const docPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await docPicker.select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return null;
      }
      const file = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
      const stat = fs.statSync(file.fd);
      const buf = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buf);
      fs.closeSync(file);
      const text: string = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buf));
      return await ShareService.decode(text, password);
    } catch (err) {
      return null;
    }
  }

  static async createQr(server: ServerInfo): Promise<ShareQrResult> {
    const r = new ShareQrResult();
    const code = ShareService.generateCode();
    const exp = Date.now() + ShareService.QR_TTL_MS;
    r.payload = await ShareService.encode(server, code, AndroidShare.ITER_QR, exp);
    r.code = code;
    r.expiresAt = exp;
    return r;
  }

  static async importQr(raw: string, code: string): Promise<ServerInfo | null> {
    return ShareService.decode(raw, code);
  }

  static isQrShare(raw: string): boolean {
    if (raw.trim().startsWith(ShareService.LEGACY_PREFIX)) {
      return true;
    }
    try {
      AndroidShare.parseEnvelope(raw);
      return true;
    } catch (err) {
      return false;
    }
  }
}
