import { AppColors, AppMetrics } from '../common/Theme';
import { SimEngine } from '../engine/SimEngine';
import {
  ActionType,
  AutomationRule,
  CompareOp,
  ConflictReport,
  LogicOp,
  ModelLabels,
  RuleCondition,
  SensorMetric
} from '../model/LabModels';
import { MockService } from '../service/MockService';

/**
 * 可视化联动规则编排与冲突/死循环检测工作台
 */
@Component
export struct RuleStudioPanel {
  engine: SimEngine | null = null;
  @Prop renderTick: number = 0;
  onEngineUpdated: () => void = () => {};
  onNotify: (msg: string, isError: boolean) => void = () => {};

  @State showBuilder: boolean = false;
  @State ruleName: string = '高温联动排风降温';
  @State metric1: SensorMetric = SensorMetric.TEMPERATURE;
  @State op1: CompareOp = CompareOp.GT;
  @State threshold1: string = '30';

  @State useSecondCondition: boolean = false;
  @State logicOp: LogicOp = LogicOp.AND;
  @State metric2: SensorMetric = SensorMetric.SMOKE;
  @State op2: CompareOp = CompareOp.GTE;
  @State threshold2: string = '35';

  @State selectedActions: ActionType[] = [ActionType.FAN_ON];
  @State lastConflict: ConflictReport | null = null;

  private readonly metricOptions: SensorMetric[] = [
    SensorMetric.TEMPERATURE,
    SensorMetric.SMOKE,
    SensorMetric.HUMIDITY,
    SensorMetric.LIGHT_LUX,
    SensorMetric.BATTERY
  ];

  private readonly opOptions: CompareOp[] = [
    CompareOp.GT,
    CompareOp.GTE,
    CompareOp.LT,
    CompareOp.LTE
  ];

  private readonly actionOptions: ActionType[] = [
    ActionType.AC_ON,
    ActionType.AC_OFF,
    ActionType.FAN_ON,
    ActionType.FAN_OFF,
    ActionType.LIGHT_ON,
    ActionType.LIGHT_OFF,
    ActionType.ALARM_ON,
    ActionType.ROBOT_RETURN_DOCK,
    ActionType.ROBOT_ESTOP
  ];

  private hasAction(act: ActionType): boolean {
    return this.selectedActions.indexOf(act) !== -1;
  }

  private toggleActionSelect(act: ActionType): void {
    let next: ActionType[] = this.selectedActions.slice();
    let idx = next.indexOf(act);
    if (idx !== -1) {
      next.splice(idx, 1);
    } else {
      next.push(act);
    }
    this.selectedActions = next;
  }

  private deployCustomRule(): void {
    if (this.engine === null) {
      return;
    }
    let val1 = Number(this.threshold1);
    if (Number.isNaN(val1)) {
      this.onNotify('条件 1 的阈值必须是有效数字', true);
      return;
    }
    let conds: RuleCondition[] = [new RuleCondition(this.metric1, this.op1, val1)];
    if (this.useSecondCondition) {
      let val2 = Number(this.threshold2);
      if (Number.isNaN(val2)) {
        this.onNotify('条件 2 的阈值必须是有效数字', true);
        return;
      }
      conds.push(new RuleCondition(this.metric2, this.op2, val2));
    }

    let candidate = new AutomationRule(
      '',
      this.ruleName.trim(),
      true,
      this.logicOp,
      conds,
      this.selectedActions.slice()
    );
    let report = this.engine.addRule(candidate);
    if (report.hasConflict) {
      this.lastConflict = report;
      this.onNotify(`已拦截冲突：${report.conflictType}`, true);
    } else {
      this.lastConflict = null;
      this.showBuilder = false;
      this.onNotify(`规则「${candidate.name}」已通过检测并上线`, false);
    }
    this.onEngineUpdated();
  }

  private runConflictDemo(): void {
    if (this.engine === null) {
      return;
    }
    let badRule = MockService.buildConflictDemoRule();
    let report = this.engine.addRule(badRule);
    if (report.hasConflict) {
      this.lastConflict = report;
      this.onNotify('冲突检测引擎已成功拦截死循环规则！', true);
    } else {
      this.lastConflict = null;
      this.onNotify('提示：默认空调规则已关闭，当前未触发冲突', false);
    }
    this.onEngineUpdated();
  }

  private addQuickEcoRule(): void {
    if (this.engine === null) {
      return;
    }
    let ecoRule = MockService.buildValidEcoRule();
    let report = this.engine.addRule(ecoRule);
    if (report.hasConflict) {
      this.lastConflict = report;
      this.onNotify(`规则拦截：${report.conflictType}`, true);
    } else {
      this.lastConflict = null;
      this.onNotify('已添加「强光自动节能关灯」规则', false);
    }
    this.onEngineUpdated();
  }

