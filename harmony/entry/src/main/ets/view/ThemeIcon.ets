import { ThemeIconAsset } from '../service/ThemeIconAsset';
import { ThemeColor } from '../service/ThemeColor';
import { KeyIconEntry } from '../service/AssetLibrary';

let customIconCacheJson: string = '';
let customIconCacheMap: Map<string, string> = new Map();

function customIconIndexOf(json: string, key: string): string {
  if (json.length === 0) {
    return '';
  }
  if (json !== customIconCacheJson) {
    const next: Map<string, string> = new Map();
    try {
      const list: KeyIconEntry[] = JSON.parse(json) as KeyIconEntry[];
      if (Array.isArray(list)) {
        for (const e of list) {
          if (e.key !== undefined && e.asset !== undefined && e.asset.path !== undefined) {
            next.set(e.key, e.asset.path);
          }
        }
      }
    } catch (err) {
    }
    customIconCacheMap = next;
    customIconCacheJson = json;
  }
  const hit: string | undefined = customIconCacheMap.get(key);
  return hit !== undefined ? hit : '';
}

@Component
export struct ThemeIcon {
  @Prop iconKey: string = 'nav.more';
  @Prop iconSize: number = 18;
  @Prop iconColor: string = '';
  @Prop packOverride: string = '';
  @StorageProp('iconMap') iconMapJson: string = '';
  @StorageProp('keyIconsJson') keyIconsJson: string = '';

  private themePrefix(): string {
    if (this.packOverride.length > 0) {
      return this.packOverride;
    }
    const pack: string = AppStorage.get<string>('uiIconPack') ?? '';
    if (pack.length > 0) {
      return pack;
    }
    return 'serverbox_android';
  }

