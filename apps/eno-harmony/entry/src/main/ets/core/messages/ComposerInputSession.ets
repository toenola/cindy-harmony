export class ComposerInputSession {
  private revision: number = 0;

  advance(): number {
    return ++this.revision;
  }

  accepts(revision: number): boolean {
    return revision === this.revision;
  }
}
