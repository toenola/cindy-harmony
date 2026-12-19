import { DRAWER_EDGE, DRAWER_WIDTH, DRAWER_NARROW_WINDOW, DRAWER_NARROW_RATIO, DRAWER_FLING } from './UiSurfaceTokens';

export function drawerWidth(width: number): number {
  return width < DRAWER_NARROW_WINDOW ? Math.min(DRAWER_WIDTH, width * DRAWER_NARROW_RATIO) : DRAWER_WIDTH;
}

export function drawerSettlesOpen(progress: number, velocity: number): boolean {
  return Math.abs(velocity) >= DRAWER_FLING ? velocity > 0 : progress >= 0.5;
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
    return (event as PanGestureEvent).offsetX > 0 && target.isBegin() ? GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE;
  }

  static reserve(event: TouchEvent): void {
    for (const point of event.changedTouches) {
      if (event.type === TouchType.Down) DrawerGesture.blocked.add(point.id);
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) DrawerGesture.blocked.delete(point.id);
    }
  }

  static accepts(x: number, width: number, creating?: boolean): boolean {
    return creating !== false && !DrawerGesture.blocked.size && x >= DRAWER_EDGE && x <= width - DRAWER_EDGE;
  }
}