  private resource(): Resource {
    switch (ThemeIconAsset.alias(this.iconKey)) {
      case 'nav.agent': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_agent.svg');
      case 'nav.cloud': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_cloud.svg');
      case 'nav.desktop': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_desktop.svg');
      case 'nav.download': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_download.svg');
      case 'nav.folder': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_folder.svg');
      case 'nav.inbox': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_inbox.svg');
      case 'nav.info': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_info.svg');
      case 'nav.translate': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_translate.svg');
      case 'nav.key': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_key.svg');
      case 'nav.more': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_more.svg');
      case 'nav.privacy': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_privacy.svg');
      case 'nav.server': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_server.svg');
      case 'nav.settings': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_settings.svg');
      case 'nav.snippet': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_snippet.svg');
      case 'nav.sort': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_sort.svg');
      case 'nav.tabs': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_tabs.svg');
      case 'nav.terminal': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_terminal.svg');
      case 'nav.tune': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_tune.svg');
      case 'nav.search': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_search.svg');
      case 'nav.refresh': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_refresh.svg');
      case 'nav.reboot': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_reboot.svg');
      case 'nav.fullscreen': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_fullscreen.svg');
      case 'nav.delete': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_delete.svg');
      case 'nav.discard': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_delete.svg');
      case 'nav.check': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_check.svg');
      case 'nav.app': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_app.svg');
      case 'nav.store': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_store.svg');
      case 'nav.back': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_back.svg');
      case 'nav.expand': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_expand.svg');
      case 'nav.collapse': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_collapse.svg');
      case 'nav.themeMode': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_theme_mode.svg');
      case 'nav.palette': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_palette.svg');
      case 'nav.wallpaper': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_wallpaper.svg');
      case 'nav.scheme': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_scheme.svg');
      case 'nav.iconPack': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_iconpack.svg');
      case 'nav.font': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_font.svg');
      case 'nav.light': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_light.svg');
      case 'nav.dark': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_dark.svg');
      case 'nav.add': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_add.svg');
      case 'nav.save': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_save.svg');
      case 'nav.edit': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_edit.svg');
      case 'nav.copy': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_copy.svg');
      case 'nav.share': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_share.svg');
      case 'nav.close': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_close.svg');
      case 'nav.play': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_play.svg');
      case 'nav.power': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_power.svg');
      case 'nav.home': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_home.svg');
      case 'nav.up': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_up.svg');
      case 'nav.down': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_down.svg');
      case 'nav.drag': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_drag.svg');
      case 'nav.swap': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_swap.svg');
      case 'nav.chevronRight': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_chevron_right.svg');
      case 'nav.process': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_process.svg');
      case 'nav.users': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_users.svg');
      case 'nav.schedule': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_schedule.svg');
      case 'nav.lineHeight': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_line_height.svg');
      case 'nav.motion': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_motion.svg');
      case 'nav.eyeOff': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_eye_off.svg');
      case 'nav.eye': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_eye.svg');
      case 'nav.blur': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_blur.svg');
      case 'nav.lock': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_lock.svg');
      case 'nav.unlock': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_unlock.svg');
      case 'nav.disk': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_disk.svg');
      case 'nav.net': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_net.svg');
      case 'nav.traffic': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_traffic.svg');
      case 'nav.restartAlt': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_restart_alt.svg');
      case 'nav.undo': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_undo.svg');
      case 'nav.searchOff': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_search_off.svg');
      case 'key.docker': return $rawfile('store/packages/' + this.themePrefix() + '/icons/key_docker.svg');
      case 'key.services': return $rawfile('store/packages/' + this.themePrefix() + '/icons/key_services.svg');
      case 'key.ports': return $rawfile('store/packages/' + this.themePrefix() + '/icons/key_ports.svg');
      case 'key.storage': return $rawfile('store/packages/' + this.themePrefix() + '/icons/key_storage.svg');
      case 'key.share': return $rawfile('store/packages/' + this.themePrefix() + '/icons/key_share.svg');
      case 'tab.server': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_server.svg');
      case 'tab.ssh': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_ssh.svg');
      case 'tab.file': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_file.svg');
      case 'tab.snippet': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_snippet.svg');
      case 'tab.agent': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_agent.svg');
      case 'tab.benchmark': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_benchmark.svg');
      case 'tab.remoteDesktop': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_remoteDesktop.svg');
      case 'tab.virt': return $rawfile('store/packages/' + this.themePrefix() + '/icons/tab_virt.svg');
      case 'nav.globe': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_globe.svg');
      case 'nav.viewAgenda': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_view_agenda.svg');
      case 'nav.viewList': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_view_list.svg');
      case 'nav.gridView': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_grid_view.svg');
      case 'nav.autoMode': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_auto_mode.svg');
      case 'nav.memory': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_memory.svg');
      case 'nav.ram': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_ram.svg');
      case 'nav.swapHoriz': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_swap_horiz.svg');
      case 'nav.hdd': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_hdd.svg');
      case 'nav.network': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_network.svg');
      case 'nav.transfer': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_transfer.svg');
      case 'nav.chartBar': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_chart_bar.svg');
        case 'nav.showChart': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_show_chart.svg');
        case 'nav.rename': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_rename.svg');
        case 'nav.accountBox': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_account_box.svg');
        case 'nav.password': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_password.svg');
        case 'nav.sell': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_sell.svg');
        case 'nav.bolt': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_bolt.svg');
        case 'nav.number123': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_123.svg');
        case 'nav.tipsAndUpdates': return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_tips_and_updates.svg');
      default: return $rawfile('store/packages/' + this.themePrefix() + '/icons/nav_more.svg');
    }
  }

  private customUri(): string {
    const path: string = customIconIndexOf(this.keyIconsJson, ThemeIconAsset.alias(this.iconKey));
    if (path.length === 0) {
      return '';
    }
    if (!ThemeIconAsset.exists(path)) {
      return '';
    }
    return ThemeIconAsset.displayUrl(path);
  }

  private packUri(): string {
    const custom: string = this.customUri();
    if (custom.length > 0) {
      return custom;
    }
    return ThemeIconAsset.packOnly(this.iconMapJson, this.iconKey);
  }

  build() {
    if (this.packUri().length > 0) {
      Image(this.packUri())
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .fillColor(this.iconColor.length > 0 ? this.iconColor : ThemeColor.token('onSurfaceVariant'))
    } else {
      Image(this.resource())
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .fillColor(this.iconColor.length > 0 ? this.iconColor : ThemeColor.token('onSurfaceVariant'))
    }
  }
}
