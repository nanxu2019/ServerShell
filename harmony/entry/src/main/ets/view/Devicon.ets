import { ThemeIconAsset } from '../service/ThemeIconAsset';

@Component
export struct Devicon {
  @Prop ext: string = 'default';
  @Prop iconSize: number = 24;
  @StorageProp('iconMap') iconMapJson: string = '';

  private packUri(): string {
    return ThemeIconAsset.packOnly(this.iconMapJson, this.ext);
  }

  private resource(): Resource {
    let name = this.ext.toLowerCase();
    if (name.startsWith('.')) {
      name = name.substring(1);
    }
    const aliases: Record<string, string> = {
      'yml': 'yml', 'yaml': 'yml', 'py': 'py', 'js': 'js', 'ts': 'ts',
      'tsx': 'tsx', 'jsx': 'jsx', 'html': 'html', 'css': 'css',
      'scss': 'scss', 'sass': 'sass', 'json': 'json', 'md': 'md',
      'java': 'java', 'go': 'go', 'rs': 'rs', 'rb': 'rb', 'php': 'php',
      'swift': 'swift', 'dart': 'dart', 'cpp': 'cpp', 'c': 'c',
      'h': 'c', 'hpp': 'cpp', 'sh': 'sh', 'sql': 'default',
      'xml': 'xml', 'vue': 'vue', 'kt': 'kt', 'lua': 'lua',
      'dockerfile': 'dockerfile', 'gitignore': 'gitignore',
      'graphql': 'graphql', 'erl': 'erl', 'ex': 'ex', 'pl': 'pl',
      'dir': 'dir', 'link': 'link', 'conf': 'conf', 'default': 'default'
    };
    const file = aliases[name] !== undefined ? aliases[name] : 'default';
    return $rawfile('store/icons/serverbox.devicons/icons/file_' + file + '.svg');
  }

  build() {
    if (this.packUri().length > 0) {
      Image(this.packUri())
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
    } else {
      Image(this.resource())
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
    }
  }
}
