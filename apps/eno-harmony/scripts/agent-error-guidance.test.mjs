import { taskErrorKey, contextOverflow, piSubscriptionCatalogMissModel } from '../entry/src/main/ets/core/messages/portable/taskPresentation.js'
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

const create = Function('taskErrorKey', 'contextOverflow', 'piSubscriptionCatalogMissModel', stripped + '\nreturn { agentErrorGuidance, isNonRetryableError, requiresAgentErrorConfigurationChange }')
const { agentErrorGuidance, isNonRetryableError, requiresAgentErrorConfigurationChange } = create(taskErrorKey, contextOverflow, piSubscriptionCatalogMissModel)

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
  assert.equal(agentErrorGuidance(msg, ''), 'v171_targetModelWindowUnverified')
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: positive — with PRECONDITION_FAILED prefix', () => {
  const msg = '[PRECONDITION_FAILED] target context window could not be verified; runtime selection was not changed'
  assert.equal(agentErrorGuidance(msg, ''), 'v171_targetModelWindowUnverified')
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: positive — remote model window refusal (stale catalog)', () => {
  const msg = 'Cannot switch from gpt-4 to claude-3. The remote model catalog is stale. Select the previous model or retry after the catalog refreshes.'
  assert.equal(agentErrorGuidance(msg, ''), 'v171_remoteModelCatalogStale')
})

test('TARGET_MODEL_WINDOW_UNVERIFIED: positive — remote model window refusal (unverified)', () => {
  const msg = '[PRECONDITION_FAILED] Cannot switch to gpt-4. The target context window could not be verified in the remote catalog. Select the previous model or one with a known context window.'
  assert.equal(agentErrorGuidance(msg, ''), 'v171_targetModelWindowUnverified')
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
    .concat(reasons.map(reason => 'v168_attachment_transfer_failed_' + reason), 'v168_target_model_window_unverified')
  const languages = readdirSync(resources).filter(name => {
    try { return readFileSync(new URL(name + '/element/string.json', resources)).length > 0 } catch { return false }
  })
  assert.equal(languages.length, 13)
  assert.equal(keys.length, 14)
  for (const language of languages) {
    const rows = JSON.parse(readFileSync(new URL(language + '/element/dev1_168.json', resources), 'utf8')).string
    const current = JSON.parse(readFileSync(new URL(language + '/element/dev1_171.json', resources), 'utf8')).string
    for (const key of ['remoteModelCatalogStale','remoteModelCatalogUnchecked','targetModelWindowUnverified',
      'remoteModelVersions','changeModel','transient','toolUseLoopDetected','toolUseLoopDetectedWithCount']) {
      assert.ok(current.find(row => row.name === 'v171_'+key)?.value, language + ' ' + key)
    }
    for (const key of keys) assert.ok(rows.find(row => row.name === key)?.value, language + ' ' + key)
  }
})

for (const [message,reason,key] of [
  ['stop','codex_compaction_not_converging','codexCompactionNotConverging'],
  ['stop','codex_compaction_not_converging_model_switch','codexCompactionNotConvergingModelSwitch'],
  ['OpenAI API error (429): {"error":{"code":"rate_limit_exceeded","type":"insufficient_quota"}}','', 'providerRateLimited'],
  ['insufficient_quota','', 'providerQuotaExhausted'],
  ['[REMOTE_AGENT_UNAVAILABLE] ended','remote_agent_run_ended','remoteRunEnded'],
  ['','acp-policy-refusal','acpPolicyRefusal'],
  ['[MODEL_SELECTION_UNAVAILABLE] Access denied: this connection cannot access the selected model. Choose another available model and retry.','', 'modelAccessDenied'],
  ['INVALID_ARGUMENT (code 400): Unable to process input: the file or media data is empty, corrupted, or malformed.', 'acp-request-failed','acpUnreadableMedia'],
  ['[MODEL_SELECTION_UNAVAILABLE] Route unavailable: {"name":"route","reasons":["belowReserve","quotaUnreadable"]}', '', 'modelGroup'],
]) test('agent guidance for '+key,()=>assert.equal(agentErrorGuidance(message,reason),'v171_'+key))

test('a member limit takes precedence over generic provider quota text',()=>{
  assert.equal(agentErrorGuidance('[REMOTE_AGENT_MEMBER_TOKEN_LIMIT_PAUSED] quota exhausted',''),'v165_share_token_limit')
  assert.equal(agentErrorGuidance('OpenAI API error (429): {"error":{"code":"rate_limit_exceeded","type":"insufficient_quota"}}','','xd'),'')
})

