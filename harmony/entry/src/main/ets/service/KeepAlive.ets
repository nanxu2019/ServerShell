import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';

const KEEP_ALIVE_NOTIFICATION_ID: number = 1000;

export class KeepAlive {
  private static running: boolean = false;

  static isRunning(): boolean {
    return KeepAlive.running;
  }

  static async start(context: common.UIAbilityContext, sessionCount: number): Promise<void> {
    if (KeepAlive.running) {
      return;
    }
    const bundleName: string = context.abilityInfo.bundleName;
    const openInfo: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: bundleName,
          abilityName: 'EntryAbility',
          uri: 'serverbox://tab/server'
        }
      ],
      operationType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0
    };
    const openAgent: WantAgent = await wantAgent.getWantAgent(openInfo);

    const stopInfo: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: bundleName,
          abilityName: 'EntryAbility',
          uri: 'serverbox://stopall'
        }
      ],
      operationType: wantAgent.OperationType.START_ABILITY,
      requestCode: 1
    };
    const stopAgent: WantAgent = await wantAgent.getWantAgent(stopInfo);

    await backgroundTaskManager.startBackgroundRunning(
      context,
      backgroundTaskManager.BackgroundMode.DATA_TRANSFER,
      openAgent
    );

    const title: string = sessionCount > 0
      ? 'SSH 会话保活中 (' + sessionCount.toString() + ')'
      : 'SSH 会话保活中';
    const request: notificationManager.NotificationRequest = {
      id: KEEP_ALIVE_NOTIFICATION_ID,
      isOngoing: true,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: '会话将在后台保持连接，点击可返回应用',
          additionalText: ''
        }
      },
      actionButtons: [
        {
          title: '停止全部',
          wantAgent: stopAgent
        }
      ]
    };
    await notificationManager.publish(request);
    KeepAlive.running = true;
  }

  static async stop(context: common.UIAbilityContext): Promise<void> {
    if (!KeepAlive.running) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(context);
    } catch (err) {
    }
    try {
      await notificationManager.cancel(KEEP_ALIVE_NOTIFICATION_ID);
    } catch (err) {
    }
    KeepAlive.running = false;
  }
}
