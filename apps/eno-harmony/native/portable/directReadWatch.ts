const READ_STALL_WINDOW_MS = 4_000;
const WATCHED_READ_CHANNELS = new Set([
  'local-db:sessions:list', 'local-db:sessions:get', 'local-db:messages:view',
  'maker:model-catalog:read', 'maker:remote-resources:list', 'maker:session-background-activity',
  'git-context:pr-status', 'git-context:mr-status',
]);

type Path = 'direct' | 'relay' | null;

interface PeerReadWatch {
  pending: Map<string, Set<{ startedAt: number }>>;
  timer?: ReturnType<typeof setTimeout>;
}

export function createDirectReadWatch(pathTo: (peer: string) => Path, directStalled: (peer: string) => void) {
  const peers = new Map<string, PeerReadWatch>();
  const watchRead = (deviceId: string, channel: string): (() => void) | undefined => {
    if (!WATCHED_READ_CHANNELS.has(channel)) return;
    let watch = peers.get(deviceId);
    if (!watch) {
      watch = { pending: new Map() };
      peers.set(deviceId, watch);
    }
    const state = watch;
    const pending = state.pending;
    const requests = pending.get(channel) ?? new Set<{ startedAt: number }>();
    const request = { startedAt: performance.now() };
    requests.add(request);
    pending.set(channel, requests);

    const arm = (reported = false, delayMs = READ_STALL_WINDOW_MS): void => {
      if (pending.size < 2 || state.timer !== undefined) return;
      const path = pathTo(deviceId);
      const armedAt = performance.now();
      state.timer = setTimeout(() => {
        state.timer = undefined;
        const now = performance.now();
        if (path !== pathTo(deviceId) || now - armedAt >= READ_STALL_WINDOW_MS * 2) {
          arm();
          return;
        }
        if (path === 'direct' && !reported) {
          const oldest = Array.from(pending.values(), reads => reads.values().next().value!.startedAt)
            .sort((a, b) => a - b);
          const overlapMs = now - oldest[1]!;
          if (overlapMs < READ_STALL_WINDOW_MS) {
            arm(false, Math.ceil(READ_STALL_WINDOW_MS - overlapMs));
            return;
          }
          directStalled(deviceId);
          reported = true;
        }
        if (peers.get(deviceId) === state) arm(pathTo(deviceId) === path && reported);
      }, delayMs);
    };
    arm();
    return () => {
      if (peers.get(deviceId) !== state || !requests.delete(request)) return;
      if (!requests.size) pending.delete(channel);
      if (pending.size >= 2) return;
      clearTimeout(state.timer);
      state.timer = undefined;
      if (!pending.size) peers.delete(deviceId);
    };
  };

  const clear = (): void => {
    for (const watch of peers.values()) clearTimeout(watch.timer);
    peers.clear();
  };
  return { watchRead, clear };
}
