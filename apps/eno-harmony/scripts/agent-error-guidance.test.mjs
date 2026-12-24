import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const source = read('core/messages/SessionTailPresentation')
const invokeErrorSource = read('core/device-link/InvokeError')

const invokeErrorStart = invokeErrorSource.indexOf('export function invokeErrorCode')
const invokeErrorEnd = invokeErrorSource.indexOf('\n}', invokeErrorStart) + 2
const invokeErrorCodeFn = invokeErrorSource.slice(invokeErrorStart, invokeErrorEnd).replace('export ', '')

const stripped = stripTypeScriptTypes(
  invokeErrorCodeFn + '\n' +
  source.replaceAll('export ', '')
    .replace(/import .*/g, '')
)

const create = Function(stripped + '\nreturn { agentErrorGuidance, isNonRetryableError, requiresAgentErrorConfigurationChange }')
const { agentErrorGuidance, isNonRetryableError, requiresAgentErrorConfigurationChange } = create()

test('OWNER_TOKEN_LIMIT_PAUSED: positive — guidance key returned', () => {
  const msg = 'Error: [REMOTE_AGENT_OWNER_TOKEN_LIMIT_PAUSED] remote requests paused'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_owner_token_limit_paused')
})

test('OWNER_TOKEN_LIMIT_PAUSED: isNonRetryableError returns true', () => {
  const msg = 'Error: [REMOTE_AGENT_OWNER_TOKEN_LIMIT_PAUSED] remote requests paused'
  assert.equal(isNonRetryableError(msg), true)
})

test('OWNER_TOKEN_LIMIT_PAUSED: requiresAgentErrorConfigurationChange returns true', () => {
  const msg = 'Error: [REMOTE_AGENT_OWNER_TOKEN_LIMIT_PAUSED] remote requests paused'
  assert.equal(requiresAgentErrorConfigurationChange(msg), true)
})

test('WORKDIR_MISSING: positive — guidance key returned', () => {
  const msg = 'WORKDIR_MISSING: /path/to/dir'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_workdir_missing')
})

test('WORKDIR_MISSING: negative — similar but not exact prefix does not match', () => {
  const msg = 'WORKDIR_MISSING something else'  // no colon-space prefix
  assert.equal(agentErrorGuidance(msg, ''), '')
})

test('WORKDIR_MISSING: retry stays available after the directory is restored', () => {
  const msg = 'WORKDIR_MISSING: /path/to/dir'
  assert.equal(isNonRetryableError(msg), false)
  assert.equal(requiresAgentErrorConfigurationChange(msg), false)
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: positive — direct form', () => {
  const msg = 'target context window could not be verified; runtime selection was not changed'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_target_model_window_unverified')
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: positive — with PRECONDITION_FAILED prefix', () => {
  const msg = '[PRECONDITION_FAILED] target context window could not be verified; runtime selection was not changed'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_target_model_window_unverified')
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: positive — remote model window refusal (stale catalog)', () => {
  const msg = 'Cannot switch from gpt-4 to claude-3. The remote model catalog is stale. Select the previous model or retry after the catalog refreshes.'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_target_model_window_unverified')
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: positive — remote model window refusal (unverified)', () => {
  const msg = '[PRECONDITION_FAILED] Cannot switch to gpt-4. The target context window could not be verified in the remote catalog. Select the previous model or one with a known context window.'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_target_model_window_unverified')
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: negative — unrelated error does not match', () => {
  const msg = 'Some other error about context window'
  assert.equal(agentErrorGuidance(msg, ''), '')
})

test('ACP_MODEL_NOT_OFFERED: positive — LAZY_CREATE_FAILED with ACP marker', () => {
  const msg = 'LAZY_CREATE_FAILED: [ACP_MODEL_NOT_OFFERED] The agent does not offer the selected model for this session.'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_acp_model_not_offered')
})

test('ACP_MODEL_NOT_OFFERED: positive — REHYDRATE_FAILED with model name', () => {
  const msg = 'REHYDRATE_FAILED: The agent does not offer model "gpt-4"'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_acp_model_not_offered')
})

test('ACP_MODEL_NOT_OFFERED: negative — unrelated LAZY_CREATE_FAILED does not match', () => {
  const msg = 'LAZY_CREATE_FAILED: some other error'
  assert.equal(agentErrorGuidance(msg, ''), '')
})

