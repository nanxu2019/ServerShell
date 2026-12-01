import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppStore, ServerInfo } from '../store/AppStore';
import { NetProbe } from '../net/NetProbe';

const TAG: string = 'FormAbility';
const DOMAIN: number = 0x0000;
const FORM_IDENTITY_KEY: string = 'ohos.extra.param.key.form_identity';

export default class FormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    AppStore.init(this.context);
    const formId: string = want.parameters !== undefined && typeof want.parameters[FORM_IDENTITY_KEY] === 'string'
      ? want.parameters[FORM_IDENTITY_KEY] as string
      : '';
    if (formId.length > 0) {
      AppStore.putString('widget_server_id_' + formId, '').catch(() => {});
    }
    const initData: Record<string, Object> = {
      'name': '--',
      'ok': false
    };
    this.refresh(formId);
    return formBindingData.createFormBindingData(initData);
  }

  onUpdateForm(formId: string): void {
    AppStore.init(this.context);
    this.refresh(formId);
  }

  onFormEvent(formId: string, message: string): void {
    AppStore.init(this.context);
    this.refresh(formId);
  }

  onRemoveForm(formId: string): void {
    AppStore.init(this.context);
    AppStore.putString('widget_server_id_' + formId, '').catch(() => {});
  }

  onCastToNormalForm(formId: string): formInfo.FormState {
    return formInfo.FormState.READY;
  }

  private refresh(formId: string): void {
    const doRefresh = async (): Promise<void> => {
      const servers: ServerInfo[] = await AppStore.getServers();
      let target: ServerInfo | null = null;
      const cfgIdRaw: string = await AppStore.getString('widget_server_id_' + formId, '');
      const cfgId: number = Number(cfgIdRaw);
      if (cfgId > 0) {
        for (const s of servers) {
          if (s.id === cfgId) {
            target = s;
            break;
          }
        }
      }
      if (target === null && servers.length > 0) {
        target = servers[0];
      }
      const data: Record<string, Object> = {
        'name': target !== null ? target.name : '未配置服务器',
        'ok': false
      };
      if (target !== null) {
        const probe = await NetProbe.probe(target.ip, target.port, 3000);
        data['ok'] = probe.reachable;
      }
      const binding = formBindingData.createFormBindingData(data);
      await formProvider.updateForm(formId, binding);
    };
    doRefresh().catch((err: Error) => {
      hilog.error(DOMAIN, TAG, 'refresh failed: %{public}s', err.message);
    });
  }
}
