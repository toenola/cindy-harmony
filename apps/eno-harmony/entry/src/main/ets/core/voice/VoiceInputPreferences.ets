import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

export const VOICE_INPUT_ENABLED_KEY = 'cindyVoiceInputEnabled';
export const VOICE_END_CUE_KEY = 'cindyVoiceEndCueAllowed';
export const VOICE_SETTING_DEFAULT = true;

interface VoicePreferenceStorage {
  read(key: string): Promise<boolean>;
  write(key: string, value: boolean): Promise<void>;
}

class NativeVoicePreferenceStorage implements VoicePreferenceStorage {
  private readonly store: preferences.Preferences;

  constructor(store: preferences.Preferences) { this.store = store; }

  async read(key: string): Promise<boolean> {
    const value = await this.store.get(key, VOICE_SETTING_DEFAULT);
    return typeof value === 'boolean' ? value : VOICE_SETTING_DEFAULT;
  }

  async write(key: string, value: boolean): Promise<void> {
    const previous = await this.read(key);
    await this.store.put(key, value);
    try {
      await this.store.flush();
    } catch (_) {
      await this.store.put(key, previous);
      throw new Error('Voice preference could not be saved');
    }
  }
}

/** Device-wide UI preferences, deliberately separate from account/credential storage. */
export class VoiceInputPreferences {
  private input = VOICE_SETTING_DEFAULT;
  private cue = VOICE_SETTING_DEFAULT;
  private storage?: VoicePreferenceStorage;
  private readonly publish: (key: string, value: boolean) => void;

  constructor(publish: (key: string, value: boolean) => void) { this.publish = publish; }

  async init(context: common.Context): Promise<void> {
    try {
      const store = await preferences.getPreferences(context, { name: 'cindy_voice_input_preferences' });
      await this.restore(new NativeVoicePreferenceStorage(store));
    } catch (_) {
      // A settings-storage failure must not prevent app startup.
    }
  }

  private async restore(storage: VoicePreferenceStorage): Promise<void> {
    this.storage = storage;
    this.apply(VOICE_INPUT_ENABLED_KEY, await storage.read(VOICE_INPUT_ENABLED_KEY));
    this.apply(VOICE_END_CUE_KEY, await storage.read(VOICE_END_CUE_KEY));
  }

  canUseVoice(loggedIn: boolean): boolean { return voiceInputVisible(loggedIn, this.input); }
  allowsEndCue(): boolean { return this.cue; }

  async setInputEnabled(value: boolean): Promise<void> {
    await this.set(VOICE_INPUT_ENABLED_KEY, this.input, value);
  }

  async setEndCueAllowed(value: boolean): Promise<void> {
    await this.set(VOICE_END_CUE_KEY, this.cue, value);
  }

  private async set(key: string, previous: boolean, value: boolean): Promise<void> {
    if (value === previous) return;
    this.apply(key, value);
    try {
      if (!this.storage) throw new Error('Voice preferences unavailable');
      await this.storage.write(key, value);
    } catch (_) {
      this.apply(key, previous);
      throw new Error('Voice preference could not be saved');
    }
  }

  private apply(key: string, value: boolean): void {
    if (key === VOICE_INPUT_ENABLED_KEY) this.input = value;
    else this.cue = value;
    this.publish(key, value);
  }
}

export function voiceInputVisible(loggedIn: boolean, preferenceEnabled: boolean): boolean {
  return loggedIn && preferenceEnabled;
}
