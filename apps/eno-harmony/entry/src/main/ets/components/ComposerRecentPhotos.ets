import {
  photoAccessHelper, PhotoPickerComponent, PickerController, PickerOptions,
  SelectMode, PickerOrientation, SingleLineConfig,
} from '@kit.MediaLibraryKit';
import { MAX_COMPOSER_IMAGES } from '../core/attachments/ComposerImageQueue';
import { UI_CLICK_EFFECT, UI_RADIUS_CONTROL, uiFontSize } from './UiKit';

const PHOTO_SIZE = 72;

function createRecentPickerOptions(): PickerOptions {
  const options = new PickerOptions();
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
  options.maxSelectNumber = MAX_COMPOSER_IMAGES;
  options.maxPhotoSelectNumber = MAX_COMPOSER_IMAGES;
  options.selectMode = SelectMode.MULTI_SELECT;
  options.orientation = PickerOrientation.HORIZONTAL;
  options.isSearchSupported = false;
  options.isPhotoTakingSupported = false;
  const singleLine = new SingleLineConfig();
  singleLine.itemBorderRadius = UI_RADIUS_CONTROL;
  singleLine.itemGap = 6;
  options.singleLineConfig = singleLine;
  return options;
}

@Component
export struct ComposerRecentPhotos {
  @Link controller: PickerController;
  takePhoto: () => void = () => {};
  selectImage: (uri: string) => void = () => {};
  deselectImage: (uri: string) => void = () => {};
  private options: PickerOptions = createRecentPickerOptions();

  aboutToAppear(): void {
    const color = getContext(this).resourceManager.getColorSync($r('app.color.bg_card').id);
    this.options.backgroundColor = `#${(color >>> 0).toString(16).padStart(8, '0')}`;
  }

  build() {
    Row() {
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.camera'))
          .fontSize(uiFontSize(26))
          .fontColor([$r('app.color.text_primary')])
      }
      .width(PHOTO_SIZE)
      .height(PHOTO_SIZE)
      .borderRadius(UI_RADIUS_CONTROL)
      .backgroundColor($r('app.color.bg_chip'))
      .accessibilityText('拍照')
      .clickEffect(UI_CLICK_EFFECT)
      .onClick(() => this.takePhoto())

      PhotoPickerComponent({
        pickerOptions: this.options,
        pickerController: this.controller,
        onSelect: (uri: string): void => this.selectImage(uri),
        onDeselect: (uri: string): void => this.deselectImage(uri),
      })
        .layoutWeight(1)
        .height(PHOTO_SIZE)
    }
    .width('100%')
    .padding({ left: 16, top: 12, bottom: 12 })
  }
}
