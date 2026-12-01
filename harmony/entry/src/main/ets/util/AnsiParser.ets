export class TermSpan {
  text: string = '';
  color: string = '#333333';
  bold: boolean = false;
}

export class AnsiParser {
  private lines: TermSpan[][] = [];
  private cur: TermSpan[] = [];
  private color: string = '#333333';
  private bold: boolean = false;
  private inEsc: boolean = false;
  private esc: string = '';
  private inOsc: boolean = false;
  private ver: number = 0;

  getVersion(): number {
    return this.ver;
  }

  clear(): void {
    this.lines = [];
    this.cur = [];
    this.ver++;
  }

  private pushSpan(text: string): void {
    if (text.length === 0) {
      return;
    }
    const sp = new TermSpan();
    sp.text = text;
    sp.color = this.color;
    sp.bold = this.bold;
    this.cur.push(sp);
  }

  private newline(): void {
    this.lines.push(this.cur);
    if (this.lines.length > 600) {
      this.lines = this.lines.slice(this.lines.length - 600);
    }
    this.cur = [];
    this.ver++;
  }

  private sgr(params: string): void {
    const p = params.length > 0 ? params.split(';') : ['0'];
    for (const raw of p) {
      const n: number = raw.length > 0 ? parseInt(raw, 10) : 0;
      if (n === 0) {
        this.color = '#333333';
        this.bold = false;
      } else if (n === 1) {
        this.bold = true;
      } else if (n === 22) {
        this.bold = false;
      } else if (n >= 30 && n <= 37) {
        this.color = this.fg(n);
      } else if (n >= 90 && n <= 97) {
        this.color = this.fg(n);
      } else if (n === 39) {
        this.color = '#333333';
      }
    }
  }

  private fg(n: number): string {
    const base: string[] = ['#4b5263', '#e06c75', '#98c379', '#e5c07b', '#61afef', '#c678dd', '#56b6c2', '#dcdfe4'];
    const bright: string[] = ['#5c6370', '#ff7b86', '#b5e890', '#ffd68a', '#7cc4ff', '#e2a6ff', '#7fdfe0', '#ffffff'];
    return n >= 90 ? bright[n - 90] : base[n - 30];
  }

  feed(text: string): void {
    let buf = '';
    let pendingCR = false;
    const applyPendingCR = (): void => {
      if (pendingCR) {
        this.cur = [];
      }
      pendingCR = false;
    };
    for (const ch of text) {
      if (pendingCR && ch !== '\n') {
        applyPendingCR();
      }
      if (this.inOsc) {
        if (ch === '\u0007') {
          this.inOsc = false;
        }
        continue;
      }
      if (this.inEsc) {
        if (this.esc === '') {
          if (ch === '[') {
            this.esc = '[';
          } else if (ch === ']') {
            this.inOsc = true;
            this.inEsc = false;
          } else {
            this.inEsc = false;
          }
          continue;
        }
        if (ch >= '@' && ch <= '~') {
          const params: string = this.esc.slice(1);
          if (ch === 'm') {
            this.pushSpan(buf);
            buf = '';
            this.sgr(params);
          } else if (ch === 'K') {
            this.pushSpan(buf);
            buf = '';
            this.cur = [];
          } else if (ch === 'J') {
            this.pushSpan(buf);
            buf = '';
            if (params === '2' || params === '3' || params === '') {
              this.lines = [];
              this.cur = [];
            }
          }
          this.inEsc = false;
          this.esc = '';
          this.ver++;
          continue;
        }
        this.esc += ch;
        continue;
      }
      if (ch === '\u001b') {
        this.pushSpan(buf);
        buf = '';
        this.inEsc = true;
        this.esc = '';
        continue;
      }
      if (ch === '\n') {
        this.pushSpan(buf);
        buf = '';
        pendingCR = false;
        this.newline();
        continue;
      }
      if (ch === '\r') {
        this.pushSpan(buf);
        buf = '';
        pendingCR = true;
        continue;
      }
      if (ch === '\b') {
        this.pushSpan(buf);
        buf = '';
        if (this.cur.length > 0) {
          const last = this.cur[this.cur.length - 1];
          if (last.text.length > 1) {
            last.text = last.text.substring(0, last.text.length - 1);
          } else {
            this.cur.pop();
          }
        }
        continue;
      }
      if (ch === '\u0007') {
        continue;
      }
      buf += ch;
    }
    applyPendingCR();
    this.pushSpan(buf);
    this.ver++;
  }

  snapshot(): TermSpan[][] {
    const out: TermSpan[][] = [];
    for (const l of this.lines) {
      out.push(l);
    }
    out.push(this.cur);
    return out;
  }
}