  private getActionListText(rule: AutomationRule): string {
    let names: string[] = [];
    for (let i = 0; i < rule.actions.length; i++) {
      names.push(ModelLabels.getActionName(rule.actions[i]));
    }
    return names.join(' + ');
  }

  build() {
    Column({ space: 12 }) {
      // 顶部操作栏
      Column({ space: 10 }) {
        Row() {
          Column({ space: 2 }) {
            Text('智能联动规则编排器')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
            Text(`当前生效规则 ${this.engine !== null ? this.engine.rules.length : 0} 条 · 支持多条件与冲突拦截`)
              .fontSize(11)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          Text(this.showBuilder ? '收起编辑器' : '+ 新建规则')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#050A14')
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .backgroundColor(this.showBuilder ? AppColors.AMBER : AppColors.CYAN)
            .borderRadius(10)
            .onClick(() => {
              this.showBuilder = !this.showBuilder;
            })
        }
        .width('100%')

        // 快捷演示按钮行
        Row({ space: 8 }) {
          Text('⚡ 一键演示冲突拦截')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.CRIMSON)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .backgroundColor(AppColors.CRIMSON_SOFT)
            .borderRadius(9)
            .border({ width: 1, color: '#66FF2E5B' })
            .onClick(() => {
              this.runConflictDemo();
            })

          Text('🌿 添加节能关灯规则')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.EMERALD)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .backgroundColor(AppColors.EMERALD_SOFT)
            .borderRadius(9)
            .border({ width: 1, color: '#5500E676' })
            .onClick(() => {
              this.addQuickEcoRule();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(AppColors.CARD_BG)
      .borderRadius(AppMetrics.RADIUS_MD)
      .border({ width: 1, color: AppColors.BORDER_SUBTLE })

      // 冲突拦截告警横幅
      if (this.lastConflict !== null && this.lastConflict.hasConflict) {
        Column({ space: 6 }) {
          Row() {
            Text(`🛑 ${this.lastConflict.conflictType}`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.CRIMSON)
            Blank()
            Text('关闭')
              .fontSize(11)
              .fontColor(AppColors.TEXT_SECONDARY)
              .onClick(() => {
                this.lastConflict = null;
              })
          }
          .width('100%')

          Text(`涉及规则：「${this.lastConflict.ruleAName}」 ⇄ 「${this.lastConflict.ruleBName}」`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .width('100%')

          Text(this.lastConflict.detail)
            .fontSize(11)
            .fontColor('#FDA4AF')
            .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#2A0E1B')
        .borderRadius(AppMetrics.RADIUS_MD)
        .border({ width: 1.4, color: AppColors.CRIMSON })
      }

      // 可视化新建规则表单
      if (this.showBuilder) {
        Column({ space: 10 }) {
          Text('可视化规则构建器 (IF → THEN)')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.CYAN)
            .width('100%')

          TextInput({ text: this.ruleName, placeholder: '输入规则名称（如：高温排风联动）' })
            .fontSize(13)
            .fontColor(AppColors.TEXT_PRIMARY)
            .placeholderColor(AppColors.TEXT_MUTED)
            .backgroundColor(AppColors.INPUT_BG)
            .borderRadius(8)
            .border({ width: 1, color: AppColors.BORDER_SUBTLE })
            .height(38)
            .onChange((val: string) => {
              this.ruleName = val;
            })

          // 条件 1
          Text('触发条件 1 (IF)')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_SECONDARY)
            .width('100%')

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.metricOptions, (m: SensorMetric) => {
              Text(ModelLabels.getMetricName(m))
                .fontSize(11)
                .fontColor(this.metric1 === m ? '#050A14' : AppColors.TEXT_SECONDARY)
                .fontWeight(this.metric1 === m ? FontWeight.Bold : FontWeight.Normal)
                .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                .margin({ right: 6, bottom: 6 })
                .backgroundColor(this.metric1 === m ? AppColors.CYAN : AppColors.INPUT_BG)
                .borderRadius(8)
                .border({ width: 1, color: this.metric1 === m ? AppColors.CYAN : AppColors.BORDER_SUBTLE })
                .onClick(() => {
                  this.metric1 = m;
                })
            }, (m: SensorMetric) => `m1_${m}`)
          }

          Row({ space: 8 }) {
            ForEach(this.opOptions, (op: CompareOp) => {
              Text(op)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.op1 === op ? '#050A14' : AppColors.TEXT_PRIMARY)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.op1 === op ? AppColors.AMBER : AppColors.INPUT_BG)
                .borderRadius(8)
                .onClick(() => {
                  this.op1 = op;
                })
            }, (op: CompareOp) => `op1_${op}`)

            TextInput({ text: this.threshold1, placeholder: '阈值' })
              .type(InputType.NUMBER_DECIMAL)
              .fontSize(13)
              .fontColor(AppColors.TEXT_PRIMARY)
              .backgroundColor(AppColors.INPUT_BG)
              .borderRadius(8)
              .border({ width: 1, color: AppColors.BORDER_SUBTLE })
              .layoutWeight(1)
              .height(34)
              .onChange((val: string) => {
                this.threshold1 = val;
              })

            Text(ModelLabels.getMetricUnit(this.metric1))
              .fontSize(12)
              .fontColor(AppColors.CYAN)
          }
          .width('100%')

          // 组合条件开关与 AND/OR 选择
          Row({ space: 8 }) {
            Text(this.useSecondCondition ? '✓ 已启用双条件组合' : '+ 追加第二条件 (AND/OR)')
              .fontSize(11)
              .fontColor(this.useSecondCondition ? AppColors.PURPLE : AppColors.TEXT_SECONDARY)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor(this.useSecondCondition ? AppColors.PURPLE_SOFT : AppColors.INPUT_BG)
              .borderRadius(8)
              .onClick(() => {
                this.useSecondCondition = !this.useSecondCondition;
              })

            if (this.useSecondCondition) {
              Text('AND 且')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.logicOp === LogicOp.AND ? '#050A14' : AppColors.TEXT_SECONDARY)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor(this.logicOp === LogicOp.AND ? AppColors.PURPLE : AppColors.INPUT_BG)
                .borderRadius(8)
                .onClick(() => {
                  this.logicOp = LogicOp.AND;
                })
              Text('OR 或')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.logicOp === LogicOp.OR ? '#050A14' : AppColors.TEXT_SECONDARY)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor(this.logicOp === LogicOp.OR ? AppColors.PURPLE : AppColors.INPUT_BG)
                .borderRadius(8)
                .onClick(() => {
                  this.logicOp = LogicOp.OR;
                })
            }
          }
          .width('100%')

          if (this.useSecondCondition) {
            Column({ space: 6 }) {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.metricOptions, (m: SensorMetric) => {
                  Text(ModelLabels.getMetricName(m))
                    .fontSize(11)
                    .fontColor(this.metric2 === m ? '#050A14' : AppColors.TEXT_SECONDARY)
                    .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                    .margin({ right: 6, bottom: 6 })
                    .backgroundColor(this.metric2 === m ? AppColors.PURPLE : AppColors.INPUT_BG)
                    .borderRadius(8)
                    .onClick(() => {
                      this.metric2 = m;
                    })
                }, (m: SensorMetric) => `m2_${m}`)
              }

              Row({ space: 8 }) {
                ForEach(this.opOptions, (op: CompareOp) => {
                  Text(op)
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.op2 === op ? '#050A14' : AppColors.TEXT_PRIMARY)
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                    .backgroundColor(this.op2 === op ? AppColors.AMBER : AppColors.INPUT_BG)
                    .borderRadius(8)
                    .onClick(() => {
                      this.op2 = op;
                    })
                }, (op: CompareOp) => `op2_${op}`)

                TextInput({ text: this.threshold2, placeholder: '阈值' })
                  .type(InputType.NUMBER_DECIMAL)
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .backgroundColor(AppColors.INPUT_BG)
                  .borderRadius(8)
                  .border({ width: 1, color: AppColors.BORDER_SUBTLE })
                  .layoutWeight(1)
                  .height(34)
                  .onChange((val: string) => {
                    this.threshold2 = val;
                  })

                Text(ModelLabels.getMetricUnit(this.metric2))
                  .fontSize(12)
                  .fontColor(AppColors.PURPLE)
              }
              .width('100%')
            }
            .width('100%')
            .padding(8)
            .backgroundColor('#0A1428')
            .borderRadius(10)
          }

          // 执行动作多选
          Text('联动执行动作 (THEN - 可多选)')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_SECONDARY)
            .width('100%')

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.actionOptions, (act: ActionType) => {
              Text(ModelLabels.getActionName(act))
                .fontSize(11)
                .fontColor(this.hasAction(act) ? '#050A14' : AppColors.TEXT_SECONDARY)
                .fontWeight(this.hasAction(act) ? FontWeight.Bold : FontWeight.Normal)
                .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                .margin({ right: 6, bottom: 6 })
                .backgroundColor(this.hasAction(act) ? AppColors.EMERALD : AppColors.INPUT_BG)
                .borderRadius(8)
                .border({ width: 1, color: this.hasAction(act) ? AppColors.EMERALD : AppColors.BORDER_SUBTLE })
                .onClick(() => {
                  this.toggleActionSelect(act);
                })
            }, (act: ActionType) => `act_${act}_${this.selectedActions.length}`)
          }

          Button('保存部署并执行冲突检测')
            .width('100%')
            .height(40)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#050A14')
            .backgroundColor(AppColors.CYAN)
            .borderRadius(10)
            .onClick(() => {
              this.deployCustomRule();
            })
        }
        .width('100%')
        .padding(12)
        .backgroundColor(AppColors.CARD_BG_ELEVATED)
        .borderRadius(AppMetrics.RADIUS_MD)
        .border({ width: 1.2, color: AppColors.CYAN_BORDER })
      }

      // 已有联动规则列表
      if (this.engine !== null) {
        ForEach(this.engine.rules, (rule: AutomationRule) => {
          Column({ space: 8 }) {
            Row() {
              Row({ space: 6 }) {
                Circle()
                  .width(8)
                  .height(8)
                  .fill(rule.enabled ? AppColors.EMERALD : AppColors.TEXT_MUTED)
                Text(rule.name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(rule.enabled ? AppColors.TEXT_PRIMARY : AppColors.TEXT_MUTED)
              }

              Blank()

              // 自定义赛博启停胶囊开关
              Row({ space: 6 }) {
                Text(rule.enabled ? '已启用' : '已暂停')
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(rule.enabled ? AppColors.EMERALD : AppColors.TEXT_MUTED)
                  .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                  .backgroundColor(rule.enabled ? AppColors.EMERALD_SOFT : AppColors.INPUT_BG)
                  .borderRadius(10)
                  .border({ width: 1, color: rule.enabled ? AppColors.EMERALD : AppColors.BORDER_SUBTLE })
                  .onClick(() => {
                    if (this.engine !== null) {
                      let report = this.engine.toggleRule(rule.id);
                      if (report.hasConflict) {
                        this.lastConflict = report;
                        this.onNotify(`无法启用：${report.conflictType}`, true);
                      } else {
                        this.lastConflict = null;
                        this.onNotify(`已切换规则「${rule.name}」状态`, false);
                      }
                      this.onEngineUpdated();
                    }
                  })

                Text('删除')
                  .fontSize(10.5)
                  .fontColor(AppColors.CRIMSON)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(AppColors.CRIMSON_SOFT)
                  .borderRadius(10)
                  .onClick(() => {
                    if (this.engine !== null) {
                      this.engine.deleteRule(rule.id);
                      this.onNotify(`已删除规则「${rule.name}」`, false);
                      this.onEngineUpdated();
                    }
                  })
              }
            }
            .width('100%')

            // IF 条件条
            Row({ space: 6 }) {
              Text('IF')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.CYAN)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(AppColors.CYAN_SOFT)
                .borderRadius(5)
              Text(this.engine !== null ? this.engine.getRuleSummary(rule) : '')
                .fontSize(11.5)
                .fontColor(AppColors.TEXT_PRIMARY)
                .layoutWeight(1)
            }
            .width('100%')

            // THEN 动作条
            Row({ space: 6 }) {
              Text('THEN')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.AMBER)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(AppColors.AMBER_SOFT)
                .borderRadius(5)
              Text(this.getActionListText(rule))
                .fontSize(11.5)
                .fontColor(AppColors.EMERALD)
                .layoutWeight(1)
            }
            .width('100%')

            // 触发统计脚注
            Row() {
              Text(`累计触发 ${rule.triggerCount} 次`)
                .fontSize(10)
                .fontColor(AppColors.TEXT_MUTED)
              Blank()
              Text(`最近触发：${rule.lastTriggered}`)
                .fontSize(10)
                .fontColor(AppColors.TEXT_MUTED)
            }
            .width('100%')
          }
          .width('100%')
          .padding(12)
          .backgroundColor(AppColors.CARD_BG)
          .borderRadius(AppMetrics.RADIUS_MD)
          .border({
            width: 1,
            color: rule.enabled ? AppColors.BORDER_SUBTLE : '#152035'
          })
        }, (rule: AutomationRule) => `${rule.id}_${rule.enabled}_${rule.triggerCount}_${this.renderTick}`)
      }
    }
    .width('100%')
  }
}