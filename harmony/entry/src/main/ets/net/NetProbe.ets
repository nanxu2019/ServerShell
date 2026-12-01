import { socket, connection } from '@kit.NetworkKit';

export class ProbeResult {
  reachable: boolean = false;
  latencyMs: number = 0;
  reason: string = '';
}

export class NetProbe {
  static async probe(host: string, port: number, timeoutMs: number): Promise<ProbeResult> {
    const result = new ProbeResult();
    if (host.length === 0 || port <= 0 || port > 65535) {
      result.reason = '参数无效';
      return result;
    }

    const targets: string[] = [];
    try {
      const addresses = await connection.getAddressesByName(host);
      for (const addr of addresses) {
        if (addr.address !== undefined && addr.address.length > 0) {
          targets.push(addr.address);
        }
      }
    } catch (resolveErr) {
    }
    if (targets.length === 0) {
      targets.push(host);
    }

    const start: number = Date.now();
    for (const target of targets) {
      const tcp = socket.constructTCPSocketInstance();
      const family: number = target.indexOf(':') >= 0 ? 2 : 1;
      try {
        await tcp.connect({
          address: { address: target, port: port, family: family },
          timeout: timeoutMs
        });
        result.reachable = true;
        result.latencyMs = Date.now() - start;
        result.reason = '';
        try {
          tcp.close();
        } catch (closeErr) {
        }
        return result;
      } catch (connErr) {
        const err = connErr as Error;
        result.reason = err.message !== undefined ? err.message : '连接失败';
        try {
          tcp.close();
        } catch (closeErr) {
        }
      }
    }
    result.reachable = false;
    return result;
  }
}
