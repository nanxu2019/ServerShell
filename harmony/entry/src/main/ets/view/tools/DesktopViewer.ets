import { image } from '@kit.ImageKit';
import { AppFont } from '../../service/AppFont';
import { ThemeColor } from '../../service/ThemeColor';
import { I18n } from '../../service/I18n';
import { ThemeIcon } from '../ThemeIcon';
import { RemoteDesktopSession, VncStateCode, VncButton, VncKeysym } from '../../service/VncService';

const POLL_MS: number = 80;

@Component
export struct DesktopViewer {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  session: RemoteDesktopSession | null = null;
  title: string = '';
  viewOnly: boolean = false;
  onClose: () => void = (): void => {};
  onRetry: () => void = (): void => {};
  @State connState: number = VncStateCode.CONNECTING;
  @State errText: string = '';
  @State pixelMap: image.PixelMap | null = null;
  @State remoteW: number = 0;
  @State remoteH: number = 0;
  @State fitMode: boolean = true;
  @State showKb: boolean = false;
  @State kbText: string = '';
  private timerId: number = -1;
  private frameBusy: boolean = false;
  private areaW: number = 0;
  private areaH: number = 0;
  private lastPx: number = 0;
  private lastPy: number = 0;
  private lastPanX: number = 0;
  private lastPanY: number = 0;

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  aboutToAppear(): void {
    this.timerId = setInterval((): void => { this.tick(); }, POLL_MS);
  }

  aboutToDisappear(): void {
    this.stopTimer();
    this.releasePixelMap();
    if (this.session !== null) {
      this.session.close();
    }
  }

