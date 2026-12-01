import { util } from '@kit.ArkTS';

export class Sudo {
  private static typedMap: Record<string, string> = {};

  static typed(serverId: number): string | null {
    const v: string | undefined = Sudo.typedMap[String(serverId)];
    return v !== undefined && v.length > 0 ? v : null;
  }

  static known(serverId: number, saved: string | null): string | null {
    const typed: string | null = Sudo.typed(serverId);
    if (typed !== null) {
      return typed;
    }
    return saved !== null && saved.length > 0 ? saved : null;
  }

  static remember(serverId: number, password: string): void {
    if (password.length === 0) {
      Sudo.forget(serverId);
      return;
    }
    Sudo.typedMap[String(serverId)] = password;
  }

  static forget(serverId: number): void {
    Sudo.typedMap[String(serverId)] = '';
  }

  static usable(password: string | null): boolean {
    if (password === null || password.length === 0) {
      return false;
    }
    return password.indexOf('\n') < 0 && password.indexOf('\r') < 0;
  }

  static looksRejected(output: string): boolean {
    const markers: string[] = ['a password is required', 'no password was provided',
      'incorrect password attempt', 'Sorry, try again'];
    for (const marker of markers) {
      if (output.indexOf(marker) >= 0) {
        return true;
      }
    }
    return false;
  }

  static rootCommand(script: string, isRoot: boolean, password: string | null): string {
    if (isRoot) {
      return "echo '" + Sudo.b64(script) + "' | base64 -d | sh";
    }
    if (Sudo.usable(password)) {
      const payload: string = password as string + '\n' + script;
      return "echo '" + Sudo.b64(payload) + "' | base64 -d | sudo -S -k -p '' sh 2>&1";
    }
    return "echo '" + Sudo.b64(script) + "' | base64 -d | sudo -n sh 2>&1";
  }

  private static b64(text: string): string {
    const bytes: Uint8Array = Sudo.encoder.encodeInto(text);
    return Sudo.helper.encodeToStringSync(bytes);
  }

  private static readonly helper: util.Base64Helper = new util.Base64Helper();
  private static readonly encoder: util.TextEncoder = util.TextEncoder.create('utf-8');
}
