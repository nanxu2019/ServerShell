import { util } from '@kit.ArkTS';

export function daysFromCivil(year: number, month: number, day: number): number {
  const y: number = month <= 2 ? year - 1 : year;
  const era: number = Math.floor((y >= 0 ? y : y - 399) / 400);
  const yoe: number = y - era * 400;
  const m: number = month;
  const doy: number = Math.floor((153 * (m > 2 ? m - 3 : m + 9) + 2) / 5) + day - 1;
  const doe: number = yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy;
  return era * 146097 + doe - 719468;
}

export function civilFromDays(days: number): number[] {
  const z: number = days + 719468;
  const era: number = Math.floor((z >= 0 ? z : z - 146096) / 146097);
  const doe: number = z - era * 146097;
  const yoe: number = Math.floor((doe - Math.floor(doe / 1460) + Math.floor(doe / 36524) - Math.floor(doe / 146096)) / 365);
  const y: number = yoe + era * 400;
  const doy: number = doe - (365 * yoe + Math.floor(yoe / 4) - Math.floor(yoe / 100));
  const mp: number = Math.floor((5 * doy + 2) / 153);
  const d: number = doy - Math.floor((153 * mp + 2) / 5) + 1;
  const m: number = mp < 10 ? mp + 3 : mp - 9;
  const year: number = m <= 2 ? y + 1 : y;
  return [year, m, d];
}

export class CivilTime {
  year: number = 1970;
  month: number = 1;
  day: number = 1;
  hour: number = 0;
  minute: number = 0;

  constructor(year: number, month: number, day: number, hour: number, minute: number) {
    this.year = year;
    this.month = month;
    this.day = day;
    this.hour = hour;
    this.minute = minute;
  }

  static fromEpochMinute(minute: number): CivilTime {
    const days: number = Math.floor(minute / 1440);
    const rem: number = ((minute % 1440) + 1440) % 1440;
    const ymd: number[] = civilFromDays(days);
    return new CivilTime(ymd[0], ymd[1], ymd[2], Math.floor(rem / 60), rem % 60);
  }

  epochMinute(): number {
    return daysFromCivil(this.year, this.month, this.day) * 1440 + this.hour * 60 + this.minute;
  }

  weekday(): number {
    const d: number = daysFromCivil(this.year, this.month, this.day) + 4;
    return ((d % 7) + 7) % 7;
  }

  toDisplay(): string {
    return pad4(this.year) + '-' + pad2(this.month) + '-' + pad2(this.day) + ' ' + pad2(this.hour) + ':' + pad2(this.minute);
  }

  toClock(): string {
    return pad2(this.hour) + ':' + pad2(this.minute);
  }
}

export function pad2(v: number): string {
  return v < 10 ? '0' + v.toString() : v.toString();
}

function pad4(v: number): string {
  if (v < 10) {
    return '000' + v.toString();
  }
  if (v < 100) {
    return '00' + v.toString();
  }
  if (v < 1000) {
    return '0' + v.toString();
  }
  return v.toString();
}

export class CronClock {
  offsetMinutes: number = 0;
  skewMs: number = 0;
  sampledAtMs: number = 0;

  static device(): CronClock {
    const c: CronClock = new CronClock();
    const d: Date = new Date();
    c.offsetMinutes = -d.getTimezoneOffset();
    c.sampledAtMs = d.getTime();
    return c;
  }

  static fromServer(epochSeconds: number, offsetMinutes: number, nowMs: number): CronClock {
    const c: CronClock = new CronClock();
    c.offsetMinutes = offsetMinutes;
    c.skewMs = epochSeconds * 1000 - nowMs;
    c.sampledAtMs = nowMs;
    return c;
  }

  nowWall(): CivilTime {
    const instantMs: number = new Date().getTime() + this.skewMs;
    const wallMs: number = instantMs + this.offsetMinutes * 60000;
    return CivilTime.fromEpochMinute(Math.floor(wallMs / 60000));
  }
}

const MONTH_NAMES: string[] = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const DAY_NAMES: string[] = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'];

const MACROS: string[][] = [
  ['@yearly', '0 0 1 1 *'], ['@annually', '0 0 1 1 *'], ['@monthly', '0 0 1 * *'],
  ['@weekly', '0 0 * * 0'], ['@daily', '0 0 * * *'], ['@midnight', '0 0 * * *'],
  ['@hourly', '0 * * * *']
];

