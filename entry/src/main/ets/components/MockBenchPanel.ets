import { AppColors, AppMetrics } from '../common/Theme';
import { SimEngine } from '../engine/SimEngine';
import { MockTestCaseResult, TestCategory } from '../model/LabModels';
import { MockService } from '../service/MockService';

/**
 * Mock 故障注入与正常/边界/异常三类自动化测试台
 */
@Component
export struct MockBenchPanel {
  engine: SimEngine | null = null;
  @Prop renderTick: number = 0;
  @Link testResults: MockTestCaseResult[];
  onEngineUpdated: () => void = () => {};
  onNotify: (msg: string, isError: boolean) => void = () => {};

  private triggerScenario(code: string, isAlarm: boolean): void {
    if (this.engine === null) {
      return;
    }
    let tip = this.engine.injectScenario(code);
    this.onNotify(tip, isAlarm);
    this.onEngineUpdated();
  }

  private runSuite(): void {
    this.testResults = MockService.runAllVerificationTests();
    let passed = this.getPassedCount();
    this.onNotify(`三类自动化模块测试完成：${passed}/${this.testResults.length} 项全部通过`, false);
  }

  private getPassedCount(): number {
    let count = 0;
    for (let i = 0; i < this.testResults.length; i++) {
      if (this.testResults[i].passed) {
        count += 1;
      }
    }
    return count;
  }

  private getCategoryColor(cat: TestCategory): string {
    switch (cat) {
      case TestCategory.NORMAL:
        return AppColors.EMERALD;
      case TestCategory.BOUNDARY:
        return AppColors.AMBER;
      case TestCategory.ABNORMAL:
        return AppColors.PURPLE;
      default:
        return AppColors.CYAN;
    }
  }

  private getCategoryBg(cat: TestCategory): string {
    switch (cat) {
      case TestCategory.NORMAL:
        return AppColors.EMERALD_SOFT;
      case TestCategory.BOUNDARY:
        return AppColors.AMBER_SOFT;
      case TestCategory.ABNORMAL:
        return AppColors.PURPLE_SOFT;
      default:
        return AppColors.CYAN_SOFT;
    }
  }

  @Builder
  ScenarioCard(
    icon: string,
    title: string,
    subtitle: string,
    accent: string,
    bgTint: string,
    code: string,
    isAlarm: boolean
  ) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(icon).fontSize(16)
        Text(title)
          .fontSize(12.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(accent)
      }
      .width('100%')

