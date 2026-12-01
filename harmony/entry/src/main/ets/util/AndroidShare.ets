import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { RawDeflate } from './RawDeflate';

export class AndroidEnvelope {
  iterations: number = 100000;
  salt: Uint8Array = new Uint8Array(0);
  nonce: Uint8Array = new Uint8Array(0);
  body: Uint8Array = new Uint8Array(0);
}

export class AndroidShare {
  static readonly ITER_QR: number = 600000;
  static readonly ITER_FILE: number = 100000;
  private static readonly MAGIC_V1: string = 'LKFL_ENC_V01';
  private static readonly MAGIC_V2: string = 'LKFL_ENC_V02';
  private static readonly MAX_ITER: number = 2000000;

  private static concat(parts: Uint8Array[]): Uint8Array {
    let total = 0;
    for (const p of parts) {
      total += p.length;
    }
    const out = new Uint8Array(total);
    let offset = 0;
    for (const p of parts) {
      for (let i = 0; i < p.length; i++) {
        out[offset + i] = p[i];
      }
      offset += p.length;
    }
    return out;
  }

  private static randomBytes(len: number): Uint8Array {
    const out = new Uint8Array(len);
    for (let i = 0; i < len; i++) {
      out[i] = Math.floor(Math.random() * 256);
    }
    return out;
  }

  static pack(jsonText: string): Uint8Array {
    const plain = new util.TextEncoder().encodeInto(jsonText);
    const deflated = RawDeflate.compress(plain);
    const out = new Uint8Array(deflated.length + 1);
    out[0] = 1;
    for (let i = 0; i < deflated.length; i++) {
      out[i + 1] = deflated[i];
    }
    return out;
  }

  static unpack(data: Uint8Array): string {
    if (data.length > 0 && data[0] === 1) {
      const body = data.subarray(1);
      return util.TextDecoder.create('utf-8').decodeToString(RawDeflate.decompress(body));
    }
    return util.TextDecoder.create('utf-8').decodeToString(data);
  }

  private static async deriveKey(password: string, salt: Uint8Array, iterations: number): Promise<Uint8Array> {
    const kdf = cryptoFramework.createKdf('PBKDF2|SHA256');
    const spec: cryptoFramework.PBKDF2Spec = {
      algName: 'PBKDF2',
      password: new util.TextEncoder().encodeInto(password),
      salt: salt,
      iterations: iterations,
      keySize: 32
    };
    const secret = await kdf.generateSecret(spec);
    return secret.data;
  }

  private static async aesEncrypt(key: Uint8Array, nonce: Uint8Array, data: Uint8Array): Promise<Uint8Array> {
    const generator = cryptoFramework.createSymKeyGenerator('AES256');
    const keyBlob: cryptoFramework.DataBlob = { data: key };
    const symKey = await generator.convertKey(keyBlob);
    const cipher = cryptoFramework.createCipher('AES256|GCM');
    const params: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec',
      iv: { data: nonce },
      aad: { data: new Uint8Array(0) },
      authTag: { data: new Uint8Array(16) }
    };
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, params);
    const input: cryptoFramework.DataBlob = { data: data };
    const out = await cipher.doFinal(input);
    return out.data;
  }

  private static async aesDecrypt(key: Uint8Array, nonce: Uint8Array, body: Uint8Array): Promise<Uint8Array> {
    if (body.length < 16) {
      throw new Error('加密数据过短');
    }
    const tag = body.subarray(body.length - 16);
    const cipherText = body.subarray(0, body.length - 16);
    const generator = cryptoFramework.createSymKeyGenerator('AES256');
    const keyBlob: cryptoFramework.DataBlob = { data: key };
    const symKey = await generator.convertKey(keyBlob);
    const cipher = cryptoFramework.createCipher('AES256|GCM');
    const params: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec',
      iv: { data: nonce },
      aad: { data: new Uint8Array(0) },
      authTag: { data: tag }
    };
    await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, params);
    const input: cryptoFramework.DataBlob = { data: cipherText };
    const out = await cipher.doFinal(input);
    return out.data;
  }

  static async encrypt(data: Uint8Array, password: string, iterations: number): Promise<string> {
    if (password.length === 0 || data.length === 0 || iterations < 1 || iterations > AndroidShare.MAX_ITER) {
      throw new Error('加密参数不合法');
    }
    const salt = AndroidShare.randomBytes(32);
    const nonce = AndroidShare.randomBytes(12);
    const key = await AndroidShare.deriveKey(password, salt, iterations);
    const encrypted = await AndroidShare.aesEncrypt(key, nonce, data);
    const encoder = new util.TextEncoder();
    const v1 = encoder.encodeInto(AndroidShare.MAGIC_V1);
    const v2 = encoder.encodeInto(AndroidShare.MAGIC_V2);
    const iterBytes = new Uint8Array([
      (iterations >> 24) & 0xff,
      (iterations >> 16) & 0xff,
      (iterations >> 8) & 0xff,
      iterations & 0xff
    ]);
    const raw: Uint8Array = iterations === AndroidShare.ITER_FILE
      ? AndroidShare.concat([v1, salt, nonce, encrypted])
      : AndroidShare.concat([v2, iterBytes, salt, nonce, encrypted]);
    return new util.Base64Helper().encodeToStringSync(raw);
  }

  private static normalizeBase64(encoded: string): string {
    let text = encoded.trim();
    text = text.replace(/\s+/g, '');
    text = text.replace(/-/g, '+').replace(/_/g, '/');
    while (text.length % 4 !== 0) {
      text += '=';
    }
    return text;
  }

  static parseEnvelope(encoded: string): AndroidEnvelope {
    const raw = new util.Base64Helper().decodeSync(AndroidShare.normalizeBase64(encoded));
    const decoder = util.TextDecoder.create('utf-8');
    const head = decoder.decodeToString(raw.subarray(0, 12));
    const env = new AndroidEnvelope();
    let offset = 12;
    if (head === AndroidShare.MAGIC_V2) {
      if (raw.length < 16) {
        throw new Error('加密数据格式错误');
      }
      env.iterations = (raw[12] << 24) | (raw[13] << 16) | (raw[14] << 8) | raw[15];
      if (env.iterations < 1 || env.iterations > AndroidShare.MAX_ITER) {
        throw new Error('KDF 迭代次数不合法');
      }
      offset = 16;
    } else if (head === AndroidShare.MAGIC_V1) {
      env.iterations = AndroidShare.ITER_FILE;
    } else {
      throw new Error('不是 ServerBox 分享格式');
    }
    if (raw.length < offset + 32 + 12 + 16) {
      throw new Error('加密数据格式错误');
    }
    env.salt = raw.subarray(offset, offset + 32);
    env.nonce = raw.subarray(offset + 32, offset + 44);
    env.body = raw.subarray(offset + 44);
    return env;
  }

  static async decrypt(encoded: string, password: string): Promise<Uint8Array> {
    const env = AndroidShare.parseEnvelope(encoded);
    const key = await AndroidShare.deriveKey(password, env.salt, env.iterations);
    return AndroidShare.aesDecrypt(key, env.nonce, env.body);
  }
}
