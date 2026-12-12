import { createGhostCardTaskAutoArchive, type TaskArchiveSnapshot } from '../../../../packages/maker-shared/src/ghostCardTaskArchive'
import { isTransientRemoteError, formatRemoteError } from '../../../../packages/maker-shared/src/deviceLinkContract'
import { normalizeScheduleList } from '../../../../packages/maker-shared/src/scheduleModel'
import { parseOrcaTeamWorkers } from '../../../../packages/maker-shared/src/orcaTeam'
import { prStatusKey, sessionPrUrl, prNumberLabel, shouldShowPrAttentionDot, remotePrStatuses,
  prStatusQuery, type SessionPrRef, type PrStatusResult, MAX_STATUS_QUERIES, PR_STATUS_REFRESH_INTERVAL_MS } from '../../../../packages/maker-shared/src/sessionPrRefs'

export { lastUserAuthoredClientId } from '../../../mobile/src/plugins/taskAutoArchive'
export { PR_STATUS_REFRESH_INTERVAL_MS, createGhostCardTaskAutoArchive }
type Invoke = (device: string, channel: string, args: unknown[], timeout?: number) => Promise<unknown>
type State = { ref: SessionPrRef; status?: PrStatusResult }

function requestUrl(ref: SessionPrRef): string {
  if (ref.provider !== 'gitlab') return sessionPrUrl(ref)
  const host = ref.host?.toLowerCase()
  if (!host || !/^[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?$/.test(host)) return ''
  if (/(?:^|\.)(?:[0-9]+|0x[a-f0-9]*)$/.test(host)) {
    const octets = host.split('.')
    if (octets.length !== 4 || octets.some(n => !/^(?:0|[1-9][0-9]{0,2})$/.test(n) || Number(n) > 255)) return ''
  }
  const project = [ref.owner, ref.repo].join('/').split('/').map(encodeURIComponent).join('/')
  return `https://${host}/${project}/-/merge_requests/${ref.prNumber}`
}

export function links(raw: unknown) {
  if (!Array.isArray(raw)) return []
  return (raw as SessionPrRef[]).filter(ref => ref && typeof ref.owner === 'string' && typeof ref.repo === 'string'
    && Number.isSafeInteger(ref.prNumber) && ref.prNumber > 0).map(ref => ({
      id: ref.id, url: requestUrl(ref), label: ref.owner + '/' + ref.repo + ' ' + prNumberLabel(ref),
      pinned: !!ref.pinned, group: ref.removedAt != null ? 'removed' : ref.associationSource === 'legacy' ? 'legacy' : 'current'
    }))
}

function render({ref, status}: State) {
  const data = status?.ok ? status : null
  const checks = data?.checks
  const kind = !data ? 'unknown' : ['merged', 'closed'].includes(data.status) ? data.status
    : checks?.failed ? 'failed' : data.conflicts ? 'conflict' : checks?.pending ? 'pending'
    : data.status === 'draft' ? 'draft' : checks?.passed ? 'passed' : 'open'
  return {ref, status, kind, lastSeenAt: ref.lastSeenAt, state: data?.status ?? 'unknown', title: data?.title ?? '', conflicts: !!data?.conflicts,
    url: requestUrl(ref), label: prNumberLabel(ref), checks: checks ?? null,
    attention: shouldShowPrAttentionDot(data?.status ?? null, data?.unresolvedCount, checks?.failed)}
}

export async function readPulls(device: string, session: string, detail: boolean, previous: State[], invoke: Invoke) {
  const raw = await invoke(device, 'git-context:pr-refs:list', [session])
  const seen = new Set<string>()
  const rows: State[] = []
  for (const ref of Array.isArray(raw) ? raw : []) {
    if (!links([ref]).length || ref.removedAt != null) continue
    const key = prStatusKey(ref)
    if (seen.has(key)) continue
    seen.add(key)
    rows.push({ref, status: previous.find(row => prStatusKey(row.ref) === key)?.status})
  }
  const settled = (s?: PrStatusResult) => Number(detail && s?.ok && (s.status === 'merged' || s.status === 'closed'))
  const order = (a: State, b: State) => Number(!!b.ref.pinned) - Number(!!a.ref.pinned)
    || (b.ref.priority ?? 0) - (a.ref.priority ?? 0) || settled(a.status) - settled(b.status)
    || b.ref.lastSeenAt - a.ref.lastSeenAt
  rows.sort(order)
  const selected = detail ? rows : rows.slice(0, MAX_STATUS_QUERIES)
  if (!detail && rows.length) {
    const latest = rows.reduce((a,b) => a.ref.lastSeenAt >= b.ref.lastSeenAt ? a : b)
    if (!selected.includes(latest)) selected[selected.length - 1] = latest
  }
  const queries = selected.filter(row => !(row.status?.ok && row.status.status === 'merged')).slice(0, 10)
  const results = queries.length ? await remotePrStatuses(queries.map(row => prStatusQuery(row.ref)), session,
    (channel, args) => invoke(device, channel, args)).catch(() => []) : []
  for (const row of selected) {
    const result = results.find(item => item && prStatusKey(item) === prStatusKey(row.ref))
    if (result?.ok || !row.status) row.status = result
  }
  return selected.sort(order).slice(0, 10).map(render)
}

type Ports = {
  device: string; id: string; lead: boolean; owner: () => boolean; active: () => boolean; running: () => boolean
  invoke: Invoke; draft: () => Promise<boolean>; archive: (current: () => boolean) => Promise<void>
}
async function archiveStatus(p: Ports, cards: string[]): Promise<TaskArchiveSnapshot> {
  const read = async (id: string, query?: string) => {
    const result = await p.invoke(p.device, 'maker:remote-resources:get', [{
      client: { protocolVersion: 1, primitives: ['plugin-card-actions', 'plugin-card-forms', 'plugin-card-rich'] },
      ref: {collectionId: 'plugin-results', kind: 'card', id}, ...(query ? {query} : {})
    }]) as {ref: {id: string; kind: string}; blocks?: Array<{id: string; primitive: string; data: any}>}
    if (result?.ref?.kind !== 'card' || result.ref.id !== id) throw new Error('invalid remote resource')
    return result.blocks
  }
  try {
    const data = (await read(p.id, 'task-auto-archive'))?.find(block => block.id === 'archive')?.data
    const status = data?.archiveStatus
    if ((status === 'ready' || status === 'waiting') && typeof data.humanRevision === 'string')
      return {status, humanRevision: data.humanRevision, ...(data.hasUnmergedPr === true ? {hasUnmergedPr: true} : {})}
    return status === 'disabled' && data.optedOut === true ? {status, optedOut: true} : {status: 'disabled'}
  } catch (error) {
    const message = formatRemoteError(error)
    if (!message.includes('NOT_FOUND') || !/Card does not exist|Task archive status unavailable/.test(message)) throw error
  }
  for (const call of cards) {
    try {
      const blocks = await read(JSON.stringify([p.id, call]))
      if (blocks?.find(block => block.primitive === 'plugin-card-actions')?.data?.taskArchive?.auto === true) return {status: 'ready'}
    } catch {}
  }
  return {status: 'disabled'}
}

async function hasBindings(p: Ports) {
  const targets = new Map<string, Set<string>>([[p.device, new Set([p.id])]])
  if (p.lead) {
    const raw = await p.invoke(p.device, 'local-db:orca-workflows:list-workers-by-lead', [p.id], 1500)
    if (!Array.isArray(raw)) return null
    for (const worker of parseOrcaTeamWorkers(raw)) {
      const device = worker.executionDevice?.deviceId ?? p.device
      const ids = targets.get(device) ?? new Set<string>()
      ids.add(worker.executionDevice?.remoteSessionId ?? worker.sessionId)
      targets.set(device, ids)
    }
  }
  const results = await Promise.all([...targets].map(async ([device, ids]) => {
    const raw = await p.invoke(device, 'maker:schedule:list', [null, {sessionBindings: true}], 1500)
    return normalizeScheduleList(raw).some(row => row.status === 'active' && !!row.targetSessionId && ids.has(row.targetSessionId))
  }))
  return results.some(Boolean)
}

export function checkLeave(machine: ReturnType<typeof createGhostCardTaskAutoArchive>, key: string, disable: () => boolean, p: Ports) {
  const cards = machine.armedCards(key)
  let tracked = false
  machine.checkAfterLeave(key, {continuedWithoutCard: disable(), isOwnerCurrent: p.owner, read: async () => {
    const facts = await archiveStatus(p, tracked ? [] : cards)
    tracked ||= facts.humanRevision !== undefined
    return facts
  }}, async (visit, read) => {
    const away = () => visit() && p.active()
    const ok = () => away() && !p.running()
    const wait = () => tracked && away() ? 'waiting' as const : undefined
    try {
      if (!away()) return
      const status = await read()
      if (!away() || status === 'disabled') return
      if (status === 'waiting' || p.running()) return wait()
      const bound = await hasBindings(p)
      if (!ok() || bound === null) return
      if (bound) return wait()
      if (await p.draft() || !ok()) return
      const tree = await p.invoke(p.device, 'worktree:removal-preview', [p.id]) as {hasWorktree?: boolean; dirty?: boolean; state?: string}
      if (!ok() || !(tree?.hasWorktree === false || (tree?.hasWorktree === true && tree.dirty === false &&
        (tree.state === undefined || tree.state === 'clean')))) return
      const confirmed = await read()
      if (!ok() || confirmed === 'disabled') return
      if (confirmed === 'waiting') return wait()
      await p.archive(ok).catch(() => {})
    } catch (error) {
      if (isTransientRemoteError(error)) return wait()
    }
  })
}

import { createPrReadSupport } from '../../../../packages/maker-shared/src/prReadSupport'
import { createLowPriorityReadGate } from '../../../mobile/src/device-link/lowPriorityReadGate'

export function createPrReader() {
  const support = createPrReadSupport()
  const gate = createLowPriorityReadGate()
  return (device: string, generation: string, channel: string, read: () => Promise<unknown>) =>
    gate.run(null, () => support.guard(device, generation, channel, read))
}