test('PI_CATALOG_MISS: positive — model unavailable in Pi catalog', () => {
  const msg = "LAZY_CREATE_FAILED: Model 'gpt-4' is unavailable in the current Pi catalog. Choose a different model for this task."
  assert.equal(agentErrorGuidance(msg, ''), 'v168_draft_model_unavailable')
})

test('PI_CATALOG_MISS: positive — without "choose a different model" suffix', () => {
  const msg = "LAZY_CREATE_FAILED: Model 'claude-3' is unavailable in the current Pi catalog."
  assert.equal(agentErrorGuidance(msg, ''), 'v168_draft_model_unavailable')
})

test('PI_CATALOG_MISS: negative — similar but not exact match', () => {
  const msg = "LAZY_CREATE_FAILED: Model 'gpt-4' is unavailable in some other catalog."
  assert.equal(agentErrorGuidance(msg, ''), '')
})

test('ATTACHMENT_TRANSFER_FAILED: positive — base without reason', () => {
  const msg = '[DEVICE_LINK_MEDIA_TRANSFER_FAILED] some details'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_attachment_transfer_failed')
})

test('ATTACHMENT_TRANSFER_FAILED: positive — every known reason has its own copy', () => {
  for (const reason of ['download_timeout', 'download_http_403', 'download_http_503', 'integrity_mismatch',
    'peer_denied', 'peer_unavailable', 'local_storage_failed', 'source_unavailable']) {
    const msg = '[DEVICE_LINK_MEDIA_TRANSFER_FAILED] Attachment transfer failed (' + reason + ')'
    assert.equal(agentErrorGuidance(msg, ''), 'v168_attachment_transfer_failed_' + reason)
  }
})

test('ATTACHMENT_TRANSFER_FAILED: positive — wrapped in IPC_ERROR', () => {
  const msg = '[IPC_ERROR] [DEVICE_LINK_MEDIA_TRANSFER_FAILED] Attachment transfer failed (peer_denied)'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_attachment_transfer_failed_peer_denied')
})

test('ATTACHMENT_TRANSFER_FAILED: positive — wrapped in remote method error', () => {
  const msg = "Error invoking remote method 'maker:send': Error: [DEVICE_LINK_MEDIA_TRANSFER_FAILED] Attachment transfer failed (download_timeout)"
  assert.equal(agentErrorGuidance(msg, ''), 'v168_attachment_transfer_failed_download_timeout')
})

test('ATTACHMENT_TRANSFER_FAILED: negative — different error code does not match', () => {
  const msg = '[SOME_OTHER_ERROR] Attachment transfer failed (download_timeout)'
  assert.equal(agentErrorGuidance(msg, ''), '')
})

test('ATTACHMENT_TRANSFER_FAILED: negative — code quoted inside another message does not match', () => {
  const msg = 'tool output mentioned [DEVICE_LINK_MEDIA_TRANSFER_FAILED] Attachment transfer failed (peer_denied)'
  assert.equal(agentErrorGuidance(msg, ''), '')
})

test('ATTACHMENT_TRANSFER_FAILED: negative — untrusted reason keeps generic copy', () => {
  const msg = '[DEVICE_LINK_MEDIA_TRANSFER_FAILED] Attachment transfer failed (unknown_reason)'
  assert.equal(agentErrorGuidance(msg, ''), 'v168_attachment_transfer_failed')
})

test('regression: companion model required still works', () => {
  const msg = '[PRECONDITION_FAILED] 请先选择已开启的伙伴模型'
  assert.equal(agentErrorGuidance(msg, ''), 'v151_companion_model_required')
})

test('every new guidance key has text in all thirteen languages', () => {
  const resources = new URL('../entry/src/main/resources/', import.meta.url)
  const reasons = [...source.matchAll(/Attachment transfer failed \\\(\(([^)]+)\)/g)][0][1].split('|')
  const keys = [...new Set(source.match(/v168_[a-z_]+[a-z]/g))]
    .concat(reasons.map(reason => 'v168_attachment_transfer_failed_' + reason))
  const languages = readdirSync(resources).filter(name => {
    try { return readFileSync(new URL(name + '/element/string.json', resources)).length > 0 } catch { return false }
  })
  assert.equal(languages.length, 13)
  assert.equal(keys.length, 14)
  for (const language of languages) {
    const rows = JSON.parse(readFileSync(new URL(language + '/element/dev1_168.json', resources), 'utf8')).string
    for (const key of keys) assert.ok(rows.find(row => row.name === key)?.value, language + ' ' + key)
  }
})
