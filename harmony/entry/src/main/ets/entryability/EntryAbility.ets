import { AbilityConstant, UIAbility, Want, ConfigurationConstant } from '@kit.AbilityKit';
import { Configuration } from '@ohos.app.ability.Configuration';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { i18n } from '@kit.LocalizationKit';
import { notificationManager } from '@kit.NotificationKit';
import { KeepAlive } from '../service/KeepAlive';
import { AppStore } from '../store/AppStore';
import { I18n } from '../service/I18n';
import { EditWindowService } from '../service/EditWindowService';

const TAG: string = 'EntryAbility';
const DOMAIN: number = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStore.init(this.context);
    I18n.init(this.context);
    const dark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate('systemColorMode', dark ? 'dark' : 'light');
    this.captureSystemLocale();
    this.handleWant(want);
    hilog.info(DOMAIN, TAG, 'onCreate');
  }

  private captureSystemLocale(): void {
    AppStorage.setOrCreate('systemLanguage', i18n.System.getSystemLanguage());
    AppStorage.setOrCreate('systemRegion', i18n.System.getSystemRegion());
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.captureSystemLocale();
    const lang: string = AppStorage.get<string>('appLanguage') ?? 'system';
    if (lang === 'system') {
      AppStorage.setOrCreate('langEpoch', Date.now());
    }
    if (newConfig.colorMode !== undefined) {
      AppStorage.setOrCreate('systemColorMode',
        newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? 'dark' : 'light');
      AppStorage.setOrCreate('themeEpoch', Date.now());
    }
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.handleWant(want);
  }

  private handleWant(want: Want): void {
    const uri: string = want.uri !== undefined ? want.uri : '';
    if (uri.startsWith('serverbox://')) {
      if (uri.indexOf('stopall') >= 0) {
        KeepAlive.stop(this.context);
        AppStorage.setOrCreate('stopAllRequested', Date.now());
        return;
      }
      AppStorage.setOrCreate('pendingUri', uri);
    }
    const paramsForRoute = want.parameters;
    if (uri.length === 0 && paramsForRoute !== undefined) {
      const router: Object | undefined = paramsForRoute['router'];
      if (typeof router === 'string') {
        AppStorage.setOrCreate('pendingUri', 'serverbox://tab/' + router);
      }
    }
    if (want.action === 'ohos.want.action.sendData' || want.action === 'ohos.want.action.sendText') {
      const params = want.parameters;
      if (params !== undefined) {
        const text = params['ohos.extra.param.key.text'];
        const shared: string = typeof text === 'string' ? text : '';
        if (shared.length > 0) {
          AppStorage.setOrCreate('incomingText', shared);
          AppStorage.setOrCreate('incomingOpened', Date.now());
        }
      }
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    EditWindowService.attachStage(windowStage);
    AppStore.getLanguage().then((lang: string) => {
      AppStorage.setOrCreate('appLanguage', lang);
    }).catch(() => {
    }).finally(() => {
      windowStage.loadContent('pages/Index', (err) => {
        if (err.code) {
          hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
          return;
        }
        hilog.info(DOMAIN, TAG, 'loadContent done');
      });
    });
    notificationManager.requestEnableNotification(this.context).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, 'notification disabled: %{public}s', err.message);
    });
  }

  onForeground(): void {
    KeepAlive.stop(this.context);
  }

  onBackground(): void {
    AppStore.getKeepAliveInBackground().then((enable: boolean) => {
      const sessions: number = AppStorage.get<number>('activeSessionCount') ?? 0;
      if (enable && sessions > 0) {
        KeepAlive.start(this.context, sessions).catch((err: Error) => {
          hilog.error(DOMAIN, TAG, 'keepAlive start failed: %{public}s', err.message);
        });
      }
    });
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }
}
