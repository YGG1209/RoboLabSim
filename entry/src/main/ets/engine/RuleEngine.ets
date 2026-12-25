import {
  ActionType,
  AutomationRule,
  CompareOp,
  ConflictReport,
  EnvTelemetry,
  LogicOp,
  ModelLabels,
  RobotModel,
  RuleCondition,
  SensorMetric
} from '../model/LabModels';

class ValueInterval {
  min: number = -100000;
  minInclusive: boolean = false;
  max: number = 100000;
  maxInclusive: boolean = false;

  constructor(min: number, minInclusive: boolean, max: number, maxInclusive: boolean) {
    this.min = min;
    this.minInclusive = minInclusive;
    this.max = max;
    this.maxInclusive = maxInclusive;
  }
}

/**
 * 自动化联动规则解析与冲突/死循环检测引擎
 */
export class RuleEngine {
  /**
   * 读取指定指标当前的实时采样值
   */
  static getMetricValue(metric: SensorMetric, telemetry: EnvTelemetry, robot: RobotModel): number {
    switch (metric) {
      case SensorMetric.TEMPERATURE:
        return telemetry.temperature;
      case SensorMetric.HUMIDITY:
        return telemetry.humidity;
      case SensorMetric.SMOKE:
        return telemetry.smoke;
      case SensorMetric.LIGHT_LUX:
        return telemetry.lightLux;
      case SensorMetric.BATTERY:
        return robot.battery;
      default:
        return 0;
    }
  }

  /**
   * 评估单个条件是否满足（传感器离线时，环境类条件安全降级为 false）
   */
  static evaluateCondition(
    cond: RuleCondition,
    telemetry: EnvTelemetry,
    robot: RobotModel
  ): boolean {
    if (!telemetry.sensorOnline && cond.metric !== SensorMetric.BATTERY) {
      return false;
    }
    let value = RuleEngine.getMetricValue(cond.metric, telemetry, robot);
    switch (cond.op) {
      case CompareOp.GT:
        return value > cond.threshold;
      case CompareOp.GTE:
        return value >= cond.threshold;
      case CompareOp.LT:
        return value < cond.threshold;
      case CompareOp.LTE:
        return value <= cond.threshold;
      default:
        return false;
    }
  }

  /**
   * 评估整条联动规则（支持多条件 AND / OR）
   */
  static evaluateRule(
    rule: AutomationRule,
    telemetry: EnvTelemetry,
    robot: RobotModel
  ): boolean {
    if (!rule.enabled || rule.conditions.length === 0 || rule.actions.length === 0) {
      return false;
    }

    if (rule.logicOp === LogicOp.AND) {
      for (let i = 0; i < rule.conditions.length; i++) {
        if (!RuleEngine.evaluateCondition(rule.conditions[i], telemetry, robot)) {
          return false;
        }
      }
      return true;
    } else {
      for (let i = 0; i < rule.conditions.length; i++) {
        if (RuleEngine.evaluateCondition(rule.conditions[i], telemetry, robot)) {
          return true;
        }
      }
      return false;
    }
  }

  /**
   * 判断两个动作是否存在直接互斥关系
   */
  static areActionsOpposite(a: ActionType, b: ActionType): boolean {
    if ((a === ActionType.AC_ON && b === ActionType.AC_OFF) ||
      (a === ActionType.AC_OFF && b === ActionType.AC_ON)) {
      return true;
    }
    if ((a === ActionType.FAN_ON && b === ActionType.FAN_OFF) ||
      (a === ActionType.FAN_OFF && b === ActionType.FAN_ON)) {
      return true;
    }
    if ((a === ActionType.LIGHT_ON && b === ActionType.LIGHT_OFF) ||
      (a === ActionType.LIGHT_OFF && b === ActionType.LIGHT_ON)) {
      return true;
    }
    if ((a === ActionType.ALARM_ON && b === ActionType.ALARM_OFF) ||
      (a === ActionType.ALARM_OFF && b === ActionType.ALARM_ON)) {
      return true;
    }
    if (a === ActionType.ROBOT_START_PATROL &&
      (b === ActionType.ROBOT_ESTOP || b === ActionType.ROBOT_RETURN_DOCK)) {
      return true;
    }
    if (b === ActionType.ROBOT_START_PATROL &&
      (a === ActionType.ROBOT_ESTOP || a === ActionType.ROBOT_RETURN_DOCK)) {
      return true;
    }
    return false;
  }

  private static toInterval(cond: RuleCondition): ValueInterval {
    switch (cond.op) {
      case CompareOp.GT:
        return new ValueInterval(cond.threshold, false, 100000, false);
      case CompareOp.GTE:
        return new ValueInterval(cond.threshold, true, 100000, false);
      case CompareOp.LT:
        return new ValueInterval(-100000, false, cond.threshold, false);
      case CompareOp.LTE:
        return new ValueInterval(-100000, false, cond.threshold, true);
      default:
        return new ValueInterval(-100000, false, 100000, false);
    }
  }

