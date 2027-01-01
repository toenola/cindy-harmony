import { readTurnCost } from '../../../../packages/maker-shared/src/remoteTurnCost.ts'
import { messageCostParts, normalizeUsageCostRows, usageCostTotals } from '../../../../packages/maker-shared/src/usageCostDetails.ts'
import { readBotTaskResults, botTaskResultKey } from '../../../../packages/maker-shared/src/botCollaboration.ts'
import { summarizeContextUsage } from '../../../../packages/maker-shared/src/sessionControls.ts'


export function contextDetails(value, copy) {
  return summarizeContextUsage(value, { translate(key, _, values) {
    const field = key.split('.').pop()
    if (['engineUsageUnavailable', 'acpNote', 'mcpTrimmed', 'mcpUntrimmed'].includes(field)) {
      return copy('v171_' + field).replace('{{tokens}}', values?.tokens ?? '')
    }
    return copy('v160_detail_' + key.split('.').slice(3).join('_').toLowerCase())
  } })
}

function symbol(m) {
  return m.currency === 'USD' ? '$' : '¥'
}

function compact(m, copy) {
  const s = symbol(m), n = m.amount
  if (n <= 0) return ''
  const text = n >= 1000 ? s + (n / 1000).toFixed(1) + 'k'
    : n >= 10 ? s + Math.round(n) : n >= 0.01 ? s + n.toFixed(2)
    : n >= 0.001 ? s + n.toFixed(3) : '<' + s + '0.001'
  return (m.kind === 'value-estimate' ? copy('v160_detail_value') + ' ' : '') + text
}

export function turnPrice(agentMeta, copy) {
  const { turnMoney } = readTurnCost({ role: 'assistant', agentMeta })
  if (!turnMoney) return ''
  const { conversation, additional } = messageCostParts(turnMoney, agentMeta.turnUsageDetails)
  return [...conversation, ...additional].map(m => compact(m, copy)).join(' + ')
}

function amount(m) {
  const s = symbol(m)
  return (m.approximate || m.kind === 'value-estimate' ? '≈ ' : '') +
    (m.amount > 0 && m.amount < 0.01 ? '<' + s + '0.01' : s + m.amount.toFixed(2))
}

export function costDetails(value, copy) {
  const rows = normalizeUsageCostRows(value)
  const sources = { subscription: copy('v160_detail_subscription'), 'cindy-ai': 'Cindy AI', provider: copy('v160_detail_provider'), unknown: copy('v160_detail_unknown') }
  return ['conversation', 'additional'].flatMap(category => {
    const group = rows.filter(row => row.category === category)
    if (!group.length) return []
    return [{ label: copy('v160_detail_' + category),
      value: usageCostTotals(group).map(amount).join(' · '), note: '' },
      ...group.map(row => {
        const source = sources[row.billingSource ?? 'unknown']
        const name = row.providerName || (row.providerId !== 'xd' ? row.providerId : '')
        const note = [name !== source && name, source, row.money.kind === 'value-estimate' ? copy('v160_detail_estimate') : copy('v160_detail_actual')]
        return { label: row.model || copy('v160_detail_unnamed'), value: amount(row.money), note: note.filter(Boolean).join(' · ') }
      })]
  })
}

export function resultCards(value) {
  return readBotTaskResults(value).map(card => ({
    key: botTaskResultKey(card), id: card.delegationId, child: card.childSessionId ?? '',
    title: card.result.title?.trim() ?? '', objective: card.objective.trim().split('\n')[0],
    body: card.result.text, error: card.result.error ?? '', root: card.result.workingDir ?? '',
    status: 'v160_detail_' + card.result.status.replace('-', '_'),
    failed: ['failed', 'timed-out'].includes(card.result.status),
    paths: [...new Set(card.result.artifacts.map(file => file.absolutePath))]
  }))
}
