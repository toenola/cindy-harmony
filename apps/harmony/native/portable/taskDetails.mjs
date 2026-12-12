import { readTurnCost } from '../../../../packages/maker-shared/src/remoteTurnCost.ts'
import { messageCostParts, normalizeUsageCostRows, usageCostTotals } from '../../../../packages/maker-shared/src/usageCostDetails.ts'
import { readBotTaskResults, botTaskResultKey } from '../../../../packages/maker-shared/src/botCollaboration.ts'
import { summarizeContextUsage } from '../../../../packages/maker-shared/src/sessionControls.ts'


export function contextDetails(value) {
  const labels = CONTEXT_LABELS
  return summarizeContextUsage(value, { translate(key, fallback) {
    return key.split('.').slice(4).reduce((obj, part) => obj?.[part], labels) ?? fallback
  } })
}

function symbol(m) {
  return m.currency === 'USD' ? '$' : '¥'
}

function compact(m) {
  const s = symbol(m), n = m.amount
  if (n <= 0) return ''
  const text = n >= 1000 ? s + (n / 1000).toFixed(1) + 'k'
    : n >= 10 ? s + Math.round(n) : n >= 0.01 ? s + n.toFixed(2)
    : n >= 0.001 ? s + n.toFixed(3) : '<' + s + '0.001'
  return (m.kind === 'value-estimate' ? '价值 ' : '') + text
}

export function turnPrice(agentMeta) {
  const { turnMoney } = readTurnCost({ role: 'assistant', agentMeta })
  if (!turnMoney) return ''
  const { conversation, additional } = messageCostParts(turnMoney, agentMeta.turnUsageDetails)
  return [...conversation, ...additional].map(compact).join(' + ')
}

function amount(m) {
  const s = symbol(m)
  return (m.approximate || m.kind === 'value-estimate' ? '≈ ' : '') +
    (m.amount > 0 && m.amount < 0.01 ? '<' + s + '0.01' : s + m.amount.toFixed(2))
}

export function costDetails(value) {
  const rows = normalizeUsageCostRows(value)
  const sources = { subscription: '订阅', 'cindy-ai': 'Cindy AI', provider: '服务商', unknown: '来源未知' }
  return ['conversation', 'additional'].flatMap(category => {
    const group = rows.filter(row => row.category === category)
    if (!group.length) return []
    return [{ label: category === 'conversation' ? '对话' : '附加费用',
      value: usageCostTotals(group).map(amount).join(' · '), note: '' },
      ...group.map(row => {
        const source = sources[row.billingSource ?? 'unknown']
        const name = row.providerName || (row.providerId !== 'xd' ? row.providerId : '')
        const note = [name !== source && name, source, row.money.kind === 'value-estimate' ? '估值' : '实际计费']
        return { label: row.model || '未记录模型', value: amount(row.money), note: note.filter(Boolean).join(' · ') }
      })]
  })
}

export function resultCards(value) {
  return readBotTaskResults(value).map(card => ({
    key: botTaskResultKey(card), id: card.delegationId, child: card.childSessionId ?? '',
    title: card.result.title?.trim() ?? '', objective: card.objective.trim().split('\n')[0],
    body: card.result.text, error: card.result.error ?? '', root: card.result.workingDir ?? '',
    status: { completed: '已完成', failed: '失败', cancelled: '已取消', 'timed-out': '超时' }[card.result.status],
    failed: ['failed', 'timed-out'].includes(card.result.status),
    paths: [...new Set(card.result.artifacts.map(file => file.absolutePath))]
  }))
}
