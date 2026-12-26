import { KeyboardAvoidMode, UIContext } from '@kit.ArkUI';

export class ManualKeyboardAvoidance {
  private static holder: ManualKeyboardAvoidance | undefined = undefined;

  hold(context: UIContext): void {
    ManualKeyboardAvoidance.holder = this;
    context.setKeyboardAvoidMode(KeyboardAvoidMode.NONE);
  }

  release(context: UIContext): void {
    if (ManualKeyboardAvoidance.holder !== this) return;
    ManualKeyboardAvoidance.holder = undefined;
    context.setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
  }
}
