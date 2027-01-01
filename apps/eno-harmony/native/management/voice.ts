import { buildSpeechSelectionForModel, parseRemoteVoiceSettingsResult, parseRemoteVoiceVoicesResult,
  remoteSpeechModelKey, remoteVoiceModelKey, isRemoteVoiceSettingsV2, COMPATIBLE_REMOTE_REALTIME_PROTOCOLS,
  COMPATIBLE_REMOTE_SPEECH_PROTOCOLS } from '../../../mobile/src/voice-call/mobileVoiceSettingsModel'
import { realtimeModelPatch, realtimeProtocolPatch, realtimeVoiceView, speechVoiceView,
  voiceChoicesWithCurrent, voiceConversationMode } from '../../../mobile/src/voice-call/globalVoiceSettingsView'

const labels = {
  'openai-realtime': 'OpenAI Realtime', 'qwen-audio-realtime': 'Qwen-Audio Realtime', openai: 'OpenAI TTS',
  elevenlabs: 'ElevenLabs', minimax: 'MiniMax', 'qwen-tts': 'Qwen3-TTS', 'dashscope-tts': 'DashScope TTS',
}

export function voiceSettings(raw: unknown, draft?: any) {
  const settings = parseRemoteVoiceSettingsResult(raw)
  if (!settings || !isRemoteVoiceSettingsV2(settings)) throw Error('UNSUPPORTED_VOICE_SETTINGS')
  const live = realtimeVoiceView(settings)
  const speech = speechVoiceView(settings, draft)
  const mode = voiceConversationMode(settings)
  const realtime = mode === 'realtime'
  const selection = realtime ? live.selection : speech.selection
  const models = realtime ? [
    ...live.recommended.map(({tier, model}) => ({ key: tier, name: model.name, provider: model.providerName,
      selected: live.activeTier === tier, patch: { realtimeTier: tier } })),
    ...live.others.map(model => ({ key: remoteVoiceModelKey(model), name: model.name, provider: model.providerName,
      selected: remoteVoiceModelKey(model) === live.selectedKey, patch: realtimeModelPatch(settings, model) })),
  ] : speech.models.map(model => ({ key: remoteSpeechModelKey(model), name: model.name, provider: model.providerName,
    selected: remoteSpeechModelKey(model) === speech.selectedKey,
    patch: { speechSelection: buildSpeechSelectionForModel(model, speech.selection) } }))
  const protocols = realtime
    ? !live.model || live.model.protocolLocked ? [] : COMPATIBLE_REMOTE_REALTIME_PROTOCOLS.map(id =>
      ({ id, title: labels[id], patch: realtimeProtocolPatch(live, id) }))
    : !speech.model || speech.model.protocolLocked ? [] : COMPATIBLE_REMOTE_SPEECH_PROTOCOLS.map(id =>
      ({ id, title: labels[id], patch: { speechSelection: buildSpeechSelectionForModel(speech.model!, speech.selection, id) } }))
  return {
    mode, models, protocols, selection: selection ? { ...selection, mode, protocol: realtime ? selection.protocol : speech.protocol } : undefined,
    preview: settings.voicePreview === true, hasRealtime: settings.models.length > 0,
    showDefault: !realtime || live.recommended.length === 0,
    tier: realtime ? live.activeTier ?? '' : '',
    custom: !realtime || live.customVoiceAllowed, available: realtime ? live.voiceAvailable : !!speech.protocol,
    voices: voiceChoicesWithCurrent(realtime ? live.voices : speech.referenceVoices, selection?.voice),
  }
}

export function voiceChoices(raw: unknown, current: string) {
  const list = parseRemoteVoiceVoicesResult(raw)?.voices ?? []
  return list.length ? voiceChoicesWithCurrent(list, current) : []
}
