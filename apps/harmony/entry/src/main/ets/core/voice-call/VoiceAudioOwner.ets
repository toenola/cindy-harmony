export class VoiceAudioOwner {
  private static active?: Object;
  static acquire(owner: Object): boolean {
    if (VoiceAudioOwner.active) return false;
    VoiceAudioOwner.active = owner;
    return true;
  }
  static release(owner: Object): void {
    if (VoiceAudioOwner.active === owner) VoiceAudioOwner.active = undefined;
  }
}
