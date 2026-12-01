import { AppFont } from '../service/AppFont';
import { AppStore, Snippet } from '../store/AppStore';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';

@Component
export struct SnippetEditPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @State editingId: number = -1;
  @State name: string = '';
  @State script: string = '';

  build() {
    NavDestination() {
      Column() {
        TextInput({ text: this.name, placeholder: '片段名称' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .onChange((v: string) => { this.name = v; })
          .margin({ top: 12 })
        TextArea({ text: this.script, placeholder: '#!/bin/bash\n脚本内容...' }).fontFamily(AppFont.familyName(this.uiFontGlobal))
          .height(220)
          .onChange((v: string) => { this.script = v; })
          .margin({ top: 10 })
        Button() {
          Row() {
            ThemeIcon({ iconKey: this.editingId >= 0 ? 'nav.save' : 'nav.add', iconSize: 16 })
            Text(this.editingId >= 0 ? '保存' : '添加')
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .margin({ left: 6 })
          }
        }
          .width('100%')
          .margin({ top: 16 })
          .onClick(() => { this.save(); })
        if (this.editingId >= 0) {
          Button() {
            Row() {
              ThemeIcon({ iconKey: 'nav.delete', iconSize: 16 })
              Text('删除')
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(14)
                .margin({ left: 6 })
            }
          }
            .width('100%')
            .margin({ top: 10 })
            .backgroundColor(ThemeColor.token('error'))
            .onClick(() => {
              this.getUIContext().showAlertDialog({
                message: '确认删除该脚本片段？',
                primaryButton: { value: '取消', action: () => {} },
                secondaryButton: {
                  value: '删除',
                  fontColor: ThemeColor.token('error'),
                  action: () => { this.remove(); }
                }
              });
            })
        }
      }
      .padding(16)
      .alignItems(HorizontalAlign.Start)
    }
    .title(this.editingId >= 0 ? '编辑片段' : '添加片段')
    .backgroundColor(Color.Transparent)
    .onReady((ctx: NavDestinationContext) => {
      const raw = ctx.pathInfo.param as number;
      const id: number = Number.isNaN(raw) ? -1 : raw;
      this.editingId = id;
      if (id >= 0) {
        this.load(id);
      }
    })
  }

  private async load(id: number): Promise<void> {
    const list: Snippet[] = await AppStore.getSnippets();
    for (const s of list) {
      if (s.id === id) {
        this.name = s.name;
        this.script = s.script;
        return;
      }
    }
  }

  private async save(): Promise<void> {
    if (this.name.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '片段名称不能为空' });
      return;
    }
    const snippet: Snippet = {
      id: this.editingId >= 0 ? this.editingId : 0,
      name: this.name,
      script: this.script,
      tags: []
    };
    await AppStore.upsertSnippet(snippet);
    AppStorage.setOrCreate('snippetListDirty', Date.now());
    AppStorage.setOrCreate('popRequest', Date.now());
  }

  private async remove(): Promise<void> {
    if (this.editingId >= 0) {
      await AppStore.deleteSnippet(this.editingId);
      AppStorage.setOrCreate('snippetListDirty', Date.now());
    }
    AppStorage.setOrCreate('popRequest', Date.now());
  }
}
