import { PathFinder } from '../engine/PathFinder';
import { RuleEngine } from '../engine/RuleEngine';
import { SimEngine } from '../engine/SimEngine';
import {
  ActionType,
  AutomationRule,
  CompareOp,
  DeviceType,
  GridPoint,
  LogicOp,
  MockTestCaseResult,
  RobotState,
  RuleCondition,
  SensorMetric,
  TestCategory
} from '../model/LabModels';

/**
 * Mock 故障打桩与三类自动化模块测试服务（正常 / 边界 / 异常）
 */
export class MockService {
  /**
   * 构造一条用于实时演示的冲突规则（与默认「温度 > 28 开启空调」区间重叠且动作互斥）
   */
  static buildConflictDemoRule(): AutomationRule {
    return new AutomationRule(
      '',
      '冲突测试: 高温关闭空调',
      true,
      LogicOp.AND,
      [new RuleCondition(SensorMetric.TEMPERATURE, CompareOp.GT, 25)],
      [ActionType.AC_OFF]
    );
  }

  /**
   * 构造一条合法的节能照明自定义规则
   */
  static buildValidEcoRule(): AutomationRule {
    return new AutomationRule(
      '',
      '强光自动节能关灯',
      true,
      LogicOp.AND,
      [new RuleCondition(SensorMetric.LIGHT_LUX, CompareOp.GTE, 600)],
      [ActionType.LIGHT_OFF]
    );
  }

  /**
   * 一键执行 6 项核心模块核验测试（覆盖正常、边界、异常三类工况）
   */
  static runAllVerificationTests(): MockTestCaseResult[] {
    let results: MockTestCaseResult[] = [];
    results.push(MockService.testNormalPathFinding());
    results.push(MockService.testNormalHighTempLinkage());
    results.push(MockService.testBoundaryExactThreshold());
    results.push(MockService.testBoundaryLowBatteryDock());
    results.push(MockService.testAbnormalRuleConflictIntercept());
    results.push(MockService.testAbnormalOfflineAndObstacle());
    return results;
  }

  // TC-01 [正常测试] A* 避障最短路径规划
  private static testNormalPathFinding(): MockTestCaseResult {
    let start = new GridPoint(1, 1);
    let goal = new GridPoint(8, 5);
    let path = PathFinder.findPath(start, goal);

    let hitObstacle = false;
    for (let i = 0; i < path.length; i++) {
      if (PathFinder.isObstacle(path[i].x, path[i].y)) {
        hitObstacle = true;
        break;
      }
    }
    let reachedGoal = path.length > 0 && path[path.length - 1].equals(goal);
    let passed = reachedGoal && !hitObstacle;

    return new MockTestCaseResult(
      'TC-01',
      TestCategory.NORMAL,
      'A* 网格避障路径规划',
      '起点 (1,1) -> 终点 (8,5)，中间含 8 个实验室障碍格',
      '生成无障碍最短路径并准确抵达 (8,5)',
      `规划步数=${path.length}，抵达终点=${reachedGoal}，碰撞障碍=${hitObstacle}`,
      passed
    );
  }

  // TC-02 [正常测试] 高温闭环联动响应
  private static testNormalHighTempLinkage(): MockTestCaseResult {
    let engine = new SimEngine();
    engine.injectScenario('HIGH_TEMP');
    let acOn = engine.isDeviceOn(DeviceType.AC);

    return new MockTestCaseResult(
      'TC-02',
      TestCategory.NORMAL,
      '高温环境自动制冷闭环',
      'Mock 注入实验室温度 = 34.5°C（高于 28°C 阈值）',
      '规则「高温自动制冷保护」触发，精密空调自动开启',
      `当前温度=${engine.telemetry.temperature}°C，精密空调状态=${acOn ? '已开启' : '未开启'}`,
      acOn
    );
  }

