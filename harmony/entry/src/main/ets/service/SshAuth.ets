import { AppStore, ServerInfo, PrivateKeyInfo } from '../store/AppStore';

export class SshAuth {
  static async credential(server: ServerInfo): Promise<string> {
    if (server.authType === 'privateKey' && server.keyId > 0) {
      try {
        const keys: PrivateKeyInfo[] = await AppStore.getPrivateKeys();
        for (const k of keys) {
          if (k.id === server.keyId && k.pem.length > 0) {
            return '@SBMKEY@' + k.pem + '@SBMPASS@';
          }
        }
      } catch (err) {
      }
    }
    return server.password;
  }
}
