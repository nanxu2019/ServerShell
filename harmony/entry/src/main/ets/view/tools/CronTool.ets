import { AppFont } from '../../service/AppFont';
import { AppStore, ServerInfo } from '../../store/AppStore';
import { ServerStatusService } from '../../service/ServerStatusService';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { ThemeIcon } from '../ThemeIcon';
import {
  CivilTime, CronClock, CronDocument, CronJobLine, CronSchedule,
  cronValidate, relativeMinutes, toB64Local
} from '../../util/CronSchedule';

@Component
export struct CronTool {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop serverId: number = -1;
  @Prop @Watch('onExternalRefresh') refreshTick: number = 0;
  @State loading: boolean = true;
  @State errorText: string = '';
  @State unavailable: boolean = false;
  @State user: string = '';
  @State doc: CronDocument | null = null;
  @State tick: number = 0;
  @State showRaw: boolean = false;
  @State showEditor: boolean = false;
  @State editIndex: number = -1;
  @State edMacro: boolean = false;
  @State edM: string = '*/5';
  @State edH: string = '*';
  @State edDom: string = '*';
  @State edMon: string = '*';
  @State edDow: string = '*';
  @State edMacroText: string = '@reboot';
  @State edCmd: string = '';
  @State edEnabled: boolean = true;
  @State preservedOpen: boolean = false;
  @State busy: boolean = false;
  @State linuxUnsupported: boolean = false;
  @State filterText: string = '';

