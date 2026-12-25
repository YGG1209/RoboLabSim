import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { StorageService } from '../service/StorageService';

const DOMAIN = 0x0000;
const TAG = 'RoboLabAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 1. 初始化本地 Preferences 持久化存储上下文
    StorageService.init(this.context);

    // 2. 统一应用深色赛博模式
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Set color mode skipped.');
    }
    hilog.info(DOMAIN, TAG, 'RoboLabSim Ability onCreate completed.');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'RoboLabSim Ability onDestroy.');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'RoboLabSim Ability onWindowStageCreate.');

    // 配置沉浸式深空配色状态栏与导航栏
    try {
      let mainWindow: window.Window = windowStage.getMainWindowSync();
      let sysBarProps: window.SystemBarProperties = {
        statusBarColor: '#050A14',
        navigationBarColor: '#050A14',
        statusBarContentColor: '#F1F5F9',
        navigationBarContentColor: '#F1F5F9'
      };
      mainWindow.setWindowSystemBarProperties(sysBarProps).catch(() => {
        hilog.warn(DOMAIN, TAG, 'SystemBarProperties apply skipped.');
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'MainWindow bar styling skipped.');
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load pages/Index. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'Succeeded in loading pages/Index.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'RoboLabSim Ability onWindowStageDestroy.');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'RoboLabSim Ability onForeground.');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'RoboLabSim Ability onBackground.');
  }
}