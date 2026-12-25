import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AppColors, AppMetrics } from '../common/Theme';
import { DeviceControlTile, KpiMetricCard, WidgetHelper } from '../components/DashboardWidgets';
import { Lab3DViewport } from '../components/Lab3DViewport';
import { LabCanvasMap } from '../components/LabCanvasMap';
import { MockBenchPanel } from '../components/MockBenchPanel';
import { RuleStudioPanel } from '../components/RuleStudioPanel';
import { TelemetryCharts } from '../components/TelemetryCharts';
import { SimEngine } from '../engine/SimEngine';
import {
  DeviceType,
  LogLevel,
  MockTestCaseResult,
  ModelLabels,
  RobotState,
  SystemLog
} from '../model/LabModels';
import { StorageService } from '../service/StorageService';

@Entry
@Component
struct Index {
  private engine: SimEngine = new SimEngine();
  private simTimerId: number = -1;
  private toastTimerId: number = -1;

  @State currentTab: number = 0;
  @State use3DView: boolean = true;
  @State is3DFullscreen: boolean = false;
  @State isRunning: boolean = true;
  @State simSpeed: number = 1; // 1x / 2x / 4x
  @State renderTick: number = 0;

  // 核心遥测响应状态（驱动仪表盘实时刷新）
  @State tempVal: number = 25.2;
  @State smokeVal: number = 5.0;
  @State humidityVal: number = 47.0;
  @State batteryVal: number = 88.0;
  @State totalPower: number = 280;
  @State sensorOnline: boolean = true;
  @State robotState: RobotState = RobotState.PATROLLING;
  @State acOn: boolean = false;
  @State fanOn: boolean = false;
  @State lightOn: boolean = true;
  @State alarmOn: boolean = false;
  @State storageStatus: string = '准备就绪';

  // Mock 自动化测试结果缓存
  @State testResults: MockTestCaseResult[] = [];

  // 赛博悬浮提示条
  @State toastText: string = '';
  @State toastIsError: boolean = false;

  aboutToAppear(): void {
    let saved = StorageService.loadSnapshot();
    if (saved !== null) {
      this.engine.importSnapshot(saved);
      this.showToast(`已从本地恢复存档（${saved.savedAt}）`, false);
    }
    this.syncUiFromEngine();
    this.restartTimer();
  }

  aboutToDisappear(): void {
    this.stopTimer();
    this.persistState();
    if (this.is3DFullscreen) {
      this.setLandscapeFullscreen(false);
    }
  }

  onBackPress(): boolean {
    if (this.is3DFullscreen) {
      this.setLandscapeFullscreen(false);
      return true;
    }
    return false;
  }

  private setLandscapeFullscreen(enable: boolean): void {
    this.is3DFullscreen = enable;
    try {
      let ctx = getContext(this) as common.UIAbilityContext;
      window.getLastWindow(ctx).then((win: window.Window) => {
        win.setPreferredOrientation(
          enable ? window.Orientation.LANDSCAPE : window.Orientation.PORTRAIT
        ).catch(() => {});
        win.setWindowSystemBarEnable(
          enable ? [] : ['status', 'navigation']
        ).catch(() => {});
      }).catch(() => {});
    } catch (err) {
      // 预览器环境下跳过系统窗口旋转调用
    }
    this.showToast(enable ? '已进入横屏全屏 3D 自由漫游模式' : '已返回竖屏总控台', false);
  }

  private syncUiFromEngine(): void {
    this.tempVal = this.engine.telemetry.temperature;
    this.smokeVal = this.engine.telemetry.smoke;
    this.humidityVal = this.engine.telemetry.humidity;
    this.batteryVal = this.engine.robot.battery;
    this.totalPower = this.engine.getTotalPowerWatt();
    this.sensorOnline = this.engine.telemetry.sensorOnline;
    this.robotState = this.engine.robot.state;
    this.acOn = this.engine.isDeviceOn(DeviceType.AC);
    this.fanOn = this.engine.isDeviceOn(DeviceType.EXHAUST_FAN);
    this.lightOn = this.engine.isDeviceOn(DeviceType.LIGHT);
    this.alarmOn = this.engine.isDeviceOn(DeviceType.ALARM_SIREN);
    this.storageStatus = StorageService.getStatusText();
    this.renderTick += 1;
  }

