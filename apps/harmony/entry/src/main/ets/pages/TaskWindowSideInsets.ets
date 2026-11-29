/** AvoidArea rectangles use window-local pixels. A side slot alone does not imply edge contact. */
export function taskWindowEdgeDepth(windowWidth: number, windowHeight: number,
  x: number, y: number, width: number, height: number, rightEdge: boolean): number {
  if (windowWidth <= 0 || windowHeight <= 0 || width <= 0 || height <= 0
    || y >= windowHeight || y + height <= 0) return 0;
  const near = Math.max(0, x);
  const far = Math.min(windowWidth, x + width);
  if (far <= near) return 0;
  if (rightEdge ? far !== windowWidth : near !== 0) return 0;
  return far - near;
}

/** Calculate extra padding on one physical edge, without mirroring or reapplying ArkUI avoidance. */
export function taskViewportSideInset(windowWidth: number, rootX: number, rootWidth: number,
  edgeDepth: number, rightEdge: boolean): number {
  if (windowWidth <= 0 || rootWidth <= 0 || edgeDepth <= 0) return 0;
  const alreadyExcluded = rightEdge ? windowWidth - rootX - rootWidth : rootX;
  return Math.max(0, edgeDepth - Math.max(0, alreadyExcluded));
}