  // TC-03 [边界测试] 阈值临界点精确区分（> 与 >=）
  private static testBoundaryExactThreshold(): MockTestCaseResult {
    let engine = new SimEngine();
    engine.telemetry.temperature = 28.0; // 规则1为 > 28，边界处不应触发
    engine.telemetry.smoke = 45.0; // 规则3为 >= 45，边界处必须触发

    let tempRuleHit = RuleEngine.evaluateRule(engine.rules[0], engine.telemetry, engine.robot);
    let smokeRuleHit = RuleEngine.evaluateRule(engine.rules[2], engine.telemetry, engine.robot);
    let passed = (!tempRuleHit) && smokeRuleHit;

    return new MockTestCaseResult(
      'TC-03',
      TestCategory.BOUNDARY,
      '传感器阈值临界边界判定',
      '温度=28.0°C (规则 >28)，烟雾=45.0ppm (规则 >=45)',
      '温度规则不误触发(false)，烟雾规则精确触发(true)',
      `温度(>28)判定=${tempRuleHit}，烟雾(>=45)判定=${smokeRuleHit}`,
      passed
    );
  }

  // TC-04 [边界测试] 低电量临界返航判定
  private static testBoundaryLowBatteryDock(): MockTestCaseResult {
    let engine = new SimEngine();
    engine.robot.x = 6;
    engine.robot.y = 5;
    engine.robot.battery = 20.0; // 规则4为 <= 20，边界命中
    let hitAt20 = RuleEngine.evaluateRule(engine.rules[3], engine.telemetry, engine.robot);

    engine.robot.battery = 20.1; // 仅高 0.1%，不应命中
    let hitAt20Point1 = RuleEngine.evaluateRule(engine.rules[3], engine.telemetry, engine.robot);

    engine.injectScenario('LOW_BATTERY');
    let returning = engine.robot.state === RobotState.RETURNING &&
      engine.robot.targetX === PathFinder.DOCK_POINT.x &&
      engine.robot.targetY === PathFinder.DOCK_POINT.y;

    let passed = hitAt20 && !hitAt20Point1 && returning;

    return new MockTestCaseResult(
      'TC-04',
      TestCategory.BOUNDARY,
      '低电量临界触发与自动返航',
      '电量 20.0% / 20.1% 边界校验 + 16% 实况注入',
      '20.0% 命中、20.1% 不命中，机器人切换返航并指向 (0,0)',
      `20.0%=${hitAt20}，20.1%=${hitAt20Point1}，返航状态=${returning}`,
      passed
    );
  }

  // TC-05 [异常测试] 跨规则区间重叠与死循环冲突拦截
  private static testAbnormalRuleConflictIntercept(): MockTestCaseResult {
    let engine = new SimEngine();
    let beforeCount = engine.rules.length;
    let conflictRule = MockService.buildConflictDemoRule();
    let report = engine.addRule(conflictRule);
    let afterCount = engine.rules.length;

    let passed = report.hasConflict && (beforeCount === afterCount);

    return new MockTestCaseResult(
      'TC-05',
      TestCategory.ABNORMAL,
      '跨规则死循环/互斥冲突拦截',
      '在「温度>28开空调」生效时，强行注入「温度>25关空调」',
      '冲突检测算法拦截写入，返回冲突报告且规则总数不变',
      `拦截成功=${report.hasConflict}，类型=${report.conflictType}，规则数 ${beforeCount}->${afterCount}`,
      passed
    );
  }

  // TC-06 [异常测试] 传感器离线降级与非法障碍导航容错
  private static testAbnormalOfflineAndObstacle(): MockTestCaseResult {
    let engine = new SimEngine();
    engine.telemetry.temperature = 55.0; // 极端高温
    engine.injectScenario('SENSOR_OFFLINE'); // 模拟总线断连
    let envRuleHit = RuleEngine.evaluateRule(engine.rules[0], engine.telemetry, engine.robot);
    let navAccepted = engine.commandRobotTo(2, 2); // (2,2) 为光学实验台障碍物

    let passed = (!envRuleHit) && (!navAccepted);

    return new MockTestCaseResult(
      'TC-06',
      TestCategory.ABNORMAL,
      '传感器离线降级与障碍坐标容错',
      '传感器离线且温度=55°C；同时向障碍格 (2,2) 下发导航',
      '环境规则安全降级不触发(false)，障碍导航被拒绝(false)',
      `离线规则触发=${envRuleHit}，障碍导航受理=${navAccepted}`,
      passed
    );
  }
}