const SEARCH_DAYS: number = 366 * 8;

export class CronSchedule {
  minutes: number[] = [];
  hours: number[] = [];
  daysOfMonth: number[] = [];
  months: number[] = [];
  daysOfWeek: number[] = [];
  dayOfMonthRestricted: boolean = false;
  dayOfWeekRestricted: boolean = false;
  isReboot: boolean = false;
  raw: string = '';

  static tryParse(expression: string): CronSchedule | null {
    const trimmed: string = expression.trim();
    if (trimmed.length === 0) {
      return null;
    }
    if (trimmed.startsWith('@')) {
      const lower: string = '@' + trimmed.substring(1).toLowerCase();
      if (lower === '@reboot') {
        const s: CronSchedule = new CronSchedule();
        s.isReboot = true;
        s.raw = trimmed;
        return s;
      }
      for (const pair of MACROS) {
        if (pair[0] === lower) {
          const parsed: CronSchedule | null = CronSchedule.tryParse(pair[1]);
          if (parsed !== null) {
            parsed.raw = trimmed;
          }
          return parsed;
        }
      }
      return null;
    }
    const fields: string[] = trimmed.split(/\s+/);
    if (fields.length !== 5) {
      return null;
    }
    const minutes: number[] | null = parseField(fields[0], 0, 59, null);
    const hours: number[] | null = parseField(fields[1], 0, 23, null);
    const daysOfMonth: number[] | null = parseField(fields[2], 1, 31, null);
    const months: number[] | null = parseField(fields[3], 1, 12, MONTH_NAMES);
    const daysOfWeekRaw: number[] | null = parseField(fields[4], 0, 7, DAY_NAMES);
    if (minutes === null || hours === null || daysOfMonth === null || months === null || daysOfWeekRaw === null) {
      return null;
    }
    const folded: number[] = [];
    for (const d of daysOfWeekRaw) {
      const v: number = d % 7;
      if (folded.indexOf(v) < 0) {
        folded.push(v);
      }
    }
    folded.sort((a: number, b: number) => a - b);
    const s: CronSchedule = new CronSchedule();
    s.minutes = minutes;
    s.hours = hours;
    s.daysOfMonth = daysOfMonth;
    s.months = months;
    s.daysOfWeek = folded;
    s.dayOfMonthRestricted = fields[2] !== '*';
    s.dayOfWeekRestricted = fields[4] !== '*';
    s.raw = trimmed;
    return s;
  }

  matchesDate(day: CivilTime): boolean {
    if (this.months.indexOf(day.month) < 0) {
      return false;
    }
    const byDom: boolean = this.daysOfMonth.indexOf(day.day) >= 0;
    const byDow: boolean = this.daysOfWeek.indexOf(day.weekday()) >= 0;
    if (this.dayOfMonthRestricted && this.dayOfWeekRestricted) {
      return byDom || byDow;
    }
    if (this.dayOfMonthRestricted) {
      return byDom;
    }
    if (this.dayOfWeekRestricted) {
      return byDow;
    }
    return true;
  }

  nextRun(from: CivilTime): CivilTime | null {
    if (this.isReboot || this.minutes.length === 0 || this.hours.length === 0) {
      return null;
    }
    const start: number = from.epochMinute() + 1;
    const minutes: number[] = this.minutes.slice().sort((a: number, b: number) => a - b);
    const hours: number[] = this.hours.slice().sort((a: number, b: number) => a - b);
    for (let offset: number = 0; offset < SEARCH_DAYS; offset++) {
      const day: CivilTime = CivilTime.fromEpochMinute(start + offset * 1440);
      if (!this.matchesDate(day)) {
        continue;
      }
      for (const hour of hours) {
        for (const minute of minutes) {
          const at: CivilTime = new CivilTime(day.year, day.month, day.day, hour, minute);
          if (at.epochMinute() < start) {
            continue;
          }
          return at;
        }
      }
    }
    return null;
  }

