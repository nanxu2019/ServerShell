interface BackEntry {
  owner: string;
  handler: () => boolean;
}

const entries: BackEntry[] = [];

export class BackIntercept {
  static register(owner: string, handler: () => boolean): void {
    BackIntercept.unregister(owner);
    entries.push({ owner: owner, handler: handler });
  }

  static unregister(owner: string): void {
    for (let i = entries.length - 1; i >= 0; i--) {
      if (entries[i].owner === owner) {
        entries.splice(i, 1);
      }
    }
  }

  static popTop(): boolean {
    for (let i = entries.length - 1; i >= 0; i--) {
      if (entries[i].handler()) {
        return true;
      }
    }
    return false;
  }
}
