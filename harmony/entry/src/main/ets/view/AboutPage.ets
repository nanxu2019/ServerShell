import { bundleManager, common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { AppFont } from '../service/AppFont';
import { ThemeColor } from '../service/ThemeColor';
import { ThemeIcon } from './ThemeIcon';
import { ThemeBackdrop } from './ThemeBackdrop';
import { I18n } from '../service/I18n';
import { BackIntercept } from '../service/BackIntercept';

const FEEDBACK_URL: string = 'https://github.com/nanxu2019/ServerShell/issues';
const ORIGINAL_REPO: string = 'https://github.com/lollipopkit/flutter_server_box';
const PROJECT_URL: string = 'https://github.com/nanxu2019/ServerShell';
const AFDIAN_URL: string = 'https://afdian.com/a/OJingJing';

interface LicensePackage {
  name: string;
  body: string;
}

const CONTRIBUTORS: string[] = [
  'PaperCube',
  'GT-610',
  'Integral-Tech',
  'its-tom',
  'leganck',
  'azkadev',
  'kalashnikov',
  'calvinweb',
  'No06',
  'QazCetelic',
  'RainSunMe',
  'FrancXPT',
  'Liloupar',
  'dccif',
  'mikropsoft',
  'CakesTwix',
  'dsvf',
  'fei1025',
  'MasedMSD',
  'GitGitro',
  'Shin-suechtig',
  'hypn4',
  'barkure',
  'yuguorui',
  'moduvoice',
  'LittleWool',
  'Sandarr95',
  'YangYuS8',
  'Explainfuture',
  'jamalkamaladdin'
];

const PARTICIPANTS: string[] = [
  'jaychoubaby',
  'fecture',
  'Tao173',
  'Jasonzhu1207',
  'QingAnLe',
  'wxdjs',
  'Aeorq',
  'allonmymind',
  'Yuuki-Rin',
  'LittleState',
  'karuboniru',
  'whosphp',
  'Climit',
  'dianso',
  'Jasondeepny',
  'kaliwell',
  'ymxkiss',
  'Ealrang',
  'hange33',
  'yuchen1204',
  'xgzxmytx',
  'wind057',
  'a1564471347',
  'fanzhebufan1',
  'wcbing',
  'balh55y',
  'wc7086',
  'michaelsara',
  'xingleiwu',
  'Cooper098',
  'xushuojie',
  'AniberMokie',
  'LucaLin233',
  'lalasou',
  'ohyoxo',
  'lovechang1986',
  'luckyreny',
  'aliuzzz',
  '58fly',
  'Potterli20',
  'Seifon',
  'bxoooooo',
  'KatharsisKing',
  'mervinniu',
  'L-Super',
  'Tridays',
  'Nebulosa-Cat',
  'dani7959',
  'MoMingRose',
  'sakalakagg',
  'cz32483490',
  'zj1123581321',
  'pctoolsx',
  'pgs666',
  'FHU-yezi',
  'ZRY233',
  'sakuraanzu',
  'licaon-kter',
  '77160860',
  'mijjjj',
  'muyunil',
  'Hua159',
  'jaydong2016',
  'geol',
  'Mooling0602',
  'IllTamer',
  'marlkiller',
  'hlarc',
  'itsandrewpao',
  'StudyingLover',
  'QJAG1024',
  'Wuming-HUST',
  'WolfCanglong',
  'liwenjie119',
  'logce',
  'h-lyf',
  '88484396',
  'honggeigei',
  'likecreep',
  'axlrose',
  'immortal521',
  'PRO-2684',
  'Xiaobao-Yang',
  'Mrhs121',
  'Fudiautobi',
  'papaj-na-wrotkach',
  'kid1412621',
  'smanx',
  'xuanyue1024',
  'RuofengX',
  'rhwong',
  'AstroEngineeer',
  'mochasweet',
  'back-lacking',
  'cainiaojr',
  'MisterMunkerz',
  'CreeperKong',
  'zxf945',
  'cnen2018',
  'xiaomeng9597',
  'mingzhao2019',
  'HHXXYY123',
  'Lancerys',
  'yaziku',
  'yeluosln',
  'FadeFx',
  'Snihc1205',
  'Bjups',
  '4061N',
  'itmagpro',
  'atikattar1104',
  'coldboy404',
  'puskyer',
  'wanababy',
  'toarujs',
  'n4vi98',
  'Android0termux',
  'idunwannagotoschool',
  'jiao114514jiao',
  'jjyou-github',
  'yeluonight',
  'Yinhono',
  'kuvaldini',
  'aliferne',
  'canronglan',
  'nickgirga',
  'xxnuo',
  'sunnysu0608',
  'Staten-Wang',
  'alterkeyy',
  'zhbyu',
  'CMJNB',
  'wcwq98',
  'Maplemister',
  'TheTearMiser',
  'Taocrypt',
  'Fabick75',
  'uniquePWD',
  'ChirmyRam',
  'Utaoki-henji',
  'smtdev',
  'tetsuya-ops',
  'maxpeyn10',
  'agczsz',
  'kuilei0926',
  'ci-sourcerer',
  'misaki258',
  'Muska-Ami',
  'wu4339',
  'shengroubao',
  'nuclear06',
  'shen-lan',
  'Sahib911',
  'SiLong96',
  'YCyingchen',
  'hiSandog',
  'PeterSpiegler',
  '13584452567',
  'TimeRainStarSky',
  'ArindamBhatta',
  'LiuShu3',
  'rayangl',
  'openwrt-jichang-core',
  'panjinxin01',
  '666diabolus',
  'BaiXiaoTao520',
  'ccmd16',
  'ck629',
  'damle90',
  'devhunk',
  'Infinifar',
  'Jamfly',
  'mc-yzy15',
  'MiguelDLM',
  'MushuScript',
  'tioners',
  'WhyVPS',
  'x19810000',
  'yj1028-bit',
  'yrmuq',
  'zsdili',
  'yahah1585',
  'txxxtxx',
  'lszyk26-code',
  'bigmanBass666',
  'liucz000',
  'boz700908',
  'efateva',
  'History-exe',
  'CarloHD',
  'KKKKKKKEM',
  'BigGee97',
  'Hatsune39',
  'c0make'
];

@Component
export struct AboutPage {
  @StorageProp('uiFont') uiFontGlobal: string = '';
  @StorageProp('langEpoch') langEpoch: number = 0;
  @State showLicense: boolean = false;
  @State showSponsor: boolean = false;
  @State licenseDetail: number = -1;
  @State licensePackages: LicensePackage[] = [];
  @State licenseText: string = '';
  @State apacheText: string = '';
  @State mitXtermText: string = '';
  @State mitQrcodeText: string = '';
  @State versionName: string = '';
  onBack: () => void = () => {
  };

  aboutToAppear(): void {
    try {
      const info: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      if (typeof info.versionName === 'string' && info.versionName.length > 0) {
        this.versionName = info.versionName;
      }
    } catch (err) {
    }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      this.licenseText = decoder.decodeToString(ctx.resourceManager.getRawFileContentSync('agpl.txt'));
      this.apacheText = decoder.decodeToString(ctx.resourceManager.getRawFileContentSync('apache2.txt'));
      this.mitXtermText = decoder.decodeToString(ctx.resourceManager.getRawFileContentSync('mit_xterm.txt'));
      this.mitQrcodeText = decoder.decodeToString(ctx.resourceManager.getRawFileContentSync('mit_qrcode.txt'));
      this.licensePackages = [
        { name: 'ServerBox', body: this.licenseText },
        { name: 'russh', body: this.apacheText },
        { name: 'xterm.js', body: this.mitXtermText },
        { name: 'qrcode.js', body: this.mitQrcodeText }
      ];
    } catch (err) {
    }
    BackIntercept.register('aboutPage', (): boolean => { return this.handleBack(); });
  }

  private handleBack(): boolean {
    if (this.showLicense && this.licenseDetail >= 0) {
      this.licenseDetail = -1;
      return true;
    }
    if (this.showLicense) {
      this.showLicense = false;
      return true;
    }
    if (this.showSponsor) {
      this.showSponsor = false;
      return true;
    }
    return false;
  }

  aboutToDisappear(): void {
    BackIntercept.unregister('aboutPage');
  }

  private t(key: string): string {
    const epoch: number = this.langEpoch;
    return I18n.t(key);
  }

  private openUrl(url: string): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    ctx.openLink(url).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: this.t('cannotOpenBrowser') });
    });
  }

  @Builder
  linkBtn(iconKey: string, label: string, url: string) {
    Row({ space: 6 }) {
      ThemeIcon({ iconKey: iconKey, iconSize: 15, iconColor: ThemeColor.token('primary') })
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(ThemeColor.token('onSurface'))
    }
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .borderRadius(20)
    .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
    .onClick(() => { this.openUrl(url); })
  }

  @Builder
  licenseBtn(label: string) {
    Row({ space: 6 }) {
      ThemeIcon({ iconKey: 'nav.privacy', iconSize: 15, iconColor: ThemeColor.token('primary') })
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(ThemeColor.token('onSurface'))
    }
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .borderRadius(20)
    .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
    .onClick(() => { this.showLicense = true; })
  }

  @Builder
  sponsorBtn(label: string) {
    Row({ space: 6 }) {
      ThemeIcon({ iconKey: 'nav.users', iconSize: 15, iconColor: ThemeColor.token('primary') })
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(13)
        .fontColor(ThemeColor.token('onSurface'))
    }
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .borderRadius(20)
    .backgroundColor(ThemeColor.token('surfaceContainerHigh'))
    .onClick(() => { this.showSponsor = true; })
  }

  @Builder
  linkChip(label: string, url: string) {
    Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
      .fontSize(11)
      .fontColor(ThemeColor.token('primary'))
      .padding({ left: 9, right: 9, top: 4, bottom: 4 })
      .borderRadius(10)
      .backgroundColor(ThemeColor.token('surfaceContainerHighest'))
      .margin(3)
      .onClick(() => { this.openUrl(url); })
  }

  @Builder
  infoRow(label: string, value: string) {
    Row() {
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width(76)
      Text(value).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurface'))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ top: 6 })
  }

  @Builder
  linkInfoRow(label: string, url: string) {
    Row() {
      Text(label).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('onSurfaceVariant'))
        .width(76)
      Text(url).fontFamily(AppFont.familyName(this.uiFontGlobal))
        .fontSize(12)
        .fontColor(ThemeColor.token('primary'))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ top: 6 })
    .onClick(() => { this.openUrl(url); })
  }

  build() {
    Stack() {
      ThemeBackdrop()
      Column() {
        Row() {
          ThemeIcon({ iconKey: 'nav.back', iconSize: 22 })
            .width(36)
            .onClick(() => { this.onBack(); })
          Text(this.t('about')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 16, top: 10, bottom: 6 })

        Scroll() {
          Column() {
            Image($r('app.media.app_icon'))
              .width(92)
              .height(92)
              .borderRadius(22)
              .margin({ top: 14 })
            Text('ServerBox').fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .margin({ top: 12 })
            Text('v' + this.versionName + ' · HarmonyOS').fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .margin({ top: 4, bottom: 14 })

            Row({ space: 10 }) {
              this.linkBtn('nav.inbox', this.t('aboutFeedback'), FEEDBACK_URL)
              this.licenseBtn(this.t('aboutLicense'))
              this.sponsorBtn(this.t('aboutSponsor'))
            }
            .margin({ bottom: 16 })

            Row() {
              ThemeIcon({ iconKey: 'nav.info', iconSize: 14 })
              Text(this.t('aboutProject')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .margin({ left: 6 })
            }
            .width('100%')
            .margin({ bottom: 6 })
            Text(this.t('aboutMigrationNotes')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(12)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
              .lineHeight(18)

            Row() {
              ThemeIcon({ iconKey: 'nav.app', iconSize: 14 })
              Text(this.t('aboutAuthors')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .margin({ left: 6 })
            }
            .width('100%')
            .margin({ top: 18, bottom: 6 })
            Column() {
              this.infoRow(this.t('aboutOriginalAuthor'), 'lollipopkit')
              this.linkInfoRow(this.t('aboutOriginalProject'), ORIGINAL_REPO)
              this.infoRow(this.t('aboutCurrentAuthor'), '南絮')
              this.infoRow(this.t('aboutContact'), 'QQ 807331475')
              this.linkInfoRow(this.t('aboutProjectUrl'), PROJECT_URL)
            }
            .padding(14)
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .width('100%')

            Column() {
              Text(this.t('aboutContributors')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColor.token('onSurface'))
                .width('100%')
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(CONTRIBUTORS, (id: string) => {
                  this.linkChip(id, ORIGINAL_REPO + '/pulls/' + id)
                }, (id: string) => id)
              }
              .width('100%')
              .margin({ top: 4 })

              Text(this.t('aboutParticipants')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColor.token('onSurface'))
                .width('100%')
                .margin({ top: 14 })
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(PARTICIPANTS, (id: string) => {
                  this.linkChip(id, ORIGINAL_REPO + '/issues?q=is%3Aissue+involves%3A' + id)
                }, (id: string) => id)
              }
              .width('100%')
              .margin({ top: 4 })
            }
            .padding(14)
            .borderRadius(12)
            .backgroundColor(ThemeColor.token('surfaceContainer'))
            .width('100%')
            .margin({ top: 18 })

            Text(this.t('aboutThanks')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(11)
              .fontColor(ThemeColor.token('onSurfaceVariant'))
              .width('100%')
              .margin({ top: 12, bottom: 24 })
          }
          .padding({ left: 16, right: 16 })
          .alignItems(HorizontalAlign.Start)
        }
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')

      if (this.showLicense) {
        Column() {
          Row() {
            ThemeIcon({ iconKey: 'nav.back', iconSize: 20 })
              .width(38)
              .height(38)
              .onClick(() => {
                if (this.licenseDetail >= 0) {
                  this.licenseDetail = -1;
                } else {
                  this.showLicense = false;
                }
              })
            Text(this.licenseDetail >= 0 && this.licenseDetail < this.licensePackages.length
              ? this.licensePackages[this.licenseDetail].name : this.t('aboutLicense'))
              .fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 8, right: 16, top: 6, bottom: 6 })

          if (this.licenseDetail < 0) {
            Scroll() {
              Column() {
                Image($r('app.media.app_icon'))
                  .width(54)
                  .height(54)
                  .borderRadius(13)
                  .margin({ top: 10 })
                Text('ServerBox').fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .margin({ top: 10 })
                Text(this.t('aboutPoweredBy')).fontFamily(AppFont.familyName(this.uiFontGlobal))
                  .fontSize(12)
                  .fontColor(ThemeColor.token('onSurfaceVariant'))
                  .margin({ top: 3, bottom: 8 })

                ForEach(this.licensePackages, (pkg: LicensePackage, index: number) => {
                  Column() {
                    Text(pkg.name).fontFamily(AppFont.familyName(this.uiFontGlobal))
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColor.token('onSurface'))
                      .width('100%')
                    Text(this.t('licenseCountFmt').replace('{n}', '1'))
                      .fontFamily(AppFont.familyName(this.uiFontGlobal))
                      .fontSize(12)
                      .fontColor(ThemeColor.token('onSurfaceVariant'))
                      .width('100%')
                      .margin({ top: 2 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .width('100%')
                  .padding({ top: 11, bottom: 11, left: 16, right: 16 })
                  .onClick(() => { this.licenseDetail = index; })
                }, (pkg: LicensePackage) => pkg.name)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Center)
            }
            .scrollBar(BarState.Off)
            .align(Alignment.TopStart)
            .layoutWeight(1)
            .width('100%')
          } else {
            Scroll() {
              Text(this.licenseDetail < this.licensePackages.length
                ? this.licensePackages[this.licenseDetail].body : '')
                .fontFamily(AppFont.familyName(this.uiFontGlobal))
                .fontSize(10)
                .lineHeight(15)
                .fontColor(ThemeColor.token('onSurfaceVariant'))
                .width('100%')
                .textAlign(TextAlign.Start)
                .padding({ left: 16, right: 16, top: 10, bottom: 20 })
            }
            .scrollBar(BarState.Off)
            .align(Alignment.TopStart)
            .layoutWeight(1)
            .width('100%')
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.token('surface'))
      }

      if (this.showSponsor) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('rgba(0,0,0,0.45)')
          .onClick(() => { this.showSponsor = false; })

        Column({ space: 10 }) {
          Row() {
            Text(this.t('aboutSponsor')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .layoutWeight(1)
            ThemeIcon({ iconKey: 'nav.close', iconSize: 18 })
              .width(36)
              .height(36)
              .onClick(() => { this.showSponsor = false; })
          }
          .width('100%')
          .padding({ left: 14, right: 6, top: 10, bottom: 4 })

          Text(this.t('aboutSponsorIntro')).fontFamily(AppFont.familyName(this.uiFontGlobal))
            .fontSize(13)
            .fontColor(ThemeColor.token('onSurfaceVariant'))
            .width('100%')
            .lineHeight(20)

          Row({ space: 6 }) {
            ThemeIcon({ iconKey: 'nav.users', iconSize: 15, iconColor: ThemeColor.token('onPrimary') })
            Text(this.t('aboutAfdian')).fontFamily(AppFont.familyName(this.uiFontGlobal))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
          }
          .padding({ left: 18, right: 18, top: 10, bottom: 10 })
          .borderRadius(22)
          .backgroundColor(ThemeColor.token('primary'))
          .onClick(() => { this.openUrl(AFDIAN_URL); })
          .margin({ top: 6, bottom: 16 })
        }
        .width('82%')
        .borderRadius(16)
        .padding({ left: 16, right: 16 })
        .backgroundColor(ThemeColor.token('surface'))
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.token('surface'))
  }

}
