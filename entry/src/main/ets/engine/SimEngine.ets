import {
  ActionType,
  AutomationRule,
  CompareOp,
  ConflictReport,
  DeviceItem,
  DeviceType,
  EnvTelemetry,
  GridPoint,
  LogLevel,
  LogicOp,
  ModelLabels,
  RobotModel,
  RobotState,
  RuleCondition,
  SensorMetric,
  SimSnapshot,
  SystemLog
} from '../model/LabModels';
import { PathFinder } from './PathFinder';
import { RuleEngine } from './RuleEngine';

/**
 * RoboLab Sim 物理闭环仿真与空地协同调度引擎
 */
export class SimEngine {
  static readonly UR5_PICKUP_POINT: GridPoint = new GridPoint(2, 5);
  static readonly DRONE_DROPOFF_POINT: GridPoint = new GridPoint(3, 3);

  telemetry: EnvTelemetry = new EnvTelemetry();
  devices: DeviceItem[] = [];
  robot: RobotModel = new RobotModel();
  rules: AutomationRule[] = [];
  logs: SystemLog[] = [];
  tempHistory: number[] = [];
  smokeHistory: number[] = [];

  // 空地协同配送状态机: IDLE | TO_UR5 | UR5_LOADING | TO_DRONE | DRONE_DELIVERING
  missionPhase: string = 'IDLE';
  missionTargetCabinet: number = 0; // 0 -> 1号防爆柜(7,3), 1 -> 2号防爆柜(7,4)
  missionAutoLoop: boolean = true;
  deliveredCount: number = 0;

  private logSeq: number = 1;
  private ruleSeq: number = 100;

  constructor() {
    this.initDefaultState();
  }

  initDefaultState(): void {
    this.telemetry = new EnvTelemetry();
    this.telemetry.temperature = 25.2;
    this.telemetry.humidity = 47.0;
    this.telemetry.smoke = 5.0;
    this.telemetry.lightLux = 480.0;
    this.telemetry.sensorOnline = true;
    this.telemetry.tickCount = 0;

    this.devices = [
      new DeviceItem('dev_ac', '精密恒温空调', DeviceType.AC, false, 1850, 'A区温控', 9, 0),
      new DeviceItem('dev_fan', '强力排风系统', DeviceType.EXHAUST_FAN, false, 420, 'B区通风', 9, 3),
      new DeviceItem('dev_light', '实验室主照明', DeviceType.LIGHT, true, 160, '全局照明', 4, 0),
      new DeviceItem('dev_alarm', '声光应急告警', DeviceType.ALARM_SIREN, false, 55, '安全监控', 0, 6)
    ];

    this.robot = new RobotModel();
    this.robot.x = 1;
    this.robot.y = 1;
    this.robot.targetX = 8;
    this.robot.targetY = 1;
    this.robot.battery = 88.0;
    this.robot.state = RobotState.PATROLLING;
    this.robot.patrolIndex = 1;
    this.robot.path = PathFinder.findPath(new GridPoint(1, 1), PathFinder.PATROL_WAYPOINTS[1]);

    this.missionPhase = 'IDLE';
    this.missionTargetCabinet = 0;
    this.missionAutoLoop = true;
    this.deliveredCount = 0;

    this.rules = [
      new AutomationRule(
        'rule_1',
        '高温自动制冷保护',
        true,
        LogicOp.AND,
        [new RuleCondition(SensorMetric.TEMPERATURE, CompareOp.GT, 28)],
        [ActionType.AC_ON]
      ),
      new AutomationRule(
        'rule_2',
        '低温节能停机',
        true,
        LogicOp.AND,
        [new RuleCondition(SensorMetric.TEMPERATURE, CompareOp.LT, 22)],
        [ActionType.AC_OFF]
      ),
      new AutomationRule(
        'rule_3',
        '浓烟与火情应急联动',
        true,
        LogicOp.OR,
        [
          new RuleCondition(SensorMetric.SMOKE, CompareOp.GTE, 45),
          new RuleCondition(SensorMetric.TEMPERATURE, CompareOp.GT, 38)
        ],
        [ActionType.FAN_ON, ActionType.ALARM_ON, ActionType.ROBOT_ESTOP]
      ),
      new AutomationRule(
        'rule_4',
        '低电量自动返航充电',
        true,
        LogicOp.AND,
        [new RuleCondition(SensorMetric.BATTERY, CompareOp.LTE, 20)],
        [ActionType.ROBOT_RETURN_DOCK]
      )
    ];

    this.tempHistory = [24.2, 24.4, 24.5, 24.7, 24.8, 25.0, 25.1, 25.2];
    this.smokeHistory = [4.0, 4.2, 4.5, 4.3, 4.8, 5.1, 4.9, 5.0];
    this.logs = [];
    this.appendLog(LogLevel.SUCCESS, '系统内核', 'RoboLab Sim 闭环仿真内核启动就绪，UR5/AMR/无人机协同调度在线。');
  }

