export class ToolPresentationHints {
  kind: string = '';
  path: string | null | undefined = undefined;
  machineName: string = '';
  projected: boolean = false;
}

export function toolPresentationHints(content: Object | undefined): ToolPresentationHints {
  const out = new ToolPresentationHints();
  if (!content || typeof content !== 'object' || Array.isArray(content)) return out;
  const record = content as Record<string, Object>;
  out.projected = record['mobilePayloadProjected'] === true;
  const machine = record['mcpToolName'];
  if (typeof machine === 'string') out.machineName = machine.trim();
  if (out.machineName) return out;
  const kind = record['acpKind'];
  if (typeof kind === 'string') out.kind = kind.trim();
  const locations = record['acpLocations'];
  if (Array.isArray(locations)) {
    if (!locations.length) out.path = null;
    for (const location of locations as Object[]) {
      if (!location || typeof location !== 'object') continue;
      const path = (location as Record<string, Object>)['path'];
      if (typeof path === 'string' && path.trim()) {
        out.path = path;
        break;
      }
    }
  }
  return out;
}

export function copyToolPresentationHints(target: Record<string, Object>, source: Record<string, Object>): void {
  const keys = ['acpKind', 'acpLocations', 'mcpToolName', 'mobilePayloadProjected'];
  for (const key of keys) {
    if (source[key] !== undefined) target[key] = source[key];
  }
}

export function mergeMissingToolPresentationHints(primary: Record<string, Object>, other: Record<string, Object>): boolean {
  const first = toolPresentationHints(primary);
  const second = toolPresentationHints(other);
  if (first.machineName) return false;
  if (second.machineName) {
    primary['mcpToolName'] = second.machineName;
    return true;
  }
  if (first.kind && second.kind && first.kind !== second.kind) return false;
  let changed = false;
  if (!first.kind && second.kind) {
    primary['acpKind'] = second.kind;
    changed = true;
  }
  if (first.path === undefined && second.path !== undefined) {
    primary['acpLocations'] = other['acpLocations'];
    changed = true;
  }
  return changed;
}