test('provider failures distinguish congestion, network, reserve and subscription limits', () => {
  assert.equal(agentErrorGuidance('ACP session/prompt failed (-1): third-party quota exhausted','acp-usage-limit'),'v171_thirdPartyUsageLimit')
  assert.equal(agentErrorGuidance('model availability is currently degraded',''),'v171_networkUnreachable')
  assert.equal(agentErrorGuidance('currently overloaded',''),'v171_overloadBusy')
  assert.equal(agentErrorGuidance('- Free space on that volume: 529',''),'')
  assert.equal(agentErrorGuidance("LAZY_CREATE_FAILED: Model 'chatgpt/gpt-5' is unavailable in the current Pi catalog.",''),'v152_pool_unavailable')
})

test('612f223ac5 nested provider ids distinguish an unchecked catalog from an unknown window',()=>{
  assert.equal(agentErrorGuidance('Cannot switch to a/b/c. The remote catalog could not be checked. Select the previous model or one with a known context window.',''),'v171_remoteModelCatalogUnchecked')
})
test('ca3e64b1e6 only online different versions are compared for a confirmed model pair',async()=>{
  const view=await import('../entry/src/main/ets/core/messages/portable/taskPresentation.js')
  const peers=[{deviceId:'a',online:true,appVersion:'v1.7.1'},{deviceId:'b',online:true,appVersion:'1.7.0'}]
  const msg='Cannot switch from gpt-4 to claude-3. The remote model catalog is stale. Select the previous model or retry after the catalog refreshes.'
  const text=()=>view.windowNotice(msg,'gpt-4','claude-3',peers,'a','b','stale','{{host}} vs {{supplier}}')
  assert.equal(text(),'gpt-4 → claude-3\nstale\n1.7.1 vs 1.7.0')
  peers[0].online=false
  assert.equal(text(),'gpt-4 → claude-3\nstale')
})
test('6e3c1bc62c a queued Pi catalog miss remains selectable on rehydrate',()=>{
  assert.equal(agentErrorGuidance("REHYDRATE_FAILED: Model 'chatgpt/gpt-5' is unavailable in the current Pi catalog.",'','','',true),'v168_draft_model_unavailable')
})
test('920f590a5d and 343ffe84da distinguish Pi estimates and upstream context rejection',()=>{
  const estimate='Even with shortened tool results, this request may exceed the context window. Compact the task or start a new task with smaller inputs.'
  assert.equal(agentErrorGuidance(estimate,'context-overflow'),'v171_piContextWindowEstimate')
  assert.equal(agentErrorGuidance('context_length_exceeded',''),'v142_context_overflow')
})
test('d9b76ebfd3 a relay rate limit is separate from a member token cap',()=>{
  assert.equal(agentErrorGuidance('[REMOTE_AGENT_BUSY] [MEMBER_RELAY_RATE]',''),'v171_memberRelayRate')
})
test('113f967672 a tool loop uses its type and count without exposing invalid arguments',async()=>{
  const view=await import('../entry/src/main/ets/core/messages/portable/taskPresentation.js')
  assert.equal(agentErrorGuidance('','tool_use_loop_detected'),'v171_toolUseLoopDetected')
  assert.equal(view.toolLoopText({kind:'contract',count:4,invalidArgs:{toolName:'write',errorCode:'INVALID_ARGS',missing:['text']}},key=>key+' {{count}}'),'v171_toolUseLoopDetectedWithCount 4')
})
for(const [ref,message,reason] of [
  ['3699baeba6','Error running remote compact task: HTTP 413 Payload Too Large: request body too large: 40000000 bytes > 33554432 bytes',''],
  ['a32ec91db4','The upstream request is too large',''],
  ['a761a1652f','request body too large: ≥40000000 bytes > 33554432 bytes','codex-local-request-body-limit']
]) test(ref+' request body limits are not model context failures',()=>{
  assert.equal(contextOverflow(message,reason),false)
})
test('queued transport errors are localized while attachment rejections remain detailed',async()=>{
  const view=await import('../entry/src/main/ets/core/messages/portable/taskPresentation.js')
  for(const msg of ['invoke timeout','invoke maker:input:enqueue timeout after 30000ms','background']){
    assert.equal(view.outboxFailureText(msg,key=>key),'v171_transient')
  }
  assert.equal(view.outboxFailureText('[INVALID_PARAMS] attachment rejected',key=>key),'[INVALID_PARAMS] attachment rejected')
})
