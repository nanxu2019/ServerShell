import { AppFont } from '../service/AppFont';
import { I18n } from '../service/I18n';
import { ServerInfo } from '../store/AppStore';
import { SparkLine } from './SparkLine';
import { ThemeIcon } from './ThemeIcon';
import { ThemeColor } from '../service/ThemeColor';

@Component
export struct ServerCard {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop server: ServerInfo = {
    id: 0,
    name: '',
    ip: '',
    port: 22,
    user: 'root',
    authType: 'password',
    password: '',
    keyId: 0,
    tags: [],
    autoConnect: false
  };
  @Prop status: string = 'unknown';
  @Prop latencyMs: number = 0;
  @Prop uptime: string = '';
  @Prop monitoring: boolean = true;
  @Prop expanded: boolean = false;
  @Prop metricKey: string = 'mem';
  @Prop metricText: string = '--';
  @Prop values: number[] = [];
  @Prop cpu: number = 0;
  @Prop mem: number = 0;
  @Prop disk: number = 0;
  @Prop netIn: number = 0;
  @Prop netOut: number = 0;
  @Prop swap: number = 0;
  @Prop traffic: number = 0;
  @Prop diskRead: number = 0;
  @Prop diskWrite: number = 0;
  @Prop detailText: string = '';
  @Prop netRx: number = 0;
  @Prop netTx: number = 0;
  @Prop hasMetrics: boolean = false;

  onSelectMetric: (key: string) => void = (key: string) => {
  };
  onToggleMonitoring: () => void = () => {
  };
  onToggleMore: () => void = () => {
  };
  onRetry: () => void = () => {
  };
  onOpenActions: () => void = () => {
  };
  onOpenEdit: () => void = () => {
  };

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  private dotColor(): string {
    if (this.status === 'online') {
      return ThemeColor.token('tertiary');
    }
    if (this.status === 'offline') {
      return ThemeColor.token('error');
    }
    if (this.status === 'checking') {
      return ThemeColor.token('tertiary');
    }
    return ThemeColor.token('onSurfaceVariant');
  }

  private statusText(): string {
    if (this.status === 'online') {
      return this.latencyMs > 0
        ? this.t('connection') + ' · ' + this.latencyMs.toString() + ' ms' : this.t('online');
    }
    if (this.status === 'offline') {
      return this.t('connFailed');
    }
    if (this.status === 'checking') {
      return this.t('checking');
    }
    return '';
  }

  private titleLine(): string {
    if (this.status === 'online') {
      return this.uptime;
    }
    return this.statusText();
  }

  private metricMenu(): MenuElement[] {
    const defs: string[] = ['cpu', 'mem', 'swap', 'disk', 'net', 'traffic'];
    const items: MenuElement[] = [];
    for (let i = 0; i < defs.length; i++) {
      const key: string = defs[i];
      if (key === this.metricKey) {
        continue;
      }
      items.push({
        value: this.metricLabelText(key),
        action: () => {
          this.onSelectMetric(key);
        }
      });
    }
    return items;
  }

  private metricIcon(key: string): string {
    if (key === 'cpu') {
      return 'nav.memory';
    }
    if (key === 'mem') {
      return 'nav.ram';
    }
    if (key === 'disk') {
      return 'nav.hdd';
    }
    if (key === 'swap') {
      return 'nav.swapHoriz';
    }
    if (key === 'net') {
      return 'nav.network';
    }
    return 'nav.chartBar';
  }

  private metricLabelText(key: string): string {
    if (key === 'cpu') {
      return 'CPU';
    }
    if (key === 'mem') {
      return this.t('memory');
    }
    if (key === 'swap') {
      return 'Swap';
    }
    if (key === 'disk') {
      return this.t('disk');
    }
    if (key === 'net') {
      return this.t('netSpeed');
    }
    return this.t('traffic');
  }

