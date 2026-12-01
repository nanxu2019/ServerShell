import { FilePage } from './FilePage';
import { ThemeColor } from '../service/ThemeColor';

@Component
export struct FileTab {
  build() {
    Column() {
      FilePage()
    }
    .width('100%')
    .height('100%')
  }
}
