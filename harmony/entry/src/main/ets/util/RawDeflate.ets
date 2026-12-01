class BitReader {
  private data: Uint8Array;
  private pos: number = 0;

  constructor(data: Uint8Array) {
    this.data = data;
  }

  readBits(n: number): number {
    let value = 0;
    for (let i = 0; i < n; i++) {
      const byte = this.data[this.pos >> 3];
      if (byte === undefined) {
        throw new Error('deflate 数据意外结束');
      }
      const bit = (byte >> (this.pos & 7)) & 1;
      if (bit !== 0) {
        value |= 1 << i;
      }
      this.pos++;
    }
    return value;
  }

  align(): void {
    this.pos = (this.pos + 7) & ~7;
  }

  readBytes(count: number): number[] {
    const out: number[] = [];
    for (let i = 0; i < count; i++) {
      out.push(this.readBits(8));
    }
    return out;
  }
}

class Huffman {
  private map: Map<number, number> = new Map();

  constructor(lengths: number[]) {
    const counts: number[] = new Array<number>(16).fill(0);
    for (const len of lengths) {
      if (len > 0 && len < 16) {
        counts[len]++;
      }
    }
    let code = 0;
    let index = 0;
    for (let len = 1; len < 16; len++) {
      code = (code + counts[len - 1]) << 1;
      for (let i = 0; i < counts[len]; i++) {
        while (index < lengths.length && lengths[index] !== len) {
          index++;
        }
        if (index >= lengths.length) {
          break;
        }
        this.map.set((len << 16) | code, index);
        index++;
        code++;
      }
    }
  }

  decode(reader: BitReader): number {
    let code = 0;
    for (let len = 1; len < 16; len++) {
      code = (code << 1) | reader.readBits(1);
      const symbol = this.map.get((len << 16) | code);
      if (symbol !== undefined) {
        return symbol;
      }
    }
    throw new Error('无效的 Huffman 编码');
  }
}

const LEN_BASE: number[] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
const LEN_EXTRA: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
const DIST_BASE: number[] = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
const DIST_EXTRA: number[] = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];

export class RawDeflate {
  private static readonly MAX_PLAIN: number = 1 << 20;

  static compress(data: Uint8Array): Uint8Array {
    const out: number[] = [];
    let pos = 0;
    while (pos < data.length) {
      const n: number = Math.min(65535, data.length - pos);
      const final: number = pos + n >= data.length ? 1 : 0;
      out.push(final);
      out.push(n & 0xff, (n >> 8) & 0xff);
      const inv = (~n) & 0xffff;
      out.push(inv & 0xff, (inv >> 8) & 0xff);
      for (let i = 0; i < n; i++) {
        out.push(data[pos + i]);
      }
      pos += n;
    }
    if (out.length === 0) {
      out.push(1, 0, 0, 0xff, 0xff);
    }
    return new Uint8Array(out);
  }

  static decompress(data: Uint8Array): Uint8Array {
    const reader = new BitReader(data);
    const out: number[] = [];
    let last = false;
    while (!last) {
      last = reader.readBits(1) === 1;
      const type = reader.readBits(2);
      if (type === 0) {
        reader.align();
        const len = reader.readBits(16);
        const nlen = reader.readBits(16);
        if (((len ^ nlen) & 0xffff) !== 0xffff) {
          throw new Error('deflate stored 块校验失败');
        }
        for (const b of reader.readBytes(len)) {
          out.push(b);
        }
      } else if (type === 1 || type === 2) {
        let litTree: Huffman;
        let distTree: Huffman;
        if (type === 1) {
          const litLengths: number[] = [];
          for (let i = 0; i < 288; i++) {
            litLengths.push(i < 144 ? 8 : (i < 256 ? 9 : (i < 280 ? 7 : 8)));
          }
          litTree = new Huffman(litLengths);
          distTree = new Huffman(new Array<number>(32).fill(5));
        } else {
          const hlit = reader.readBits(5) + 257;
          const hdist = reader.readBits(5) + 1;
          const hclen = reader.readBits(4) + 4;
          const order: number[] = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
          const codeLengths: number[] = new Array<number>(19).fill(0);
          for (let i = 0; i < hclen; i++) {
            codeLengths[order[i]] = reader.readBits(3);
          }
          const codeTree = new Huffman(codeLengths);
          const allLengths: number[] = [];
          while (allLengths.length < hlit + hdist) {
            const sym = codeTree.decode(reader);
            if (sym < 16) {
              allLengths.push(sym);
            } else if (sym === 16) {
              if (allLengths.length === 0) {
                throw new Error('deflate 重复长度异常');
              }
              const prev = allLengths[allLengths.length - 1];
              const repeat = 3 + reader.readBits(2);
              for (let i = 0; i < repeat; i++) {
                allLengths.push(prev);
              }
            } else if (sym === 17) {
              const repeat = 3 + reader.readBits(3);
              for (let i = 0; i < repeat; i++) {
                allLengths.push(0);
              }
            } else {
              const repeat = 11 + reader.readBits(7);
              for (let i = 0; i < repeat; i++) {
                allLengths.push(0);
              }
            }
          }
          litTree = new Huffman(allLengths.slice(0, hlit));
          distTree = new Huffman(allLengths.slice(hlit, hlit + hdist));
        }

        while (true) {
          const sym = litTree.decode(reader);
          if (sym === 256) {
            break;
          }
          if (sym < 256) {
            out.push(sym);
          } else if (sym <= 285) {
            const idx = sym - 257;
            const len = LEN_BASE[idx] + reader.readBits(LEN_EXTRA[idx]);
            const dsym = distTree.decode(reader);
            if (dsym >= DIST_BASE.length) {
              throw new Error('deflate 距离码越界');
            }
            const dist = DIST_BASE[dsym] + reader.readBits(DIST_EXTRA[dsym]);
            if (dist > out.length) {
              throw new Error('deflate 距离越界');
            }
            for (let i = 0; i < len; i++) {
              out.push(out[out.length - dist]);
            }
          } else {
            throw new Error('deflate 长度码越界');
          }
          if (out.length > RawDeflate.MAX_PLAIN) {
            throw new Error('分享数据过大');
          }
        }
      } else {
        throw new Error('不支持的 deflate 块类型');
      }
    }
    return new Uint8Array(out);
  }
}