  private barHeight(v: number): number {
    const min: number = 2;
    const max: number = 40;
    if (v <= 0) {
      return min;
    }
    const h: number = max * (v > 100 ? 100 : v) / 100;
    return h < min ? min : h;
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

  private formatRate(bytes: number): string {
    if (bytes < 1024) {
      return bytes.toFixed(0) + ' B/s';
    }
    const kb: number = bytes / 1024;
    if (kb < 1024) {
      return kb.toFixed(1) + ' KB/s';
    }
    return (kb / 1024).toFixed(1) + ' MB/s';
  }

  build() {
    Column() {
      Row() {
        Column().width(8).height(8).borderRadius(4).backgroundColor(this.dotColor())
        Row() {
          Text(this.server.name)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          ThemeIcon({ iconKey: 'nav.chevronRight', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
            .margin({ left: 2 })
        }
        .layoutWeight(1)
        .margin({ left: 8 })
        if (this.titleLine().length > 0) {
          Text(this.titleLine())
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(1)
            .constraintSize({ maxWidth: 150 })
            .margin({ right: 7 })
        }
        if (this.status === 'online') {
          Text(this.monitoring ? '◉' : '○')
            .fontSize(15)
            .fontColor(this.monitoring ? ThemeColor.token('tertiary') : ThemeColor.token('onSurfaceVariant'))
            .onClick(() => { this.onToggleMonitoring(); })
        } else if (this.status === 'checking') {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(ThemeColor.token('onSurfaceVariant'))
        } else {
          ThemeIcon({ iconKey: 'nav.refresh', iconSize: 16, iconColor: ThemeColor.token('onSurfaceVariant') })
            .onClick(() => { this.onRetry(); })
        }
      }
      .width('100%')

      Row() {
        Row() {
          ThemeIcon({ iconKey: this.metricIcon(this.metricKey), iconSize: 18, iconColor: ThemeColor.token('primary') })
          Text(this.metricLabelText(this.metricKey))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
            .margin({ left: 9 })
          ThemeIcon({ iconKey: 'nav.expand', iconSize: 14, iconColor: ThemeColor.token('onSurfaceVariant') })
            .margin({ left: 5 })
        }
        .alignItems(VerticalAlign.Center)
        .bindMenu(this.metricMenu())

        Blank()

        Text(this.metricText)
          .fontSize(21)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.token('onSurface'))
      }
      .width('100%')
      .margin({ top: 10 })

      if (this.values.length > 1) {
        SparkLine({ values: this.values, color: ThemeColor.token('primary'), fillColor: ThemeColor.token('primaryContainer'), chartHeight: 52 })
          .margin({ top: 6 })
      } else {
        Row() {
          Text(this.hasMetrics ? this.t('noSamples') : this.t('waitingSamples'))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
        }
        .height(46)
        .width('100%')
      }

      if (this.expanded) {
        if (this.metricKey !== 'cpu') {
          this.metricRowIcon('nav.memory', 'CPU', this.hasMetrics ? this.cpu : 0,
            '', this.hasMetrics ? this.cpu.toFixed(1) + '%' : '--')
        }
        if (this.metricKey !== 'mem') {
          this.metricRowIcon('nav.ram', this.t('memory'), this.hasMetrics ? this.mem : 0,
            '', this.hasMetrics ? this.mem.toFixed(1) + '%' : '--')
        }
        if (this.metricKey !== 'disk') {
          this.metricRowIcon('nav.hdd', this.t('disk'), this.hasMetrics ? this.disk : 0,
            '', this.hasMetrics ? this.disk.toFixed(1) + '%' : '--')
        }
        if (this.metricKey !== 'swap') {
          this.metricRowIcon('nav.swapHoriz', 'Swap', this.hasMetrics ? this.swap : 0,
            '', this.hasMetrics ? this.swap.toFixed(1) + '%' : '--')
        }
        if (this.metricKey !== 'disk') {
          this.metricRowIcon('nav.transfer', this.t('diskIo'), -1,
            this.hasMetrics ? this.formatRate(this.diskRead) + ' ' + this.t('read') : '',
            this.hasMetrics ? this.formatRate(this.diskWrite) : '--')
        }
        if (this.metricKey !== 'net') {
          this.metricRowIcon('nav.network', this.t('netSpeed'), -1,
            this.hasMetrics ? '↑ ' + this.formatRate(this.netOut) : '',
            this.hasMetrics ? '↓ ' + this.formatRate(this.netIn) : '--')
        }
        this.metricRowIcon('nav.chartBar', this.t('traffic'), -1,
          this.hasMetrics ? '↑ ' + this.formatTraffic(this.netTx) : '',
          this.hasMetrics ? '↓ ' + this.formatTraffic(this.netRx) : '--')
      } else {
        this.detailLine()
      }

      Row() {
        Blank()
        Row() {
          Text(this.expanded ? this.t('collapse') : '+' + this.unseenCount().toString() + ' ' + this.t('more'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('primary'))
          ThemeIcon({ iconKey: this.expanded ? 'nav.collapse' : 'nav.expand', iconSize: 14, iconColor: ThemeColor.token('primary') })
            .margin({ left: 2 })
        }
        .alignItems(VerticalAlign.Center)
        .onClick(() => { this.onToggleMore(); })
      }
      .width('100%')
      .margin({ top: 6 })
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(14)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .width('100%')
    .gesture(LongPressGesture().onAction(() => {
      this.onOpenActions();
    }))
  }

  private unseenCount(): number {
    const keys: string[] = ['cpu', 'mem', 'swap', 'disk', 'diskio', 'net', 'traffic'];
    let count = 0;
    for (const k of keys) {
      if (k === this.metricKey) {
        continue;
      }
      if (k === 'diskio' && this.metricKey === 'disk') {
        continue;
      }
      count++;
    }
    return count;
  }

  @Builder
  detailLine() {
    Text(this.detailText.length > 0 ? this.detailText : (this.hasMetrics ? '' : this.t('waitingSamples')))
      .fontSize(11)
      .fontColor(ThemeColor.token('onSurfaceVariant'))
      .width('100%')
      .maxLines(2)
      .textAlign(this.expanded ? TextAlign.Center : TextAlign.Start)
      .margin({ top: 6 })
  }

  private currentPercent(): number {
    if (!this.hasMetrics) {
      return 0;
    }
    if (this.metricKey === 'cpu') {
      return this.cpu;
    }
    if (this.metricKey === 'disk') {
      return this.disk;
    }
    if (this.metricKey === 'mem') {
      return this.mem;
    }
    return 0;
  }

  @Builder
  metricRowIcon(icon: string, label: string, percent: number, sub: string, main: string) {
    Row() {
      ThemeIcon({ iconKey: icon, iconSize: 18 })
        .width(20)
      Text(label)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width(54)
      if (percent >= 0) {
        Progress({ value: percent, total: 100, type: ProgressType.Linear })
          .color(ThemeColor.token('primary'))
          .style({ strokeWidth: 4 })
          .layoutWeight(1)
          .margin({ left: 2, right: 8 })
      } else {
        Text(sub)
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Text(main)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width(96)
        .textAlign(TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ top: 8 })
  }

  @Builder
  metricLine(label: string, percent: number, value: string) {
    Row() {
      Text(label)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width(58)
      if (percent >= 0) {
        Progress({ value: percent, total: 100, type: ProgressType.Linear })
          .color(ThemeColor.token('primary'))
          .style({ strokeWidth: 4 })
          .layoutWeight(1)
          .margin({ left: 4, right: 8 })
      } else {
        Blank()
      }
      Text(value)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .width(120)
        .textAlign(TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ top: 8 })
  }

  @Builder
  metricRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width(70)
      Text(value)
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .margin({ top: 6 })
  }
}