  private persistState(): void {
    let snap = this.engine.exportSnapshot();
    StorageService.saveSnapshot(snap);
    this.storageStatus = StorageService.getStatusText();
  }

  private stopTimer(): void {
    if (this.simTimerId !== -1) {
      clearInterval(this.simTimerId);
      this.simTimerId = -1;
    }
  }

  private restartTimer(): void {
    this.stopTimer();
    if (!this.isRunning) {
      return;
    }
    let intervalMs = 1000;
    if (this.simSpeed === 2) {
      intervalMs = 500;
    } else if (this.simSpeed === 4) {
      intervalMs = 260;
    }
    this.simTimerId = setInterval(() => {
      this.engine.step();
      if (this.engine.telemetry.tickCount % 5 === 0) {
        this.persistState();
      }
      this.syncUiFromEngine();
    }, intervalMs);
  }

  private toggleRunning(): void {
    this.isRunning = !this.isRunning;
    if (this.isRunning) {
      this.restartTimer();
      this.showToast('闭环物理仿真已恢复运行', false);
    } else {
      this.stopTimer();
      this.persistState();
      this.showToast('仿真已暂停并保存当前快照', false);
    }
  }

  private cycleSpeed(): void {
    if (this.simSpeed === 1) {
      this.simSpeed = 2;
    } else if (this.simSpeed === 2) {
      this.simSpeed = 4;
    } else {
      this.simSpeed = 1;
    }
    if (this.isRunning) {
      this.restartTimer();
    }
    this.showToast(`仿真步进倍率切换为 ${this.simSpeed}x`, false);
  }

  private showToast(msg: string, isError: boolean): void {
    this.toastText = msg;
    this.toastIsError = isError;
    if (this.toastTimerId !== -1) {
      clearTimeout(this.toastTimerId);
    }
    this.toastTimerId = setTimeout(() => {
      this.toastText = '';
      this.toastTimerId = -1;
    }, 2600);
  }

  private handleMapCellTap(gx: number, gy: number): void {
    let ok = this.engine.commandRobotTo(gx, gy);
    this.persistState();
    this.syncUiFromEngine();
    if (ok) {
      this.showToast(`A* 导航指令已下发 -> 坐标 (${gx}, ${gy})`, false);
    } else {
      this.showToast(`坐标 (${gx}, ${gy}) 为障碍物或不可达区域`, true);
    }
  }

  private getLogColor(level: LogLevel): string {
    switch (level) {
      case LogLevel.ERROR:
        return AppColors.CRIMSON;
      case LogLevel.WARN:
        return AppColors.AMBER;
      case LogLevel.SUCCESS:
        return AppColors.EMERALD;
      case LogLevel.RULE:
        return AppColors.CYAN;
      default:
        return AppColors.BLUE;
    }
  }

  private getBatteryColor(): string {
    if (this.batteryVal <= 20) {
      return AppColors.CRIMSON;
    }
    if (this.batteryVal <= 45) {
      return AppColors.AMBER;
    }
    return AppColors.EMERALD;
  }

  @Builder
  TopHudHeader() {
    Row() {
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text('ROBOLAB SIM')
            .fontSize(16)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AppColors.TEXT_PRIMARY)
            .letterSpacing(1)
          Text(this.use3DView ? '3D TWIN' : '2D HUD')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor('#050A14')
            .padding({ left: 5, right: 5, top: 2, bottom: 2 })
            .backgroundColor(AppColors.CYAN)
            .borderRadius(4)
        }

