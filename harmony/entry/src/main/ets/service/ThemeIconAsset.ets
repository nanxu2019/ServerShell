import fs from '@ohos.file.fs';
import { common } from '@kit.AbilityKit';
import { fileUri } from '@kit.CoreFileKit';
import { IconDef } from './ThemeUtil';
import { ThemeTokens } from './ThemeTokens';

export class ThemeIconAsset {
  private static dir: string = '';

  private static files: string[] = [
    'nav_agent.svg', 'nav_cloud.svg', 'nav_desktop.svg', 'nav_download.svg',
    'nav_folder.svg', 'nav_inbox.svg', 'nav_info.svg', 'nav_key.svg',
    'nav_more.svg', 'nav_privacy.svg', 'nav_server.svg', 'nav_settings.svg',
    'nav_snippet.svg', 'nav_sort.svg', 'nav_tabs.svg', 'nav_terminal.svg',
    'nav_tune.svg', 'tab_server.svg', 'tab_ssh.svg', 'tab_file.svg',
    'tab_snippet.svg', 'tab_agent.svg', 'tab_benchmark.svg',
    'tab_remoteDesktop.svg', 'tab_virt.svg',
    'nav_search.svg', 'nav_refresh.svg', 'nav_delete.svg', 'nav_check.svg', 'nav_app.svg', 'nav_store.svg', 'nav_back.svg', 'nav_expand.svg', 'nav_collapse.svg',
    'nav_theme_mode.svg', 'nav_palette.svg', 'nav_wallpaper.svg', 'nav_scheme.svg', 'nav_iconpack.svg',
    'nav_font.svg', 'nav_light.svg', 'nav_dark.svg',
    'nav_add.svg', 'nav_save.svg', 'nav_edit.svg', 'nav_copy.svg',
    'nav_share.svg', 'nav_close.svg', 'nav_play.svg', 'nav_power.svg',
    'nav_home.svg', 'nav_up.svg', 'nav_down.svg', 'nav_swap.svg', 'nav_drag.svg',
    'nav_chevron_right.svg', 'nav_process.svg', 'nav_users.svg', 'nav_schedule.svg',
    'nav_line_height.svg', 'nav_motion.svg', 'nav_eye_off.svg', 'nav_blur.svg',
    'nav_disk.svg', 'nav_net.svg', 'nav_traffic.svg', 'nav_translate.svg',
    'nav_fullscreen.svg', 'nav_reboot.svg', 'nav_lock.svg', 'nav_unlock.svg',
    'nav_restart_alt.svg', 'nav_undo.svg', 'nav_search_off.svg',
    'key_docker.svg', 'key_services.svg', 'key_ports.svg', 'key_storage.svg', 'key_share.svg',
    'tab_server_selected.svg', 'tab_ssh_selected.svg', 'tab_file_selected.svg', 'tab_snippet_selected.svg',
    'tab_agent_selected.svg', 'tab_benchmark_selected.svg', 'tab_remoteDesktop_selected.svg', 'tab_virt_selected.svg'
  ];

