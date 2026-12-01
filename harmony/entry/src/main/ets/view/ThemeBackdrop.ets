import { ThemeTokens } from '../service/ThemeTokens';
import { ThemeIconAsset } from '../service/ThemeIconAsset';
import { AssetLibrary } from '../service/AssetLibrary';

@Component
export struct ThemeBackdrop {
  @StorageProp('themeTokens') tokensJson: string = '';
  @StorageProp('customBackground') customBackground: string = '';

  private customUrl(): string {
    if (this.customBackground.length === 0 || !ThemeIconAsset.exists(this.customBackground)) {
      return '';
    }
    return AssetLibrary.displayUrl(this.customBackground);
  }

  private bgUrl(): string {
    const tokens: ThemeTokens | null = ThemeTokens.fromJson(this.tokensJson);
    if (tokens === null || tokens.backgroundImage.length === 0 ||
      !ThemeIconAsset.exists(tokens.backgroundImage)) {
      return '';
    }
    return ThemeIconAsset.displayUrl(tokens.backgroundImage);
  }

  private bgOpacity(): number {
    if (this.customUrl().length > 0) {
      const tokens: ThemeTokens | null = ThemeTokens.fromJson(this.tokensJson);
      const fallback: number = tokens === null ? 0.35 : Math.min(0.6, Math.max(0, tokens.backgroundOpacity));
      return fallback > 0 ? fallback : 0.35;
    }
    const tokens: ThemeTokens | null = ThemeTokens.fromJson(this.tokensJson);
    if (tokens === null) {
      return 0;
    }
    return Math.min(0.6, Math.max(0, tokens.backgroundOpacity));
  }

  private bgBlur(): number {
    const tokens: ThemeTokens | null = ThemeTokens.fromJson(this.tokensJson);
    return tokens === null ? 0 : Math.min(30, Math.max(0, tokens.backgroundBlur));
  }

  build() {
    Stack() {
      if (this.customUrl().length > 0) {
        Image(this.customUrl())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .opacity(this.bgOpacity())
          .blur(this.bgBlur())
      } else if (this.bgUrl().length > 0) {
        Image(this.bgUrl())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .opacity(this.bgOpacity())
          .blur(this.bgBlur())
      }
    }
    .width('100%')
    .height('100%')
  }
}
