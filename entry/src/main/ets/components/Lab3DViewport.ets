import { webview } from '@kit.ArkWeb';
import { AppColors, AppMetrics } from '../common/Theme';
import { SimEngine } from '../engine/SimEngine';
import { DeviceType, ModelLabels, RobotState } from '../model/LabModels';

interface Lab3DPointPayload {
  x: number;
  y: number;
}

interface Lab3DStatePayload {
  robotX: number;
  robotY: number;
  robotState: string;
  battery: number;
  smoke: number;
  temperature: number;
  acOn: boolean;
  fanOn: boolean;
  lightOn: boolean;
  alarmOn: boolean;
  path: Lab3DPointPayload[];
}

/**
 * 提供给 3D WebGL 页面的 JSBridge 对象
 */
class Lab3DBridge {
  private onTapHandler: (gx: number, gy: number) => void;
  private onReadyHandler: () => void;

  constructor(
    onTapHandler: (gx: number, gy: number) => void,
    onReadyHandler: () => void
  ) {
    this.onTapHandler = onTapHandler;
    this.onReadyHandler = onReadyHandler;
  }

  onCellTap(gx: number, gy: number): void {
    this.onTapHandler(gx, gy);
  }

  onSceneReady(): void {
    this.onReadyHandler();
  }
}

/**
 * 工业级离线 Three.js 3D 数字孪生实验室视口组件
 */
@Component
export struct Lab3DViewport {
  engine: SimEngine | null = null;
  @Prop @Watch('onRenderTickChange') renderTick: number = 0;
  onCellTap: (gx: number, gy: number) => void = () => {};
  onSwitch2D: () => void = () => {};

  private webController: webview.WebviewController = new webview.WebviewController();
  private isWebReady: boolean = false;
  private bridge: Lab3DBridge = new Lab3DBridge(
    (gx: number, gy: number) => {
      this.onCellTap(gx, gy);
    },
    () => {
      this.isWebReady = true;
      this.pushStateTo3D();
    }
  );

  onRenderTickChange(): void {
    if (this.isWebReady) {
      this.pushStateTo3D();
    }
  }

  private getRobotAccentColor(state: RobotState): string {
    switch (state) {
      case RobotState.CHARGING:
        return AppColors.EMERALD;
      case RobotState.RETURNING:
        return AppColors.AMBER;
      case RobotState.EMERGENCY_STOP:
        return AppColors.CRIMSON;
      case RobotState.NAVIGATING:
        return AppColors.PURPLE;
      default:
        return AppColors.CYAN;
    }
  }

  private pushStateTo3D(): void {
    if (this.engine === null || !this.isWebReady) {
      return;
    }
    let pathList: Lab3DPointPayload[] = [];
    for (let i = 0; i < this.engine.robot.path.length; i++) {
      let pt = this.engine.robot.path[i];
      pathList.push({ x: pt.x, y: pt.y });
    }
    let payload: Lab3DStatePayload = {
      robotX: this.engine.robot.x,
      robotY: this.engine.robot.y,
      robotState: this.engine.robot.state,
      battery: this.engine.robot.battery,
      smoke: this.engine.telemetry.smoke,
      temperature: this.engine.telemetry.temperature,
      acOn: this.engine.isDeviceOn(DeviceType.AC),
      fanOn: this.engine.isDeviceOn(DeviceType.EXHAUST_FAN),
      lightOn: this.engine.isDeviceOn(DeviceType.LIGHT),
      alarmOn: this.engine.isDeviceOn(DeviceType.ALARM_SIREN),
      path: pathList
    };
    let jsonStr = JSON.stringify(payload);
    try {
      this.webController.runJavaScript(`if(window.updateLabState){window.updateLabState(${jsonStr});}`)
        .catch(() => {});
    } catch (err) {
      // 预览器环境下忽略 Web 控制器调用异常
    }
  }

  build() {
    Column({ space: 8 }) {
      // 3D 视口标题与 3D/2D 切换栏
      Row() {
        Row({ space: 6 }) {
          Circle()
            .width(8)
            .height(8)
            .fill(this.engine !== null && this.engine.isDeviceOn(DeviceType.ALARM_SIREN)
              ? AppColors.CRIMSON
              : AppColors.CYAN)
          Text('3D 实验室数字孪生视口')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
        }

        Blank()

        Row({ space: 6 }) {
          if (this.engine !== null) {
            Text(ModelLabels.getRobotStateName(this.engine.robot.state))
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getRobotAccentColor(this.engine.robot.state))
              .padding({ left: 7, right: 7, top: 3, bottom: 3 })
              .backgroundColor('#111E36')
              .borderRadius(8)
          }

          Text('切 2D 态势')
            .fontSize(10.5)
            .fontWeight(FontWeight.Bold)
            .fontColor('#050A14')
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(AppColors.CYAN)
            .borderRadius(8)
            .onClick(() => {
              this.onSwitch2D();
            })
        }
      }
      .width('100%')

      // 离线 WebGL 3D 视口容器
      Web({ src: $rawfile('lab3d.html'), controller: this.webController })
        .width('100%')
        .height(275)
        .borderRadius(12)
        .backgroundColor('#050B16')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(true)
        .javaScriptProxy({
          object: this.bridge,
          name: 'roboBridge',
          methodList: ['onCellTap', 'onSceneReady'],
          controller: this.webController
        })
        .onPageEnd(() => {
          this.isWebReady = true;
          this.pushStateTo3D();
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(AppColors.CARD_BG)
    .borderRadius(AppMetrics.RADIUS_LG)
    .border({
      width: 1.2,
      color: this.engine !== null && this.engine.isDeviceOn(DeviceType.ALARM_SIREN)
        ? AppColors.CRIMSON
        : AppColors.CYAN_BORDER
    })
    .shadow({
      radius: 16,
      color: '#44000000',
      offsetX: 0,
      offsetY: 4
    })
  }
}