  private stopTimer(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private releasePixelMap(): void {
    const old: image.PixelMap | null = this.pixelMap;
    this.pixelMap = null;
    if (old !== null) {
      old.release().catch((): void => {});
    }
  }

  private tick(): void {
    const s: RemoteDesktopSession | null = this.session;
    if (s === null) {
      this.stopTimer();
      return;
    }
    const st: number = s.state();
    if (st !== this.connState) {
      this.connState = st;
    }
    if (st === VncStateCode.ENDED || st === VncStateCode.ERROR) {
      if (this.errText.length === 0) {
        this.errText = s.errorText();
      }
      this.stopTimer();
      this.releasePixelMap();
      return;
    }
    if (st !== VncStateCode.CONNECTED || this.frameBusy) {
      return;
    }
    const w: number = s.width();
    const h: number = s.height();
    if (w <= 0 || h <= 0) {
      return;
    }
    const bytes: number = w * h * 4;
    const buf: ArrayBuffer = new ArrayBuffer(bytes);
    const n: number = s.frame(buf);
    if (n !== bytes) {
      return;
    }
    this.frameBusy = true;
    const opts: image.InitializationOptions = {
      size: { width: w, height: h },
      pixelFormat: image.PixelMapFormat.BGRA_8888,
      srcPixelFormat: image.PixelMapFormat.BGRA_8888
    };
    image.createPixelMap(buf, opts).then((pm: image.PixelMap): void => {
      this.frameBusy = false;
      const old: image.PixelMap | null = this.pixelMap;
      this.pixelMap = pm;
      this.remoteW = w;
      this.remoteH = h;
      if (old !== null) {
        old.release().catch((): void => {});
      }
    }).catch((): void => {
      this.frameBusy = false;
    });
  }

  private toRemote(tx: number, ty: number): number[] {
    const w: number = this.remoteW;
    const h: number = this.remoteH;
    if (w <= 0 || h <= 0 || this.areaW <= 0 || this.areaH <= 0) {
      return [-1, -1];
    }
    let scale: number = Math.min(this.areaW / w, this.areaH / h);
    if (this.fitMode === false) {
      scale = 1;
    }
    const offX: number = (this.areaW - w * scale) / 2;
    const offY: number = (this.areaH - h * scale) / 2;
    let rx: number = Math.floor((tx - offX) / scale);
    let ry: number = Math.floor((ty - offY) / scale);
    if (rx < 0) {
      rx = 0;
    }
    if (ry < 0) {
      ry = 0;
    }
    if (rx >= w) {
      rx = w - 1;
    }
    if (ry >= h) {
      ry = h - 1;
    }
    return [rx, ry];
  }

  private clickAt(tx: number, ty: number, button: number, times: number): void {
    if (this.viewOnly || this.connState !== VncStateCode.CONNECTED) {
      return;
    }
    const s: RemoteDesktopSession | null = this.session;
    if (s === null) {
      return;
    }
    const p: number[] = this.toRemote(tx, ty);
    if (p[0] < 0) {
      return;
    }
    this.lastPx = p[0];
    this.lastPy = p[1];
    for (let i: number = 0; i < times; i++) {
      s.pointer(p[0], p[1], button);
      s.pointer(p[0], p[1], 0);
    }
  }

  private sendKeysym(keysym: number): void {
    const s: RemoteDesktopSession | null = this.session;
    if (s === null || this.connState !== VncStateCode.CONNECTED || this.viewOnly) {
      return;
    }
    s.key(keysym, true);
    s.key(keysym, false);
  }

  private onKbChange(v: string): void {
    const s: RemoteDesktopSession | null = this.session;
    if (s === null) {
      return;
    }
    const old: string = this.kbText;
    this.kbText = v;
    let common: number = 0;
    const maxCommon: number = Math.min(old.length, v.length);
    while (common < maxCommon && old.charAt(common) === v.charAt(common)) {
      common++;
    }
    const removed: number = old.length - common;
    const added: string = v.substring(common);
    if (!this.viewOnly && this.connState === VncStateCode.CONNECTED) {
      for (let i: number = 0; i < removed; i++) {
        s.key(VncKeysym.BACKSPACE, true);
        s.key(VncKeysym.BACKSPACE, false);
      }
      if (added.length > 0) {
        s.text(added);
      }
    }
  }

  private statusText(): string {
    if (this.connState === VncStateCode.CONNECTING) {
      return this.t('rdConnecting');
    }
    if (this.connState === VncStateCode.CONNECTED) {
      return this.t('rdConnected') +
        (this.remoteW > 0 ? ' 路 ' + this.remoteW.toString() + '脳' + this.remoteH.toString() : '');
    }
    if (this.connState === VncStateCode.ENDED) {
      return this.t('rdDisconnected');
    }
    return this.t('rdConnectFailed');
  }

  private inputAllowed(): boolean {
    return !this.viewOnly && this.connState === VncStateCode.CONNECTED && this.pixelMap !== null;
  }

  private lenToVp(l: Length): number {
    return typeof l === 'number' ? l : 0;
  }

  build() {
    Column() {
      this.topBar()
      Stack() {
        this.stage()
        if (this.connState !== VncStateCode.CONNECTED || this.pixelMap === null) {
          this.centerPanel()
        }
      }
      .layoutWeight(1)
      .width('100%')

      if (this.showKb && this.connState === VncStateCode.CONNECTED) {
        this.kbBar()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }

  @Builder
  topBar() {
    Row() {
      Column() {
        Text(this.title)
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.statusText())
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(10)
          .fontColor('rgba(255,255,255,0.7)')
          .maxLines(1)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      this.tbChip(this.fitMode ? this.t('rdFit') : this.t('rdActualSize'), false, (): void => {
        this.fitMode = !this.fitMode;
      })
      if (!this.viewOnly) {
        this.tbChip(this.t('rdKeyboard'), this.showKb, (): void => {
          this.showKb = !this.showKb;
          this.kbText = '';
        })
      }
      ThemeIcon({ iconKey: 'nav.close', iconSize: 18, iconColor: '#FFFFFF' })
        .margin({ left: 12 })
        .onClick((): void => { this.onClose(); })
    }
    .alignItems(VerticalAlign.Center)
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor('rgba(0,0,0,0.55)')
  }

  @Builder
  tbChip(label: string, active: boolean, action: () => void) {
    Text(label)
      .fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(active ? '#000000' : '#FFFFFF')
      .backgroundColor(active ? '#FFFFFF' : 'rgba(255,255,255,0.18)')
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(12)
      .margin({ left: 8 })
      .onClick(action)
  }

  @Builder
  stage() {
    Stack() {
      if (this.pixelMap !== null) {
        Image(this.pixelMap)
          .objectFit(this.fitMode ? ImageFit.Contain : ImageFit.None)
          .autoResize(true)
          .width('100%')
          .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((oldArea: Area, newArea: Area): void => {
      this.areaW = this.lenToVp(newArea.width);
      this.areaH = this.lenToVp(newArea.height);
    })
    .gesture(GestureGroup(GestureMode.Parallel,
      GestureGroup(GestureMode.Exclusive,
        TapGesture({ count: 2 })
          .onAction((event: GestureEvent): void => {
            if (this.inputAllowed() && event.fingerList.length > 0) {
              this.clickAt(event.fingerList[0].localX, event.fingerList[0].localY, VncButton.LEFT, 2);
            }
          }),
        TapGesture({ count: 1 })
          .onAction((event: GestureEvent): void => {
            if (this.inputAllowed() && event.fingerList.length > 0) {
              this.clickAt(event.fingerList[0].localX, event.fingerList[0].localY, VncButton.LEFT, 1);
            }
          })
      ),
      LongPressGesture({ repeat: false })
        .onAction((event: GestureEvent): void => {
          if (this.inputAllowed() && event.fingerList.length > 0) {
            this.clickAt(event.fingerList[0].localX, event.fingerList[0].localY, VncButton.RIGHT, 1);
          }
        }),
      PinchGesture()
        .onActionUpdate((event: GestureEvent): void => {
          if (event.scale > 1.3) {
            this.fitMode = false;
          } else if (event.scale < 0.75) {
            this.fitMode = true;
          }
        }),
      PanGesture({ fingers: 2, direction: PanDirection.All })
        .onActionStart((event: GestureEvent): void => {
          this.lastPanX = 0;
          this.lastPanY = 0;
        })
        .onActionUpdate((event: GestureEvent): void => {
          if (!this.inputAllowed()) {
            return;
          }
          const dx: number = Math.round(event.offsetX - this.lastPanX);
          const dy: number = Math.round(event.offsetY - this.lastPanY);
          this.lastPanX = event.offsetX;
          this.lastPanY = event.offsetY;
          const s: RemoteDesktopSession | null = this.session;
          if (s !== null && (dx !== 0 || dy !== 0)) {
            s.wheel(this.lastPx, this.lastPy, dx, dy);
          }
        })
    ))
  }

  @Builder
  centerPanel() {
    Column({ space: 12 }) {
      if (this.connState === VncStateCode.CONNECTING || this.connState === VncStateCode.CONNECTED) {
        LoadingProgress()
          .width(32)
          .height(32)
          .color('#FFFFFF')
        Text(this.connState === VncStateCode.CONNECTED ? this.t('rdConnected') : this.t('rdConnecting'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(13)
          .fontColor('rgba(255,255,255,0.85)')
      } else if (this.connState === VncStateCode.ENDED) {
        Text(this.t('rdSessionEnded'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontColor('#FFFFFF')
        Button(this.t('close'))
          .height(34)
          .fontSize(12)
          .backgroundColor('rgba(255,255,255,0.18)')
          .onClick((): void => { this.onClose(); })
      } else {
        Text(this.t('rdConnectFailed'))
          .fontFamily(AppFont.familyName(this.uiFontGlobal))
          .fontSize(14)
          .fontColor(ThemeColor.token('error'))
        if (this.errText.length > 0) {
          Text(this.errText)
            .fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(11)
            .fontColor('rgba(255,255,255,0.6)')
            .textAlign(TextAlign.Center)
            .padding({ left: 24, right: 24 })
        }
        Row({ space: 10 }) {
          Button(this.t('retry'))
            .height(34)
            .fontSize(12)
            .backgroundColor('#FFFFFF')
            .fontColor('#000000')
            .onClick((): void => { this.onRetry(); })
          Button(this.t('close'))
            .height(34)
            .fontSize(12)
            .backgroundColor('rgba(255,255,255,0.18)')
            .onClick((): void => { this.onClose(); })
        }
      }
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .width('100%')
    .height('100%')
  }

  @Builder
  kbBar() {
    Row() {
      ThemeIcon({ iconKey: 'nav.key', iconSize: 16, iconColor: 'rgba(255,255,255,0.8)' })
        .margin({ left: 10 })
      TextInput({ text: this.kbText, placeholder: this.t('rdKeyboardHint') })
        .fontFamily(AppFont.familyName(this.uiFontGlobal))
        .height(40)
        .fontSize(13)
        .fontColor('#FFFFFF')
        .placeholderColor('rgba(255,255,255,0.5)')
        .backgroundColor('rgba(255,255,255,0.12)')
        .borderRadius(10)
        .layoutWeight(1)
        .margin({ left: 8, right: 8 })
        .onChange((v: string): void => { this.onKbChange(v); })
        .onSubmit((): void => { this.sendKeysym(VncKeysym.ENTER); })
      ThemeIcon({ iconKey: 'nav.close', iconSize: 18, iconColor: '#FFFFFF' })
        .margin({ right: 12 })
        .onClick((): void => {
          this.showKb = false;
          this.kbText = '';
        })
    }
    .alignItems(VerticalAlign.Center)
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .backgroundColor('rgba(0,0,0,0.55)')
  }
}
