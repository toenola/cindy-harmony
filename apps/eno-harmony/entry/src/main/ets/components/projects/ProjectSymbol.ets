import { util } from '@kit.ArkTS';
import { markInkFilter } from '../common/MarkInk';
import { projectIconForeground, projectIconGradient } from '../../core/projects/ProjectIconPalette';
import { PROJECT_CINDY_MARK_EARRING_PATH, projectSymbolFilled, projectSymbolPaths,
  projectSymbolShowsAccent } from '../../core/projects/ProjectSymbolPaths';
@Component
export struct ProjectSymbol {
  @Prop name: string = 'Folder';
  @Prop symbolColor: string = '';
  private gradientSource(stops: Resource[]): string {
    const context = this.getUIContext().getHostContext();
    const colors = stops.map((stop: Resource, index: number): string => {
      const rgb = (context?.resourceManager.getColorSync(stop.id) ?? 0) & 0xffffff;
      const hex = rgb.toString(16).padStart(6, '0');
      return '<stop offset="' + index / (stops.length - 1) + '" stop-color="#' + hex + '"/>';
    }).join('');
    const filled = projectSymbolFilled(this.name);
    const paint = filled ? 'fill="url(#g)" fill-rule="evenodd"' : 'fill="none" stroke="url(#g)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"';
    const content = projectSymbolPaths(this.name).map((path: string): string => '<path d="' + path + '" ' + paint + '/>').join('');
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">'
      + '<defs><linearGradient id="g" x2="100%" y2="100%">' + colors + '</linearGradient></defs>' + content + '</svg>';
    return 'data:image/svg+xml;base64,' + new util.Base64Helper().encodeToStringSync(new util.TextEncoder().encodeInto(svg));
  }

  build() {
    Stack() {
      if (projectIconGradient(this.symbolColor).length > 0) {
        Image(this.gradientSource(projectIconGradient(this.symbolColor))).width(24).height(24)
      } else if (this.name === 'CindyMark') {
        Image($r('app.media.project_symbol_cindy_mark'))
          .width(24).height(24).objectFit(ImageFit.Contain)
          .fillColor(projectIconForeground(this.symbolColor))
          .colorFilter(markInkFilter(this.getUIContext().getHostContext(), projectIconForeground(this.symbolColor)))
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
          Path().commands(path).fill(projectIconForeground(this.symbolColor)).stroke(Color.Transparent)
        }, (path: string): string => path)
      } else {
        ForEach(projectSymbolPaths(this.name), (path: string) => {
          Path().commands(path).fill(Color.Transparent).stroke(projectIconForeground(this.symbolColor)).strokeWidth(2)
        }, (path: string): string => path)
      }
    }.width(24).height(24)
  }
}
