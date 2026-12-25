import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SimSnapshot } from '../model/LabModels';

const STORE_NAME: string = 'robolab_sim_prefs';
const KEY_SNAPSHOT: string = 'sim_snapshot_v1';
const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'RoboLabStorage';

/**
 * 基于 @kit.ArkData Preferences 的本地数据持久化服务
 * 支持真机/模拟器完整落盘与重启恢复，同时兼容预览器内存降级
 */
export class StorageService {
  private static pref: preferences.Preferences | null = null;
  private static initialized: boolean = false;
  private static memoryFallback: string = '';
  private static lastStatus: string = '等待初始化';

  static init(context: common.Context): boolean {
    if (StorageService.initialized && StorageService.pref !== null) {
      return true;
    }
    try {
      let options: preferences.Options = { name: STORE_NAME };
      StorageService.pref = preferences.getPreferencesSync(context, options);
      StorageService.initialized = true;
      StorageService.lastStatus = 'Preferences 本地存储已就绪';
      hilog.info(LOG_DOMAIN, LOG_TAG, 'Preferences initialized successfully.');
      return true;
    } catch (err) {
      StorageService.pref = null;
      StorageService.initialized = false;
      StorageService.lastStatus = '内存降级模式（当前非真机/模拟器环境）';
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'Preferences fallback to memory mode.');
      return false;
    }
  }

  static saveSnapshot(snapshot: SimSnapshot): boolean {
    try {
      let serialized: string = JSON.stringify(snapshot);
      StorageService.memoryFallback = serialized;
      if (StorageService.pref !== null) {
        StorageService.pref.putSync(KEY_SNAPSHOT, serialized);
        StorageService.pref.flush().catch(() => {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'Preferences async flush failed.');
        });
        StorageService.lastStatus = `已落盘保存 (${snapshot.savedAt})`;
        return true;
      }
      StorageService.lastStatus = `已暂存内存 (${snapshot.savedAt})`;
      return true;
    } catch (err) {
      StorageService.lastStatus = '保存快照失败';
      hilog.error(LOG_DOMAIN, LOG_TAG, 'Failed to save snapshot.');
      return false;
    }
  }

  static loadSnapshot(): SimSnapshot | null {
    try {
      let raw: string = '';
      if (StorageService.pref !== null) {
        let val = StorageService.pref.getSync(KEY_SNAPSHOT, '');
        if (typeof val === 'string') {
          raw = val;
        }
      } else {
        raw = StorageService.memoryFallback;
      }

      if (raw.length === 0) {
        return null;
      }
      let parsed: SimSnapshot = JSON.parse(raw) as SimSnapshot;
      StorageService.lastStatus = `已恢复存档 (${parsed.savedAt})`;
      return parsed;
    } catch (err) {
      StorageService.lastStatus = '读取存档异常，已重置默认状态';
      hilog.error(LOG_DOMAIN, LOG_TAG, 'Failed to parse snapshot.');
      return null;
    }
  }

  static clearSnapshot(): boolean {
    try {
      StorageService.memoryFallback = '';
      if (StorageService.pref !== null) {
        StorageService.pref.deleteSync(KEY_SNAPSHOT);
        StorageService.pref.flush().catch(() => {});
      }
      StorageService.lastStatus = '本地存档已清空';
      return true;
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'Failed to clear snapshot.');
      return false;
    }
  }

  static getStatusText(): string {
    return StorageService.lastStatus;
  }

  static isPersistentReady(): boolean {
    return StorageService.pref !== null;
  }
}