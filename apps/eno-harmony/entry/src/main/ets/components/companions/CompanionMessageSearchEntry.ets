import { UiListRow } from '../common/UiList';

@Component
export struct CompanionMessageSearchEntry {
  @Require onOpenSearch: () => void = (): void => {};

  build() {
    UiListRow({ label: $r('app.string.companion_search_messages'), showChevron: true,
      onRowClick: (): void => this.onOpenSearch() })
  }
}
