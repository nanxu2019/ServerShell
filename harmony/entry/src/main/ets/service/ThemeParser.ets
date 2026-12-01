export class TomlTable {
  values: Map<string, string> = new Map();

  get(key: string, def: string): string {
    const v = this.values.get(key);
    return v !== undefined ? v : def;
  }
}

export class TomlDoc {
  sections: Map<string, TomlTable> = new Map();
  arrays: Map<string, TomlTable[]> = new Map();

  section(name: string): TomlTable {
    let t = this.sections.get(name);
    if (t === undefined) {
      t = new TomlTable();
      this.sections.set(name, t);
    }
    return t;
  }

  array(name: string): TomlTable[] {
    let list = this.arrays.get(name);
    if (list === undefined) {
      list = [];
      this.arrays.set(name, list);
    }
    return list;
  }

  hasSection(name: string): boolean {
    return this.sections.has(name);
  }

  get(section: string, key: string, def: string): string {
    const t = this.sections.get(section);
    return t !== undefined ? t.get(key, def) : def;
  }
}

export class TomlParser {
  static stripComment(line: string): string {
    let quote = false;
    let out = '';
    for (let i = 0; i < line.length; i++) {
      const ch = line.charAt(i);
      if (ch === '"') {
        quote = !quote;
      }
      if (ch === '#' && !quote) {
        break;
      }
      out += ch;
    }
    return out;
  }

  static unquote(value: string): string {
    let v = value.trim();
    if (v.length >= 2 && v.startsWith('"') && v.endsWith('"')) {
      v = v.substring(1, v.length - 1);
    }
    return v;
  }

  static parse(text: string): TomlDoc {
    const doc = new TomlDoc();
    let current: TomlTable = doc.section('');
    const lines: string[] = text.split('\n');
    for (let i = 0; i < lines.length; i++) {
      let line: string = TomlParser.stripComment(lines[i]).trim();
      if (line.length === 0) {
        continue;
      }
      if (line.startsWith('[[') && line.endsWith(']]')) {
        const name: string = line.substring(2, line.length - 2).trim();
        current = new TomlTable();
        doc.array(name).push(current);
        continue;
      }
      if (line.startsWith('[') && line.endsWith(']')) {
        const name: string = line.substring(1, line.length - 1).trim();
        current = doc.section(name);
        continue;
      }
      const eq: number = line.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const key: string = TomlParser.unquote(line.substring(0, eq).trim());
      const value: string = line.substring(eq + 1).trim();
      current.values.set(key, value);
    }
    return doc;
  }

  static stringArray(raw: string): string[] {
    const out: string[] = [];
    let v = raw.trim();
    if (v.startsWith('[') && v.endsWith(']')) {
      v = v.substring(1, v.length - 1);
    }
    const parts: string[] = v.split(',');
    for (const p of parts) {
      const s = TomlParser.unquote(p.trim());
      if (s.length > 0) {
        out.push(s);
      }
    }
    return out;
  }

  static toColor(raw: string, fallback: string): string {
    const v = TomlParser.unquote(raw).trim();
    if (v.startsWith('0x') || v.startsWith('0X')) {
      let hex = v.substring(2).toUpperCase();
      while (hex.length < 8) {
        hex = '0' + hex;
      }
      return '#' + hex;
    }
    if (v.startsWith('#')) {
      return v.toUpperCase();
    }
    if (v.length === 0) {
      return fallback;
    }
    return v;
  }

  static number(raw: string, fallback: number): number {
    const n = Number(TomlParser.unquote(raw));
    return Number.isNaN(n) ? fallback : n;
  }
}
