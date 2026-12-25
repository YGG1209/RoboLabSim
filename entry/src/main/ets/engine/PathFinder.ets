import { AppMetrics } from '../common/Theme';
import { GridPoint } from '../model/LabModels';

class AStarNode {
  x: number = 0;
  y: number = 0;
  g: number = 0;
  h: number = 0;
  f: number = 0;
  parent: AStarNode | null = null;

  constructor(x: number, y: number, g: number, h: number, parent: AStarNode | null) {
    this.x = x;
    this.y = y;
    this.g = g;
    this.h = h;
    this.f = g + h;
    this.parent = parent;
  }
}

export class ObstacleBlock {
  x: number = 0;
  y: number = 0;
  label: string = '';

  constructor(x: number, y: number, label: string) {
    this.x = x;
    this.y = y;
    this.label = label;
  }
}

/**
 * 2D 实验室网格地图与 A* 避障最短寻路算法
 */
export class PathFinder {
  static readonly COLS: number = AppMetrics.MAP_COLS;
  static readonly ROWS: number = AppMetrics.MAP_ROWS;
  static readonly DOCK_POINT: GridPoint = new GridPoint(0, 0);

  // 实验室固定障碍物（实验台、算力机柜、机械臂工位、危化品柜）
  static readonly OBSTACLES: ObstacleBlock[] = [
    new ObstacleBlock(2, 2, '光学台'),
    new ObstacleBlock(3, 2, '光学台'),
    new ObstacleBlock(5, 2, '算力柜'),
    new ObstacleBlock(5, 3, '算力柜'),
    new ObstacleBlock(2, 4, '机械臂'),
    new ObstacleBlock(3, 4, '机械臂'),
    new ObstacleBlock(7, 3, '试剂柜'),
    new ObstacleBlock(7, 4, '试剂柜')
  ];

  // 自动巡检固定航点
  static readonly PATROL_WAYPOINTS: GridPoint[] = [
    new GridPoint(1, 1),
    new GridPoint(8, 1),
    new GridPoint(8, 5),
    new GridPoint(1, 5)
  ];

  static isInside(x: number, y: number): boolean {
    return x >= 0 && x < PathFinder.COLS && y >= 0 && y < PathFinder.ROWS;
  }

  static isObstacle(x: number, y: number): boolean {
    for (let i = 0; i < PathFinder.OBSTACLES.length; i++) {
      let obs = PathFinder.OBSTACLES[i];
      if (obs.x === x && obs.y === y) {
        return true;
      }
    }
    return false;
  }

  static isWalkable(x: number, y: number): boolean {
    return PathFinder.isInside(x, y) && !PathFinder.isObstacle(x, y);
  }

  /**
   * 计算从 start 到 goal 的 A* 最短避障路径（返回不含起点的移动序列）
   */
  static findPath(start: GridPoint, goal: GridPoint): GridPoint[] {
    if (!PathFinder.isWalkable(start.x, start.y) || !PathFinder.isWalkable(goal.x, goal.y)) {
      return [];
    }
    if (start.equals(goal)) {
      return [];
    }

    let openList: AStarNode[] = [];
    let closed: boolean[][] = [];
    for (let r = 0; r < PathFinder.ROWS; r++) {
      let row: boolean[] = [];
      for (let c = 0; c < PathFinder.COLS; c++) {
        row.push(false);
      }
      closed.push(row);
    }

    let startH = Math.abs(start.x - goal.x) + Math.abs(start.y - goal.y);
    openList.push(new AStarNode(start.x, start.y, 0, startH, null));

    let dirs: number[][] = [
      [0, -1],
      [1, 0],
      [0, 1],
      [-1, 0]
    ];

    while (openList.length > 0) {
      let bestIndex = 0;
      for (let i = 1; i < openList.length; i++) {
        if (openList[i].f < openList[bestIndex].f) {
          bestIndex = i;
        }
      }

      let current = openList.splice(bestIndex, 1)[0];
      if (current.x === goal.x && current.y === goal.y) {
        return PathFinder.reconstructPath(current);
      }

      closed[current.y][current.x] = true;

      for (let d = 0; d < dirs.length; d++) {
        let nx = current.x + dirs[d][0];
        let ny = current.y + dirs[d][1];

        if (!PathFinder.isWalkable(nx, ny) || closed[ny][nx]) {
          continue;
        }

        let tentativeG = current.g + 1;
        let existingIdx = -1;
        for (let i = 0; i < openList.length; i++) {
          if (openList[i].x === nx && openList[i].y === ny) {
            existingIdx = i;
            break;
          }
        }

        if (existingIdx === -1) {
          let h = Math.abs(nx - goal.x) + Math.abs(ny - goal.y);
          openList.push(new AStarNode(nx, ny, tentativeG, h, current));
        } else if (tentativeG < openList[existingIdx].g) {
          openList[existingIdx].g = tentativeG;
          openList[existingIdx].f = tentativeG + openList[existingIdx].h;
          openList[existingIdx].parent = current;
        }
      }
    }

    return [];
  }

  private static reconstructPath(endNode: AStarNode): GridPoint[] {
    let reversed: GridPoint[] = [];
    let cursor: AStarNode | null = endNode;
    while (cursor !== null && cursor.parent !== null) {
      reversed.push(new GridPoint(cursor.x, cursor.y));
      cursor = cursor.parent;
    }
    let result: GridPoint[] = [];
    for (let i = reversed.length - 1; i >= 0; i--) {
      result.push(reversed[i]);
    }
    return result;
  }
}