  private static intervalsOverlap(a: ValueInterval, b: ValueInterval): boolean {
    if (a.max < b.min || b.max < a.min) {
      return false;
    }
    if (a.max === b.min && !(a.maxInclusive && b.minInclusive)) {
      return false;
    }
    if (b.max === a.min && !(b.maxInclusive && a.minInclusive)) {
      return false;
    }
    return true;
  }

  /**
   * 判断两条规则的触发条件区间是否存在同时成立的可能
   */
  private static canTriggerSimultaneously(ruleA: AutomationRule, ruleB: AutomationRule): boolean {
    if (ruleA.conditions.length === 0 || ruleB.conditions.length === 0) {
      return false;
    }
    // 检查所有同指标条件对：如果都是 AND 逻辑且存在同指标完全不相交区间（例如 T > 28 与 T < 22），则安全不冲突
    if (ruleA.logicOp === LogicOp.AND && ruleB.logicOp === LogicOp.AND) {
      for (let i = 0; i < ruleA.conditions.length; i++) {
        let ca = ruleA.conditions[i];
        for (let j = 0; j < ruleB.conditions.length; j++) {
          let cb = ruleB.conditions[j];
          if (ca.metric === cb.metric) {
            if (!RuleEngine.intervalsOverlap(RuleEngine.toInterval(ca), RuleEngine.toInterval(cb))) {
              return false;
            }
          }
        }
      }
      return true;
    }

    // 任一规则含 OR 逻辑时，只要任意分支对可同时满足即存在并发风险
    for (let i = 0; i < ruleA.conditions.length; i++) {
      let ca = ruleA.conditions[i];
      for (let j = 0; j < ruleB.conditions.length; j++) {
        let cb = ruleB.conditions[j];
        if (ca.metric !== cb.metric) {
          return true;
        }
        if (RuleEngine.intervalsOverlap(RuleEngine.toInterval(ca), RuleEngine.toInterval(cb))) {
          return true;
        }
      }
    }
    return false;
  }

  /**
   * 核心算法：规则合法性、自相矛盾与跨规则死循环震荡检测
   */
  static detectConflicts(
    candidate: AutomationRule,
    existingRules: AutomationRule[]
  ): ConflictReport {
    // 1. 基础合法性校验
    if (candidate.name.trim().length === 0) {
      return new ConflictReport(true, '规则校验失败', '未命名规则', '-', '规则名称不能为空。');
    }
    if (candidate.conditions.length === 0 || candidate.actions.length === 0) {
      return new ConflictReport(true, '规则不完整', candidate.name, '-', '请至少配置 1 个触发条件与 1 个执行动作。');
    }

    // 2. 单条规则内部动作自相矛盾检测
    for (let i = 0; i < candidate.actions.length; i++) {
      for (let j = i + 1; j < candidate.actions.length; j++) {
        if (RuleEngine.areActionsOpposite(candidate.actions[i], candidate.actions[j])) {
          let actA = ModelLabels.getActionName(candidate.actions[i]);
          let actB = ModelLabels.getActionName(candidate.actions[j]);
          return new ConflictReport(
            true,
            '规则内部动作自相矛盾',
            candidate.name,
            candidate.name,
            `同一规则内同时包含互斥指令「${actA}」与「${actB}」，会导致执行器震荡。`
          );
        }
      }
    }

    // 3. 若候选规则未启用，无需检测与现有规则的并发冲突
    if (!candidate.enabled) {
      return new ConflictReport(false, '', '', '', '规则校验通过');
    }

    // 4. 跨规则区间重叠与死循环震荡检测
    for (let r = 0; r < existingRules.length; r++) {
      let other = existingRules[r];
      if (!other.enabled || other.id === candidate.id) {
        continue;
      }

      for (let i = 0; i < candidate.actions.length; i++) {
        for (let j = 0; j < other.actions.length; j++) {
          if (RuleEngine.areActionsOpposite(candidate.actions[i], other.actions[j])) {
            if (RuleEngine.canTriggerSimultaneously(candidate, other)) {
              let actA = ModelLabels.getActionName(candidate.actions[i]);
              let actB = ModelLabels.getActionName(other.actions[j]);
              return new ConflictReport(
                true,
                '跨规则死循环/互斥冲突',
                candidate.name,
                other.name,
                `触发区间存在重叠，可能同时下发互斥指令「${actA}」与「${actB}」，已自动拦截！`
              );
            }
          }
        }
      }
    }

    return new ConflictReport(false, '', '', '', '无冲突，规则可安全部署');
  }
}