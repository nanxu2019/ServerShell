import { AppFont } from '../service/AppFont';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppStore, ServerInfo } from '../store/AppStore';
import { I18n } from '../service/I18n';
import { ServerStatusService, ServerStatusSnapshot } from '../service/ServerStatusService';
import { SparkLine } from './SparkLine';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';

@Component
export struct ServerDetailPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @State serverId: number = -1;
  @State name: string = '';
  @State ip: string = '';
  @State port: number = 22;
  @State user: string = '';
  @State authType: string = 'password';
  @State autoConnect: boolean = false;
  @State tags: string = '';
  @State status: string = 'checking';
  @State latency: number = 0;
  @State cpu: number = 0;
  @State mem: number = 0;
  @State swap: number = 0;
  @State disk: number = 0;
  @State netIn: number = 0;
  @State netOut: number = 0;
  @State traffic: number = 0;
  @State diskRead: number = 0;
  @State diskWrite: number = 0;
  @State hasMetrics: boolean = false;
  @State logoUrl: string = '';
  @State curveCpu: number[] = [];
  @State updated: string = '--';
  private timer: number = -1;
  private busy: boolean = false;

  private t(key: string): string {
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.startTimer();
  }

  aboutToDisappear(): void {
    this.stopTimer();
  }

  private startTimer(): void {
    this.stopTimer();
    this.timer = setInterval(() => {
      this.refresh();
    }, 2000);
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private timeText(ts: number): string {
    if (ts <= 0) {
      return '--';
    }
    const d = new Date(ts);
    const h = (d.getHours() < 10 ? '0' : '') + d.getHours().toString();
    const m = (d.getMinutes() < 10 ? '0' : '') + d.getMinutes().toString();
    const s = (d.getSeconds() < 10 ? '0' : '') + d.getSeconds().toString();
    return h + ':' + m + ':' + s;
  }

  private async refresh(): Promise<void> {
    if (this.busy || this.serverId < 0) {
      return;
    }
    this.busy = true;
    try {
      const list: ServerInfo[] = await AppStore.getServers();
      let target: ServerInfo | null = null;
      for (const s of list) {
        if (s.id === this.serverId) {
          target = s;
          break;
        }
      }
      if (target === null) {
        this.status = 'offline';
        return;
      }
      this.name = target.name;
      this.ip = target.ip;
      this.port = target.port;
      this.user = target.user;
      this.authType = target.authType === 'privateKey' ? this.t('privateKey') : this.t('password');
      this.autoConnect = target.autoConnect;
      this.tags = target.tags.length > 0 ? target.tags.join(', ') : this.t('none');
      this.logoUrl = target.logoUrl ?? '';

      const st: ServerStatusSnapshot = await ServerStatusService.refresh(target);
      this.status = st.online ? 'online' : 'offline';
      this.latency = st.latencyMs;
      if (st.hasMetrics) {
        this.hasMetrics = true;
        this.cpu = st.cpu;
        this.mem = st.mem;
        this.swap = st.swap;
        this.disk = st.disk;
        this.netIn = st.netIn;
        this.netOut = st.netOut;
        this.traffic = st.traffic;
        this.diskRead = st.diskRead;
        this.diskWrite = st.diskWrite;
        this.updated = this.timeText(st.updatedAt);
        const nextCurve: number[] = [];
        for (const v of this.curveCpu) {
          nextCurve.push(v);
        }
        nextCurve.push(st.cpu);
        while (nextCurve.length > 60) {
          nextCurve.shift();
        }
        this.curveCpu = nextCurve;
      }
    } finally {
      this.busy = false;
    }
  }

  private share(): void {
    const link: string = 'ssh://' + this.user + '@' + this.ip + ':' + this.port.toString();
    this.getUIContext().showAlertDialog({
      title: this.t('shareServer'),
      message: link,
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('copyLink'),
        fontColor: ThemeColor.token('primary'),
        action: () => {
          try {
            const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link);
            pasteboard.getSystemPasteboard().setData(data).then(() => {
              this.getUIContext().getPromptAction().showToast({ message: this.t('linkCopied') });
            });
          } catch (err) {
            this.getUIContext().getPromptAction().showToast({ message: this.t('copyFailed') });
          }
        }
      }
    });
  }

  private formatTraffic(bytes: number): string {
    if (bytes < 1024 * 1024) {
      return (bytes / 1024).toFixed(1) + ' KB';
    }
    const mb: number = bytes / 1024 / 1024;
    if (mb < 1024) {
      return mb.toFixed(1) + ' MB';
    }
    return (mb / 1024).toFixed(2) + ' GB';
  }

  build() {
    NavDestination() {
      Column() {
        Scroll() {
          Column() {
            if (this.logoUrl.length > 0) {
              Image(this.logoUrl)
                .width('100%')
                .height(110)
                .objectFit(ImageFit.Cover)
                .borderRadius(12)
                .margin({ top: 12 })
            }
            Row() {
              Column().width(10).height(10).borderRadius(5)
                .backgroundColor(this.status === 'online' ? ThemeColor.token('tertiary') : (this.status === 'checking' ? ThemeColor.token('tertiary') : ThemeColor.token('error')))
              Text(this.name.length > 0 ? this.name : this.t('serverDetail'))
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .margin({ left: 8 })
                .layoutWeight(1)
              Text(this.status === 'online' ? this.t('live') + ' ' + this.updated : (this.status === 'offline' ? this.t('offline') : this.t('checking')))
                .fontSize(11)
                .fontColor(this.status === 'online' ? ThemeColor.token('tertiary') : ThemeColor.token('error'))
            }
            .width('100%')
            .margin({ top: 12 })

            Row() {
              ThemeIcon({ iconKey: 'nav.desktop', iconSize: 14 })
              Text(this.t('performanceMonitor'))
                .fontSize(13)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ left: 6 })
            }
            .width('100%')
            .margin({ top: 14, bottom: 6 })
            Column() {
              this.metricBar('CPU', this.hasMetrics ? this.cpu : 0, this.hasMetrics ? this.cpu.toFixed(1) + '%' : '--', ThemeColor.token('primary'))
              this.metricBar(this.t('memory'), this.hasMetrics ? this.mem : 0, this.hasMetrics ? this.mem.toFixed(1) + '%' : '--', ThemeColor.token('primary'))
              this.metricBar('Swap', this.hasMetrics ? this.swap : 0, this.hasMetrics ? this.swap.toFixed(1) + '%' : '--', ThemeColor.token('secondary'))
              this.metricBar(this.t('disk'), this.hasMetrics ? this.disk : 0, this.hasMetrics ? this.disk.toFixed(1) + '%' : '--', ThemeColor.token('tertiary'))
              this.infoLine(this.t('netSpeed'), this.hasMetrics ? '↓ ' + ServerStatusService.formatRate(this.netIn) + '  ↑ ' + ServerStatusService.formatRate(this.netOut) : '--')
              this.infoLine(this.t('diskIo'), this.hasMetrics ? 'R ' + ServerStatusService.formatRate(this.diskRead) + ' / W ' + ServerStatusService.formatRate(this.diskWrite) : '--')
              this.infoLine(this.t('traffic'), this.hasMetrics ? this.formatTraffic(this.traffic) : '--')

              if (this.curveCpu.length > 1) {
                SparkLine({
                  values: this.curveCpu,
                  color: ThemeColor.token('primary'),
                  fillColor: ThemeColor.token('primaryContainer'),
                  chartHeight: 72,
                  showGrid: true
                })
                  .margin({ top: 10 })
                Text(this.t('cpuLiveChart'))
                  .fontSize(10)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .margin({ top: 2 })
              }
            }
            .padding(14)
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .width('100%')

            Row() {
              ThemeIcon({ iconKey: 'nav.server', iconSize: 14 })
              Text(this.t('serverInfo'))
                .fontSize(13)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .margin({ left: 6 })
            }
            .width('100%')
            .margin({ top: 14, bottom: 6 })
            Column() {
              this.infoLine(this.t('address'), this.ip)
              this.infoLine(this.t('port'), this.port.toString())
              this.infoLine(this.t('user'), this.user)
              this.infoLine(this.t('authMethod'), this.authType)
              this.infoLine(this.t('autoConnect'), this.autoConnect ? this.t('yes') : this.t('no'))
              this.infoLine(this.t('latency'), this.status === 'online' ? this.latency.toString() + ' ms' : '--')
              this.infoLine(this.t('tags'), this.tags)
            }
            .padding(14)
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .width('100%')

            Row() {
              Button() {
                Row() {
                  ThemeIcon({ iconKey: 'nav.edit', iconSize: 16 })
                  Text(this.t('edit'))
                    .fontSize(14)
                    .margin({ left: 6 })
                }
              }
                .layoutWeight(1)
                .height(38)
                .onClick(() => {
                  AppStorage.setOrCreate('editServerRequest', this.serverId);
                  this.getUIContext().getPromptAction().showToast({ message: this.t('editOpened') });
                })
              Button() {
                Row() {
                  ThemeIcon({ iconKey: 'nav.terminal', iconSize: 16 })
                  Text(this.t('openTerminal'))
                    .fontSize(14)
                    .margin({ left: 6 })
                }
              }
                .layoutWeight(1)
                .height(38)
                .margin({ left: 10 })
                .backgroundColor(ThemeColor.token('tertiary'))
                .onClick(() => {
                  AppStorage.setOrCreate('switchTabRequest', 1);
                })
            }
            .width('100%')
            .margin({ top: 16, bottom: 24 })
          }
          .padding({ left: 16, right: 16 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
    }
    .title(this.t('serverDetail'))
    .backgroundColor(Color.Transparent)
    .menus([
      {
        value: this.t('share'),
        action: () => {
          this.share();
        }
      },
      {
        value: this.t('edit'),
        action: () => {
          AppStorage.setOrCreate('editServerRequest', this.serverId);
        }
      }
    ])
    .onReady((ctx: NavDestinationContext) => {
      const raw = ctx.pathInfo.param as number;
      this.serverId = Number.isNaN(raw) ? -1 : raw;
      this.hasMetrics = false;
      this.status = 'checking';
      this.startTimer();
      this.refresh();
    })
  }

  @Builder
  metricBar(label: string, value: number, text: string, color: string) {
    Row() {
      Text(label)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width(56)
      Progress({ value: value, total: 100, type: ProgressType.Linear })
        .color(color)
        .style({ strokeWidth: 6 })
        .layoutWeight(1)
        .margin({ left: 6, right: 8 })
      Text(text)
        .fontSize(12)
        .width(52)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .margin({ top: 6 })
  }

  @Builder
  infoLine(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width(70)
      Text(value)
        .fontSize(12)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ top: 6 })
  }
}