      Text(subtitle)
        .fontSize(10.5)
        .fontColor(AppColors.TEXT_SECONDARY)
        .width('100%')
    }
    .layoutWeight(1)
    .padding(11)
    .backgroundColor(bgTint)
    .borderRadius(AppMetrics.RADIUS_MD)
    .border({ width: 1, color: accent })
    .onClick(() => {
      this.triggerScenario(code, isAlarm);
    })
  }

  build() {
    Column({ space: 12 }) {
      // 1. 故障与工况实时注入矩阵
      Column({ space: 10 }) {
        Row() {
          Column({ space: 2 }) {
            Text('Mock 工况与故障注入面板')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
            Text('点击下方工况实时驱动闭环仿真与联动规则响应')
              .fontSize(11)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')

        Row({ space: 8 }) {
          this.ScenarioCard(
            '🔥',
            '高温骤升 34.5°C',
            '触发自动制冷保护',
            AppColors.AMBER,
            '#22FFB300',
            'HIGH_TEMP',
            false
          )
          this.ScenarioCard(
            '💨',
            '浓烟突发 78ppm',
            '触发排风+告警+急停',
            AppColors.CRIMSON,
            '#22FF2E5B',
            'HEAVY_SMOKE',
            true
          )
        }
        .width('100%')

        Row({ space: 8 }) {
          this.ScenarioCard(
            '🔋',
            '低电量 16%',
            'A* 自动规划返航充电',
            AppColors.CYAN,
            '#1F00F0FF',
            'LOW_BATTERY',
            false
          )
          this.ScenarioCard(
            '📡',
            '传感器总线离线',
            '触发环境规则安全降级',
            AppColors.PURPLE,
            '#22A855F7',
            'SENSOR_OFFLINE',
            true
          )
        }
        .width('100%')

        Button('🛡️ 一键复位至标准安全运行工况')
          .width('100%')
          .height(38)
          .fontSize(12.5)
          .fontWeight(FontWeight.Bold)
          .fontColor('#050A14')
          .backgroundColor(AppColors.EMERALD)
          .borderRadius(10)
          .onClick(() => {
            this.triggerScenario('RECOVER_NORMAL', false);
          })
      }
      .width('100%')
      .padding(12)
      .backgroundColor(AppColors.CARD_BG)
      .borderRadius(AppMetrics.RADIUS_MD)
      .border({ width: 1, color: AppColors.BORDER_SUBTLE })

      // 2. 自动化模块核验测试台（覆盖正常 / 边界 / 异常三类）
      Column({ space: 10 }) {
        Row() {
          Column({ space: 2 }) {
            Text('自动化模块核验测试台')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
            Text('覆盖正常 / 边界 / 异常三类 Mock 打桩测试用例')
              .fontSize(11)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          if (this.testResults.length > 0) {
            Text(`${this.getPassedCount()}/${this.testResults.length} PASS`)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.EMERALD)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor(AppColors.EMERALD_SOFT)
              .borderRadius(8)
          }
        }
        .width('100%')

        Button('▶ 一键执行三类自动化模块测试 (TC-01 ~ TC-06)')
          .width('100%')
          .height(40)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#050A14')
          .backgroundColor(AppColors.CYAN)
          .borderRadius(10)
          .onClick(() => {
            this.runSuite();
          })

        if (this.testResults.length === 0) {
          Column({ space: 4 }) {
            Text('尚未运行核验套件')
              .fontSize(12.5)
              .fontColor(AppColors.TEXT_SECONDARY)
            Text('点击上方按钮即可自动运行 6 项核心算法与容错校验，并生成可核查测试报告')
              .fontSize(11)
              .fontColor(AppColors.TEXT_MUTED)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.INPUT_BG)
          .borderRadius(10)
        } else {
          ForEach(this.testResults, (item: MockTestCaseResult) => {
            Column({ space: 6 }) {
              Row() {
                Row({ space: 6 }) {
                  Text(item.caseId)
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(AppColors.CYAN)
                  Text(item.category)
                    .fontSize(10)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.getCategoryColor(item.category))
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .backgroundColor(this.getCategoryBg(item.category))
                    .borderRadius(5)
                }

                Blank()

                Text(item.passed ? '✓ PASS' : '✕ FAIL')
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(item.passed ? AppColors.EMERALD : AppColors.CRIMSON)
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                  .backgroundColor(item.passed ? AppColors.EMERALD_SOFT : AppColors.CRIMSON_SOFT)
                  .borderRadius(6)
              }
              .width('100%')

              Text(item.title)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.TEXT_PRIMARY)
                .width('100%')

              Text(`输入：${item.inputDesc}`)
                .fontSize(11)
                .fontColor(AppColors.TEXT_SECONDARY)
                .width('100%')

              Text(`预期：${item.expectedDesc}`)
                .fontSize(11)
                .fontColor(AppColors.TEXT_SECONDARY)
                .width('100%')

              Text(`实际：${item.actualDesc}`)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(item.passed ? AppColors.EMERALD : AppColors.CRIMSON)
                .width('100%')
            }
            .width('100%')
            .padding(11)
            .backgroundColor(AppColors.INPUT_BG)
            .borderRadius(10)
            .border({
              width: 1,
              color: item.passed ? '#2200E676' : AppColors.CRIMSON
            })
          }, (item: MockTestCaseResult) => `${item.caseId}_${item.passed}_${this.renderTick}`)
        }
      }
      .width('100%')
      .padding(12)
      .backgroundColor(AppColors.CARD_BG)
      .borderRadius(AppMetrics.RADIUS_MD)
      .border({ width: 1, color: AppColors.BORDER_SUBTLE })
    }
    .width('100%')
  }
}