import { DRAWER_EDGE, DRAWER_WIDTH, DRAWER_NARROW_WINDOW, DRAWER_NARROW_RATIO, DRAWER_FLING } from './UiSurfaceTokens';
import { DRAWER_MAX_WIDTH, DRAWER_SCRIM_MIN, DRAWER_RAIL_INSIDE, DRAWER_RAIL_OUTSIDE } from './UiSurfaceTokens';

import { DRAWER_RIGHT_KEY } from '../../core/settings/ReadingAppearance';

export function drawerMinWidth(width: number): number {
  return width < DRAWER_NARROW_WINDOW ? Math.min(DRAWER_WIDTH, width * DRAWER_NARROW_RATIO) : DRAWER_WIDTH;
}

export function drawerMaxWidth(width: number): number {
  return Math.max(drawerMinWidth(width), Math.min(DRAWER_MAX_WIDTH, Math.floor(width - DRAWER_SCRIM_MIN)));
}

export function drawerWidth(width: number, preferred: number = 0): number {
  return Math.min(drawerMaxWidth(width), Math.max(drawerMinWidth(width), preferred));
}

export function drawerRailStart(width: number, paneWidth: number, right: boolean): number {
  return right ? width - paneWidth - DRAWER_RAIL_OUTSIDE : paneWidth - DRAWER_RAIL_INSIDE;
}

export function drawerRailEdge(right: boolean): number {
  return right ? DRAWER_RAIL_OUTSIDE : DRAWER_RAIL_INSIDE;
}

export function drawerRailOverScrim(x: number, right: boolean): boolean {
  return right ? x < DRAWER_RAIL_OUTSIDE : x > DRAWER_RAIL_INSIDE;
}

export function drawerOpeningMotion(horizontal: number, right: boolean): number {
  return right ? -horizontal : horizontal;
}

export function drawerSettlesOpen(progress: number, velocity: number, right: boolean = false): boolean {
  return Math.abs(velocity) >= DRAWER_FLING ? drawerOpeningMotion(velocity, right) > 0 : progress >= 0.5;
}

export function drawerImageStripYields(offset: number, atStart: boolean, atEnd: boolean, right: boolean): boolean {
  return drawerOpeningMotion(offset, right) > 0 && (right ? atEnd : atStart);
}

export class DrawerGesture {
  private static blocked: Set<number> = new Set();

  static begin(event: TouchEvent): HitTestMode {
    if (event.type === TouchType.Down && event.touches.length === 1) DrawerGesture.blocked.clear();
    return HitTestMode.Default;
  }

  static imageStripGesture(event: BaseGestureEvent, current: GestureRecognizer): GestureJudgeResult {
    if (!current.isBuiltIn() || current.getType() !== GestureControl.GestureType.PAN_GESTURE) return GestureJudgeResult.CONTINUE;
    const target = current.getEventTargetInfo() as ScrollableTargetInfo;
    const right = AppStorage.get<boolean>(DRAWER_RIGHT_KEY) === true;
    return drawerImageStripYields((event as PanGestureEvent).offsetX, !right && target.isBegin(), right && target.isEnd(), right)
      ? GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE;
  }

  static reserve(event: TouchEvent): void {
    for (const point of event.changedTouches) {
      if (event.type === TouchType.Down) DrawerGesture.blocked.add(point.id);
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) DrawerGesture.blocked.delete(point.id);
    }
  }

  static reserved(): boolean { return DrawerGesture.blocked.size > 0; }

  static accepts(x: number, width: number): boolean {
    return !DrawerGesture.reserved() && x >= DRAWER_EDGE && x <= width - DRAWER_EDGE;
  }
}
