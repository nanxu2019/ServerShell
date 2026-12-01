import { ThemeColor } from '../service/ThemeColor';
let storage = new LocalStorage();

@Entry(storage)
@Component
struct StatusCard {
  @LocalStorageProp('name') name: string = '--';
  @LocalStorageProp('ok') ok: boolean = false;

  build() {
    Column() {
      Row() {
        Column()
          .width(8).height(8).borderRadius(4)
          .backgroundColor(this.ok ? ThemeColor.token('tertiary') : ThemeColor.token('error'))
        Text(this.name)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 6 })
          .layoutWeight(1)
      }
      .width('100%')

      Column() {
        Text(this.ok ? '在线' : '离线')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.ok ? ThemeColor.token('tertiary') : ThemeColor.token('error'))
        Text('点击卡片查看详情')
          .fontSize(10)
          .fontColor(ThemeColor.token('onSurfaceVariant'))
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ top: 8 })

      Button('刷新')
        .fontSize(11)
        .height(24)
        .width('100%')
        .backgroundColor(ThemeColor.token('primary'))
        .onClick(() => {
          postCardAction(this, {
            action: 'call',
            abilityName: 'FormAbility',
            params: { msg: 'refresh' }
          });
        })
    }
    .justifyContent(FlexAlign.SpaceBetween)
    .padding(12)
    .backgroundColor(ThemeColor.token('surfaceContainer'))
    .borderRadius(16)
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { router: 'server' }
      });
    })
  }
}
