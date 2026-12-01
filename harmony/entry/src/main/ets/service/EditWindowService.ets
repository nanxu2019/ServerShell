import { window } from '@kit.ArkUI';

export class EditWindowService {
  static attachStage(_stage: window.WindowStage): void {
  }

  static isOpen(): boolean {
    return AppStorage.get<boolean>('editWindowOpen') ?? false;
  }

  static async open(editingId: number): Promise<void> {
    AppStorage.setOrCreate('editWindowId', editingId);
    AppStorage.setOrCreate('editWindowOpen', true);
  }

  static close(): void {
    AppStorage.setOrCreate('editWindowOpen', false);
  }
}
