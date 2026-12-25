import { AppColors, AppMetrics } from '../common/Theme';
import { SimEngine } from '../engine/SimEngine';

/**
 * 双通道霓虹遥测实时波形图（温度 °C & 烟雾 ppm）
 */
@Component
export struct TelemetryCharts {
  engine: SimEngine | null = null;
  @Prop @Watch('onRenderTickChange') renderTick: number = 0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private isReady: boolean = false;

  onRenderTickChange(): void {
    if (this.isReady) {
      this.drawChart();
    }
  }

  private drawChart(): void {
    if (this.engine === null) {
      return;
    }
    let ctx = this.ctx;
    let w = ctx.width;
    let h = ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }

    ctx.clearRect(0, 0, w, h);

    let padL = 28;
    let padR = 10;
    let padT = 12;
    let padB = 16;
    let plotW = w - padL - padR;
    let plotH = h - padT - padB;

    // 1. 深色示波器底板与水平刻度参考线
    ctx.fillStyle = '#071020';
    ctx.fillRect(padL, padT, plotW, plotH);

    ctx.strokeStyle = 'rgba(148, 163, 184, 0.12)';
    ctx.lineWidth = 0.8;
    for (let i = 0; i <= 4; i++) {
      let y = padT + (plotH * i) / 4;
      ctx.beginPath();
      ctx.moveTo(padL, y);
      ctx.lineTo(padL + plotW, y);
      ctx.stroke();
    }

    // 左侧温度刻度标尺（15°C ~ 50°C）
    ctx.fillStyle = AppColors.TEXT_MUTED;
    ctx.font = '8vp sans-serif';
    ctx.textAlign = 'right';
    ctx.textBaseline = 'middle';
    ctx.fillText('50°', padL - 4, padT + 2);
    ctx.fillText('32°', padL - 4, padT + plotH / 2);
    ctx.fillText('15°', padL - 4, padT + plotH - 2);

    // 2. 28°C 高温警戒虚线
    let tempWarnRatio = (28 - 15) / (50 - 15);
    let tempWarnY = padT + plotH * (1 - tempWarnRatio);
    ctx.save();
    ctx.setLineDash([4, 4]);
    ctx.strokeStyle = 'rgba(0, 240, 255, 0.35)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(padL, tempWarnY);
    ctx.lineTo(padL + plotW, tempWarnY);
    ctx.stroke();
    ctx.restore();

    // 3. 温度实时曲线 + 渐变面积填充
    let temps = this.engine.tempHistory;
    if (temps.length >= 2) {
      let stepX = plotW / Math.max(19, temps.length - 1);
      ctx.beginPath();
      for (let i = 0; i < temps.length; i++) {
        let ratio = Math.max(0, Math.min(1, (temps[i] - 15) / 35));
        let px = padL + i * stepX;
        let py = padT + plotH * (1 - ratio);
        if (i === 0) {
          ctx.moveTo(px, py);
        } else {
          ctx.lineTo(px, py);
        }
      }
      ctx.save();
      ctx.strokeStyle = AppColors.CYAN;
      ctx.lineWidth = 2;
      ctx.shadowColor = AppColors.CYAN;
      ctx.shadowBlur = 6;
      ctx.stroke();
      ctx.restore();

      // 曲线下方半透明青色渐变
      let lastIdx = temps.length - 1;
      let lastX = padL + lastIdx * stepX;
      ctx.lineTo(lastX, padT + plotH);
      ctx.lineTo(padL, padT + plotH);
      ctx.closePath();
      let areaGrad = ctx.createLinearGradient(0, padT, 0, padT + plotH);
      areaGrad.addColorStop(0, 'rgba(0, 240, 255, 0.24)');
      areaGrad.addColorStop(1, 'rgba(0, 240, 255, 0.01)');
      ctx.fillStyle = areaGrad;
      ctx.fill();

      // 末端实时脉冲发光点
      let lastRatio = Math.max(0, Math.min(1, (temps[lastIdx] - 15) / 35));
      let lastY = padT + plotH * (1 - lastRatio);
      ctx.beginPath();
      ctx.arc(lastX, lastY, 3.2, 0, Math.PI * 2);
      ctx.fillStyle = AppColors.CYAN;
      ctx.fill();
    }

    // 4. 烟雾浓度实时曲线（0 ~ 100 ppm，高浓度自动切绯红）
    let smokes = this.engine.smokeHistory;
    if (smokes.length >= 2) {
      let stepX = plotW / Math.max(19, smokes.length - 1);
      let isHighSmoke = this.engine.telemetry.smoke >= 45;
      let smokeColor = isHighSmoke ? AppColors.CRIMSON : AppColors.AMBER;

      ctx.beginPath();
      for (let i = 0; i < smokes.length; i++) {
        let ratio = Math.max(0, Math.min(1, smokes[i] / 100));
        let px = padL + i * stepX;
        let py = padT + plotH * (1 - ratio);
        if (i === 0) {
          ctx.moveTo(px, py);
        } else {
          ctx.lineTo(px, py);
        }
      }
      ctx.save();
      ctx.strokeStyle = smokeColor;
      ctx.lineWidth = 1.8;
      ctx.shadowColor = smokeColor;
      ctx.shadowBlur = 5;
      ctx.stroke();
      ctx.restore();

      let lastIdx = smokes.length - 1;
      let lastX = padL + lastIdx * stepX;
      let lastRatio = Math.max(0, Math.min(1, smokes[lastIdx] / 100));
      let lastY = padT + plotH * (1 - lastRatio);
      ctx.beginPath();
      ctx.arc(lastX, lastY, 2.8, 0, Math.PI * 2);
      ctx.fillStyle = smokeColor;
      ctx.fill();
    }

    // 5. 传感器离线时的科幻遮罩提示
    if (!this.engine.telemetry.sensorOnline) {
      ctx.fillStyle = 'rgba(255, 46, 91, 0.18)';
      ctx.fillRect(padL, padT, plotW, plotH);
      ctx.fillStyle = AppColors.CRIMSON;
      ctx.font = 'bold 11vp sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText('⚠ SIGNAL LOST // 传感器总线离线', padL + plotW / 2, padT + plotH / 2);
    }
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Text('实时遥测示波器')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)

        Blank()

        Row({ space: 10 }) {
          Row({ space: 4 }) {
            Circle().width(6).height(6).fill(AppColors.CYAN)
            Text('温度 °C').fontSize(10).fontColor(AppColors.TEXT_SECONDARY)
          }
          Row({ space: 4 }) {
            Circle().width(6).height(6).fill(AppColors.AMBER)
            Text('烟雾 ppm').fontSize(10).fontColor(AppColors.TEXT_SECONDARY)
          }
          Text(this.engine !== null && this.engine.telemetry.sensorOnline ? 'BUS OK' : 'OFFLINE')
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.engine !== null && this.engine.telemetry.sensorOnline
              ? AppColors.EMERALD
              : AppColors.CRIMSON)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(this.engine !== null && this.engine.telemetry.sensorOnline
              ? AppColors.EMERALD_SOFT
              : AppColors.CRIMSON_SOFT)
            .borderRadius(6)
        }
      }
      .width('100%')

      Canvas(this.ctx)
        .width('100%')
        .height(115)
        .onReady(() => {
          this.isReady = true;
          this.drawChart();
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(AppColors.CARD_BG)
    .borderRadius(AppMetrics.RADIUS_MD)
    .border({ width: 1, color: AppColors.BORDER_SUBTLE })
  }
}