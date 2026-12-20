@Component
export struct FileMediaPlayer {
  @Prop source: string = '';

  build() {
    Video({ src: this.source }).controls(true).autoPlay(false).width('100%').height('100%')
  }
}