        Row({ space: 8 }) {
          Row({ space: 4 }) {
            Circle()
              .width(6)
              .height(6)
              .fill(this.isRunning ? AppColors.EMERALD : AppColors.AMBER)
            Text(this.isRunning ? '闭环仿真运行中' : '仿真已暂停')
              .fontSize(10.5)
              .fontColor(this.isRunning ? AppColors.EMERALD : AppColors.AMBER)
          }
          Text(`| 总功耗 ${this.totalPower}W`)
            .fontSize(10.5)
            .fontColor(AppColors.TEXT_SECONDARY)
        }
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      Row({ space: 6 }) {
        Text(this.isRunning ? '⏸' : '▶')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isRunning ? AppColors.AMBER : AppColors.EMERALD)
          .width(32)
          .height(30)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.CARD_BG_ELEVATED)
          .borderRadius(8)
          .border({ width: 1, color: AppColors.BORDER_SUBTLE })
          .onClick(() => {
            this.toggleRunning();
          })

        Text(`${this.simSpeed}x`)
          .fontSize(11.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.CYAN)
          .padding({ left: 9, right: 9 })
          .height(30)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.CARD_BG_ELEVATED)
          .borderRadius(8)
          .border({ width: 1, color: AppColors.CYAN_BORDER })
          .onClick(() => {
            this.cycleSpeed();
          })

        Text('💾')
          .fontSize(13)
          .width(32)
          .height(30)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.CARD_BG_ELEVATED)
          .borderRadius(8)
          .border({ width: 1, color: AppColors.BORDER_SUBTLE })
          .onClick(() => {
            this.persistState();
            this.syncUiFromEngine();
            this.showToast('当前实验室快照已写入本地持久化存储', false);
          })
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor('#081224')
    .border({ width: { bottom: 1 }, color: AppColors.BORDER_SUBTLE })
  }

  @Builder
  DashboardTabView() {
    Column({ space: 12 }) {
      // 1. 3D 真三维数字孪生视口 / 2D 态势图一键双模切换
      if (this.use3DView) {
        Lab3DViewport({
          engine: this.engine,
          renderTick: this.renderTick,
          isFullscreen: false,
          onCellTap: (gx: number, gy: number) => {
            this.handleMapCellTap(gx, gy);
          },
          onSwitch2D: () => {
            this.use3DView = false;
            this.showToast('已切换至 2D 平面态势图模式', false);
          },
          onToggleFullscreen: () => {
            this.setLandscapeFullscreen(true);
          },
          onEngineUpdated: () => {
            this.persistState();
            this.syncUiFromEngine();
          }
        })
      } else {
        Column({ space: 6 }) {
          LabCanvasMap({
            engine: this.engine,
            renderTick: this.renderTick,
            onCellTap: (gx: number, gy: number) => {
              this.handleMapCellTap(gx, gy);
            }
          })

          Button('🧊 切换至 3D 数字孪生仿真视口（支持横屏全屏漫游）')
            .width('100%')
            .height(34)
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor('#050A14')
            .backgroundColor(AppColors.CYAN)
            .borderRadius(9)
            .onClick(() => {
              this.use3DView = true;
              this.showToast('已切换至 3D 数字孪生视口', false);
            })
        }
        .width('100%')
      }

      // 2. 机器人调度指令台
      Column({ space: 8 }) {
        Row() {
          Text('ROBO-X1 巡检机器人指令台')
            .fontSize(12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
          Blank()
          Text(`电量 ${this.batteryVal.toFixed(1)}% · ${ModelLabels.getRobotStateName(this.robotState)}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getBatteryColor())
        }
        .width('100%')

        Row({ space: 8 }) {
          Text('▶ 自动巡检')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.robotState === RobotState.PATROLLING ? '#050A14' : AppColors.CYAN)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .backgroundColor(this.robotState === RobotState.PATROLLING ? AppColors.CYAN : AppColors.CYAN_SOFT)
            .borderRadius(9)
            .onClick(() => {
              this.engine.commandRobotStartPatrol('手动调度');
              this.persistState();
              this.syncUiFromEngine();
              this.showToast('机器人已切换为自动巡检模式', false);
            })

          Text('⚡ 返航充电')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor((this.robotState === RobotState.RETURNING || this.robotState === RobotState.CHARGING)
              ? '#050A14'
              : AppColors.EMERALD)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .backgroundColor((this.robotState === RobotState.RETURNING || this.robotState === RobotState.CHARGING)
              ? AppColors.EMERALD
              : AppColors.EMERALD_SOFT)
            .borderRadius(9)
            .onClick(() => {
              this.engine.commandRobotReturnDock('手动调度');
              this.persistState();
              this.syncUiFromEngine();
              this.showToast('机器人已通过 A* 规划返航至充电桩', false);
            })

          Text('🛑 紧急制动')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.robotState === RobotState.EMERGENCY_STOP ? '#FFFFFF' : AppColors.CRIMSON)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .backgroundColor(this.robotState === RobotState.EMERGENCY_STOP
              ? AppColors.CRIMSON
              : AppColors.CRIMSON_SOFT)
            .borderRadius(9)
            .onClick(() => {
              this.engine.commandRobotEmergencyStop('手动调度');
              this.persistState();
              this.syncUiFromEngine();
              this.showToast('已触发机器人紧急制动 (E-STOP)', true);
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(AppColors.CARD_BG)
      .borderRadius(AppMetrics.RADIUS_MD)
      .border({ width: 1, color: AppColors.BORDER_SUBTLE })

      // 3. 四项核心环境与能源 KPI 卡片
      Row({ space: 10 }) {
        KpiMetricCard({
          title: '实验室温度',
          valueText: this.sensorOnline ? this.tempVal.toFixed(1) : '--',
          unit: '°C',
          accentColor: this.tempVal > 28 ? AppColors.CRIMSON : AppColors.CYAN,
          progressValue: ((this.tempVal - 15) / 35) * 100,
          badgeText: !this.sensorOnline ? '离线' : (this.tempVal > 28 ? '偏高' : '恒温')
        })

        KpiMetricCard({
          title: '烟雾浓度',
          valueText: this.sensorOnline ? this.smokeVal.toFixed(1) : '--',
          unit: 'ppm',
          accentColor: this.smokeVal >= 45 ? AppColors.CRIMSON : AppColors.AMBER,
          progressValue: this.smokeVal,
          badgeText: !this.sensorOnline ? '离线' : (this.smokeVal >= 45 ? '告警' : '安全')
        })
      }
      .width('100%')

      Row({ space: 10 }) {
        KpiMetricCard({
          title: '环境湿度',
          valueText: this.sensorOnline ? this.humidityVal.toFixed(0) : '--',
          unit: '%',
          accentColor: AppColors.BLUE,
          progressValue: this.humidityVal,
          badgeText: !this.sensorOnline ? '离线' : '舒适'
        })

        KpiMetricCard({
          title: '机器人电量',
          valueText: this.batteryVal.toFixed(0),
          unit: '%',
          accentColor: this.getBatteryColor(),
          progressValue: this.batteryVal,
          badgeText: this.robotState === RobotState.CHARGING ? '快充中' : (this.batteryVal <= 20 ? '低电' : '充足')
        })
      }
      .width('100%')

      // 4. 双通道实时示波器波形图
      TelemetryCharts({
        engine: this.engine,
        renderTick: this.renderTick
      })

      // 5. 智能设备手动控制矩阵
      Column({ space: 8 }) {
        Row() {
          Text('实验室多设备执行终端')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
          Blank()
          Text('点击磁贴实时启停')
            .fontSize(10.5)
            .fontColor(AppColors.TEXT_MUTED)
        }
        .width('100%')

        Row({ space: 10 }) {
          DeviceControlTile({
            deviceName: WidgetHelper.getDeviceSafe(this.engine.devices, 0).name,
            deviceZone: WidgetHelper.getDeviceSafe(this.engine.devices, 0).zone,
            deviceType: DeviceType.AC,
            isOn: this.acOn,
            powerWatt: WidgetHelper.getDeviceSafe(this.engine.devices, 0).powerWatt,
            onToggle: () => {
              this.engine.toggleDevice('dev_ac');
              this.persistState();
              this.syncUiFromEngine();
            }
          })
          DeviceControlTile({
            deviceName: WidgetHelper.getDeviceSafe(this.engine.devices, 1).name,
            deviceZone: WidgetHelper.getDeviceSafe(this.engine.devices, 1).zone,
            deviceType: DeviceType.EXHAUST_FAN,
            isOn: this.fanOn,
            powerWatt: WidgetHelper.getDeviceSafe(this.engine.devices, 1).powerWatt,
            onToggle: () => {
              this.engine.toggleDevice('dev_fan');
              this.persistState();
              this.syncUiFromEngine();
            }
          })
        }
        .width('100%')

        Row({ space: 10 }) {
          DeviceControlTile({
            deviceName: WidgetHelper.getDeviceSafe(this.engine.devices, 2).name,
            deviceZone: WidgetHelper.getDeviceSafe(this.engine.devices, 2).zone,
            deviceType: DeviceType.LIGHT,
            isOn: this.lightOn,
            powerWatt: WidgetHelper.getDeviceSafe(this.engine.devices, 2).powerWatt,
            onToggle: () => {
              this.engine.toggleDevice('dev_light');
              this.persistState();
              this.syncUiFromEngine();
            }
          })
          DeviceControlTile({
            deviceName: WidgetHelper.getDeviceSafe(this.engine.devices, 3).name,
            deviceZone: WidgetHelper.getDeviceSafe(this.engine.devices, 3).zone,
            deviceType: DeviceType.ALARM_SIREN,
            isOn: this.alarmOn,
            powerWatt: WidgetHelper.getDeviceSafe(this.engine.devices, 3).powerWatt,
            onToggle: () => {
              this.engine.toggleDevice('dev_alarm');
              this.persistState();
              this.syncUiFromEngine();
            }
          })
        }
        .width('100%')
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  LogsAndStorageTabView() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        Row() {
          Column({ space: 2 }) {
            Text('数据持久化与存档管理')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
            Text(`存储引擎：@kit.ArkData Preferences`)
              .fontSize(11)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          Text(StorageService.isPersistentReady() ? '本地落盘就绪' : '预览内存模式')
            .fontSize(10.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(StorageService.isPersistentReady() ? AppColors.EMERALD : AppColors.AMBER)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(StorageService.isPersistentReady() ? AppColors.EMERALD_SOFT : AppColors.AMBER_SOFT)
            .borderRadius(8)
        }
        .width('100%')

        Text(`当前状态：${this.storageStatus}`)
          .fontSize(11.5)
          .fontColor(AppColors.CYAN)
          .width('100%')
          .padding(9)
          .backgroundColor(AppColors.INPUT_BG)
          .borderRadius(8)

        Row({ space: 8 }) {
          Button('💾 立即保存完整快照')
            .layoutWeight(1)
            .height(36)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#050A14')
            .backgroundColor(AppColors.CYAN)
            .borderRadius(9)
            .onClick(() => {
              this.persistState();
              this.syncUiFromEngine();
              this.showToast('设备状态、规则与日志已持久化落盘', false);
            })

          Button('↺ 清空存档并重置')
            .layoutWeight(1)
            .height(36)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.CRIMSON)
            .backgroundColor(AppColors.CRIMSON_SOFT)
            .borderRadius(9)
            .onClick(() => {
              StorageService.clearSnapshot();
              this.engine.initDefaultState();
              this.syncUiFromEngine();
              this.showToast('本地存档已清空，实验室已恢复出厂配置', false);
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(AppColors.CARD_BG)
      .borderRadius(AppMetrics.RADIUS_MD)
      .border({ width: 1, color: AppColors.BORDER_SUBTLE })

      Column({ space: 8 }) {
        Row() {
          Text('闭环事件与联动日志流')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
          Blank()
          Text(`共 ${this.engine.logs.length} 条 · Tick #${this.engine.telemetry.tickCount}`)
            .fontSize(10.5)
            .fontColor(AppColors.TEXT_MUTED)
        }
        .width('100%')

        ForEach(this.engine.logs, (log: SystemLog) => {
          Row({ space: 8 }) {
            Column()
              .width(3)
              .height(34)
              .backgroundColor(this.getLogColor(log.level))
              .borderRadius(2)

            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text(log.time)
                  .fontSize(10)
                  .fontColor(AppColors.TEXT_MUTED)
                Text(log.source)
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.getLogColor(log.level))
                  .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                  .backgroundColor('#11203B')
                  .borderRadius(4)
              }

              Text(log.message)
                .fontSize(11.5)
                .fontColor(AppColors.TEXT_PRIMARY)
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(9)
          .backgroundColor(AppColors.INPUT_BG)
          .borderRadius(8)
        }, (log: SystemLog) => `${log.id}_${this.renderTick}`)
      }
      .width('100%')
      .padding(12)
      .backgroundColor(AppColors.CARD_BG)
      .borderRadius(AppMetrics.RADIUS_MD)
      .border({ width: 1, color: AppColors.BORDER_SUBTLE })
    }
    .width('100%')
  }

  @Builder
  TabItemButton(index: number, icon: string, label: string) {
    Column({ space: 3 }) {
      Column()
        .width(24)
        .height(2.5)
        .backgroundColor(this.currentTab === index ? AppColors.CYAN : Color.Transparent)
        .borderRadius(2)
        .margin({ bottom: 2 })

      Text(icon)
        .fontSize(16)
      Text(label)
        .fontSize(10.5)
        .fontWeight(this.currentTab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTab === index ? AppColors.CYAN : AppColors.TEXT_MUTED)
    }
    .layoutWeight(1)
    .padding({ top: 4, bottom: 8 })
    .onClick(() => {
      this.currentTab = index;
    })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.is3DFullscreen) {
        // 横屏全屏独占 3D 视口（彻底脱离 Scroll，手势零冲突）
        Lab3DViewport({
          engine: this.engine,
          renderTick: this.renderTick,
          isFullscreen: true,
          onCellTap: (gx: number, gy: number) => {
            this.handleMapCellTap(gx, gy);
          },
          onSwitch2D: () => {
            this.setLandscapeFullscreen(false);
            this.use3DView = false;
          },
          onToggleFullscreen: () => {
            this.setLandscapeFullscreen(false);
          },
          onEngineUpdated: () => {
            this.persistState();
            this.syncUiFromEngine();
          }
        })
          .width('100%')
          .height('100%')
      } else {
        Column() {
          this.TopHudHeader()

          Scroll() {
            Column() {
              if (this.currentTab === 0) {
                this.DashboardTabView()
              } else if (this.currentTab === 1) {
                RuleStudioPanel({
                  engine: this.engine,
                  renderTick: this.renderTick,
                  onEngineUpdated: () => {
                    this.persistState();
                    this.syncUiFromEngine();
                  },
                  onNotify: (msg: string, isError: boolean) => {
                    this.showToast(msg, isError);
                  }
                })
              } else if (this.currentTab === 2) {
                MockBenchPanel({
                  engine: this.engine,
                  renderTick: this.renderTick,
                  testResults: $testResults,
                  onEngineUpdated: () => {
                    this.persistState();
                    this.syncUiFromEngine();
                  },
                  onNotify: (msg: string, isError: boolean) => {
                    this.showToast(msg, isError);
                  }
                })
              } else {
                this.LogsAndStorageTabView()
              }
            }
            .width('100%')
            .padding(AppMetrics.PADDING_PAGE)
          }
          .align(Alignment.Top)
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)

          Row() {
            this.TabItemButton(0, '🛰️', '态势总控')
            this.TabItemButton(1, '⚙️', '规则编排')
            this.TabItemButton(2, '🧪', 'Mock测试')
            this.TabItemButton(3, '📜', '日志存档')
          }
          .width('100%')
          .backgroundColor('#081224')
          .border({ width: { top: 1 }, color: AppColors.BORDER_SUBTLE })
        }
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [
            [AppColors.BG_GRADIENT_TOP, 0.0],
            [AppColors.BG_GRADIENT_BOTTOM, 1.0]
          ]
        })
      }

      if (this.toastText.length > 0) {
        Row({ space: 6 }) {
          Circle()
            .width(7)
            .height(7)
            .fill(this.toastIsError ? AppColors.CRIMSON : AppColors.CYAN)
          Text(this.toastText)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .maxLines(2)
        }
        .padding({ left: 14, right: 14, top: 9, bottom: 9 })
        .margin({ top: this.is3DFullscreen ? 12 : 64, left: 16, right: 16 })
        .backgroundColor(this.toastIsError ? '#EE2A0E1B' : '#EE0B1F3A')
        .borderRadius(12)
        .border({
          width: 1.2,
          color: this.toastIsError ? AppColors.CRIMSON : AppColors.CYAN
        })
        .shadow({
          radius: 16,
          color: '#66000000',
          offsetX: 0,
          offsetY: 4
        })
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BG_DEEP)
  }
}