  static ensureBuiltinUiIcons(context: common.UIAbilityContext): void {
    console.info('ThemeIconAsset ensure start dir=' + context.filesDir);
    try {
      const dir: string = context.filesDir + '/store_icons/ui';
      ThemeIconAsset.dir = dir;
      try {
        fs.mkdirSync(dir, true);
      } catch (err) {
      }
      for (const file of ThemeIconAsset.files) {
        const dest: string = dir + '/' + file;
        if (fs.accessSync(dest)) {
          continue;
        }
        const data: Uint8Array = context.resourceManager.getRawFileContentSync(
          'store/packages/serverbox_android/icons/' + file);
        const out = fs.openSync(dest,
          fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        fs.writeSync(out.fd, data.buffer);
        fs.closeSync(out);
      }
      console.info('ThemeIconAsset ensure done');
    } catch (err) {
      console.error('ThemeIconAsset ensure failed: ' +
        ((err as Error).message !== undefined ? (err as Error).message : 'unknown'));
    }
  }

  static resolve(tokensJson: string, key: string): string {
    if (tokensJson.length > 0) {
      const tokens: ThemeTokens | null = ThemeTokens.fromJson(tokensJson);
      if (tokens !== null) {
        const path: string | undefined = tokens.icons.get(ThemeIconAsset.alias(key));
        if (path !== undefined && path.length > 0 && ThemeIconAsset.exists(path)) {
          return ThemeIconAsset.uri(path);
        }
      }
    }
    return ThemeIconAsset.builtin(key);
  }

  static themeOnly(tokensJson: string, key: string): string {
    if (tokensJson.length === 0) {
      return '';
    }
    const tokens: ThemeTokens | null = ThemeTokens.fromJson(tokensJson);
    if (tokens === null) {
      return '';
    }
    const path: string | undefined = tokens.icons.get(ThemeIconAsset.alias(key));
    if (path !== undefined && path.length > 0 && ThemeIconAsset.exists(path)) {
      return ThemeIconAsset.uri(path);
    }
    return '';
  }

  static packOnly(iconMapJson: string, key: string): string {
    if (iconMapJson.length === 0) {
      return '';
    }
    try {
      const icons: IconDef[] = JSON.parse(iconMapJson) as IconDef[];
      const normalized: string = ThemeIconAsset.alias(key).toLowerCase();
      for (const icon of icons) {
        if (icon.name.toLowerCase() === normalized && icon.url.length > 0
          && ThemeIconAsset.exists(icon.url)) {
          return ThemeIconAsset.uri(icon.url);
        }
        for (const ext of icon.extensions) {
          if (ext.toLowerCase() === normalized && icon.url.length > 0
            && ThemeIconAsset.exists(icon.url)) {
            return ThemeIconAsset.uri(icon.url);
          }
        }
      }
    } catch (err) {
    }
    return '';
  }

  static resolveAll(tokensJson: string, iconMapJson: string, key: string): string {
    const fromTheme: string = ThemeIconAsset.resolve(tokensJson, key);
    if (fromTheme.length > 0) {
      return fromTheme;
    }
    if (iconMapJson.length > 0) {
      try {
        const icons: IconDef[] = JSON.parse(iconMapJson) as IconDef[];
        const normalized: string = ThemeIconAsset.alias(key).toLowerCase();
        for (const icon of icons) {
          if (icon.name.toLowerCase() === normalized && icon.url.length > 0
            && ThemeIconAsset.exists(icon.url)) {
            return ThemeIconAsset.uri(icon.url);
          }
          for (const ext of icon.extensions) {
            if (ext.toLowerCase() === normalized && ThemeIconAsset.exists(icon.url)) {
              return ThemeIconAsset.uri(icon.url);
            }
          }
        }
      } catch (err) {
      }
    }
    return '';
  }

  static keyForGlyph(glyph: string): string {
    switch (glyph) {
      case '⚙': return 'nav.settings';
      case '🎨': case '🖌': case '🌓': return 'nav.tune';
      case '🛡': case '🔒': return 'nav.privacy';
      case '⌨': case '>_': return 'nav.terminal';
      case '▤': return 'nav.tabs';
      case '🔑': return 'nav.key';
      case '🖥': case '🔳': return 'nav.desktop';
      case '☀': case '🌙': return 'nav.settings';
      case '✦': return 'tab.snippet';
      case '▣': return 'tab.file';
      case '⇅': return 'nav.sort';
      case '⇕': return 'nav.lineHeight';
      case '⇄': return 'nav.swap';
      case '⇵': return 'nav.traffic';
      case '◎': return 'nav.disk';
      case '⊕': return 'nav.net';
      case '📱': return 'nav.power';
      case '🌀': return 'nav.motion';
      case '👁': return 'nav.eyeOff';
      case '◐': return 'nav.blur';
      case '🗑': return 'nav.more';
      default: return 'nav.more';
    }
  }

  static alias(key: string): string {
    switch (key) {
      case 'general': case 'services': case 'settings': return 'nav.settings';
      case 'appearance': case 'theme': case 'themeSeed': return 'nav.tune';
      case 'privacy': case 'keepAwake': return 'nav.privacy';
      case 'shortcut': case 'terminal': return 'nav.terminal';
      case 'home': case 'storage': case 'dir': case 'memory': return 'nav.folder';
      case 'tabs': return 'nav.tabs';
      case 'privateKey': return 'nav.key';
      case 'desktop': case 'render': case 'softInput': return 'nav.desktop';
      case 'light': case 'dark': return 'nav.settings';
      case 'snippet': case 'snippets': return 'tab.snippet';
      case 'file': case 'files': return 'tab.file';
      case 'server': case 'servers': return 'tab.server';
      case 'ssh': return 'tab.ssh';
      case 'sort': return 'nav.sort';
      case 'more': return 'nav.more';
      case 'info': return 'nav.info';
      case 'download': return 'nav.download';
      case 'cloud': return 'nav.cloud';
      case 'discard': case 'nav.discard': return 'nav.delete';
      default: return key;
    }
  }

  private static builtin(key: string): string {
    if (ThemeIconAsset.dir.length === 0) {
      return '';
    }
    const alias: string = ThemeIconAsset.alias(key).replace(/\./g, '_').replace(/\.selected$/, '');
    const dest: string = ThemeIconAsset.dir + '/' + alias + '.svg';
    if (!ThemeIconAsset.exists(dest)) {
      return '';
    }
    return ThemeIconAsset.uri(dest);
  }

  static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (err) {
      return false;
    }
  }

  private static uri(path: string): string {
    if (path.startsWith('file://') || !path.startsWith('/data/storage/')) {
      return path;
    }
    try {
      return fileUri.getUriFromPath(path);
    } catch (err) {
      return path;
    }
  }

  static displayUrl(path: string): string {
    return ThemeIconAsset.uri(path);
  }
}
