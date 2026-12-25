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
  missionPhase: string;
  missionTargetCabinet: number;
  deliveredCount: number;
  path: Lab3DPointPayload[];
}

/**
 * 提供给 3D WebGL 页面的双向 JSBridge
 */
class Lab3DBridge {
  private onTapHandler: (gx: number, gy: number) => void;
  private onReadyHandler: () => void;
  private onMissionDoneHandler: (phase: string) => void;
  private onToggleMissionHandler: () => void;

  constructor(
    onTapHandler: (gx: number, gy: number) => void,
    onReadyHandler: () => void,
    onMissionDoneHandler: (phase: string) => void,
    onToggleMissionHandler: () => void
  ) {
    this.onTapHandler = onTapHandler;
    this.onReadyHandler = onReadyHandler;
    this.onMissionDoneHandler = onMissionDoneHandler;
    this.onToggleMissionHandler = onToggleMissionHandler;
  }

  onCellTap(gx: number, gy: number): void {
    this.onTapHandler(gx, gy);
  }

  onSceneReady(): void {
    this.onReadyHandler();
  }

  onMissionStepDone(phase: string): void {
    this.onMissionDoneHandler(phase);
  }

  onToggleMission(): void {
    this.onToggleMissionHandler();
  }
}

/**
 * 写实风离线 Three.js 3D 数字孪生视口（UR5 + AMR + 无人机空地协同）
 */
@Component
export struct Lab3DViewport {
  private static hasAutoStarted: boolean = false;

  engine: SimEngine | null = null;
  @Prop @Watch('onRenderTickChange') renderTick: number = 0;
  @Prop isFullscreen: boolean = false;
  onCellTap: (gx: number, gy: number) => void = () => {};
  onSwitch2D: () => void = () => {};
  onToggleFullscreen: () => void = () => {};
  onEngineUpdated: () => void = () => {};

  private webController: webview.WebviewController = new webview.WebviewController();
  private isWebReady: boolean = false;
  private bridge: Lab3DBridge = new Lab3DBridge(
    (gx: number, gy: number) => {
      this.onCellTap(gx, gy);
    },
    () => {
      this.isWebReady = true;
      if (!Lab3DViewport.hasAutoStarted && this.engine !== null && this.engine.missionPhase === 'IDLE') {
        Lab3DViewport.hasAutoStarted = true;
        this.engine.startCoopMission(true);
        this.onEngineUpdated();
      }
      this.pushStateTo3D();
    },
    (phase: string) => {
      if (this.engine !== null) {
        this.engine.advanceMissionFrom3D(phase);
        this.onEngineUpdated();
        this.pushStateTo3D();
      }
    },
    () => {
      if (this.engine !== null) {
        this.engine.toggleCoopMission();
        this.onEngineUpdated();
        this.pushStateTo3D();
      }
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
      missionPhase: this.engine.missionPhase,
      missionTargetCabinet: this.engine.missionTargetCabinet,
      deliveredCount: this.engine.deliveredCount,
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
    if (this.isFullscreen) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Web({ src: $rawfile('lab3d.html'), controller: this.webController })
          .width('100%')
          .height('100%')
          .backgroundColor('#141B26')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(true)
          .javaScriptProxy({
            object: this.bridge,
            name: 'roboBridge',
            methodList: ['onCellTap', 'onSceneReady', 'onMissionStepDone', 'onToggleMission'],
            controller: this.webController
          })
          .onPageEnd(() => {
            this.isWebReady = true;
            this.pushStateTo3D();
          })

        Row({ space: 8 }) {
          if (this.engine !== null) {
            Row({ space: 6 }) {
              Circle()
                .width(7)
                .height(7)
                .fill(this.getRobotAccentColor(this.engine.robot.state))
              Text(`${ModelLabels.getRobotStateName(this.engine.robot.state)} · 已送 ${this.engine.deliveredCount} 单`)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor('#CC081224')
            .borderRadius(9)
            .border({ width: 1, color: AppColors.BORDER_SUBTLE })
          }

          Text('⤢ 退出横屏')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor('#050A14')
            .padding({ left: 11, right: 11, top: 6, bottom: 6 })
            .backgroundColor(AppColors.CYAN)
            .borderRadius(9)
            .onClick(() => {
              this.onToggleFullscreen();
            })
        }
        .margin({ top: 10, right: 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#141B26')
    } else {
      Column({ space: 8 }) {
        Row() {
          Row({ space: 6 }) {
            Circle()
              .width(8)
              .height(8)
              .fill(this.engine !== null && this.engine.isDeviceOn(DeviceType.ALARM_SIREN)
                ? AppColors.CRIMSON
                : AppColors.CYAN)
            Text('3D 写实实验室仿真')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
          }

          Blank()

          Row({ space: 6 }) {
            Text('⛶ 横屏全屏')
              .fontSize(10.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.CYAN)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor(AppColors.CYAN_SOFT)
              .borderRadius(8)
              .border({ width: 1, color: AppColors.CYAN_BORDER })
              .onClick(() => {
                this.onToggleFullscreen();
              })

            Text('切 2D')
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

        Web({ src: $rawfile('lab3d.html'), controller: this.webController })
          .width('100%')
          .height(285)
          .borderRadius(12)
          .backgroundColor('#141B26')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(true)
          .javaScriptProxy({
            object: this.bridge,
            name: 'roboBridge',
            methodList: ['onCellTap', 'onSceneReady', 'onMissionStepDone', 'onToggleMission'],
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
}