export interface VoiceChoice { id: string; title: string; detail?: string }
export interface VoiceProtocol { id: string; title: string; patch: Record<string, Object> }
export interface VoiceModel {
  key: string;
  name: string;
  provider: string;
  selected: boolean;
  patch: Record<string, Object>;
}
export interface VoiceSettings {
  mode: string;
  models: VoiceModel[];
  protocols: VoiceProtocol[];
  voices: VoiceChoice[];
  selection?: Record<string, Object>;
  tier: string;
  available: boolean;
  custom: boolean;
  preview: boolean;
  hasRealtime: boolean;
  showDefault: boolean;
}
export function voiceSettings(raw: Object, draft?: Record<string, Object>): VoiceSettings;
export function voiceChoices(raw: Object, current: string): VoiceChoice[];