  describe(t: (key: string) => string): string | null {
    if (this.isReboot) {
      return t('cronAtBoot');
    }
    const minute: number | null = this.minutes.length === 1 ? this.minutes[0] : null;
    const hour: number | null = this.hours.length === 1 ? this.hours[0] : null;
    const everyMonth: boolean = this.months.length === 12;
    const everyDay: boolean = everyMonth && !this.dayOfMonthRestricted && !this.dayOfWeekRestricted;
    if (everyDay) {
      if (this.minutes.length === 60 && this.hours.length === 24) {
        return t('cronEveryMin');
      }
      if (this.hours.length === 24) {
        const step: number | null = stepOf(this.minutes, 0, 59);
        if (step !== null) {
          return fmt(t('cronEveryMinsFmt'), step.toString());
        }
        if (minute !== null) {
          return fmt(t('cronHourlyAtFmt'), pad2(minute));
        }
      }
      if (minute !== null) {
        const step: number | null = stepOf(this.hours, 0, 23);
        if (step !== null) {
          if (minute === 0) {
            return fmt(t('cronEveryHoursFmt'), step.toString());
          }
          return fmt2(t('cronEveryHoursAtFmt'), step.toString(), pad2(minute));
        }
      }
    }
    if (minute === null || hour === null || !everyMonth) {
      return null;
    }
    const at: string = pad2(hour) + ':' + pad2(minute);
    if (this.dayOfMonthRestricted && this.dayOfWeekRestricted) {
      return null;
    }
    if (this.dayOfWeekRestricted) {
      if (setEquals(this.daysOfWeek, [1, 2, 3, 4, 5])) {
        return fmt(t('cronWeekdaysAtFmt'), at);
      }
      if (this.daysOfWeek.length === 1) {
        return fmt2(t('cronWeekdayAtFmt'), weekdayName(this.daysOfWeek[0], t), at);
      }
      return null;
    }
    if (this.dayOfMonthRestricted) {
      if (this.daysOfMonth.length === 1) {
        return fmt2(t('cronMonthlyAtFmt'), this.daysOfMonth[0].toString(), at);
      }
      return null;
    }
    return fmt(t('cronDailyAtFmt'), at);
  }
}

export function fmt(tpl: string, arg: string): string {
  return tpl.replace('{0}', arg);
}

export function fmt2(tpl: string, a: string, b: string): string {
  return tpl.replace('{0}', a).replace('{1}', b);
}

function weekdayName(day: number, t: (key: string) => string): string {
  return t('cronDay' + day.toString());
}

