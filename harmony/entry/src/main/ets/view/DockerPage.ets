import { AppFont } from '../service/AppFont';
import { promptAction } from '@kit.ArkUI';
import { AppStore, ServerInfo } from '../store/AppStore';
import { DockerContainer, DockerImage, DockerService, DockerSnapshot } from '../service/DockerService';
import { ThemeIcon } from './ThemeIcon';
import { ThemeColor } from '../service/ThemeColor';

@Component
export struct DockerPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @Prop serverId: number = -1;
  onClose: () => void = () => {
  };
  @State tab: number = 0;
  @State loading: boolean = false;
  @State serverName: string = '';
  @State snap: DockerSnapshot = new DockerSnapshot();
  @State showLogs: boolean = false;
  @State logTitle: string = '';
  @State logText: string = '';

  aboutToAppear(): void {
    this.load();
  }

  private async findServer(): Promise<ServerInfo | null> {
    const list: ServerInfo[] = await AppStore.getServers();
    for (const s of list) {
      if (s.id === this.serverId) {
        return s;
      }
    }
    return null;
  }

  private async load(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    try {
      const server: ServerInfo | null = await this.findServer();
      if (server === null) {
        this.snap = new DockerSnapshot();
        this.snap.error = '服务器不存在';
        return;
      }
      this.serverName = server.name.length > 0 ? server.name : server.ip;
      this.snap = await DockerService.load(server);
    } finally {
      this.loading = false;
    }
  }

  private async doAction(c: DockerContainer, index: number): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.getUIContext().getPromptAction().showToast({ message: '正在执行…' });
    if (index === 0) {
      await DockerService.action(server, c.id, c.running ? 'stop' : 'start');
    } else if (index === 1) {
      await DockerService.action(server, c.id, 'restart');
    } else if (index === 2) {
      await DockerService.action(server, c.id, 'rm -f');
    } else if (index === 3) {
      this.logTitle = c.name;
      this.logText = '加载中…';
      this.showLogs = true;
      this.logText = await DockerService.logs(server, c.id);
      return;
    }
    await this.load();
  }

  private containerMenu(c: DockerContainer): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: c.name,
      buttons: [
        { text: c.running ? '停止' : '启动', color: ThemeColor.menuColor() },
        { text: '重启', color: ThemeColor.menuColor() },
        { text: '删除', color: ThemeColor.menuColor() },
        { text: '日志', color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      this.doAction(c, res.index);
    });
  }

  private async imageAction(img: DockerImage, index: number): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    if (index === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '正在拉取…' });
      const out = await DockerService.pullImage(server, img.repository, img.tag);
      this.getUIContext().getPromptAction().showToast({ message: out.length > 0 ? '拉取完成' : '拉取失败' });
    } else {
      await DockerService.action(server, img.id, 'rmi -f');
    }
    await this.load();
  }

  private imageMenu(img: DockerImage): void {
    this.getUIContext().getPromptAction().showActionMenu({
      title: img.repository + ':' + img.tag,
      buttons: [
        { text: '拉取', color: ThemeColor.menuColor() },
        { text: '删除', color: ThemeColor.menuColor() }
      ]
    }).then((res: promptAction.ActionMenuSuccessResponse) => {
      this.imageAction(img, res.index);
    });
  }

  private async prune(volumes: boolean): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.getUIContext().getPromptAction().showToast({ message: '正在清理…' });
    await DockerService.prune(server, volumes);
    this.getUIContext().getPromptAction().showToast({ message: '清理完成' });
    await this.load();
  }

  private projectOf(index: number): string {
    const c = this.snap.containers[index];
    return c.project.length > 0 ? c.project : '其他';
  }

  build() {
    Stack() {
      Column() {
        Row() {
          ThemeIcon({ iconKey: 'nav.back', iconSize: 22 }).width(36)
            .onClick(() => { this.onClose(); })
          Column() {
            Text('容器').fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
            Text(this.serverName).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          ThemeIcon({ iconKey: 'nav.refresh', iconSize: 18 })
            .margin({ right: 16 })
            .onClick(() => { this.load(); })
        }
        .width('100%')
        .padding({ left: 12, right: 16, top: 10, bottom: 8 })

        Row() {
          ThemeIcon({ iconKey: 'tab.virt', iconSize: 18 })
            .margin({ right: 6 })
          Text(this.snap.backend === 'podman' ? 'Podman' : 'Docker').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
          Blank()
          Text(this.snap.version.length > 0 ? this.snap.version : '--').fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 2 })
        Text(this.snap.available ? this.snap.running.toString() + ' 运行中' : (this.snap.error.length > 0 ? this.snap.error : '连接中…')).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })

        Row() {
          this.tabItem('容器', 0)
          this.tabItem('镜像', 1)
          this.tabItem('设置', 2)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })

        if (this.loading) {
          Column() { Text('加载中…').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('onSurfaceVariant')) }
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
        } else if (this.tab === 0) {
          this.containerList()
        } else if (this.tab === 1) {
          this.imageList()
        } else {
          this.settingsList()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.token('surface'))

      if (this.showLogs) {
        Column() {
          Column() {
            Row() {
              Text('日志 · ' + this.logTitle).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .layoutWeight(1)
              Text('关闭').fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontColor(ThemeColor.token('primary'))
                .onClick(() => { this.showLogs = false; })
            }
            .width('100%')
            .padding({ bottom: 8 })
            Scroll() {
              Text(this.logText).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurface'))
                .width('100%')
            }
            .layoutWeight(1)
          }
          .padding(16)
          .width('94%')
          .height('80%')
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          .borderRadius(16)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(ThemeColor.token('scrim'))
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  tabItem(label: string, index: number) {
    Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(13)
      .fontWeight(this.tab === index ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.tab === index ? ThemeColor.token('primary') : ThemeColor.token('onSurfaceVariant'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .borderRadius(17)
      .backgroundColor(this.tab === index ? ThemeColor.token('primaryContainer') : ThemeColor.token('surfaceContainer'))
      .margin({ left: 3, right: 3 })
      .onClick(() => { this.tab = index; })
  }

  @Builder
  containerList() {
    if (this.snap.containers.length === 0) {
      Column() { Text(this.snap.error.length > 0 ? this.snap.error : '暂无容器').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('onSurfaceVariant')) }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
    } else {
      List({ space: 8 }) {
        ForEach(this.snap.containers, (c: DockerContainer, i: number) => {
          if (i === 0 || this.projectOf(i - 1) !== this.projectOf(i)) {
            ListItem() {
              Text(this.projectOf(i) + ' · 项目').fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .width('100%')
                .padding({ left: 4, top: 6 })
            }
          }
          ListItem() {
            Column() {
              Row() {
                Text(c.running ? '●' : '○').fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(c.running ? ThemeColor.token('tertiary') : ThemeColor.token('outline'))
                Text(c.name).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .margin({ left: 6 })
                  .layoutWeight(1)
                Text(c.status).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .maxLines(1)
                ThemeIcon({ iconKey: 'nav.more', iconSize: 16 })
                  .margin({ left: 8 })
                  .onClick(() => { this.containerMenu(c); })
              }
              .width('100%')
              Text(c.image).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(11)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .width('100%')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
              Text('CPU ' + c.cpu + ' · Mem ' + c.mem + (c.memUsage.length > 0 ? ' (' + c.memUsage + ')' : '')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .width('100%')
                .margin({ top: 2 })
              if (c.ports.length > 0) {
                Text(c.ports).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
            }
            .padding(12)
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .width('100%')
          }
        }, (c: DockerContainer) => c.id + c.state + c.cpu + c.mem)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
  }

  @Builder
  imageList() {
    if (this.snap.images.length === 0) {
      Column() { Text('暂无镜像').fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(13).fontColor(ThemeColor.token('onSurfaceVariant')) }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
    } else {
      List({ space: 8 }) {
        ForEach(this.snap.images, (img: DockerImage) => {
          ListItem() {
            Row() {
              Column() {
                Text(img.repository + ':' + img.tag).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(img.id + (img.created.length > 0 ? ' · ' + img.created : '')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .width('100%')
                  .maxLines(1)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text(img.size).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(12)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
              ThemeIcon({ iconKey: 'nav.more', iconSize: 16 })
                .margin({ left: 8 })
                .onClick(() => { this.imageMenu(img); })
            }
            .padding(12)
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .width('100%')
          }
        }, (img: DockerImage) => img.id + img.tag)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
  }

  @Builder
  settingsList() {
    Column({ space: 8 }) {
      this.settingRow('nav.server', '编辑 DOCKER_HOST', '当前通过 SSH 会话使用服务端默认 Socket', () => {
        this.getUIContext().getPromptAction().showToast({ message: '使用当前 SSH 会话，无需配置 DOCKER_HOST' });
      })
      this.settingRow('nav.swap', DockerService.backend(this.serverId) === 'podman' ? '切换到 Docker' : '切换到 Podman',
        '兼容容器引擎切换，数据保存在服务端', () => {
          DockerService.setBackend(this.serverId,
            DockerService.backend(this.serverId) === 'podman' ? 'docker' : 'podman');
          this.load();
        })
      this.settingRow('nav.folder', '清理卷', '删除未使用的容器 volume', () => { this.prune(true); })
      this.settingRow('nav.delete', '清理未使用数据', '删除停止的容器、无用镜像与缓存', () => { this.prune(false); })
      this.settingRow('nav.refresh', '刷新容器信息', '重新读取版本与容器状态', () => { this.load(); })
      Text('DOCKER_HOST：通过当前 SSH 会话使用服务端默认容器 Socket').fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ top: 6 })
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 16, right: 16 })
  }

  @Builder
  settingRow(icon: string, title: string, sub: string, action: () => void) {
    Row() {
      ThemeIcon({ iconKey: icon, iconSize: 18 })
        .width(38)
      Column() {
        Text(title).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(14)
        Text(sub).fontFamily(AppFont.familyName(this.uiFontGlobal)).fontSize(10).fontColor(ThemeColor.token('onSurfaceVariant')).margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 18 })
    }
    .padding(14)
    .borderRadius(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .width('100%')
    .onClick(action)
  }
}
