import 'l10n/generated/strings.dart';
import 'widgets/line_icon.dart';

/// Candidate migrations from references in the host. Brand marks stay separate.
/// Keeping aliases as names avoids shipping a second copy of the old icon fonts.
const legacyNames = <AnxGlyph, String>{
  AnxGlyph.back:
      'Icons.arrow_back EvaIcons.arrow_ios_back_outline EvaIcons.chevron_left',
  AnxGlyph.forward:
      'Icons.arrow_forward Icons.arrow_forward_ios Icons.chevron_right EvaIcons.chevron_right',
  AnxGlyph.search: 'Icons.search',
  AnxGlyph.add: 'Icons.add Icons.add_circle_outline',
  AnxGlyph.remove: 'Icons.remove_circle',
  AnxGlyph.close:
      'Icons.close Icons.clear Bootstrap.x EvaIcons.close_circle OctIcons.x_circle',
  AnxGlyph.check: 'Icons.check Icons.done',
  AnxGlyph.more: 'Icons.more_horiz Icons.more_vert EvaIcons.more_vertical',
  AnxGlyph.book:
      'EvaIcons.book_open Icons.menu_book_outlined Icons.menu_book_rounded Icons.auto_stories',
  AnxGlyph.shelf:
      'Icons.book Icons.book_rounded Icons.book_outlined EvaIcons.book',
  AnxGlyph.bookmark:
      'Icons.bookmark Icons.bookmark_border EvaIcons.bookmark EvaIcons.bookmark_outline',
  AnxGlyph.note:
      'Icons.note Icons.note_alt_outlined Icons.sticky_note_2_outlined',
  AnxGlyph.headphones: 'Icons.headphones EvaIcons.headphones',
  AnxGlyph.sliders: 'Icons.tune Icons.tune_rounded',
  AnxGlyph.download:
      'Icons.download Icons.file_download_outlined Icons.cloud_download',
  AnxGlyph.refresh:
      'Icons.sync Icons.refresh Icons.cached Icons.sync_outlined EvaIcons.refresh',
  AnxGlyph.tag: 'Icons.label_important EvaIcons.pricetags_outline',
  AnxGlyph.star: 'Icons.star Icons.star_outline',
  AnxGlyph.settings:
      'EvaIcons.settings_2 Icons.settings Icons.settings_outlined',
  AnxGlyph.contents: 'Icons.toc',
  AnxGlyph.clock: 'Icons.access_time EvaIcons.clock_outline',
  AnxGlyph.grid: 'Icons.grid_view Icons.grid_view_rounded',
  AnxGlyph.list: 'Icons.table_chart',
  AnxGlyph.chart:
      'Icons.show_chart Icons.bar_chart Icons.bar_chart_rounded EvaIcons.activity_outline',
  AnxGlyph.spark: 'Icons.auto_awesome Icons.auto_awesome_outlined',
  AnxGlyph.heart: 'Icons.favorite',
  AnxGlyph.moon: 'Icons.dark_mode Icons.nightlight_outlined Icons.brightness_2',
  AnxGlyph.sun: 'Icons.light_mode Icons.brightness_5',
  AnxGlyph.edit:
      'Icons.edit Icons.edit_document Icons.edit_outlined EvaIcons.edit EvaIcons.edit_2_outline',
  AnxGlyph.trash:
      'Icons.delete Icons.delete_outline EvaIcons.trash EvaIcons.trash_2',
  AnxGlyph.copy: 'Icons.copy EvaIcons.copy',
  AnxGlyph.share:
      'Icons.share Icons.ios_share EvaIcons.share EvaIcons.share_outline',
  AnxGlyph.cloud: 'Icons.cloud Bootstrap.cloud',
  AnxGlyph.upload:
      'Icons.cloud_upload Icons.file_upload_outlined EvaIcons.cloud_upload',
  AnxGlyph.play:
      'Icons.play_arrow Icons.play_arrow_rounded Icons.play_circle_outline EvaIcons.play_circle_outline',
  AnxGlyph.pause: 'Icons.pause EvaIcons.pause_circle_outline',
  AnxGlyph.stop: 'Icons.stop EvaIcons.stop_circle_outline',
  AnxGlyph.next: 'EvaIcons.arrowhead_right',
  AnxGlyph.previous: 'EvaIcons.arrowhead_left',
  AnxGlyph.timer: 'Icons.timer_outlined',
  AnxGlyph.type:
      'Icons.text_fields Icons.format_size Icons.font_download Icons.font_download_outlined',
  AnxGlyph.translate:
      'Icons.translate Icons.translate_outlined Icons.g_translate',
  AnxGlyph.quote: 'Icons.format_quote',
  AnxGlyph.alignLeft: 'Icons.format_align_left',
  AnxGlyph.alignCenter: 'Icons.format_align_center',
  AnxGlyph.alignRight: 'Icons.format_align_right',
  AnxGlyph.alignJustify: 'Icons.format_align_justify',
  AnxGlyph.info: 'Icons.info_outline Icons.info_outline_rounded',
  AnxGlyph.alert: 'Icons.error Icons.error_outline Icons.warning_rounded',
  AnxGlyph.done:
      'Icons.check_circle Icons.check_circle_outline EvaIcons.checkmark_circle EvaIcons.checkmark_circle_2',
  AnxGlyph.filter: 'EvaIcons.funnel EvaIcons.funnel_outline',
  AnxGlyph.sort: 'Icons.sort',
  AnxGlyph.calendar:
      'Icons.calendar_month Icons.calendar_today Icons.calendar_today_outlined',
  AnxGlyph.message: 'Icons.chat EvaIcons.message_circle_outline',
  AnxGlyph.send: 'Icons.send',
  AnxGlyph.eye: 'Icons.visibility',
  AnxGlyph.palette:
      'Icons.palette Icons.palette_outlined Icons.color_lens Icons.color_lens_outlined',
  AnxGlyph.expand: 'Icons.expand_more Icons.keyboard_arrow_down',
  AnxGlyph.collapse: 'Icons.expand_less Icons.keyboard_arrow_up',
  AnxGlyph.menu: 'Icons.menu',
};

