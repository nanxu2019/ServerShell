import { AppFont } from '../service/AppFont';
import { ThemeColor } from '../service/ThemeColor';
import { I18n } from '../service/I18n';

@Component
export struct SudoAsk {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @Prop show: boolean = false;
  @Prop refused: boolean = false;
  onOk: (password: string) => void = (password: string) => {
  };
  onCancel: () => void = () => {
  };
  @State private input: string = '';

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  private close(): void {
    this.input = '';
  }

  build() {
    if (this.show) {
      Stack() {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(ThemeColor.token('scrim'))
          .onClick((): void => {
            this.close();
            this.onCancel();
          })
        Column() {
          Text(this.t('sudoPassword'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.token('onSurface'))
            .width('100%')
          Text(this.t('sudoAskHint'))
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(12)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .margin({ top: 6 })
          TextInput({ text: this.input, placeholder: '******' })
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(14)
            .type(InputType.Password)
            .height(42)
            .backgroundColor(ThemeColor.token('surfaceContainerLow'))
            .borderRadius(10)
            .margin({ top: 12 })
            .onChange((v: string) => {
              this.input = v;
            })
          if (this.refused) {
            Text(this.t('sudoWrongPassword'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('error'))
              .width('100%')
              .margin({ top: 8 })
          }
          Row() {
            Button(this.t('cancel'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontColor(ThemeColor.token('onSurface'))
              .layoutWeight(1)
              .height(36)
              .backgroundColor(ThemeColor.token('outline'))
              .onClick((): void => {
                this.close();
                this.onCancel();
              })
            Button(this.t('confirm'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColor.token('onPrimary'))
              .layoutWeight(1)
              .height(36)
              .backgroundColor(ThemeColor.token('primary'))
              .margin({ left: 10 })
              .enabled(this.input.trim().length > 0)
              .onClick((): void => {
                const pwd: string = this.input;
                this.close();
                this.onOk(pwd);
              })
          }
          .width('100%')
          .margin({ top: 16 })
        }
        .padding(20)
        .width('84%')
        .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
        .borderRadius(18)
        .onClick((): void => {
        })
      }
      .width('100%')
      .height('100%')
    }
  }
}