  private formatNow(): string {
    let now = new Date();
    let h = now.getHours().toString().padStart(2, '0');
    let m = now.getMinutes().toString().padStart(2, '0');
    let s = now.getSeconds().toString().padStart(2, '0');
    return `${h}:${m}:${s}`;
  }

  private clamp(val: number, min: number, max: number): number {
    if (val < min) {
      return min;
    }
    if (val > max) {
      return max;
    }
    return val;
  }

  private round1(val: number): number {
    return Math.round(val * 10) / 10;
  }

  appendLog(level: LogLevel, source: string, message: string): void {
    let item = new SystemLog(`log_${this.logSeq++}`, this.formatNow(), level, source, message);
    this.logs.unshift(item);
    if (this.logs.length > 60) {
      this.logs.pop();
    }
  }

  getDeviceByType(type: DeviceType): DeviceItem | null {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].type === type) {
        return this.devices[i];
      }
    }
    return null;
  }

  isDeviceOn(type: DeviceType): boolean {
    let dev = this.getDeviceByType(type);
    return dev !== null && dev.isOn;
  }

  getTotalPowerWatt(): number {
    let total = 120;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].isOn) {
        total += this.devices[i].powerWatt;
      }
    }
    if (this.robot.state === RobotState.CHARGING) {
      total += 240;
    }
    if (this.missionPhase === 'UR5_LOADING') {
      total += 320;
    } else if (this.missionPhase === 'DRONE_DELIVERING') {
      total += 180;
    }
    return total;
  }

  toggleDevice(deviceId: string): boolean {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === deviceId) {
        this.devices[i].isOn = !this.devices[i].isOn;
        let stateText = this.devices[i].isOn ? '已开启' : '已关闭';
        this.appendLog(LogLevel.INFO, '手动控制', `${this.devices[i].name} ${stateText}`);
        return true;
      }
    }
    return false;
  }

  setDeviceState(type: DeviceType, isOn: boolean, source: string): boolean {
    let dev = this.getDeviceByType(type);
    if (dev === null) {
      return false;
    }
    if (dev.isOn === isOn) {
      return false;
    }
    dev.isOn = isOn;
    let level = (type === DeviceType.ALARM_SIREN && isOn) ? LogLevel.ERROR : LogLevel.RULE;
    this.appendLog(level, source, `${dev.name} -> ${isOn ? '启动' : '关闭'}`);
    return true;
  }

  private routeRobotForMission(target: GridPoint): boolean {
    if (this.robot.x === target.x && this.robot.y === target.y) {
      this.robot.targetX = target.x;
      this.robot.targetY = target.y;
      this.robot.path = [];
      this.robot.state = RobotState.IDLE;
      return true;
    }
    let path = PathFinder.findPath(new GridPoint(this.robot.x, this.robot.y), target);
    if (path.length === 0) {
      return false;
    }
    this.robot.targetX = target.x;
    this.robot.targetY = target.y;
    this.robot.path = path;
    this.robot.state = RobotState.NAVIGATING;
    return true;
  }

  /**
   * 启动空地协同闭环配送：AMR 前往 UR5 工位 -> 机械臂抓取装车 -> AMR 运抵无人机桌 -> 无人机空投进柜
   */
  startCoopMission(autoLoop: boolean = true): boolean {
    if (this.robot.battery <= 12) {
      this.appendLog(LogLevel.WARN, '协同调度', '机器人电量不足，请先充电后再启动空地协同配送。');
      return false;
    }
    if (this.robot.state === RobotState.EMERGENCY_STOP) {
      this.appendLog(LogLevel.WARN, '协同调度', '机器人处于紧急制动状态，已拒绝协同任务。');
      return false;
    }
    this.missionAutoLoop = autoLoop;
    let pickup = SimEngine.UR5_PICKUP_POINT;
    if (this.robot.x === pickup.x && this.robot.y === pickup.y) {
      this.robot.path = [];
      this.robot.state = RobotState.IDLE;
      this.missionPhase = 'UR5_LOADING';
      this.appendLog(LogLevel.SUCCESS, '协同调度', 'AMR 已在 UR5 工位 (2,5)，立即触发 UR5 抓取装车。');
      return true;
    }
    let ok = this.routeRobotForMission(pickup);
    if (ok) {
      this.missionPhase = 'TO_UR5';
      this.appendLog(LogLevel.SUCCESS, '协同调度', '启动空地协同配送：AMR 前往 UR5 机械臂工位 (2,5)。');
      return true;
    }
    return false;
  }

  stopCoopMission(): void {
    if (this.missionPhase !== 'IDLE') {
      this.missionPhase = 'IDLE';
      this.missionAutoLoop = false;
      this.appendLog(LogLevel.INFO, '协同调度', '已停止空地协同配送循环。');
    }
  }

  toggleCoopMission(): boolean {
    if (this.missionPhase === 'IDLE') {
      return this.startCoopMission(true);
    } else {
      this.stopCoopMission();
      this.commandRobotStartPatrol('协同调度');
      return false;
    }
  }

  /**
   * 由 3D 场景完成 UR5 装车或无人机空投后回调推进下一阶段
   */
  advanceMissionFrom3D(completedPhase: string): void {
    if (completedPhase === 'UR5_LOADING' && this.missionPhase === 'UR5_LOADING') {
      let dropoff = SimEngine.DRONE_DROPOFF_POINT;
      this.appendLog(LogLevel.SUCCESS, 'UR5 机械臂', '样品箱已抓取并放置至 AMR 货斗，出发前往无人机转运台 (3,3)。');
      if (this.robot.x === dropoff.x && this.robot.y === dropoff.y) {
        this.robot.path = [];
        this.robot.state = RobotState.IDLE;
        this.missionPhase = 'DRONE_DELIVERING';
      } else {
        this.routeRobotForMission(dropoff);
        this.missionPhase = 'TO_DRONE';
      }
    } else if (completedPhase === 'DRONE_DELIVERING' && this.missionPhase === 'DRONE_DELIVERING') {
      this.deliveredCount += 1;
      let cabName = this.missionTargetCabinet === 0 ? '1号防爆柜(7,3)' : '2号防爆柜(7,4)';
      this.appendLog(
        LogLevel.SUCCESS,
        '无人机配送',
        `样品箱已精准空投存入${cabName}（累计完成 ${this.deliveredCount} 单）`
      );
      this.missionTargetCabinet = (this.missionTargetCabinet + 1) % 2;

      if (this.missionAutoLoop && this.robot.battery > 22 && this.robot.state !== RobotState.EMERGENCY_STOP) {
        this.startCoopMission(true);
      } else {
        this.missionPhase = 'IDLE';
        this.commandRobotStartPatrol('协同调度');
      }
    }
  }

  /**
   * 指挥机器人使用 A* 避障算法前往目标网格（手动控制优先，自动退出当前协同任务）
   */
  commandRobotTo(targetX: number, targetY: number): boolean {
    if (!PathFinder.isWalkable(targetX, targetY)) {
      this.appendLog(LogLevel.WARN, 'A* 导航', `目标 (${targetX}, ${targetY}) 为障碍物或越界坐标，已拒绝导航。`);
      return false;
    }
    if (this.robot.battery <= 1) {
      this.appendLog(LogLevel.ERROR, 'A* 导航', '机器人电量耗尽，无法响应移动指令。');
      return false;
    }
    this.missionPhase = 'IDLE';
    if (this.robot.x === targetX && this.robot.y === targetY) {
      return true;
    }
    let path = PathFinder.findPath(new GridPoint(this.robot.x, this.robot.y), new GridPoint(targetX, targetY));
    if (path.length === 0) {
      this.appendLog(LogLevel.WARN, 'A* 导航', `无法规划到达 (${targetX}, ${targetY}) 的无障碍路径。`);
      return false;
    }
    this.robot.targetX = targetX;
    this.robot.targetY = targetY;
    this.robot.path = path;
    this.robot.state = RobotState.NAVIGATING;
    this.appendLog(LogLevel.INFO, 'A* 导航', `已规划避障路径至 (${targetX}, ${targetY})，共 ${path.length} 步。`);
    return true;
  }

  commandRobotReturnDock(source: string): void {
    this.missionPhase = 'IDLE';
    if (this.robot.state === RobotState.CHARGING) {
      return;
    }
    let dock = PathFinder.DOCK_POINT;
    if (this.robot.x === dock.x && this.robot.y === dock.y) {
      this.robot.state = RobotState.CHARGING;
      this.robot.path = [];
      this.appendLog(LogLevel.SUCCESS, source, '机器人已在充电桩，立即进入快充模式。');
      return;
    }
    if (this.robot.state === RobotState.RETURNING && this.robot.path.length > 0) {
      return;
    }
    let path = PathFinder.findPath(new GridPoint(this.robot.x, this.robot.y), dock);
    this.robot.targetX = dock.x;
    this.robot.targetY = dock.y;
    this.robot.path = path;
    this.robot.state = RobotState.RETURNING;
    this.appendLog(LogLevel.WARN, source, `触发返航充电，A* 规划返航路径 ${path.length} 步。`);
  }

  commandRobotStartPatrol(source: string): void {
    this.missionPhase = 'IDLE';
    if (this.robot.battery <= 5) {
      this.appendLog(LogLevel.WARN, source, '电量过低（≤5%），禁止启动巡检，请先充电。');
      return;
    }
    if (this.robot.state === RobotState.PATROLLING) {
      return;
    }
    let nextWp = PathFinder.PATROL_WAYPOINTS[this.robot.patrolIndex % PathFinder.PATROL_WAYPOINTS.length];
    this.robot.state = RobotState.PATROLLING;
    this.robot.targetX = nextWp.x;
    this.robot.targetY = nextWp.y;
    this.robot.path = PathFinder.findPath(new GridPoint(this.robot.x, this.robot.y), nextWp);
    this.appendLog(LogLevel.SUCCESS, source, '机器人恢复全实验室自动巡检。');
  }

  commandRobotEmergencyStop(source: string): void {
    this.missionPhase = 'IDLE';
    if (this.robot.state === RobotState.EMERGENCY_STOP) {
      return;
    }
    this.robot.state = RobotState.EMERGENCY_STOP;
    this.robot.path = [];
    this.appendLog(LogLevel.ERROR, source, '执行机器人紧急制动（E-STOP），所有运动已锁定。');
  }

  addRule(rule: AutomationRule): ConflictReport {
    let report = RuleEngine.detectConflicts(rule, this.rules);
    if (report.hasConflict) {
      this.appendLog(LogLevel.ERROR, '冲突检测', `拦截规则「${rule.name}」：${report.detail}`);
      return report;
    }
    let cloned = rule.clone();
    if (cloned.id.length === 0) {
      cloned.id = `rule_${this.ruleSeq++}`;
    }
    this.rules.unshift(cloned);
    this.appendLog(LogLevel.SUCCESS, '规则编排', `新规则「${cloned.name}」通过冲突检测并已上线。`);
    return report;
  }

  toggleRule(ruleId: string): ConflictReport {
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id === ruleId) {
        let target = this.rules[i];
        if (!target.enabled) {
          let testCopy = target.clone();
          testCopy.enabled = true;
          let report = RuleEngine.detectConflicts(testCopy, this.rules);
          if (report.hasConflict) {
            this.appendLog(LogLevel.ERROR, '冲突检测', `无法启用「${target.name}」：${report.detail}`);
            return report;
          }
          target.enabled = true;
          this.appendLog(LogLevel.INFO, '规则编排', `已启用规则「${target.name}」`);
          return report;
        } else {
          target.enabled = false;
          this.appendLog(LogLevel.INFO, '规则编排', `已暂停规则「${target.name}」`);
          return new ConflictReport(false, '', '', '', '已暂停规则');
        }
      }
    }
    return new ConflictReport(true, '规则不存在', '-', '-', '未找到指定规则 ID');
  }

  deleteRule(ruleId: string): boolean {
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id === ruleId) {
        let name = this.rules[i].name;
        this.rules.splice(i, 1);
        this.appendLog(LogLevel.WARN, '规则编排', `已删除规则「${name}」`);
        return true;
      }
    }
    return false;
  }

  step(): void {
    this.telemetry.tickCount += 1;

    if (this.telemetry.sensorOnline) {
      let acOn = this.isDeviceOn(DeviceType.AC);
      let fanOn = this.isDeviceOn(DeviceType.EXHAUST_FAN);
      let lightOn = this.isDeviceOn(DeviceType.LIGHT);

      let tempDelta = 0.28 + (this.telemetry.temperature < 26.5 ? 0.12 : 0.0);
      if (acOn) {
        tempDelta -= 1.05;
      }
      if (fanOn) {
        tempDelta -= 0.25;
      }
      this.telemetry.temperature = this.round1(this.clamp(this.telemetry.temperature + tempDelta, 12.0, 65.0));

      let smokeDelta = -0.35;
      if (fanOn) {
        smokeDelta -= 4.8;
      }
      this.telemetry.smoke = this.round1(this.clamp(this.telemetry.smoke + smokeDelta, 2.0, 120.0));

      let humDelta = acOn ? -0.55 : (this.telemetry.humidity < 52 ? 0.25 : -0.1);
      this.telemetry.humidity = this.round1(this.clamp(this.telemetry.humidity + humDelta, 20.0, 90.0));

      let targetLux = lightOn ? 680.0 : 120.0;
      let luxDiff = targetLux - this.telemetry.lightLux;
      this.telemetry.lightLux = this.round1(this.telemetry.lightLux + luxDiff * 0.35);
    }

    this.stepRobot();
    this.stepRules();

    this.tempHistory.push(this.telemetry.temperature);
    if (this.tempHistory.length > 20) {
      this.tempHistory.shift();
    }
    this.smokeHistory.push(this.telemetry.smoke);
    if (this.smokeHistory.length > 20) {
      this.smokeHistory.shift();
    }
  }

  private stepRobot(): void {
    if (this.robot.state === RobotState.CHARGING) {
      this.robot.battery = this.round1(this.clamp(this.robot.battery + 6.5, 0, 100));
      if (this.robot.battery >= 98) {
        this.robot.battery = 100;
        if (this.missionAutoLoop) {
          this.startCoopMission(true);
        } else {
          this.commandRobotStartPatrol('能源管理');
        }
      }
      return;
    }

    if (this.robot.state === RobotState.EMERGENCY_STOP) {
      this.robot.battery = this.round1(this.clamp(this.robot.battery - 0.05, 0, 100));
      return;
    }

    if (this.robot.state === RobotState.IDLE) {
      this.robot.battery = this.round1(this.clamp(this.robot.battery - 0.12, 0, 100));
      return;
    }

    if (this.robot.battery <= 0.5) {
      this.robot.battery = 0;
      this.commandRobotEmergencyStop('能源保护');
      return;
    }

    if (this.robot.path.length > 0) {
      let nextStep = this.robot.path.shift();
      if (nextStep !== undefined) {
        this.robot.x = nextStep.x;
        this.robot.y = nextStep.y;
      }
      this.robot.battery = this.round1(this.clamp(this.robot.battery - 0.7, 0, 100));
    }

    if (this.robot.path.length === 0) {
      if (this.robot.state === RobotState.RETURNING) {
        if (this.robot.x === PathFinder.DOCK_POINT.x && this.robot.y === PathFinder.DOCK_POINT.y) {
          this.robot.state = RobotState.CHARGING;
          this.appendLog(LogLevel.SUCCESS, '能源管理', '机器人已对接充电桩 (0,0)，开始快速充电。');
        } else {
          this.robot.path = PathFinder.findPath(new GridPoint(this.robot.x, this.robot.y), PathFinder.DOCK_POINT);
        }
      } else if (this.robot.state === RobotState.NAVIGATING) {
        this.robot.state = RobotState.IDLE;
        let pickup = SimEngine.UR5_PICKUP_POINT;
        let dropoff = SimEngine.DRONE_DROPOFF_POINT;

        if (this.missionPhase === 'TO_UR5' && this.robot.x === pickup.x && this.robot.y === pickup.y) {
          this.missionPhase = 'UR5_LOADING';
          this.appendLog(LogLevel.INFO, '协同调度', 'AMR 抵达 UR5 工位 (2,5)，机械臂开始逆运动学抓取装车。');
        } else if (this.missionPhase === 'TO_DRONE' && this.robot.x === dropoff.x && this.robot.y === dropoff.y) {
          this.missionPhase = 'DRONE_DELIVERING';
          this.appendLog(LogLevel.INFO, '协同调度', 'AMR 抵达无人机转运台 (3,3)，四旋翼无人机起飞取货。');
        } else {
          this.appendLog(LogLevel.SUCCESS, 'A* 导航', `机器人已抵达指定坐标 (${this.robot.x}, ${this.robot.y})。`);
        }
      } else if (this.robot.state === RobotState.PATROLLING) {
        this.robot.patrolIndex = (this.robot.patrolIndex + 1) % PathFinder.PATROL_WAYPOINTS.length;
        let nextWp = PathFinder.PATROL_WAYPOINTS[this.robot.patrolIndex];
        this.robot.targetX = nextWp.x;
        this.robot.targetY = nextWp.y;
        this.robot.path = PathFinder.findPath(new GridPoint(this.robot.x, this.robot.y), nextWp);
      }
    }
  }

  private stepRules(): void {
    for (let i = 0; i < this.rules.length; i++) {
      let rule = this.rules[i];
      if (!rule.enabled) {
        continue;
      }
      let matched = RuleEngine.evaluateRule(rule, this.telemetry, this.robot);
      if (matched) {
        let anyEffect = false;
        for (let j = 0; j < rule.actions.length; j++) {
          let changed = this.executeAction(rule.actions[j], `规则:${rule.name}`);
          if (changed) {
            anyEffect = true;
          }
        }
        if (anyEffect) {
          rule.triggerCount += 1;
          rule.lastTriggered = this.formatNow();
        }
      }
    }
  }

  private executeAction(action: ActionType, source: string): boolean {
    switch (action) {
      case ActionType.AC_ON:
        return this.setDeviceState(DeviceType.AC, true, source);
      case ActionType.AC_OFF:
        return this.setDeviceState(DeviceType.AC, false, source);
      case ActionType.FAN_ON:
        return this.setDeviceState(DeviceType.EXHAUST_FAN, true, source);
      case ActionType.FAN_OFF:
        return this.setDeviceState(DeviceType.EXHAUST_FAN, false, source);
      case ActionType.LIGHT_ON:
        return this.setDeviceState(DeviceType.LIGHT, true, source);
      case ActionType.LIGHT_OFF:
        return this.setDeviceState(DeviceType.LIGHT, false, source);
      case ActionType.ALARM_ON:
        return this.setDeviceState(DeviceType.ALARM_SIREN, true, source);
      case ActionType.ALARM_OFF:
        return this.setDeviceState(DeviceType.ALARM_SIREN, false, source);
      case ActionType.ROBOT_RETURN_DOCK:
        if (this.robot.state !== RobotState.RETURNING && this.robot.state !== RobotState.CHARGING) {
          this.commandRobotReturnDock(source);
          return true;
        }
        return false;
      case ActionType.ROBOT_START_PATROL:
        if (this.robot.state !== RobotState.PATROLLING && this.robot.battery > 5) {
          this.commandRobotStartPatrol(source);
          return true;
        }
        return false;
      case ActionType.ROBOT_ESTOP:
        if (this.robot.state !== RobotState.EMERGENCY_STOP) {
          this.commandRobotEmergencyStop(source);
          return true;
        }
        return false;
      default:
        return false;
    }
  }

  injectScenario(scenarioCode: string): string {
    if (scenarioCode === 'HIGH_TEMP') {
      this.telemetry.sensorOnline = true;
      this.telemetry.temperature = 34.5;
      this.appendLog(LogLevel.WARN, 'Mock 注入', '注入高温工况：实验室温度骤升至 34.5°C');
      this.stepRules();
      return '已注入高温 34.5°C 工况';
    } else if (scenarioCode === 'HEAVY_SMOKE') {
      this.telemetry.sensorOnline = true;
      this.telemetry.smoke = 78.0;
      this.appendLog(LogLevel.ERROR, 'Mock 注入', '注入火情浓烟工况：烟雾浓度飙升至 78.0 ppm！');
      this.stepRules();
      return '已注入浓烟 78.0 ppm 告警工况';
    } else if (scenarioCode === 'LOW_BATTERY') {
      this.robot.battery = 16.0;
      this.appendLog(LogLevel.WARN, 'Mock 注入', '注入低电量工况：机器人电量跌至 16%');
      this.stepRules();
      return '已注入低电量 16% 返航工况';
    } else if (scenarioCode === 'SENSOR_OFFLINE') {
      this.telemetry.sensorOnline = false;
      this.appendLog(LogLevel.ERROR, 'Mock 注入', '模拟环境传感器总线断连！环境类自动化规则已自动安全降级。');
      return '已注入传感器离线异常';
    } else if (scenarioCode === 'RECOVER_NORMAL') {
      this.telemetry.sensorOnline = true;
      this.telemetry.temperature = 25.0;
      this.telemetry.smoke = 5.0;
      this.telemetry.humidity = 48.0;
      this.setDeviceState(DeviceType.ALARM_SIREN, false, '故障恢复');
      this.setDeviceState(DeviceType.EXHAUST_FAN, false, '故障恢复');
      this.robot.battery = 85.0;
      this.startCoopMission(true);
      this.appendLog(LogLevel.SUCCESS, 'Mock 注入', '所有传感器与告警已恢复，重启空地协同配送。');
      return '已一键恢复安全工况并重启协同配送';
    }
    return '未知工况代码';
  }

  exportSnapshot(): SimSnapshot {
    let snap = new SimSnapshot();
    snap.telemetry = this.telemetry.clone();
    snap.robot = this.robot.clone();

    let devs: DeviceItem[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      devs.push(this.devices[i].clone());
    }
    snap.devices = devs;

    let rs: AutomationRule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      rs.push(this.rules[i].clone());
    }
    snap.rules = rs;

    let ls: SystemLog[] = [];
    let maxLogs = Math.min(this.logs.length, 25);
    for (let i = 0; i < maxLogs; i++) {
      let item = this.logs[i];
      ls.push(new SystemLog(item.id, item.time, item.level, item.source, item.message));
    }
    snap.logs = ls;

    snap.tempHistory = this.tempHistory.slice();
    snap.smokeHistory = this.smokeHistory.slice();
    snap.savedAt = this.formatNow();
    return snap;
  }

  importSnapshot(snap: SimSnapshot): void {
    if (snap.telemetry !== undefined && snap.telemetry !== null) {
      let t = new EnvTelemetry();
      t.temperature = snap.telemetry.temperature;
      t.humidity = snap.telemetry.humidity;
      t.smoke = snap.telemetry.smoke;
      t.lightLux = snap.telemetry.lightLux;
      t.sensorOnline = snap.telemetry.sensorOnline;
      t.tickCount = snap.telemetry.tickCount;
      this.telemetry = t;
    }

    if (snap.devices !== undefined && snap.devices.length > 0) {
      let devs: DeviceItem[] = [];
      for (let i = 0; i < snap.devices.length; i++) {
        let d = snap.devices[i];
        devs.push(new DeviceItem(d.id, d.name, d.type, d.isOn, d.powerWatt, d.zone, d.gridX, d.gridY));
      }
      this.devices = devs;
    }

    if (snap.robot !== undefined && snap.robot !== null) {
      let r = new RobotModel();
      r.name = snap.robot.name;
      r.x = snap.robot.x;
      r.y = snap.robot.y;
      r.targetX = snap.robot.targetX;
      r.targetY = snap.robot.targetY;
      r.battery = snap.robot.battery;
      r.state = snap.robot.state;
      r.patrolIndex = snap.robot.patrolIndex;
      let restoredPath: GridPoint[] = [];
      if (snap.robot.path !== undefined) {
        for (let i = 0; i < snap.robot.path.length; i++) {
          restoredPath.push(new GridPoint(snap.robot.path[i].x, snap.robot.path[i].y));
        }
      }
      r.path = restoredPath;
      this.robot = r;
    }

    if (snap.rules !== undefined && snap.rules.length > 0) {
      let rs: AutomationRule[] = [];
      for (let i = 0; i < snap.rules.length; i++) {
        let item = snap.rules[i];
        let conds: RuleCondition[] = [];
        for (let j = 0; j < item.conditions.length; j++) {
          conds.push(new RuleCondition(item.conditions[j].metric, item.conditions[j].op, item.conditions[j].threshold));
        }
        let acts: ActionType[] = [];
        for (let j = 0; j < item.actions.length; j++) {
          acts.push(item.actions[j]);
        }
        let rule = new AutomationRule(item.id, item.name, item.enabled, item.logicOp, conds, acts);
        rule.triggerCount = item.triggerCount;
        rule.lastTriggered = item.lastTriggered;
        rs.push(rule);
      }
      this.rules = rs;
    }

    if (snap.logs !== undefined && snap.logs.length > 0) {
      let ls: SystemLog[] = [];
      for (let i = 0; i < snap.logs.length; i++) {
        let item = snap.logs[i];
        ls.push(new SystemLog(item.id, item.time, item.level, item.source, item.message));
      }
      this.logs = ls;
    }

    if (snap.tempHistory !== undefined && snap.tempHistory.length > 0) {
      this.tempHistory = snap.tempHistory.slice();
    }
    if (snap.smokeHistory !== undefined && snap.smokeHistory.length > 0) {
      this.smokeHistory = snap.smokeHistory.slice();
    }

    this.appendLog(LogLevel.SUCCESS, '数据持久化', `已成功从本地恢复上次会话快照（保存于 ${snap.savedAt}）。`);
  }

  getRuleSummary(rule: AutomationRule): string {
    let condParts: string[] = [];
    for (let i = 0; i < rule.conditions.length; i++) {
      let c = rule.conditions[i];
      condParts.push(`${ModelLabels.getMetricName(c.metric)} ${c.op} ${c.threshold}${ModelLabels.getMetricUnit(c.metric)}`);
    }
    let joiner = rule.logicOp === LogicOp.AND ? ' 且 ' : ' 或 ';
    return condParts.join(joiner);
  }
}