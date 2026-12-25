/**
 * RoboLab Sim 核心业务数据模型
 */

export enum DeviceType {
  AC = 'AC',
  EXHAUST_FAN = 'EXHAUST_FAN',
  LIGHT = 'LIGHT',
  ALARM_SIREN = 'ALARM_SIREN'
}

export enum RobotState {
  IDLE = 'IDLE',
  PATROLLING = 'PATROLLING',
  NAVIGATING = 'NAVIGATING',
  RETURNING = 'RETURNING',
  CHARGING = 'CHARGING',
  EMERGENCY_STOP = 'EMERGENCY_STOP'
}

export enum SensorMetric {
  TEMPERATURE = 'TEMPERATURE',
  HUMIDITY = 'HUMIDITY',
  SMOKE = 'SMOKE',
  LIGHT_LUX = 'LIGHT_LUX',
  BATTERY = 'BATTERY'
}

export enum CompareOp {
  GT = '>',
  GTE = '>=',
  LT = '<',
  LTE = '<='
}

export enum LogicOp {
  AND = 'AND',
  OR = 'OR'
}

export enum ActionType {
  AC_ON = 'AC_ON',
  AC_OFF = 'AC_OFF',
  FAN_ON = 'FAN_ON',
  FAN_OFF = 'FAN_OFF',
  LIGHT_ON = 'LIGHT_ON',
  LIGHT_OFF = 'LIGHT_OFF',
  ALARM_ON = 'ALARM_ON',
  ALARM_OFF = 'ALARM_OFF',
  ROBOT_RETURN_DOCK = 'ROBOT_RETURN_DOCK',
  ROBOT_START_PATROL = 'ROBOT_START_PATROL',
  ROBOT_ESTOP = 'ROBOT_ESTOP'
}

export enum LogLevel {
  INFO = 'INFO',
  SUCCESS = 'SUCCESS',
  WARN = 'WARN',
  ERROR = 'ERROR',
  RULE = 'RULE'
}

export enum TestCategory {
  NORMAL = '正常测试',
  BOUNDARY = '边界测试',
  ABNORMAL = '异常测试'
}

export class GridPoint {
  x: number = 0;
  y: number = 0;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }

  equals(other: GridPoint): boolean {
    return this.x === other.x && this.y === other.y;
  }

  clone(): GridPoint {
    return new GridPoint(this.x, this.y);
  }
}

export class EnvTelemetry {
  temperature: number = 24.5; // °C
  humidity: number = 48.0; // %
  smoke: number = 6.0; // ppm
  lightLux: number = 420.0; // lux
  sensorOnline: boolean = true;
  tickCount: number = 0;

  clone(): EnvTelemetry {
    let copy = new EnvTelemetry();
    copy.temperature = this.temperature;
    copy.humidity = this.humidity;
    copy.smoke = this.smoke;
    copy.lightLux = this.lightLux;
    copy.sensorOnline = this.sensorOnline;
    copy.tickCount = this.tickCount;
    return copy;
  }
}

export class DeviceItem {
  id: string = '';
  name: string = '';
  type: DeviceType = DeviceType.AC;
  isOn: boolean = false;
  powerWatt: number = 0;
  zone: string = '';
  gridX: number = 0;
  gridY: number = 0;

  constructor(
    id: string,
    name: string,
    type: DeviceType,
    isOn: boolean,
    powerWatt: number,
    zone: string,
    gridX: number,
    gridY: number
  ) {
    this.id = id;
    this.name = name;
    this.type = type;
    this.isOn = isOn;
    this.powerWatt = powerWatt;
    this.zone = zone;
    this.gridX = gridX;
    this.gridY = gridY;
  }

  clone(): DeviceItem {
    return new DeviceItem(
      this.id,
      this.name,
      this.type,
      this.isOn,
      this.powerWatt,
      this.zone,
      this.gridX,
      this.gridY
    );
  }
}

export class RobotModel {
  name: string = 'ROBO-X1 巡检单元';
  x: number = 1;
  y: number = 1;
  targetX: number = 1;
  targetY: number = 1;
  battery: number = 86.0;
  state: RobotState = RobotState.PATROLLING;
  path: GridPoint[] = [];
  patrolIndex: number = 0;

  clone(): RobotModel {
    let copy = new RobotModel();
    copy.name = this.name;
    copy.x = this.x;
    copy.y = this.y;
    copy.targetX = this.targetX;
    copy.targetY = this.targetY;
    copy.battery = this.battery;
    copy.state = this.state;
    copy.patrolIndex = this.patrolIndex;
    let clonedPath: GridPoint[] = [];
    for (let i = 0; i < this.path.length; i++) {
      clonedPath.push(this.path[i].clone());
    }
    copy.path = clonedPath;
    return copy;
  }
}

export class RuleCondition {
  metric: SensorMetric = SensorMetric.TEMPERATURE;
  op: CompareOp = CompareOp.GT;
  threshold: number = 30;

  constructor(metric: SensorMetric, op: CompareOp, threshold: number) {
    this.metric = metric;
    this.op = op;
    this.threshold = threshold;
  }

  clone(): RuleCondition {
    return new RuleCondition(this.metric, this.op, this.threshold);
  }
}

export class AutomationRule {
  id: string = '';
  name: string = '';
  enabled: boolean = true;
  logicOp: LogicOp = LogicOp.AND;
  conditions: RuleCondition[] = [];
  actions: ActionType[] = [];
  triggerCount: number = 0;
  lastTriggered: string = '尚未触发';

