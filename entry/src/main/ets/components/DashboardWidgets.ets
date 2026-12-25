import { AppColors, AppMetrics } from '../common/Theme';
import { DeviceItem, DeviceType } from '../model/LabModels';

/**
 * 赛博风格传感器核心指标卡片
 */
@Component
export struct KpiMetricCard {
  @Prop title: string = '';
  @Prop valueText: string = '0';
  @Prop unit: string = '';
  @Prop accentColor: string = AppColors.CYAN;
  @Prop progressValue: number = 50;
  @Prop badgeText: string = '正常';

  build() {
    Column({ space: 6 }) {
      Row() {
        Text(this.title)
          .fontSize(11)
          .fontColor(AppColors.TEXT_SECONDARY)
        Blank()
        Text(this.badgeText)
          .fontSize(9.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#13233F')
          .borderRadius(6)
      }
      .width('100%')

      Row({ space: 3 }) {
        Text(this.valueText)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Text(this.unit)
          .fontSize(11)
          .fontColor(AppColors.TEXT_MUTED)
          .margin({ bottom: 2 })
      }
      .alignItems(VerticalAlign.Bottom)
      .width('100%')

      Progress({ value: Math.max(0, Math.min(100, this.progressValue)), total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(4)
        .color(this.accentColor)
        .backgroundColor('#1A2C4A')
    }
    .layoutWeight(1)
    .padding(11)
    .backgroundColor(AppColors.CARD_BG)
    .borderRadius(AppMetrics.RADIUS_MD)
    .border({ width: 1, color: AppColors.BORDER_SUBTLE })
  }
}

/**
 * 智能设备发光控制磁贴
 */
@Component
export struct DeviceControlTile {
  @Prop deviceName: string = '';
  @Prop deviceZone: string = '';
  @Prop deviceType: DeviceType = DeviceType.AC;
  @Prop isOn: boolean = false;
  @Prop powerWatt: number = 0;
  onToggle: () => void = () => {};

  private getAccentColor(): string {
    switch (this.deviceType) {
      case DeviceType.AC:
        return AppColors.CYAN;
      case DeviceType.EXHAUST_FAN:
        return AppColors.EMERALD;
      case DeviceType.LIGHT:
        return AppColors.AMBER;
      case DeviceType.ALARM_SIREN:
        return AppColors.CRIMSON;
      default:
        return AppColors.BLUE;
    }
  }

  private getSymbolText(): string {
    switch (this.deviceType) {
      case DeviceType.AC:
        return '❄';
      case DeviceType.EXHAUST_FAN:
        return '🌀';
      case DeviceType.LIGHT:
        return '💡';
      case DeviceType.ALARM_SIREN:
        return '🚨';
      default:
        return '⚡';
    }
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Text(this.getSymbolText())
          .fontSize(18)
        Blank()
        Row({ space: 4 }) {
          Circle()
            .width(6)
            .height(6)
            .fill(this.isOn ? this.getAccentColor() : AppColors.TEXT_MUTED)
          Text(this.isOn ? '运行中' : '已关闭')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isOn ? this.getAccentColor() : AppColors.TEXT_MUTED)
        }
        .padding({ left: 7, right: 7, top: 3, bottom: 3 })
        .backgroundColor(this.isOn ? '#11223D' : '#0A1324')
        .borderRadius(10)
      }
      .width('100%')

      Column({ space: 2 }) {
        Text(this.deviceName)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
          .maxLines(1)
        Text(`${this.deviceZone} · ${this.isOn ? this.powerWatt : 0} W`)
          .fontSize(10.5)
          .fontColor(this.isOn ? AppColors.TEXT_SECONDARY : AppColors.TEXT_MUTED)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
    .layoutWeight(1)
    .padding(12)
    .backgroundColor(this.isOn ? AppColors.CARD_BG_ELEVATED : AppColors.CARD_BG)
    .borderRadius(AppMetrics.RADIUS_MD)
    .border({
      width: this.isOn ? 1.4 : 1,
      color: this.isOn ? this.getAccentColor() : AppColors.BORDER_SUBTLE
    })
    .shadow({
      radius: this.isOn ? 12 : 0,
      color: this.isOn ? '#3300F0FF' : '#00000000',
      offsetX: 0,
      offsetY: 0
    })
    .onClick(() => {
      this.onToggle();
    })
  }
}

/**
 * 快捷参数读取辅助
 */
export class WidgetHelper {
  static getDeviceSafe(devices: DeviceItem[], index: number): DeviceItem {
    if (index >= 0 && index < devices.length) {
      return devices[index];
    }
    return new DeviceItem('empty', '未配置', DeviceType.AC, false, 0, '-', 0, 0);
  }
}