function setEquals(a: number[], b: number[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (const v of b) {
    if (a.indexOf(v) < 0) {
      return false;
    }
  }
  return true;
}

function stepOf(values: number[], min: number, max: number): number | null {
  if (values.length < 2) {
    return null;
  }
  const sorted: number[] = values.slice().sort((a: number, b: number) => a - b);
  if (sorted[0] !== min) {
    return null;
  }
  const step: number = sorted[1] - sorted[0];
  if (step < 2) {
    return null;
  }
  for (let i: number = 1; i < sorted.length; i++) {
    if (sorted[i] - sorted[i - 1] !== step) {
      return null;
    }
  }
  if (sorted[sorted.length - 1] + step <= max) {
    return null;
  }
  return step;
}

function fieldValue(raw: string, names: string[] | null, min: number, max: number): number | null {
  const token: string = raw.trim();
  if (token.length === 0) {
    return null;
  }
  let value: number = Number(token);
  if (isNaN(value)) {
    if (names === null) {
      return null;
    }
    const lower: string = token.toLowerCase();
    const idx: number = names.indexOf(lower);
    if (idx < 0) {
      return null;
    }
    value = names === MONTH_NAMES ? idx + 1 : idx;
  }
  if (value < min || value > max) {
    return null;
  }
  return value;
}

function parseToken(token: string, min: number, max: number, names: string[] | null): number[] | null {
  if (token.length === 0) {
    return null;
  }
  let body: string = token;
  let step: number = 1;
  const stepped: boolean = token.indexOf('/') >= 0;
  if (stepped) {
    const slash: number = token.indexOf('/');
    body = token.substring(0, slash);
    step = Number(token.substring(slash + 1));
    if (isNaN(step) || step < 1) {
      return null;
    }
  }
  let from: number = 0;
  let to: number = 0;
  if (body === '*') {
    from = min;
    to = max;
  } else {
    const parts: string[] = body.split('-');
    if (parts.length > 2) {
      return null;
    }
    const f: number | null = fieldValue(parts[0], names, min, max);
    if (f === null) {
      return null;
    }
    from = f;
    if (parts.length === 2) {
      const t2: number | null = fieldValue(parts[1], names, min, max);
      if (t2 === null) {
        return null;
      }
      to = t2;
    } else {
      to = stepped ? max : from;
    }
  }
  if (to < from) {
    return null;
  }
  const out: number[] = [];
  for (let v: number = from; v <= to; v += step) {
    out.push(v);
  }
  return out;
}

function parseField(field: string, min: number, max: number, names: string[] | null): number[] | null {
  const values: number[] = [];
  for (const rawToken of field.split(',')) {
    const parsed: number[] | null = parseToken(rawToken.trim(), min, max, names);
    if (parsed === null) {
      return null;
    }
    for (const v of parsed) {
      if (values.indexOf(v) < 0) {
        values.push(v);
      }
    }
  }
  if (values.length === 0) {
    return null;
  }
  values.sort((a: number, b: number) => a - b);
  return values;
}

export const DISABLED_PREFIX: string = '# ServerBox disabled: ';

export function toB64Local(text: string): string {
  const bytes: Uint8Array = util.TextEncoder.create('utf-8').encodeInto(text);
  return new util.Base64Helper().encodeToStringSync(bytes);
}

export class CronJobLine {
  lineIndex: number = 0;
  schedule: string = '';
  command: string = '';
  enabled: boolean = true;

  parsed(): CronSchedule | null {
    return CronSchedule.tryParse(this.schedule);
  }
}

export class CronDocument {
  lines: string[] = [];
  jobs: CronJobLine[] = [];

  static parse(raw: string): CronDocument {
    const doc: CronDocument = new CronDocument();
    const normalized: string = raw.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    if (normalized.length > 0) {
      doc.lines = normalized.split('\n');
      if (doc.lines.length > 0 && doc.lines[doc.lines.length - 1].length === 0) {
        doc.lines.pop();
      }
    }
    doc.jobs = CronDocument.parseJobs(doc.lines);
    return doc;
  }

  static fromLines(lines: string[]): CronDocument {
    const doc: CronDocument = new CronDocument();
    doc.lines = lines.slice();
    doc.jobs = CronDocument.parseJobs(doc.lines);
    return doc;
  }

  preserved(): string[] {
    const taskLines: number[] = [];
    for (const job of this.jobs) {
      taskLines.push(job.lineIndex);
    }
    const out: string[] = [];
    for (let i: number = 0; i < this.lines.length; i++) {
      if (taskLines.indexOf(i) >= 0) {
        continue;
      }
      const line: string = this.lines[i];
      if (line.trim().length === 0) {
        continue;
      }
      out.push(line);
    }
    return out;
  }

  render(): string {
    if (this.lines.length === 0) {
      return '';
    }
    return this.lines.join('\n') + '\n';
  }

  private jobAt(lineIndex: number): CronJobLine | null {
    for (const job of this.jobs) {
      if (job.lineIndex === lineIndex) {
        return job;
      }
    }
    return null;
  }

  upsert(lineIndex: number, schedule: string, command: string, enabled: boolean): string {
    const err: string = cronValidate(schedule, command);
    if (err.length > 0) {
      return err;
    }
    const line: string = renderJob(schedule.trim(), command.trim(), enabled);
    if (lineIndex < 0) {
      const next: string[] = this.lines.slice();
      next.push(line);
      const doc: CronDocument = CronDocument.fromLines(next);
      this.lines = doc.lines;
      this.jobs = doc.jobs;
      return '';
    }
    if (this.jobAt(lineIndex) === null) {
      return 'unknownLine';
    }
    const next: string[] = this.lines.slice();
    next[lineIndex] = line;
    const doc: CronDocument = CronDocument.fromLines(next);
    this.lines = doc.lines;
    this.jobs = doc.jobs;
    return '';
  }

  remove(lineIndex: number): string {
    if (this.jobAt(lineIndex) === null) {
      return 'unknownLine';
    }
    const next: string[] = this.lines.slice();
    next.splice(lineIndex, 1);
    const doc: CronDocument = CronDocument.fromLines(next);
    this.lines = doc.lines;
    this.jobs = doc.jobs;
    return '';
  }

  setEnabled(lineIndex: number, enabled: boolean): string {
    const job: CronJobLine | null = this.jobAt(lineIndex);
    if (job === null) {
      return 'unknownLine';
    }
    return this.upsert(lineIndex, job.schedule, job.command, enabled);
  }

  private static parseJobs(lines: string[]): CronJobLine[] {
    const jobs: CronJobLine[] = [];
    for (let index: number = 0; index < lines.length; index++) {
      const line: string = lines[index];
      let candidate: string = line.trimStart();
      let enabled: boolean = true;
      if (candidate.startsWith(DISABLED_PREFIX)) {
        candidate = candidate.substring(DISABLED_PREFIX.length).trimStart();
        enabled = false;
      } else if (candidate.length === 0 || candidate.startsWith('#')) {
        continue;
      }
      const parsed: string[] | null = parseJobLine(candidate);
      if (parsed === null) {
        continue;
      }
      const job: CronJobLine = new CronJobLine();
      job.lineIndex = index;
      job.schedule = parsed[0];
      job.command = parsed[1];
      job.enabled = enabled;
      jobs.push(job);
    }
    return jobs;
  }
}

function parseJobLine(line: string): string[] | null {
  if (line.startsWith('@')) {
    let end: number = -1;
    for (let i: number = 0; i < line.length; i++) {
      const ch: string = line.charAt(i);
      if (ch === ' ' || ch === '\t') {
        end = i;
        break;
      }
    }
    if (end < 0) {
      return null;
    }
    const command: string = line.substring(end).trim();
    if (command.length === 0) {
      return null;
    }
    return [line.substring(0, end), command];
  }
  let rest: string = line;
  const fields: string[] = [];
  for (let i: number = 0; i < 5; i++) {
    rest = rest.replace(/^\s+/, '');
    if (rest.length === 0) {
      return null;
    }
    let end: number = rest.length;
    for (let k: number = 0; k < rest.length; k++) {
      const ch: string = rest.charAt(k);
      if (ch === ' ' || ch === '\t') {
        end = k;
        break;
      }
    }
    fields.push(rest.substring(0, end));
    rest = rest.substring(end);
  }
  const command: string = rest.trim();
  if (command.length === 0) {
    return null;
  }
  return [fields.join(' '), command];
}

export function renderJob(schedule: string, command: string, enabled: boolean): string {
  const line: string = schedule + ' ' + command;
  return enabled ? line : DISABLED_PREFIX + line;
}

export function cronValidate(schedule: string, command: string): string {
  const s: string = schedule.trim();
  const c: string = command.trim();
  if (s.length === 0) {
    return 'scheduleEmpty';
  }
  if (c.length === 0) {
    return 'commandEmpty';
  }
  if (hasLineBreak(s) || hasLineBreak(c)) {
    return 'lineBreak';
  }
  if (s.startsWith('@')) {
    if (s.length === 1 || s.split(/\s+/).length !== 1) {
      return 'macro';
    }
    return '';
  }
  if (s.split(/\s+/).length !== 5) {
    return 'fieldCount';
  }
  return '';
}

function hasLineBreak(value: string): boolean {
  return value.indexOf('\n') >= 0 || value.indexOf('\r') >= 0 || value.indexOf('\0') >= 0;
}

export function isNoCrontab(text: string): boolean {
  const line: string = text.trim().toLowerCase();
  if (line.indexOf('no crontab for ') >= 0) {
    return true;
  }
  return line.startsWith("crontab: can't open '") && line.endsWith('no such file or directory');
}

export function relativeMinutes(minutes: number): string {
  if (minutes < 1) {
    return '<1m';
  }
  if (minutes < 60) {
    return Math.floor(minutes).toString() + 'm';
  }
  if (minutes < 1440) {
    const h: number = Math.floor(minutes / 60);
    const m: number = Math.floor(minutes % 60);
    return m > 0 ? h.toString() + 'h ' + m.toString() + 'm' : h.toString() + 'h';
  }
  const d: number = Math.floor(minutes / 1440);
  const h: number = Math.floor((minutes % 1440) / 60);
  return h > 0 ? d.toString() + 'd ' + h.toString() + 'h' : d.toString() + 'd';
}
