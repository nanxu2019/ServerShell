import { AppStore, ServerInfo } from '../store/AppStore';
import { ServerStatusService } from './ServerStatusService';

export class DockerContainer {
  id: string = '';
  name: string = '';
  image: string = '';
  state: string = '';
  status: string = '';
  ports: string = '';
  project: string = '';
  cpu: string = '0%';
  mem: string = '0%';
  memUsage: string = '';
  net: string = '';
  block: string = '';
  running: boolean = false;
}

export class DockerImage {
  id: string = '';
  repository: string = '';
  tag: string = '';
  size: string = '';
  created: string = '';
}

export class DockerSnapshot {
  backend: string = 'docker';
  available: boolean = false;
  version: string = '';
  error: string = '';
  running: number = 0;
  containers: DockerContainer[] = [];
  images: DockerImage[] = [];
}

interface DockerPsRaw {
  ID?: string;
  Names?: string;
  Image?: string;
  State?: string;
  Status?: string;
  Ports?: string;
  Labels?: string;
}

interface DockerStatsRaw {
  Name?: string;
  CPUPerc?: string;
  MemPerc?: string;
  MemUsage?: string;
  NetIO?: string;
  BlockIO?: string;
}

interface DockerImageRaw {
  ID?: string;
  Repository?: string;
  Tag?: string;
  Size?: string;
  CreatedSince?: string;
}

export class DockerService {
  private static backends: Map<number, string> = new Map();

  static backend(serverId: number): string {
    return DockerService.backends.get(serverId) ?? 'docker';
  }

  static setBackend(serverId: number, backend: string): void {
    DockerService.backends.set(serverId, backend === 'podman' ? 'podman' : 'docker');
  }

  private static cli(server: ServerInfo): string {
    return DockerService.backend(server.id);
  }

  private static command(server: ServerInfo): string {
    const cli = DockerService.cli(server);
    return "echo '#VER'; " + cli + " version --format '{{.Server.Version}}' 2>&1; " +
      "echo '#PS'; " + cli + " ps -a --format '{{json .}}' 2>&1; " +
      "echo '#IMG'; " + cli + " images --format '{{json .}}' 2>&1; " +
      "echo '#STATS'; " + cli + " stats --no-stream --format '{{json .}}' 2>&1";
  }

  static async load(server: ServerInfo): Promise<DockerSnapshot> {
    const snap = new DockerSnapshot();
    if (!DockerService.backends.has(server.id)) {
      const globalBackend: string = await AppStore.getContainerBackend();
      DockerService.backends.set(server.id, globalBackend);
    }
    snap.backend = DockerService.cli(server);
    const out: string = await ServerStatusService.runCommand(server, DockerService.command(server));
    if (out.length === 0) {
      snap.error = '无法连接服务器或执行 docker 命令';
      return snap;
    }
    let section = '';
    const stats = new Map<string, DockerStatsRaw>();
    for (const rawLine of out.split('\n')) {
      const line = rawLine.trim();
      if (line.length === 0) {
        continue;
      }
      if (line.startsWith('#')) {
        section = line;
        continue;
      }
      if (section === '#VER') {
        if (line.toLowerCase().indexOf('command not found') >= 0 ||
          line.toLowerCase().indexOf('not found') >= 0) {
          snap.error = '服务器未安装 ' + DockerService.cli(server).toUpperCase() + ' 或当前用户无执行权限';
          return snap;
        }
        snap.version = line;
        snap.available = true;
      } else if (section === '#PS') {
        try {
          const p = JSON.parse(line) as DockerPsRaw;
          const c = new DockerContainer();
          c.id = p.ID !== undefined ? p.ID : '';
          c.name = p.Names !== undefined ? p.Names : '';
          c.image = p.Image !== undefined ? p.Image : '';
          c.state = p.State !== undefined ? p.State : '';
          c.status = p.Status !== undefined ? p.Status : '';
          c.ports = p.Ports !== undefined ? p.Ports : '';
          c.running = c.state.toLowerCase() === 'running';
          const labels = p.Labels !== undefined ? p.Labels : '';
          for (const kv of labels.split(',')) {
            if (kv.startsWith('com.docker.compose.project=')) {
              c.project = kv.substring('com.docker.compose.project='.length);
              break;
            }
          }
          if (c.running) {
            snap.running++;
          }
          snap.containers.push(c);
        } catch (err) {
        }
      } else if (section === '#IMG') {
        try {
          const p = JSON.parse(line) as DockerImageRaw;
          const img = new DockerImage();
          img.id = p.ID !== undefined ? p.ID : '';
          img.repository = p.Repository !== undefined ? p.Repository : '';
          img.tag = p.Tag !== undefined ? p.Tag : '';
          img.size = p.Size !== undefined ? p.Size : '';
          img.created = p.CreatedSince !== undefined ? p.CreatedSince : '';
          snap.images.push(img);
        } catch (err) {
        }
      } else if (section === '#STATS') {
        try {
          const p = JSON.parse(line) as DockerStatsRaw;
          if (p.Name !== undefined) {
            stats.set(p.Name, p);
          }
        } catch (err) {
        }
      }
    }
    for (const c of snap.containers) {
      const s = stats.get(c.name);
      if (s !== undefined) {
        c.cpu = s.CPUPerc !== undefined ? s.CPUPerc : '0%';
        c.mem = s.MemPerc !== undefined ? s.MemPerc : '0%';
        c.memUsage = s.MemUsage !== undefined ? s.MemUsage : '';
        c.net = s.NetIO !== undefined ? s.NetIO : '';
        c.block = s.BlockIO !== undefined ? s.BlockIO : '';
      }
    }
    return snap;
  }

  private static safeId(id: string): string {
    return id.match(/^[a-zA-Z0-9_.-]+$/) !== null ? id : '';
  }

  static async action(server: ServerInfo, id: string, action: string): Promise<string> {
    const safe = DockerService.safeId(id);
    if (safe.length === 0) {
      return '无效的容器 ID';
    }
    const command: string = DockerService.cli(server) + ' ' + action + ' ' + safe + ' 2>&1';
    return ServerStatusService.runCommand(server, command);
  }

  static async logs(server: ServerInfo, id: string): Promise<string> {
    const safe = DockerService.safeId(id);
    if (safe.length === 0) {
      return '无效的容器 ID';
    }
    return ServerStatusService.runCommand(server, DockerService.cli(server) + ' logs --tail 200 ' + safe + ' 2>&1');
  }

  static async pullImage(server: ServerInfo, repository: string, tag: string): Promise<string> {
    const name = repository + ':' + tag;
    if (name.match(/^[a-zA-Z0-9_./:-]+$/) === null) {
      return '无效的镜像名';
    }
    return ServerStatusService.runCommand(server, DockerService.cli(server) + ' pull ' + name + ' 2>&1');
  }

  static async prune(server: ServerInfo, volumes: boolean): Promise<string> {
    const cli = DockerService.cli(server);
    const command = volumes ? cli + ' volume prune -f 2>&1' : cli + ' system prune -af 2>&1';
    return ServerStatusService.runCommand(server, command);
  }
}
