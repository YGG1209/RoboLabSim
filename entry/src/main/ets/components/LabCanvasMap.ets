import { AppColors, AppMetrics } from '../common/Theme';
import { PathFinder } from '../engine/PathFinder';
import { SimEngine } from '../engine/SimEngine';
import { DeviceType, ModelLabels, RobotState } from '../model/LabModels';

/**
 * 2D 实验室数字孪生交互态势图（Canvas 动态渲染 + 点击 A* 导航）
 */
@Component
export struct LabCanvasMap {
  engine: SimEngine | null = null;
  @Prop @Watch('onRenderTickChange') renderTick: number = 0;
  onCellTap: (gx: number, gy: number) => void = () => {};

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private isReady: boolean = false;
  private cellSize: number = 28;
  private offsetX: number = 8;
  private offsetY: number = 8;

  onRenderTickChange(): void {
    if (this.isReady) {
      this.drawScene();
    }
  }

  private drawRoundRect(
    ctx: CanvasRenderingContext2D,
    x: number,
    y: number,
    w: number,
    h: number,
    r: number
  ): void {
    let radius = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    ctx.moveTo(x + radius, y);
    ctx.lineTo(x + w - radius, y);
    ctx.quadraticCurveTo(x + w, y, x + w, y + radius);
    ctx.lineTo(x + w, y + h - radius);
    ctx.quadraticCurveTo(x + w, y + h, x + w - radius, y + h);
    ctx.lineTo(x + radius, y + h);
    ctx.quadraticCurveTo(x, y + h, x, y + h - radius);
    ctx.lineTo(x, y + radius);
    ctx.quadraticCurveTo(x, y, x + radius, y);
    ctx.closePath();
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

  private drawScene(): void {
    if (this.engine === null) {
      return;
    }
    let ctx = this.ctx;
    let w = ctx.width;
    let h = ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }

    let cols = AppMetrics.MAP_COLS;
    let rows = AppMetrics.MAP_ROWS;
    this.cellSize = Math.min((w - 16) / cols, (h - 16) / rows);
    let boardW = this.cellSize * cols;
    let boardH = this.cellSize * rows;
    this.offsetX = (w - boardW) / 2;
    this.offsetY = (h - boardH) / 2;

    // 1. 清空画布并绘制深空网格底板
    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = '#060E1D';
    this.drawRoundRect(ctx, this.offsetX - 4, this.offsetY - 4, boardW + 8, boardH + 8, 10);
    ctx.fill();

    // 2. 环境光效（主照明开启时渲染柔和中心光晕；告警开启时叠加脉冲红光）
    let lightOn = this.engine.isDeviceOn(DeviceType.LIGHT);
    if (lightOn) {
      let grad = ctx.createRadialGradient(
        w / 2,
        h / 2,
        10,
        w / 2,
        h / 2,
        Math.max(boardW, boardH) * 0.6
      );
      grad.addColorStop(0, 'rgba(0, 240, 255, 0.10)');
      grad.addColorStop(1, 'rgba(6, 14, 29, 0.0)');
      ctx.fillStyle = grad;
      ctx.fillRect(this.offsetX, this.offsetY, boardW, boardH);
    }

    let alarmOn = this.engine.isDeviceOn(DeviceType.ALARM_SIREN);
    if (alarmOn && (this.renderTick % 2 === 0)) {
      ctx.fillStyle = 'rgba(255, 46, 91, 0.16)';
      ctx.fillRect(this.offsetX, this.offsetY, boardW, boardH);
    }

    // 3. 科技网格线与坐标交叉点
    ctx.strokeStyle = 'rgba(56, 189, 248, 0.13)';
    ctx.lineWidth = 0.8;
    for (let c = 0; c <= cols; c++) {
      let x = this.offsetX + c * this.cellSize;
      ctx.beginPath();
      ctx.moveTo(x, this.offsetY);
      ctx.lineTo(x, this.offsetY + boardH);
      ctx.stroke();
    }
    for (let r = 0; r <= rows; r++) {
      let y = this.offsetY + r * this.cellSize;
      ctx.beginPath();
      ctx.moveTo(this.offsetX, y);
      ctx.lineTo(this.offsetX + boardW, y);
      ctx.stroke();
    }

    // 4. 自动巡检航点菱形微标
    ctx.fillStyle = 'rgba(0, 240, 255, 0.28)';
    for (let i = 0; i < PathFinder.PATROL_WAYPOINTS.length; i++) {
      let wp = PathFinder.PATROL_WAYPOINTS[i];
      let cx = this.offsetX + (wp.x + 0.5) * this.cellSize;
      let cy = this.offsetY + (wp.y + 0.5) * this.cellSize;
      ctx.beginPath();
      ctx.moveTo(cx, cy - 3.5);
      ctx.lineTo(cx + 3.5, cy);
      ctx.lineTo(cx, cy + 3.5);
      ctx.lineTo(cx - 3.5, cy);
      ctx.closePath();
      ctx.fill();
    }

    // 5. 充电桩底座 (0, 0)
    let dockX = this.offsetX + PathFinder.DOCK_POINT.x * this.cellSize;
    let dockY = this.offsetY + PathFinder.DOCK_POINT.y * this.cellSize;
    ctx.fillStyle = 'rgba(0, 230, 118, 0.18)';
    ctx.strokeStyle = AppColors.EMERALD;
    ctx.lineWidth = 1.2;
    this.drawRoundRect(ctx, dockX + 2, dockY + 2, this.cellSize - 4, this.cellSize - 4, 5);
    ctx.fill();
    ctx.stroke();
    ctx.fillStyle = AppColors.EMERALD;
    ctx.font = 'bold 8vp sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText('⚡桩', dockX + this.cellSize / 2, dockY + this.cellSize / 2);

    // 6. 实验室固定障碍物（光学台 / 算力柜 / 机械臂 / 试剂柜）
    for (let i = 0; i < PathFinder.OBSTACLES.length; i++) {
      let obs = PathFinder.OBSTACLES[i];
      let ox = this.offsetX + obs.x * this.cellSize;
      let oy = this.offsetY + obs.y * this.cellSize;

      ctx.fillStyle = '#152744';
      ctx.strokeStyle = '#2B4C7E';
      ctx.lineWidth = 1;
      this.drawRoundRect(ctx, ox + 2, oy + 2, this.cellSize - 4, this.cellSize - 4, 5);
      ctx.fill();
      ctx.stroke();

      // 顶部电光蓝装饰细线
      ctx.fillStyle = '#38BDF8';
      ctx.fillRect(ox + 5, oy + 3, this.cellSize - 10, 2);

      ctx.fillStyle = '#94A3B8';
      ctx.font = '7.5vp sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(obs.label, ox + this.cellSize / 2, oy + this.cellSize / 2 + 1);
    }

    // 7. 实验室智能设备节点（动态光环 / 旋转扇叶）
    for (let i = 0; i < this.engine.devices.length; i++) {
      let dev = this.engine.devices[i];
      let cx = this.offsetX + (dev.gridX + 0.5) * this.cellSize;
      let cy = this.offsetY + (dev.gridY + 0.5) * this.cellSize;

      let activeColor = AppColors.CYAN;
      let shortTag = 'DEV';
      if (dev.type === DeviceType.AC) {
        activeColor = '#38BDF8';
        shortTag = '空调';
      } else if (dev.type === DeviceType.EXHAUST_FAN) {
        activeColor = AppColors.EMERALD;
        shortTag = '排风';
      } else if (dev.type === DeviceType.LIGHT) {
        activeColor = AppColors.AMBER;
        shortTag = '照明';
      } else if (dev.type === DeviceType.ALARM_SIREN) {
        activeColor = AppColors.CRIMSON;
        shortTag = '告警';
      }

      if (dev.isOn) {
        let pulseR = this.cellSize * (0.45 + (this.renderTick % 3) * 0.08);
        ctx.beginPath();
        ctx.arc(cx, cy, pulseR, 0, Math.PI * 2);
        ctx.strokeStyle = activeColor;
        ctx.lineWidth = 1.2;
        ctx.stroke();
      }

      ctx.fillStyle = dev.isOn ? activeColor : '#1E293B';
      this.drawRoundRect(
        ctx,
        cx - this.cellSize * 0.36,
        cy - this.cellSize * 0.36,
        this.cellSize * 0.72,
        this.cellSize * 0.72,
        6
      );
      ctx.fill();

      // 排风机开启时绘制旋转三叶涡轮
      if (dev.type === DeviceType.EXHAUST_FAN && dev.isOn) {
        ctx.save();
        ctx.translate(cx, cy);
        ctx.rotate((this.renderTick * Math.PI) / 3);
        ctx.strokeStyle = '#050A14';
        ctx.lineWidth = 2;
        for (let b = 0; b < 3; b++) {
          ctx.rotate((Math.PI * 2) / 3);
          ctx.beginPath();
          ctx.moveTo(0, 0);
          ctx.lineTo(0, -this.cellSize * 0.25);
          ctx.stroke();
        }
        ctx.restore();
      } else {
        ctx.fillStyle = dev.isOn ? '#050A14' : '#64748B';
        ctx.font = 'bold 7.5vp sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.fillText(shortTag, cx, cy);
      }
    }

    // 8. A* 避障规划发光轨迹线与目标十字准星
    let robot = this.engine.robot;
    let roboColor = this.getRobotAccentColor(robot.state);
    if (robot.path.length > 0) {
      ctx.save();
      ctx.strokeStyle = roboColor;
      ctx.lineWidth = 2.2;
      ctx.shadowColor = roboColor;
      ctx.shadowBlur = 8;
      ctx.setLineDash([5, 4]);
      ctx.beginPath();
      let startCx = this.offsetX + (robot.x + 0.5) * this.cellSize;
      let startCy = this.offsetY + (robot.y + 0.5) * this.cellSize;
      ctx.moveTo(startCx, startCy);
      for (let i = 0; i < robot.path.length; i++) {
        let px = this.offsetX + (robot.path[i].x + 0.5) * this.cellSize;
        let py = this.offsetY + (robot.path[i].y + 0.5) * this.cellSize;
        ctx.lineTo(px, py);
      }
      ctx.stroke();
      ctx.setLineDash([]);
      ctx.restore();

      // 目标点十字锁定准星
      let lastPt = robot.path[robot.path.length - 1];
      let tx = this.offsetX + (lastPt.x + 0.5) * this.cellSize;
      let ty = this.offsetY + (lastPt.y + 0.5) * this.cellSize;
      ctx.strokeStyle = roboColor;
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      ctx.arc(tx, ty, this.cellSize * 0.28, 0, Math.PI * 2);
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(tx - 6, ty);
      ctx.lineTo(tx + 6, ty);
      ctx.moveTo(tx, ty - 6);
      ctx.lineTo(tx, ty + 6);
      ctx.stroke();
    }

    // 9. 巡检机器人本体 + 雷达扫描波纹 + 电量微环
    let rx = this.offsetX + (robot.x + 0.5) * this.cellSize;
    let ry = this.offsetY + (robot.y + 0.5) * this.cellSize;

    // 扩散雷达波纹
    let radarRadius = this.cellSize * (0.42 + (this.renderTick % 4) * 0.14);
    let radarAlpha = Math.max(0.12, 0.72 - (this.renderTick % 4) * 0.18);
    ctx.beginPath();
    ctx.arc(rx, ry, radarRadius, 0, Math.PI * 2);
    ctx.strokeStyle = `rgba(0, 240, 255, ${radarAlpha})`;
    ctx.lineWidth = 1.3;
    ctx.stroke();

    // 发光机器人外壳
    ctx.save();
    ctx.shadowColor = roboColor;
    ctx.shadowBlur = 12;
    ctx.beginPath();
    ctx.arc(rx, ry, this.cellSize * 0.38, 0, Math.PI * 2);
    ctx.fillStyle = '#0B162C';
    ctx.fill();
    ctx.lineWidth = 2.4;
    ctx.strokeStyle = roboColor;
    ctx.stroke();
    ctx.restore();

    // 机器人内核指示灯
    ctx.beginPath();
    ctx.arc(rx, ry, this.cellSize * 0.15, 0, Math.PI * 2);
    ctx.fillStyle = roboColor;
    ctx.fill();

    // 底部外框霓虹细边
    ctx.strokeStyle = alarmOn ? AppColors.CRIMSON : AppColors.CYAN_BORDER;
    ctx.lineWidth = alarmOn ? 1.8 : 1.0;
    this.drawRoundRect(ctx, this.offsetX - 4, this.offsetY - 4, boardW + 8, boardH + 8, 10);
    ctx.stroke();
  }