  constructor(
    id: string,
    name: string,
    enabled: boolean,
    logicOp: LogicOp,
    conditions: RuleCondition[],
    actions: ActionType[]
  ) {
    this.id = id;
    this.name = name;
    this.enabled = enabled;
    this.logicOp = logicOp;
    this.conditions = conditions;
    this.actions = actions;
  }

  clone(): AutomationRule {
    let clonedConds: RuleCondition[] = [];
    for (let i = 0; i < this.conditions.length; i++) {
      clonedConds.push(this.conditions[i].clone());
    }
    let clonedActs: ActionType[] = [];
    for (let i = 0; i < this.actions.length; i++) {
      clonedActs.push(this.actions[i]);
    }
    let copy = new AutomationRule(
      this.id,
      this.name,
      this.enabled,
      this.logicOp,
      clonedConds,
      clonedActs
    );
    copy.triggerCount = this.triggerCount;
    copy.lastTriggered = this.lastTriggered;
    return copy;
  }
}

export class ConflictReport {
  hasConflict: boolean = false;
  conflictType: string = '';
  ruleAName: string = '';
  ruleBName: string = '';
  detail: string = '';

  constructor(
    hasConflict: boolean,
    conflictType: string,
    ruleAName: string,
    ruleBName: string,
    detail: string
  ) {
    this.hasConflict = hasConflict;
    this.conflictType = conflictType;
    this.ruleAName = ruleAName;
    this.ruleBName = ruleBName;
    this.detail = detail;
  }
}

export class SystemLog {
  id: string = '';
  time: string = '';
  level: LogLevel = LogLevel.INFO;
  source: string = '';
  message: string = '';

  constructor(id: string, time: string, level: LogLevel, source: string, message: string) {
    this.id = id;
    this.time = time;
    this.level = level;
    this.source = source;
    this.message = message;
  }
}

export class MockTestCaseResult {
  caseId: string = '';
  category: TestCategory = TestCategory.NORMAL;
  title: string = '';
  inputDesc: string = '';
  expectedDesc: string = '';
  actualDesc: string = '';
  passed: boolean = false;

  constructor(
    caseId: string,
    category: TestCategory,
    title: string,
    inputDesc: string,
    expectedDesc: string,
    actualDesc: string,
    passed: boolean
  ) {
    this.caseId = caseId;
    this.category = category;
    this.title = title;
    this.inputDesc = inputDesc;
    this.expectedDesc = expectedDesc;
    this.actualDesc = actualDesc;
    this.passed = passed;
  }
}

export class SimSnapshot {
  telemetry: EnvTelemetry = new EnvTelemetry();
  devices: DeviceItem[] = [];
  robot: RobotModel = new RobotModel();
  rules: AutomationRule[] = [];
  logs: SystemLog[] = [];
  tempHistory: number[] = [];
  smokeHistory: number[] = [];
  savedAt: string = '';
}

/**
 * 文案映射工具函数（用于 UI 展示）
 */
export class ModelLabels {
  static getMetricName(metric: SensorMetric): string {
    switch (metric) {
      case SensorMetric.TEMPERATURE:
        return '实验室温度';
      case SensorMetric.HUMIDITY:
        return '环境湿度';
      case SensorMetric.SMOKE:
        return '烟雾浓度';
      case SensorMetric.LIGHT_LUX:
        return '光照强度';
      case SensorMetric.BATTERY:
        return '机器人电量';
      default:
        return '未知指标';
    }
  }

  static getMetricUnit(metric: SensorMetric): string {
    switch (metric) {
      case SensorMetric.TEMPERATURE:
        return '°C';
      case SensorMetric.HUMIDITY:
        return '%';
      case SensorMetric.SMOKE:
        return 'ppm';
      case SensorMetric.LIGHT_LUX:
        return 'lx';
      case SensorMetric.BATTERY:
        return '%';
      default:
        return '';
    }
  }

  static getActionName(action: ActionType): string {
    switch (action) {
      case ActionType.AC_ON:
        return '开启精密空调';
      case ActionType.AC_OFF:
        return '关闭精密空调';
      case ActionType.FAN_ON:
        return '开启强力排风';
      case ActionType.FAN_OFF:
        return '关闭强力排风';
      case ActionType.LIGHT_ON:
        return '开启实验照明';
      case ActionType.LIGHT_OFF:
        return '关闭实验照明';
      case ActionType.ALARM_ON:
        return '触发声光告警';
      case ActionType.ALARM_OFF:
        return '解除声光告警';
      case ActionType.ROBOT_RETURN_DOCK:
        return '机器人返航充电';
      case ActionType.ROBOT_START_PATROL:
        return '机器人恢复巡检';
      case ActionType.ROBOT_ESTOP:
        return '机器人紧急制动';
      default:
        return '未知动作';
    }
  }

  static getRobotStateName(state: RobotState): string {
    switch (state) {
      case RobotState.IDLE:
        return '待命监控';
      case RobotState.PATROLLING:
        return '自动巡检中';
      case RobotState.NAVIGATING:
        return '定点导航中';
      case RobotState.RETURNING:
        return '低电返航中';
      case RobotState.CHARGING:
        return '快速充电中';
      case RobotState.EMERGENCY_STOP:
        return '紧急制动';
      default:
        return '未知';
    }
  }
}