Map<String, List<AnxGlyph>> iconGroups(Strings l) => {
  l.navigation: const [
    AnxGlyph.shelf,
    AnxGlyph.chart,
    AnxGlyph.spark,
    AnxGlyph.note,
    AnxGlyph.settings,
    AnxGlyph.back,
    AnxGlyph.forward,
    AnxGlyph.more,
    AnxGlyph.menu,
    AnxGlyph.expand,
    AnxGlyph.collapse,
    AnxGlyph.close,
  ],
  l.library: const [
    AnxGlyph.search,
    AnxGlyph.add,
    AnxGlyph.grid,
    AnxGlyph.list,
    AnxGlyph.filter,
    AnxGlyph.sort,
    AnxGlyph.tag,
    AnxGlyph.heart,
    AnxGlyph.star,
    AnxGlyph.calendar,
  ],
  l.reading: const [
    AnxGlyph.book,
    AnxGlyph.contents,
    AnxGlyph.bookmark,
    AnxGlyph.quote,
    AnxGlyph.translate,
    AnxGlyph.type,
    AnxGlyph.alignLeft,
    AnxGlyph.alignCenter,
    AnxGlyph.alignRight,
    AnxGlyph.alignJustify,
  ],
  l.media: const [
    AnxGlyph.headphones,
    AnxGlyph.previous,
    AnxGlyph.play,
    AnxGlyph.pause,
    AnxGlyph.next,
    AnxGlyph.stop,
    AnxGlyph.timer,
    AnxGlyph.clock,
  ],
  l.editing: const [
    AnxGlyph.edit,
    AnxGlyph.copy,
    AnxGlyph.share,
    AnxGlyph.trash,
    AnxGlyph.remove,
    AnxGlyph.check,
    AnxGlyph.message,
    AnxGlyph.send,
  ],
  l.tools: const [
    AnxGlyph.sliders,
    AnxGlyph.moon,
    AnxGlyph.sun,
    AnxGlyph.palette,
    AnxGlyph.eye,
    AnxGlyph.download,
    AnxGlyph.upload,
    AnxGlyph.cloud,
    AnxGlyph.refresh,
    AnxGlyph.info,
    AnxGlyph.alert,
    AnxGlyph.done,
  ],
};
