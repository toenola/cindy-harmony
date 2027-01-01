import { ImageViewer } from '../ImageViewer';

export type ChatImageLoader = (reference: string) => Promise<string>;

@Component
export struct ChatImageGallery {
  @Prop references: string[] = [];
  @Prop initialIndex: number = 0;
  load: ChatImageLoader = async (): Promise<string> => '';
  onSave?: (index: number) => void;
  onClose: () => void = () => {};
  @State private sources: string[] = [];
  @State private failures: boolean[] = [];
  private active: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    this.sources = this.references.map((): string => '');
    this.failures = this.references.map((): boolean => false);
    void this.loadImage(this.initialIndex);
  }

  aboutToDisappear(): void { this.active = false; }

  private async loadImage(index: number): Promise<void> {
    try {
      const source = await this.load(this.references[index]);
      if (this.active) this.sources[index] = source;
    } catch (_) {
      if (this.active) this.failures[index] = true;
    }
  }

  build() {
    ImageViewer({ sources: $sources, failures: $failures, imageIndex: this.initialIndex, onSave: this.onSave, onClose: this.onClose,
      onPage: (index: number): void => { void this.loadImage(index); },
      onRetry: (index: number): void => { this.failures[index] = false; void this.loadImage(index); } })
  }
}