  private handleCanvasTap(x: number, y: number): void {
    let gx = Math.floor((x - this.offsetX) / this.cellSize);
    let gy = Math.floor((y - this.offsetY) / this.cellSize);
    if (PathFinder.isInside(gx, gy)) {
      this.onCellTap(gx, gy);
    }
  }

  build() {
    Column({ space: 8 }) {
      // 地图顶部状态栏
      Row() {
        Row({ space: 6 }) {
          Circle()
            .width(8)
            .height(8)
            .fill(this.engine !== null && this.engine.isDeviceOn(DeviceType.ALARM_SIREN)
              ? AppColors.CRIMSON
              : AppColors.CYAN)
          Text('2D 实验室数字孪生态势图')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
        }

        Blank()

        if (this.engine !== null) {
          Text(`${ModelLabels.getRobotStateName(this.engine.robot.state)} (${this.engine.robot.x},${this.engine.robot.y})`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getRobotAccentColor(this.engine.robot.state))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor('#111E36')
            .borderRadius(10)
            .border({ width: 1, color: AppColors.BORDER_SUBTLE })
        }
      }
      .width('100%')

      // 交互式 Canvas 地图
      Canvas(this.ctx)
        .width('100%')
        .height(225)
        .onReady(() => {
          this.isReady = true;
          this.drawScene();
        })
        .onClick((event: ClickEvent) => {
          this.handleCanvasTap(event.x, event.y);
        })

      // 底部交互引导图例
      Row({ space: 12 }) {
        Row({ space: 4 }) {
          Circle().width(6).height(6).fill(AppColors.CYAN)
          Text('点击地图空地指派 A* 避障导航')
            .fontSize(10.5)
            .fontColor(AppColors.TEXT_SECONDARY)
        }
        Blank()
        Row({ space: 4 }) {
          Circle().width(6).height(6).fill(AppColors.EMERALD)
          Text('⚡桩 (0,0)')
            .fontSize(10.5)
            .fontColor(AppColors.TEXT_MUTED)
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(AppColors.CARD_BG)
    .borderRadius(AppMetrics.RADIUS_LG)
    .border({
      width: 1,
      color: this.engine !== null && this.engine.isDeviceOn(DeviceType.ALARM_SIREN)
        ? AppColors.CRIMSON
        : AppColors.BORDER_SUBTLE
    })
    .shadow({
      radius: 14,
      color: '#33000000',
      offsetX: 0,
      offsetY: 4
    })
  }
}