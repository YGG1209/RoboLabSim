# RoboLab Sim — 智能机器人与实验室场景编排及闭环仿真系统

![HarmonyOS](https://img.shields.io/badge/HarmonyOS-API%2017%20(5.0.5)-0A59F7?style=flat-square)
![ArkTS](https://img.shields.io/badge/Language-ArkTS%20%2F%20ArkUI-00F0FF?style=flat-square)
![3D Engine](https://img.shields.io/badge/3D%20Twin-Offline%20Three.js%20WebGL-22C55E?style=flat-square)
![Storage](https://img.shields.io/badge/Persistence-ArkData%20Preferences-FFB300?style=flat-square)

> **《移动应用开发基础》期末大作业**
> - **选题方向**：主题三 — 智能场景规则编排与交互仿真系统
> - **完成方式**：独立完成
> - **GitHub 仓库**：[https://github.com/YGG1209/RoboLabSim](https://github.com/YGG1209/RoboLabSim)
> - **开发者账号**：`YGG1209`
> - **需求文档**：[《软件需求说明书》](./docs/软件需求说明书.md)

---

## 1. 项目介绍

**RoboLab Sim** 是一款基于 **HarmonyOS（Stage 模型 / API 17）** 开发的智能实验室数字孪生与多设备闭环仿真应用。系统融合了 **ArkUI 声明式深色仪表盘** 与 **本地离线 Three.js WebGL 写实 3D 视口**，构建了一套真实可交互的科研实验室场景：

- **写实 3D 空地协同流水线**：实现 **UR5 六轴工业机械臂（解析法逆运动学抓放）→ AMR 自主移动巡检车（A\* 避障转运）→ 碳纤维四旋翼无人机（起飞越障空投）→ 电动开合防爆储物柜** 的端到端自动化物流闭环。
- **物理环境与联动规则闭环**：内置物理步进仿真内核，实时演化温度、湿度、烟雾、光照与机器人电量；支持用户可视化编排 `IF (多条件 AND/OR) THEN (多动作)` 联动规则，并在保存前自动执行**跨规则区间重叠与死循环冲突拦截**。
- **全离线运行与本地持久化**：3D 渲染引擎（`three.min.js`）完整本地化打包至 `rawfile`，断网可运行；基于 `@kit.ArkData` Preferences 实现设备状态、规则配置、遥测历史与事件日志的落盘存储，应用彻底关闭重启后可完整恢复现场。

---

## 2. 系统整体架构

系统采用清晰的四层模块化架构设计，数据单向流动并与 3D/2D 视口双向同步：

```mermaid
graph TD
    subgraph UI["展示层 (ArkUI Pages & Components)"]
        Index["Index 主控框架 (4 Tab 导航 + 横屏全屏窗口控制)"]
        V3D["Lab3DViewport (离线 Three.js WebGL + JSBridge)"]
        V2D["LabCanvasMap (2D 网格 Canvas 态势图)"]
        Chart["TelemetryCharts (双通道实时示波器)"]
        RuleUI["RuleStudioPanel (可视化规则编排与冲突告警)"]
        MockUI["MockBenchPanel (工况故障注入与 6 项核验台)"]
    end

    subgraph Engine["核心引擎层 (Engine)"]
        Sim["SimEngine (物理闭环演化 + 空地协同状态机)"]
        AStar["PathFinder (10×7 障碍网格 A* 避障寻路)"]
        RuleEng["RuleEngine (多条件求值 + 区间重叠/死循环检测)"]
    end

    subgraph Service["服务与数据层 (Service & Model)"]
        Storage["StorageService (@kit.ArkData Preferences 持久化)"]
        Mock["MockService (正常/边界/异常自动化测试套件)"]
        Model["LabModels & Theme (强类型实体与视觉规范)"]
    end

    Index --> V3D & V2D & Chart & RuleUI & MockUI
    V3D <-->|JSBridge 双向通信| Sim
    V2D & RuleUI & MockUI --> Sim
    Sim --> AStar & RuleEng
    Index --> Storage
    MockUI --> Mock
    Sim & Storage & Mock --> Model
```

---

## 3. 核心功能说明

### 3.1 3D 写实数字孪生与 2D 态势双模视口
- **3D 写实洁净室仿真**：支持 **横屏全屏沉浸模式**、`全景 / 跟随 / 俯视` 三机位切换、**自由旋转与自由平移漫游**，以及 **Raycaster 射线拾取**（轻点 3D 地面任意空地直接指派 AMR 避障寻路）。
- **空地协同作业闭环**：AMR 自动导航至 UR5 工位 `(2,5)` → UR5 机械臂通过逆运动学夹爪抓取精密样品箱装车 → AMR 运抵无人机停机坪 `(3,3)` → 四旋翼无人机起飞抓货越过算力机柜，目标防爆柜电动顶盖自动滑开完成空投落架。
- **3D / 2D 一键无缝切换**：支持随时切换为轻量级 2D Canvas 雷达网格态势图，适配多种交互与预览场景。

### 3.2 闭环物理仿真与多设备联动控制
- 实时模拟实验室算力产热、空调制冷除湿、强力排风抽烟、照明调光与机器人充放电动态曲线，并同步渲染于双通道实时示波器。
- 支持仿真运行/暂停、`1x / 2x / 4x` 倍速调节、实时总功耗核算及四路执行终端（精密空调、强力排风、实验照明、声光告警）手动与自动双重控制。

### 3.3 可视化联动规则编排与冲突/死循环检测
- 支持自由创建、启停、删除多条件（`AND / OR`）组合联动规则。
- **核心防冲突算法（`RuleEngine.detectConflicts`）**：自动识别**单规则内部动作互斥**及**跨规则条件区间重叠导致的执行器震荡/死循环**（如在“温度 > 28°C 开空调”生效时拦截“温度 > 25°C 关空调”），第一时间阻断写入并弹出冲突诊断报告。

### 3.4 Mock 工况故障注入与三类自动化模块测试
- **一键故障注入**：支持高温骤升 `34.5°C`、浓烟突发 `78 ppm`（触发 3D 粒子浓烟 + 警灯红光扫射 + 排风 + 机器人急停）、低电量 `16%` 自动 A\* 返航快充、传感器总线离线安全降级及一键复位。
- **三类自动化核验套件（TC-01 ~ TC-06）**：内置覆盖 **正常测试、边界测试、异常测试** 共 6 项自动化校验，一键输出“输入 / 预期 / 实际 / PASS 状态”核验报告。

### 3.5 本地数据持久化与事件日志流
- 在 `EntryAbility.onCreate` 阶段初始化 `@kit.ArkData` Preferences 存储引擎，在仿真周期节点、规则变更及手动操作时自动序列化 `SimSnapshot` 快照落盘。
- 应用彻底关闭进程并重新启动后，自动恢复温湿度/烟雾状态、设备开关、自定义规则、机器人坐标与历史日志。

---

## 4. 运行截图展示

### 4.1 3D 写实横屏全屏仿真（UR5 机械臂 + AMR + 四旋翼无人机协同）
![横屏全屏 3D 仿真](./docs/images/02_3d_fullscreen.png)

### 4.2 核心功能模块界面
| 态势总控（3D 双模视口与 KPI 监控） | 2D 态势图、示波器与多设备控制 |
| :---: | :---: |
| ![态势总控 3D](./docs/images/01_dashboard_3d.png) | ![态势总控 2D](./docs/images/03_dashboard_2d.png) |

| 规则编排与死循环冲突拦截告警 | Mock 故障注入与三类自动化测试全绿 |
| :---: | :---: |
| ![规则冲突拦截](./docs/images/04_rules_conflict.png) | ![Mock 核验测试](./docs/images/05_mock_tests.png) |

| Preferences 本地持久化落盘与实时日志流 |
| :---: |
| <img src="./docs/images/06_logs_storage.png" width="46%" alt="日志与持久化存档" /> |

---

## 5. 实际运行录屏

- **横屏 3D 写实空地协同仿真演示视频（点击之后需要点击View raw;下载视频后即可观看）**：[点击查看 / 下载 `docs/demo_3d.mp4`](./docs/demo_3d.mp4)
- **完整业务闭环与重启持久化恢复演示视频（点击之后需要点击View raw;下载视频后即可观看）**：[点击查看 / 下载 `docs/demo_full.mp4`](./docs/demo_full.mp4)

<!-- 提示：在 GitHub 网页端编辑 README.md 时，直接将 mp4 文件拖入此位置，即可自动生成网页内嵌播放器 -->

---

## 6. 工程目录结构

```text
RoboLabSim/
├── README.md                                  # 项目说明主页
├── docs/
│   ├── 软件需求说明书.md                       # 需求分析与系统设计说明书
│   ├── demo_3d.mp4                            # 横屏 3D 协同仿真运行录屏
│   ├── demo_full.mp4                          # 全功能与持久化重启演示录屏
│   └── images/                                # 应用实机运行截图
└── entry/src/
    ├── main/
    │   ├── ets/
    │   │   ├── common/Theme.ets               # 深色视觉主题与布局规范
    │   │   ├── model/LabModels.ets            # 核心业务数据模型与枚举定义
    │   │   ├── engine/
    │   │   │   ├── PathFinder.ets             # 10×7 网格地图与 A* 避障寻路算法
    │   │   │   ├── RuleEngine.ets             # 多条件联动求值与冲突/死循环检测引擎
    │   │   │   └── SimEngine.ets              # 物理闭环仿真与空地协同调度核心
    │   │   ├── service/
    │   │   │   ├── StorageService.ets         # ArkData Preferences 本地持久化服务
    │   │   │   └── MockService.ets            # Mock 故障打桩与三类模块测试套件
    │   │   ├── components/
    │   │   │   ├── Lab3DViewport.ets          # 离线 Three.js 3D 视口与横屏全屏桥接组件
    │   │   │   ├── LabCanvasMap.ets           # 2D 数字孪生 Canvas 动态地图
    │   │   │   ├── TelemetryCharts.ets        # 双通道实时遥测波形图
    │   │   │   ├── DashboardWidgets.ets       # KPI 指标卡与设备控制磁贴
    │   │   │   ├── RuleStudioPanel.ets        # 可视化规则构建器与冲突告警面板
    │   │   │   └── MockBenchPanel.ets         # 工况故障注入与自动化测试报告台
    │   │   ├── entryability/EntryAbility.ets  # Ability 生命周期、存储初始化与深色沉浸栏
    │   │   └── pages/Index.ets                # 应用主入口、4 Tab 路由与状态总控
    │   └── resources/rawfile/
    │       ├── three.min.js                   # 离线 Three.js r128 渲染引擎
    │       └── lab3d.html                     # 写实 3D 实验室场景（UR5/AMR/UAV/防爆柜）
    └── test/
        └── LocalUnit.test.ets                 # 核心算法单元测试用例
```

---

## 7. 开发环境与运行方式

### 开发环境
- **IDE**：DevEco Studio（HarmonyOS 5.0.5 / API 17）
- **开发语言与框架**：ArkTS / ArkUI（Stage 模型）
- **3D 渲染**：离线 Three.js r128（WebGL / ArkWeb JSBridge）
- **运行设备**：DevEco Studio Local Emulator `Huawei_Phone`（`x86_64` / API 17）或 HarmonyOS 真机（`arm64-v8a`）

### 编译与运行步骤
1. 克隆本仓库至本地：
   ```bash
   git clone [https://github.com/YGG1209/RoboLabSim.git](https://github.com/YGG1209/RoboLabSim.git)
   ```
2. 使用 **DevEco Studio** 打开 `RoboLabSim` 工程目录，等待自动 Sync 完成（`entry/build-profile.json5` 已配置 `abiFilters: ["arm64-v8a", "x86_64"]`，同时兼容本地模拟器与真机）。
3. 打开顶部 **Device Manager**，启动 API 17 的 **Phone 本地模拟器**（或通过 USB 连接 HarmonyOS 真机）。
4. 点击顶部绿色 **▶ Run 'entry'** 按钮即可自动构建并安装运行。
   > **提示**：由于 DevEco 轻量级 Previewer 不支持 `ArkWeb` WebGL 渲染与完整文件系统落盘，**请在本地模拟器或真机中运行**以体验完整的 3D 写实协同仿真、横屏全屏漫游与 Preferences 持久化恢复；预览器中可点击右上角 `切 2D` 预览平面态势与其余业务页面。