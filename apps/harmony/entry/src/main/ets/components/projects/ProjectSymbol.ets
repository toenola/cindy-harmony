import { PROJECT_CINDY_MARK_EARRING_PATH, projectSymbolFilled, projectSymbolPaths,
  projectSymbolShowsAccent } from '../../core/projects/ProjectSymbolPaths';
@Component
export struct ProjectSymbol {
  name: string = 'Folder';
  symbolColor: string = '';
  build() {
    Stack() {
      if (this.name === 'CindyMark') {
        Image($r('app.media.project_symbol_cindy_mark'))
          .width(24).height(24).objectFit(ImageFit.Contain).fillColor($r('app.color.text_primary'))
        if (projectSymbolShowsAccent(this.name, this.symbolColor)) {
          Shape() {
            Path().commands(PROJECT_CINDY_MARK_EARRING_PATH)
          }
          .viewPort({ x: 0, y: 0, width: 24, height: 24 })
          .width(24).height(24)
          .fill($r('app.color.project_symbol_brand_accent')).stroke(Color.Transparent)
        }
      } else if (projectSymbolFilled(this.name)) {
        ForEach(projectSymbolPaths(this.name), (path: string) => {
          Path().commands(path).fill($r('app.color.text_primary')).stroke(Color.Transparent)
        }, (path: string): string => path)
      } else {
        ForEach(projectSymbolPaths(this.name), (path: string) => {
          Path().commands(path).fill(Color.Transparent).stroke($r('app.color.text_primary')).strokeWidth(2)
        }, (path: string): string => path)
      }
    }.width(24).height(24)
  }
}