  private clock: CronClock = CronClock.device();
  private timerId: number = -1;

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.reload();
    this.timerId = setInterval(() => {
      this.tick++;
    }, 30000);
  }

  aboutToDisappear(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  onExternalRefresh(): void {
    this.reload();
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

  private listCommand(): string {
    return "echo '### uname'; uname -s; " +
      "printf 'SrvBoxCron.User %s\\n' \"$(id -un 2>/dev/null)\"; " +
      "printf 'SrvBoxCron.Clock %s\\n' \"$(date +'%s %z' 2>/dev/null)\"; " +
      "printf 'SrvBoxCron.Body\\n'; " +
      "command -v crontab >/dev/null 2>&1 || { printf 'SrvBoxCron.NoCrontab\\n'; exit 0; }; " +
      "crontab -l 2>/dev/null; exit 0";
  }

  private async reload(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.linuxUnsupported = false;
    const server = await this.findServer();
    if (server === null) {
      this.errorText = this.t('serverNotFound');
      this.loading = false;
      return;
    }
    const out: string = await ServerStatusService.runCommand(server, this.listCommand());
    if (out.trim().length === 0) {
      this.errorText = this.t('fwProbeFailed');
      this.loading = false;
      return;
    }
    this.errorText = '';
    const unameAt: number = out.indexOf('### uname\n');
    let unameVal: string = '';
    if (unameAt >= 0) {
      const unameRest: string = out.substring(unameAt + '### uname\n'.length);
      const unameNl: number = unameRest.indexOf('\n');
      const unameHash: number = unameRest.indexOf('###');
      let unameEnd: number = unameNl >= 0 ? unameNl : unameRest.length;
      if (unameHash >= 0 && unameHash < unameEnd) {
        unameEnd = unameHash;
      }
      unameVal = unameRest.substring(0, unameEnd).trim();
    }
    if (unameVal !== 'Linux') {
      this.linuxUnsupported = true;
      this.loading = false;
      return;
    }
    if (out.indexOf('SrvBoxCron.NoCrontab') >= 0) {
      this.unavailable = true;
      this.loading = false;
      return;
    }
    this.unavailable = false;
    let body: string = '';
    const bodyAt: number = out.indexOf('SrvBoxCron.Body\n');
    if (bodyAt >= 0) {
      body = out.substring(bodyAt + 'SrvBoxCron.Body\n'.length);
    }
    const userMatch: RegExpMatchArray | null = out.match(/^SrvBoxCron\.User (\S*)$/m);
    this.user = userMatch !== null ? userMatch[1] : '';
    const clockMatch: RegExpMatchArray | null = out.match(/^SrvBoxCron\.Clock (\d+) ([+-]\d{4})$/m);
    if (clockMatch !== null) {
      const epoch: number = Number(clockMatch[1]);
      const zone: string = clockMatch[2];
      const sign: number = zone.charAt(0) === '-' ? -1 : 1;
      const offsetMin: number = sign * (Number(zone.substring(1, 3)) * 60 + Number(zone.substring(3, 5)));
      this.clock = CronClock.fromServer(epoch, offsetMin, new Date().getTime());
    } else {
      this.clock = CronClock.device();
    }
    this.doc = CronDocument.parse(body);
    this.loading = false;
  }

  private async saveDoc(next: CronDocument): Promise<void> {
    const server = await this.findServer();
    if (server === null) {
      return;
    }
    this.busy = true;
    const payload: string = next.render();
    const b64: string = toB64Local(payload);
    const out: string = await ServerStatusService.runCommand(server,
      "echo '" + b64 + "' | base64 -d | crontab - >/dev/null 2>&1 && printf 'SrvBoxCronOk' || printf 'SrvBoxCronFail'");
    this.busy = false;
    if (out.indexOf('SrvBoxCronOk') < 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.t('cronSaveFailed') });
      await this.reload();
      return;
    }
    this.getUIContext().getPromptAction().showToast({ message: this.t('saved') });
    this.doc = next;
  }

  private async toggleJob(job: CronJobLine): Promise<void> {
    if (this.busy) {
      return;
    }
    if (this.doc === null) {
      return;
    }
    const next: CronDocument = CronDocument.fromLines(this.doc.lines);
    const err: string = next.setEnabled(job.lineIndex, !job.enabled);
    if (err.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.cronErrText(err) });
      return;
    }
    await this.saveDoc(next);
  }

  private deleteJob(job: CronJobLine): void {
    if (this.busy) {
      return;
    }
    this.getUIContext().showAlertDialog({
      message: this.t('cronDeleteConfirmFmt').replace('{0}', job.schedule + ' ' + job.command),
      primaryButton: { value: this.t('cancel'), action: () => {} },
      secondaryButton: {
        value: this.t('delete'),
        fontColor: ThemeColor.token('error'),
        action: async () => {
          if (this.doc === null) {
            return;
          }
          const next: CronDocument = CronDocument.fromLines(this.doc.lines);
          const err: string = next.remove(job.lineIndex);
          if (err.length > 0) {
            this.getUIContext().getPromptAction().showToast({ message: this.cronErrText(err) });
            return;
          }
          await this.saveDoc(next);
        }
      }
    });
  }

  private openAdd(): void {
    if (this.busy) {
      return;
    }
    this.editIndex = -1;
    this.edMacro = false;
    this.edMacroText = '@reboot';
    this.edM = '0';
    this.edH = '2';
    this.edDom = '*';
    this.edMon = '*';
    this.edDow = '*';
    this.edCmd = '';
    this.edEnabled = true;
    this.showEditor = true;
  }

  private openEdit(job: CronJobLine): void {
    if (this.busy) {
      return;
    }
    this.editIndex = job.lineIndex;
    this.edCmd = job.command;
    this.edEnabled = job.enabled;
    const schedule: string = job.schedule.trim();
    if (schedule.startsWith('@')) {
      this.edMacro = true;
      this.edMacroText = schedule;
    } else {
      this.edMacro = false;
      const f: string[] = schedule.split(/\s+/);
      this.edM = f.length > 0 ? f[0] : '*';
      this.edH = f.length > 1 ? f[1] : '*';
      this.edDom = f.length > 2 ? f[2] : '*';
      this.edMon = f.length > 3 ? f[3] : '*';
      this.edDow = f.length > 4 ? f[4] : '*';
    }
    this.showEditor = true;
  }

  private editorSchedule(): string {
    if (this.edMacro) {
      return this.edMacroText.trim();
    }
    return (this.edM.trim() + ' ' + this.edH.trim() + ' ' + this.edDom.trim() + ' ' +
      this.edMon.trim() + ' ' + this.edDow.trim()).replace(/\s+/g, ' ').trim();
  }

  private cronErrText(err: string): string {
    if (err === 'scheduleEmpty') {
      return this.t('cronErrScheduleEmpty');
    }
    if (err === 'commandEmpty') {
      return this.t('cronErrCommandEmpty');
    }
    if (err === 'lineBreak') {
      return this.t('cronErrLineBreak');
    }
    if (err === 'macro') {
      return this.t('cronErrMacro');
    }
    if (err === 'fieldCount') {
      return this.t('cronErrFieldCount');
    }
    if (err === 'unknownLine') {
      return this.t('cronErrUnknownLine');
    }
    return err;
  }

  private async submitEditor(): Promise<void> {
    if (this.doc === null) {
      return;
    }
    const schedule: string = this.editorSchedule();
    const command: string = this.edCmd.trim();
    const err: string = cronValidate(schedule, command);
    if (err.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.cronErrText(err) });
      return;
    }
    const next: CronDocument = CronDocument.fromLines(this.doc.lines);
    const upErr: string = next.upsert(this.editIndex, schedule, command, this.edEnabled);
    if (upErr.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.cronErrText(upErr) });
      return;
    }
    this.showEditor = false;
    await this.saveDoc(next);
  }

  private applyPreset(expr: string): void {
    const trimmed: string = expr.trim();
    if (trimmed.startsWith('@')) {
      this.edMacro = true;
      this.edMacroText = trimmed;
      return;
    }
    this.edMacro = false;
    const f: string[] = trimmed.split(/\s+/);
    this.edM = f[0];
    this.edH = f.length > 1 ? f[1] : '*';
    this.edDom = f.length > 2 ? f[2] : '*';
    this.edMon = f.length > 3 ? f[3] : '*';
    this.edDow = f.length > 4 ? f[4] : '*';
  }

  private jobsEnabled(): CronJobLine[] {
    if (this.doc === null) {
      return [];
    }
    return this.doc.jobs.filter((j: CronJobLine) => j.enabled);
  }

  private jobsDisabled(): CronJobLine[] {
    if (this.doc === null) {
      return [];
    }
    return this.doc.jobs.filter((j: CronJobLine) => !j.enabled);
  }

  private filterActive(): boolean {
    return this.filterText.trim().length > 0;
  }

  private jobMatchesFilter(job: CronJobLine): boolean {
    const q: string = this.filterText.trim().toLowerCase();
    if (q.length === 0) {
      return true;
    }
    if (job.command.toLowerCase().indexOf(q) >= 0) {
      return true;
    }
    if (job.schedule.toLowerCase().indexOf(q) >= 0) {
      return true;
    }
    const parsed: CronSchedule | null = job.parsed();
    if (parsed !== null) {
      const desc: string | null = parsed.describe((key: string) => this.t(key));
      if (desc !== null && desc.toLowerCase().indexOf(q) >= 0) {
        return true;
      }
    }
    return false;
  }

  private jobsEnabledFiltered(): CronJobLine[] {
    return this.jobsEnabled().filter((j: CronJobLine) => this.jobMatchesFilter(j));
  }

  private jobsDisabledFiltered(): CronJobLine[] {
    return this.jobsDisabled().filter((j: CronJobLine) => this.jobMatchesFilter(j));
  }

  private preservedLines(): string[] {
    return this.doc !== null ? this.doc.preserved() : [];
  }

  private jobTitle(job: CronJobLine): string {
    const parsed: CronSchedule | null = job.parsed();
    if (parsed === null) {
      return job.schedule;
    }
    const desc: string | null = parsed.describe((key: string) => this.t(key));
    return desc !== null ? desc : job.schedule;
  }

  private jobNext(job: CronJobLine): CivilTime | null {
    if (!job.enabled) {
      return null;
    }
    const parsed: CronSchedule | null = job.parsed();
    if (parsed === null || parsed.isReboot) {
      return null;
    }
    return parsed.nextRun(this.clock.nowWall());
  }

  private nextText(at: CivilTime): string {
    const now: CivilTime = this.clock.nowWall();
    const diff: number = at.epochMinute() - now.epochMinute();
    return this.t('scheduledTaskNextInFmt').replace('{0}', relativeMinutes(diff)) + ' · ' + at.toClock() +
      (diff >= 1440 ? ' · ' + at.toDisplay().substring(0, 10) : '');
  }

  private jobNextText(job: CronJobLine): string {
    const at: CivilTime | null = this.jobNext(job);
    return at !== null ? this.nextText(at) : '';
  }

  private soonestJob(): CronJobLine | null {
    let best: CronJobLine | null = null;
    let bestAt: CivilTime | null = null;
    for (const job of this.jobsEnabled()) {
      const at: CivilTime | null = this.jobNext(job);
      if (at !== null && (bestAt === null || at.epochMinute() < bestAt.epochMinute())) {
        best = job;
        bestAt = at;
      }
    }
    return best;
  }

  private soonestNextText(): string {
    const at: CivilTime | null = this.soonestNext();
    return at !== null ? this.nextText(at) : '';
  }

  private soonestNext(): CivilTime | null {
    let best: CivilTime | null = null;
    for (const job of this.jobsEnabled()) {
      const at: CivilTime | null = this.jobNext(job);
      if (at !== null && (best === null || at.epochMinute() < best.epochMinute())) {
        best = at;
      }
    }
    return best;
  }

  private rawText(): string {
    return this.doc !== null ? this.doc.render() : '';
  }

  build() {
    Stack() {
      Column() {
        if (this.loading) {
          Column() {
            LoadingProgress()
              .width(28)
              .height(28)
            Text(this.t('loading'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 8 })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.errorText.length > 0) {
          Column() {
            Text(this.errorText)
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('error'))
              .padding(12)
            Row() {
              this.chip(this.t('retry'), false, (): void => { this.reload(); })
            }
            .margin({ top: 10 })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.linuxUnsupported) {
          Column() {
            ThemeIcon({ iconKey: 'nav.info', iconSize: 30, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('scheduledTaskLinuxOnly'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 10 })
              .padding({ left: 24, right: 24 })
              .textAlign(TextAlign.Center)
            Row() {
              this.chip(this.t('retry'), false, (): void => { this.reload(); })
            }
            .margin({ top: 10 })
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.unavailable) {
          Column() {
            ThemeIcon({ iconKey: 'nav.info', iconSize: 30, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('scheduledTaskUnavailable'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 10 })
              .padding({ left: 24, right: 24 })
              .textAlign(TextAlign.Center)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          this.cronBody()
        }
      }
      .width('100%')
      .height('100%')

      if (this.showRaw) {
        this.rawOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  cronBody() {
    Scroll() {
      Column() {
        Row() {
          Row() {
            ThemeIcon({ iconKey: 'nav.users', iconSize: 14, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.user.length > 0 ? this.user : '--')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ left: 4 })
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(12)
          .backgroundColor(ThemeColor.token('surfaceContainerLow'))
          Blank()
          ThemeIcon({ iconKey: 'nav.snippet', iconSize: 17, iconColor: ThemeColor.token('onSurfaceVariant') })
            .margin({ right: 14 })
            .onClick((): void => {
              if (this.busy) {
                return;
              }
              this.showRaw = true;
            })
          Row() {
            ThemeIcon({ iconKey: 'nav.add', iconSize: 14, iconColor: ThemeColor.token('primary') })
            Text(this.t('addTask'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('primary'))
              .margin({ left: 4 })
          }
          .onClick((): void => { this.openAdd(); })
        }
        .width('100%')

        if (this.busy) {
          Progress({ value: 0, total: 100, type: ProgressType.Linear })
            .color(ThemeColor.token('primary'))
            .height(2)
            .width('100%')
            .margin({ top: 6 })
        }

        Text(this.t('scheduledTaskSummaryFmt')
          .replace('{0}', (this.jobsEnabled().length + this.jobsDisabled().length).toString())
          .replace('{1}', this.jobsEnabled().length.toString()))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .width('100%')
          .margin({ top: 8 })

        TextInput({ placeholder: this.t('scheduledTaskFilterHint') })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(34)
          .fontSize(13)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(17)
          .width('100%')
          .margin({ top: 8 })
          .onChange((v: string) => { this.filterText = v; })

        if (!this.filterActive() && this.soonestNext() !== null) {
          Column() {
            Row() {
              ThemeIcon({ iconKey: 'nav.schedule', iconSize: 16, iconColor: ThemeColor.token('primary') })
              Text(this.t('scheduledTaskNextRun'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColor.token('onSurface'))
                .margin({ left: 6 })
              Text(' · ' + this.soonestNextText())
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontColor(ThemeColor.token('onSurface'))
            }
            .width('100%')

            Text(this.soonestJob()?.schedule ?? '')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
              .margin({ top: 6 })

            Text(this.soonestJob()?.command ?? '')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 2 })
          }
          .width('100%')
          .padding(12)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(12)
          .margin({ top: 10 })
          .alignItems(HorizontalAlign.Start)
        }

        if (this.filterActive() && this.jobsEnabledFiltered().length === 0 && this.jobsDisabledFiltered().length === 0) {
          Text(this.t('scheduledTaskNoMatch'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 24 })
        } else if (this.doc !== null && this.doc.jobs.length === 0) {
          Column() {
            ThemeIcon({ iconKey: 'nav.schedule', iconSize: 30, iconColor: ThemeColor.token('onSurfaceVariant') })
            Text(this.t('scheduledTaskEmptyFmt').replace('{0}', this.user.length > 0 ? this.user : 'crontab'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 10 })
            Button(this.t('addTask'), { type: ButtonType.Capsule })
              .height(30)
              .padding({ left: 14, right: 14 })
              .fontSize(12)
              .backgroundColor(ThemeColor.token('primaryContainer'))
              .fontColor(ThemeColor.token('onPrimaryContainer'))
              .margin({ top: 12 })
              .onClick((): void => { this.openAdd(); })
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Center)
        }

        if (this.jobsEnabledFiltered().length > 0) {
          this.sectionHeader(this.t('jobEnabled') + ' · ' + this.jobsEnabledFiltered().length.toString())
        }
        ForEach(this.jobsEnabledFiltered(), (j: CronJobLine) => {
          this.jobCard(j)
        }, (j: CronJobLine) => 'e' + j.lineIndex.toString() + '_' + j.schedule + '_' + j.command)

        if (this.jobsDisabledFiltered().length > 0) {
          this.sectionHeader(this.t('jobDisabled') + ' · ' + this.jobsDisabledFiltered().length.toString())
        }
        ForEach(this.jobsDisabledFiltered(), (j: CronJobLine) => {
          this.jobCard(j)
        }, (j: CronJobLine) => 'd' + j.lineIndex.toString() + '_' + j.schedule + '_' + j.command)

        if (!this.filterActive() && this.preservedLines().length > 0) {
          this.preservedCard()
        }

        if (this.showEditor) {
          this.editorCard()
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 4, bottom: 20 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Auto)
  }

  @Builder
  sectionHeader(label: string) {
    Column() {
      Text(label)
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .letterSpacing(0.8)
        .width('100%')
      Divider()
        .color(ThemeColor.token('outline'))
        .strokeWidth(0.5)
        .margin({ top: 4 })
    }
    .width('100%')
    .margin({ top: 14, bottom: 6 })
  }

  @Builder
  chip(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .onClick(action)
  }

  @Builder
  mChip(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? ThemeColor.token('surface') : ThemeColor.token('primary'))
      .backgroundColor(active ? ThemeColor.token('primary') : ThemeColor.token('primaryContainer'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .margin({ right: 6, bottom: 6 })
      .onClick(action)
  }

  @Builder
  jobCard(j: CronJobLine) {
    Column() {
      Row() {
        Column() {
          Row() {
            Text(this.jobTitle(j))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(j.enabled ? ThemeColor.token('onSurface') : ThemeColor.token('onSurfaceVariant'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (this.jobTitle(j) !== j.schedule) {
              Text(j.schedule)
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(9)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(ThemeColor.token('surfaceContainer'))
                .margin({ left: 6 })
                .maxLines(1)
            }
            if (!j.enabled) {
              Text(this.t('scheduledTaskCommentedOut'))
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderWidth(1)
                .borderColor(ThemeColor.token('outline'))
                .borderRadius(6)
                .margin({ left: 6 })
            }
          }
          .width('100%')
          Text('$ ' + j.command)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 3 })
          if (this.jobNextText(j).length > 0) {
            Text(this.jobNextText(j))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(10)
              .fontColor(ThemeColor.token('tertiary'))
              .width('100%')
              .margin({ top: 3 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick((): void => { this.openEdit(j); })
        Column() {
          Toggle({ type: ToggleType.Switch, isOn: j.enabled })
            .onChange(() => { this.toggleJob(j); })
          Row({ space: 10 }) {
            ThemeIcon({ iconKey: 'nav.edit', iconSize: 15, iconColor: ThemeColor.token('onSurfaceVariant') })
              .onClick((): void => { this.openEdit(j); })
            ThemeIcon({ iconKey: 'nav.delete', iconSize: 15, iconColor: ThemeColor.token('error') })
              .onClick((): void => { this.deleteJob(j); })
          }
          .margin({ top: 6 })
        }
        .alignItems(HorizontalAlign.End)
        .margin({ left: 8 })
      }
      .alignItems(VerticalAlign.Top)
      .width('100%')
    }
    .padding(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .margin({ bottom: 6 })
  }

  @Builder
  preservedCard() {
    Column() {
      Row() {
        ThemeIcon({ iconKey: 'nav.snippet', iconSize: 14, iconColor: ThemeColor.token('onSurfaceVariant') })
        Text(this.t('scheduledTaskPreserved') + ' · ' + this.preservedLines().length.toString())
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ left: 6 })
          .layoutWeight(1)
        ThemeIcon({
          iconKey: this.preservedOpen ? 'nav.collapse' : 'nav.expand',
          iconSize: 15,
          iconColor: ThemeColor.token('onSurfaceVariant')
        })
      }
      .width('100%')
      .onClick((): void => { this.preservedOpen = !this.preservedOpen; })

      Text(this.t('scheduledTaskPreservedTip'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')
        .margin({ top: 4 })

      if (this.preservedOpen) {
        ForEach(this.preservedLines(), (line: string, i: number) => {
          Text(line)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurface'))
            .width('100%')
            .margin({ top: 4 })
        }, (line: string, i: number) => i.toString() + '_' + line)
      }
    }
    .padding(12)
    .backgroundColor(ThemeColor.token('surfaceContainerLow'))
    .borderRadius(12)
    .width('100%')
    .margin({ top: 14 })
  }

  @Builder
  editorCard() {
    Column({ space: 8 }) {
      Text(this.editIndex >= 0 ? this.t('cronEditTask') : this.t('addTask'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Text(this.t('scheduledTaskSchedule'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        this.mChip(this.presetLabel('@reboot'), this.editorSchedule() === '@reboot', (): void => { this.applyPreset('@reboot'); })
        this.mChip(this.presetLabel('*/5 * * * *'), this.editorSchedule() === '*/5 * * * *', (): void => { this.applyPreset('*/5 * * * *'); })
        this.mChip(this.presetLabel('0 * * * *'), this.editorSchedule() === '0 * * * *', (): void => { this.applyPreset('0 * * * *'); })
        this.mChip(this.presetLabel('0 2 * * *'), this.editorSchedule() === '0 2 * * *', (): void => { this.applyPreset('0 2 * * *'); })
        this.mChip(this.presetLabel('30 4 * * 0'), this.editorSchedule() === '30 4 * * 0', (): void => { this.applyPreset('30 4 * * 0'); })
        this.mChip(this.presetLabel('0 0 1 * *'), this.editorSchedule() === '0 0 1 * *', (): void => { this.applyPreset('0 0 1 * *'); })
      }
      .width('100%')

      Row({ space: 6 }) {
        this.chip(this.t('cronFields'), !this.edMacro, (): void => { this.edMacro = false; })
        this.chip('@', this.edMacro, (): void => { this.edMacro = true; })
      }
      .width('100%')

      if (this.edMacro) {
        TextInput({ text: this.edMacroText, placeholder: '@reboot / @daily / @hourly' })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(36)
          .fontSize(13)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .onChange((v: string) => { this.edMacroText = v; })
      } else {
        Row({ space: 5 }) {
          TextInput({ text: this.edM })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(34)
            .fontSize(12)
            .textAlign(TextAlign.Center)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(8)
            .onChange((v: string) => {
              if (v.indexOf(' ') >= 0) {
                const tokens: string[] = v.trim().split(/\s+/);
                if (tokens.length === 5) {
                  this.edM = tokens[0];
                  this.edH = tokens[1];
                  this.edDom = tokens[2];
                  this.edMon = tokens[3];
                  this.edDow = tokens[4];
                  return;
                }
              }
              this.edM = v;
            })
          TextInput({ text: this.edH })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(34)
            .fontSize(12)
            .textAlign(TextAlign.Center)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(8)
            .onChange((v: string) => { this.edH = v; })
          TextInput({ text: this.edDom })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(34)
            .fontSize(12)
            .textAlign(TextAlign.Center)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(8)
            .onChange((v: string) => { this.edDom = v; })
          TextInput({ text: this.edMon })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(34)
            .fontSize(12)
            .textAlign(TextAlign.Center)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(8)
            .onChange((v: string) => { this.edMon = v; })
          TextInput({ text: this.edDow })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .layoutWeight(1)
            .height(34)
            .fontSize(12)
            .textAlign(TextAlign.Center)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .borderRadius(8)
            .onChange((v: string) => { this.edDow = v; })
        }
        .width('100%')

        Row({ space: 5 }) {
          Text(this.t('scheduledTaskFieldMinute'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
          Text(this.t('scheduledTaskFieldHour'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
          Text(this.t('scheduledTaskFieldDayOfMonth'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
          Text(this.t('scheduledTaskFieldMonth'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
          Text(this.t('scheduledTaskFieldDayOfWeek'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(10)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
        }
        .width('100%')
      }

      if (this.editorPreview().length > 0) {
        Row() {
          ThemeIcon({ iconKey: 'nav.schedule', iconSize: 14, iconColor: ThemeColor.token('primary') })
          Column() {
            Text(this.editorPreview())
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(13)
              .fontColor(ThemeColor.token('onSurface'))
              .width('100%')
            Text(this.editorPreviewNext())
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .margin({ left: 6 })
        }
        .width('100%')
        .padding(8)
        .backgroundColor(ThemeColor.token('surfaceContainer'))
        .borderRadius(10)
        .alignItems(VerticalAlign.Top)
      }

      Text(this.t('command'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')

      Row() {
        Text('$')
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ right: 6 })
        TextArea({ text: this.edCmd, placeholder: '/usr/bin/rsync -a /srv /mnt/backup' })
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(64)
          .fontSize(12)
          .backgroundColor(ThemeColor.token('surfaceContainer'))
          .borderRadius(10)
          .layoutWeight(1)
          .onChange((v: string) => { this.edCmd = v; })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row() {
        Text(this.t('enableNow'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(12)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.edEnabled })
          .onChange((on: boolean) => { this.edEnabled = on; })
      }
      .width('100%')

      Text(this.t('scheduledTaskEnableNowTip'))
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(10)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width('100%')

      Row() {
        Button(this.t('cancel'))
          .layoutWeight(1)
          .height(34)
          .backgroundColor(ThemeColor.token('outline'))
          .onClick((): void => { this.showEditor = false; })
        Button(this.t('save'))
          .layoutWeight(1)
          .height(34)
          .margin({ left: 10 })
          .backgroundColor(ThemeColor.token('primary'))
          .onClick((): void => { this.submitEditor(); })
      }
      .width('100%')
    }
    .padding(14)
    .backgroundColor(ThemeColor.token('surface'))
    .borderRadius(14)
    .width('100%')
    .margin({ top: 14 })
  }

  private editorPreview(): string {
    const schedule: string = this.editorSchedule();
    if (schedule.length === 0) {
      return '';
    }
    const parsed: CronSchedule | null = CronSchedule.tryParse(schedule);
    if (parsed === null) {
      return '';
    }
    const desc: string | null = parsed.describe((key: string) => this.t(key));
    return desc !== null ? desc : schedule;
  }

  private presetLabel(preset: string): string {
    const parsed: CronSchedule | null = CronSchedule.tryParse(preset);
    if (parsed === null) {
      return preset;
    }
    const desc: string | null = parsed.describe((key: string) => this.t(key));
    return desc !== null ? desc : preset;
  }

  private editorPreviewNext(): string {
    const parsed: CronSchedule | null = CronSchedule.tryParse(this.editorSchedule());
    if (parsed === null) {
      return '';
    }
    if (parsed.isReboot) {
      return this.t('cronAtBoot');
    }
    const at: CivilTime | null = parsed.nextRun(this.clock.nowWall());
    return at !== null ? this.nextText(at) : '';
  }

  @Builder
  rawOverlay() {
    Column() {
      Row() {
        Text(this.t('scheduledTaskRaw'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .layoutWeight(1)
        ThemeIcon({ iconKey: 'nav.close', iconSize: 20, iconColor: ThemeColor.token('onSurfaceVariant') })
          .onClick((): void => { this.showRaw = false; })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 8 })

      Scroll() {
        Text(this.rawText().length > 0 ? this.rawText() : '#')
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(11)
          .fontColor(ThemeColor.token('onSurface'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 20 })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('surface'))
  }
}
