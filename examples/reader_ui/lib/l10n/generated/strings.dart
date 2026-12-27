import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'strings_en.dart';
import 'strings_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of Strings
/// returned by `Strings.of(context)`.
///
/// Applications need to include `Strings.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/strings.dart';
///
/// return MaterialApp(
///   localizationsDelegates: Strings.localizationsDelegates,
///   supportedLocales: Strings.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the Strings.supportedLocales
/// property.
abstract class Strings {
  Strings(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static Strings of(BuildContext context) {
    return Localizations.of<Strings>(context, Strings)!;
  }

  static const LocalizationsDelegate<Strings> delegate = _StringsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh', 'CN'),
    Locale('zh'),
  ];

  /// No description provided for @advancedMaterial.
  ///
  /// In en, this message translates to:
  /// **'Advanced material'**
  String get advancedMaterial;

  /// No description provided for @standardMaterial.
  ///
  /// In en, this message translates to:
  /// **'Standard material'**
  String get standardMaterial;

  /// No description provided for @inkMaterial.
  ///
  /// In en, this message translates to:
  /// **'E-Ink'**
  String get inkMaterial;

  /// No description provided for @advancedTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced controls'**
  String get advancedTitle;

  /// No description provided for @feedbackTab.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get feedbackTab;

  /// No description provided for @actionTab.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get actionTab;

  /// No description provided for @pickerTab.
  ///
  /// In en, this message translates to:
  /// **'Pickers'**
  String get pickerTab;

  /// No description provided for @layoutTab.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get layoutTab;

  /// No description provided for @shelfTab.
  ///
  /// In en, this message translates to:
  /// **'Shelf'**
  String get shelfTab;

  /// No description provided for @dataState.
  ///
  /// In en, this message translates to:
  /// **'Library states'**
  String get dataState;

  /// No description provided for @emptyLabel.
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get emptyLabel;

  /// No description provided for @errorLabel.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get errorLabel;

  /// No description provided for @retryLabel.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retryLabel;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the library'**
  String get errorTitle;

  /// No description provided for @errorDetail.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get errorDetail;

  /// No description provided for @emptyDetail.
  ///
  /// In en, this message translates to:
  /// **'Add a book to start reading.'**
  String get emptyDetail;

  /// No description provided for @syncLabel.
  ///
  /// In en, this message translates to:
  /// **'Sync reading progress'**
  String get syncLabel;

  /// No description provided for @syncReady.
  ///
  /// In en, this message translates to:
  /// **'All changes synced'**
  String get syncReady;

  /// No description provided for @syncDetail.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks, notes and reading positions'**
  String get syncDetail;

  /// No description provided for @startSync.
  ///
  /// In en, this message translates to:
  /// **'Run demo'**
  String get startSync;

  /// No description provided for @showNotice.
  ///
  /// In en, this message translates to:
  /// **'Show notice'**
  String get showNotice;

  /// No description provided for @badgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Unread count'**
  String get badgeTitle;

  /// No description provided for @activityHeading.
  ///
  /// In en, this message translates to:
  /// **'Sync and notifications'**
  String get activityHeading;

  /// No description provided for @disclosureTitle.
  ///
  /// In en, this message translates to:
  /// **'What gets synced?'**
  String get disclosureTitle;

  /// No description provided for @menuHeading.
  ///
  /// In en, this message translates to:
  /// **'Book actions'**
  String get menuHeading;

  /// No description provided for @menuHelp.
  ///
  /// In en, this message translates to:
  /// **'Hold or right-click a book for more actions. Swipe to reveal shortcuts.'**
  String get menuHelp;

  /// No description provided for @moveLabel.
  ///
  /// In en, this message translates to:
  /// **'Move to'**
  String get moveLabel;

  /// No description provided for @removeItem.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeItem;

  /// No description provided for @movedLabel.
  ///
  /// In en, this message translates to:
  /// **'Moved'**
  String get movedLabel;

  /// No description provided for @sampleFolders.
  ///
  /// In en, this message translates to:
  /// **'Reading,Later,Archive'**
  String get sampleFolders;

  /// No description provided for @readerTools.
  ///
  /// In en, this message translates to:
  /// **'Reading tools'**
  String get readerTools;

  /// No description provided for @askSample.
  ///
  /// In en, this message translates to:
  /// **'Ask about this passage'**
  String get askSample;

  /// No description provided for @askHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a question'**
  String get askHint;

  /// No description provided for @sendLabel.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get sendLabel;

  /// No description provided for @localAnswer.
  ///
  /// In en, this message translates to:
  /// **'Sample reply · The author imagines the sky as a letter and the tide as its messenger.'**
  String get localAnswer;

  /// No description provided for @localHint.
  ///
  /// In en, this message translates to:
  /// **'Local demo only. No requests are sent.'**
  String get localHint;

  /// No description provided for @timeLabel.
  ///
  /// In en, this message translates to:
  /// **'Reading reminder'**
  String get timeLabel;

  /// No description provided for @hoursLabel.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get hoursLabel;

  /// No description provided for @minutesLabel.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get minutesLabel;

  /// No description provided for @dateRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'Reading period'**
  String get dateRangeLabel;

  /// No description provided for @chooseEnd.
  ///
  /// In en, this message translates to:
  /// **'Choose an end date'**
  String get chooseEnd;

  /// No description provided for @pickLabels.
  ///
  /// In en, this message translates to:
  /// **'Filter by tag'**
  String get pickLabels;

  /// No description provided for @topicNames.
  ///
  /// In en, this message translates to:
  /// **'Literature,Travel,History,Nature,Art,Design,Fiction,Essays'**
  String get topicNames;

  /// No description provided for @splitLabel.
  ///
  /// In en, this message translates to:
  /// **'Resize columns'**
  String get splitLabel;

  /// No description provided for @splitHelp.
  ///
  /// In en, this message translates to:
  /// **'Drag the divider or focus it and use the arrow keys.'**
  String get splitHelp;

  /// No description provided for @addCard.
  ///
  /// In en, this message translates to:
  /// **'Add card'**
  String get addCard;

  /// No description provided for @resizeCard.
  ///
  /// In en, this message translates to:
  /// **'Change width'**
  String get resizeCard;

  /// No description provided for @cardHelp.
  ///
  /// In en, this message translates to:
  /// **'Drag cards to reorder. Switch between half and full width.'**
  String get cardHelp;

  /// No description provided for @shelfHelp.
  ///
  /// In en, this message translates to:
  /// **'Hold and drag a cover to another position or folder. Tap a cover for more options.'**
  String get shelfHelp;

  /// No description provided for @moveEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get moveEarlier;

  /// No description provided for @moveLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get moveLater;

  /// No description provided for @showTools.
  ///
  /// In en, this message translates to:
  /// **'Show actions'**
  String get showTools;

  /// No description provided for @hideTools.
  ///
  /// In en, this message translates to:
  /// **'Hide actions'**
  String get hideTools;

  /// No description provided for @studyPaper.
  ///
  /// In en, this message translates to:
  /// **'Folio'**
  String get studyPaper;

  /// No description provided for @studySpace.
  ///
  /// In en, this message translates to:
  /// **'Bare'**
  String get studySpace;

  /// No description provided for @studyLight.
  ///
  /// In en, this message translates to:
  /// **'Lumen'**
  String get studyLight;

  /// No description provided for @studyControls.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get studyControls;

  /// No description provided for @gallery.
  ///
  /// In en, this message translates to:
  /// **'Components'**
  String get gallery;

  /// No description provided for @motion.
  ///
  /// In en, this message translates to:
  /// **'Motion'**
  String get motion;

  /// No description provided for @reduced.
  ///
  /// In en, this message translates to:
  /// **'Reduced by system'**
  String get reduced;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @primary.
  ///
  /// In en, this message translates to:
  /// **'Primary'**
  String get primary;

  /// No description provided for @secondary.
  ///
  /// In en, this message translates to:
  /// **'Secondary'**
  String get secondary;

  /// No description provided for @icons.
  ///
  /// In en, this message translates to:
  /// **'Icon buttons'**
  String get icons;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add to shelf'**
  String get add;

  /// No description provided for @added.
  ///
  /// In en, this message translates to:
  /// **'On shelf'**
  String get added;

  /// No description provided for @read.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get read;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get done;

  /// No description provided for @bookmark.
  ///
  /// In en, this message translates to:
  /// **'Bookmark'**
  String get bookmark;

  /// No description provided for @note.
  ///
  /// In en, this message translates to:
  /// **'Annotate'**
  String get note;

  /// No description provided for @listen.
  ///
  /// In en, this message translates to:
  /// **'Listen'**
  String get listen;

  /// No description provided for @slider.
  ///
  /// In en, this message translates to:
  /// **'Slider'**
  String get slider;

  /// No description provided for @segments.
  ///
  /// In en, this message translates to:
  /// **'Segments'**
  String get segments;

  /// No description provided for @left.
  ///
  /// In en, this message translates to:
  /// **'Align left'**
  String get left;

  /// No description provided for @center.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get center;

  /// No description provided for @right.
  ///
  /// In en, this message translates to:
  /// **'Align right'**
  String get right;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @stepper.
  ///
  /// In en, this message translates to:
  /// **'Stepper'**
  String get stepper;

  /// No description provided for @decrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get decrease;

  /// No description provided for @increase.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get increase;

  /// No description provided for @switches.
  ///
  /// In en, this message translates to:
  /// **'Switches'**
  String get switches;

  /// No description provided for @first.
  ///
  /// In en, this message translates to:
  /// **'First switch'**
  String get first;

  /// No description provided for @second.
  ///
  /// In en, this message translates to:
  /// **'Second switch'**
  String get second;

  /// No description provided for @fallback.
  ///
  /// In en, this message translates to:
  /// **'Using solid material'**
  String get fallback;

  /// No description provided for @controls.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get controls;

  /// No description provided for @surfaces.
  ///
  /// In en, this message translates to:
  /// **'Surfaces'**
  String get surfaces;

  /// No description provided for @border.
  ///
  /// In en, this message translates to:
  /// **'Border'**
  String get border;

  /// No description provided for @card.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get card;

  /// No description provided for @sheet.
  ///
  /// In en, this message translates to:
  /// **'Sheet'**
  String get sheet;

  /// No description provided for @dialog.
  ///
  /// In en, this message translates to:
  /// **'Dialog'**
  String get dialog;

  /// No description provided for @thin.
  ///
  /// In en, this message translates to:
  /// **'Thin'**
  String get thin;

  /// No description provided for @bold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get bold;

  /// No description provided for @doubleLine.
  ///
  /// In en, this message translates to:
  /// **'Double'**
  String get doubleLine;

  /// No description provided for @progress.
  ///
  /// In en, this message translates to:
  /// **'Reading progress'**
  String get progress;

  /// No description provided for @chapter.
  ///
  /// In en, this message translates to:
  /// **'Ch. 7 · Tides'**
  String get chapter;

  /// No description provided for @adjust.
  ///
  /// In en, this message translates to:
  /// **'Adjust progress'**
  String get adjust;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get confirm;

  /// No description provided for @question.
  ///
  /// In en, this message translates to:
  /// **'Reset progress?'**
  String get question;

  /// No description provided for @detail.
  ///
  /// In en, this message translates to:
  /// **'Only the sample progress will change. Your books are unaffected.'**
  String get detail;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @clearProgress.
  ///
  /// In en, this message translates to:
  /// **'Clear progress'**
  String get clearProgress;

  /// No description provided for @tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// No description provided for @fiction.
  ///
  /// In en, this message translates to:
  /// **'Fiction'**
  String get fiction;

  /// No description provided for @rating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get rating;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @expandSheet.
  ///
  /// In en, this message translates to:
  /// **'Expand sheet'**
  String get expandSheet;

  /// No description provided for @collapseSheet.
  ///
  /// In en, this message translates to:
  /// **'Collapse sheet'**
  String get collapseSheet;

  /// No description provided for @toc.
  ///
  /// In en, this message translates to:
  /// **'Chapters'**
  String get toc;

  /// No description provided for @chapterNames.
  ///
  /// In en, this message translates to:
  /// **'Prelude,Harbour,Salt and fog,Lighthouse,Islands,Drift,Tides,Polaris,Night sailing,Monsoon,Letters,Low tide,Return,Epilogue'**
  String get chapterNames;

  /// No description provided for @lists.
  ///
  /// In en, this message translates to:
  /// **'Lists'**
  String get lists;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Find a book'**
  String get searchHint;

  /// No description provided for @noResults.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get noResults;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @choice.
  ///
  /// In en, this message translates to:
  /// **'Radio'**
  String get choice;

  /// No description provided for @multi.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get multi;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @group.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get group;

  /// No description provided for @details.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get details;

  /// No description provided for @local.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get local;

  /// No description provided for @cloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud'**
  String get cloud;

  /// No description provided for @synced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get synced;

  /// No description provided for @waiting.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get waiting;

  /// No description provided for @library.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get library;

  /// No description provided for @books.
  ///
  /// In en, this message translates to:
  /// **'Tidal Letters,Plant Time,City at Four,Among Stars,Roaming,Polar Night,Shape of Wind,Island Notes,Quiet Valley'**
  String get books;

  /// No description provided for @authors.
  ///
  /// In en, this message translates to:
  /// **'Lin Che,Zhou Mi,Cheng Guang,Lu Xingye,Nan Jin,Yu Lan,Ming Xi,Chen Yu,Su Xiao'**
  String get authors;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @reading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get reading;

  /// No description provided for @finished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get finished;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @layout.
  ///
  /// In en, this message translates to:
  /// **'Shelf layout'**
  String get layout;

  /// No description provided for @spacing.
  ///
  /// In en, this message translates to:
  /// **'Spacing'**
  String get spacing;

  /// No description provided for @compact.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get compact;

  /// No description provided for @normal.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get normal;

  /// No description provided for @airy.
  ///
  /// In en, this message translates to:
  /// **'Spacious'**
  String get airy;

  /// No description provided for @viewList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get viewList;

  /// No description provided for @viewGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get viewGrid;

  /// No description provided for @margins.
  ///
  /// In en, this message translates to:
  /// **'Margin'**
  String get margins;

  /// No description provided for @gutter.
  ///
  /// In en, this message translates to:
  /// **'Gap'**
  String get gutter;

  /// No description provided for @ink.
  ///
  /// In en, this message translates to:
  /// **'E-Ink'**
  String get ink;

  /// No description provided for @stroke.
  ///
  /// In en, this message translates to:
  /// **'Stroke'**
  String get stroke;

  /// No description provided for @iconTitle.
  ///
  /// In en, this message translates to:
  /// **'Line icon gallery'**
  String get iconTitle;

  /// No description provided for @navigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get navigation;

  /// No description provided for @editing.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get editing;

  /// No description provided for @media.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get media;

  /// No description provided for @tools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get tools;

  /// No description provided for @references.
  ///
  /// In en, this message translates to:
  /// **'Source icons'**
  String get references;

  /// No description provided for @closeSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearch;

  /// No description provided for @resetFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get resetFilters;

  /// No description provided for @showMetrics.
  ///
  /// In en, this message translates to:
  /// **'Spacing guides'**
  String get showMetrics;

  /// No description provided for @glyphNames.
  ///
  /// In en, this message translates to:
  /// **'Back,Forward,Search,Add,Remove,Close,Check,More,Read,Shelf,Bookmark,Notes,Listen,Adjust,Download,Refresh,Tag,Rating,Settings,Contents,Clock,Grid,List,Stats,AI,Favorite,Night,Day,Edit,Delete,Copy,Share,Cloud,Upload,Play,Pause,Stop,Next,Previous,Timer,Font,Translate,Quote,Left,Center,Right,Justify,Info,Warning,Done,Filter,Sort,Calendar,Chat,Send,Show,Palette,Expand,Collapse,Menu,Left,Right,Up,Down,Options,Drag,Open link,First,Last,Top,Bottom,To end,Width,Height,Swap,Swipe left,Marked,Highlight,Idea,Think,Columns,Split,Right edge,Indent,Bold,Underline,Heading,Font file,Weight,Captions,Play button,Pause button,Stop button,Timer off,New,Cancel,Erase,Clear all,Link,Save,File,Document,Folders,Image,Add image,Storage,Layers,Hierarchy,Synced,Cloud pull,Cloud push,Offline,Language,HTTP,Wi-Fi,Find Wi-Fi,Hotspot,Usage,Profile,Female,Male,Touch ID,Security,Privacy,Verified,Key off,Hidden,Blocked,Alerts,Trophy,Streak,Award,Bars,Trend,Mosaic,Compare,Contrast,Auto light,Animation,Battery,Vibrate,Locate,Restore,Update,Help,Error,Circle,Dot,Detail,Debug,Tools,Calculator,Code,Code off,Data,Developer,Table,Remove item,Skip,Book,Export,Sync,Rated,Saved mark'**
  String get glyphNames;

  /// No description provided for @panelStyle.
  ///
  /// In en, this message translates to:
  /// **'Panel'**
  String get panelStyle;

  /// No description provided for @flat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get flat;

  /// No description provided for @raised.
  ///
  /// In en, this message translates to:
  /// **'Raised'**
  String get raised;

  /// No description provided for @inset.
  ///
  /// In en, this message translates to:
  /// **'Inset'**
  String get inset;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account & privacy'**
  String get account;

  /// No description provided for @stats.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get stats;

  /// No description provided for @gestures.
  ///
  /// In en, this message translates to:
  /// **'Gestures & directions'**
  String get gestures;

  /// No description provided for @files.
  ///
  /// In en, this message translates to:
  /// **'Files & images'**
  String get files;

  /// No description provided for @typesetting.
  ///
  /// In en, this message translates to:
  /// **'Typography'**
  String get typesetting;

  /// No description provided for @network.
  ///
  /// In en, this message translates to:
  /// **'Sync & network'**
  String get network;

  /// No description provided for @development.
  ///
  /// In en, this message translates to:
  /// **'Development'**
  String get development;

  /// No description provided for @symbols.
  ///
  /// In en, this message translates to:
  /// **'Icons'**
  String get symbols;

  /// No description provided for @originals.
  ///
  /// In en, this message translates to:
  /// **'Compare'**
  String get originals;

  /// No description provided for @marks.
  ///
  /// In en, this message translates to:
  /// **'Logos'**
  String get marks;

  /// No description provided for @originalMark.
  ///
  /// In en, this message translates to:
  /// **'Original logo'**
  String get originalMark;

  /// No description provided for @sourcesHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name or source file'**
  String get sourcesHint;

  /// No description provided for @originalHint.
  ///
  /// In en, this message translates to:
  /// **'Original and new icons. Tap a row to see its files.'**
  String get originalHint;

  /// No description provided for @markHint.
  ///
  /// In en, this message translates to:
  /// **'Original logos keep their own shapes and colors.'**
  String get markHint;

  /// No description provided for @logoNames.
  ///
  /// In en, this message translates to:
  /// **'Telegram,GitHub,Markdown,Anx Reader,Claude,AI,DeepSeek,Gemini,OpenAI,OpenRouter,QQ,Requesty,Xiaohongshu'**
  String get logoNames;

  /// No description provided for @preferences.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get preferences;

  /// No description provided for @statistics.
  ///
  /// In en, this message translates to:
  /// **'Reading stats'**
  String get statistics;

  /// No description provided for @navStats.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get navStats;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Continue reading'**
  String get resume;

  /// No description provided for @timeToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get timeToday;

  /// No description provided for @dailyGoal.
  ///
  /// In en, this message translates to:
  /// **'Daily goal'**
  String get dailyGoal;

  /// No description provided for @weekly.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get weekly;

  /// No description provided for @monthly.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get monthly;

  /// No description provided for @yearly.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get yearly;

  /// No description provided for @weekdays.
  ///
  /// In en, this message translates to:
  /// **'Mon,Tue,Wed,Thu,Fri,Sat,Sun'**
  String get weekdays;

  /// No description provided for @months.
  ///
  /// In en, this message translates to:
  /// **'Jan,Feb,Mar,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec'**
  String get months;

  /// No description provided for @hour.
  ///
  /// In en, this message translates to:
  /// **'h'**
  String get hour;

  /// No description provided for @minute.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get minute;

  /// No description provided for @sessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessions;

  /// No description provided for @readingDays.
  ///
  /// In en, this message translates to:
  /// **'Days read'**
  String get readingDays;

  /// No description provided for @dailyMean.
  ///
  /// In en, this message translates to:
  /// **'Daily average'**
  String get dailyMean;

  /// No description provided for @readingTime.
  ///
  /// In en, this message translates to:
  /// **'Time read'**
  String get readingTime;

  /// No description provided for @byBook.
  ///
  /// In en, this message translates to:
  /// **'Time by book'**
  String get byBook;

  /// No description provided for @moreBooks.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get moreBooks;

  /// No description provided for @lessBooks.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get lessBooks;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeSeed.
  ///
  /// In en, this message translates to:
  /// **'Theme color'**
  String get themeSeed;

  /// No description provided for @customColor.
  ///
  /// In en, this message translates to:
  /// **'Custom color'**
  String get customColor;

  /// No description provided for @hexHint.
  ///
  /// In en, this message translates to:
  /// **'6 hex digits'**
  String get hexHint;

  /// No description provided for @applyColor.
  ///
  /// In en, this message translates to:
  /// **'Apply color'**
  String get applyColor;

  /// No description provided for @roundness.
  ///
  /// In en, this message translates to:
  /// **'Corner radius'**
  String get roundness;

  /// No description provided for @pageDesign.
  ///
  /// In en, this message translates to:
  /// **'Page style'**
  String get pageDesign;

  /// No description provided for @colorLabels.
  ///
  /// In en, this message translates to:
  /// **'Pine,Lagoon,Iris,Berry,Persimmon,Ochre'**
  String get colorLabels;

  /// No description provided for @showAuthors.
  ///
  /// In en, this message translates to:
  /// **'Show authors'**
  String get showAuthors;

  /// No description provided for @showProgress.
  ///
  /// In en, this message translates to:
  /// **'Show progress'**
  String get showProgress;

  /// No description provided for @tryDesign.
  ///
  /// In en, this message translates to:
  /// **'Sample data only. Nothing is saved or sent.'**
  String get tryDesign;

  /// No description provided for @readingSample.
  ///
  /// In en, this message translates to:
  /// **'Reading sample'**
  String get readingSample;

  /// No description provided for @sampleSentence.
  ///
  /// In en, this message translates to:
  /// **'At dawn, the sea folded the sky into a letter and sent it ashore.'**
  String get sampleSentence;

  /// No description provided for @fontSize.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get fontSize;

  /// No description provided for @bookInfo.
  ///
  /// In en, this message translates to:
  /// **'Book details'**
  String get bookInfo;

  /// No description provided for @emptyShelf.
  ///
  /// In en, this message translates to:
  /// **'No books match this filter'**
  String get emptyShelf;

  /// No description provided for @removeSaved.
  ///
  /// In en, this message translates to:
  /// **'Remove from saved'**
  String get removeSaved;

  /// No description provided for @saveBook.
  ///
  /// In en, this message translates to:
  /// **'Save book'**
  String get saveBook;

  /// No description provided for @resetStyle.
  ///
  /// In en, this message translates to:
  /// **'Reset appearance'**
  String get resetStyle;

  /// No description provided for @webDav.
  ///
  /// In en, this message translates to:
  /// **'WebDAV sync'**
  String get webDav;

  /// No description provided for @assistant.
  ///
  /// In en, this message translates to:
  /// **'AI assistant'**
  String get assistant;

  /// No description provided for @narration.
  ///
  /// In en, this message translates to:
  /// **'Read aloud'**
  String get narration;

  /// No description provided for @expandMessages.
  ///
  /// In en, this message translates to:
  /// **'Expand notifications'**
  String get expandMessages;

  /// No description provided for @foldMessages.
  ///
  /// In en, this message translates to:
  /// **'Collapse notifications'**
  String get foldMessages;

  /// No description provided for @dismissMessage.
  ///
  /// In en, this message translates to:
  /// **'Dismiss notification'**
  String get dismissMessage;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Toasts'**
  String get notifications;

  /// No description provided for @tryStack.
  ///
  /// In en, this message translates to:
  /// **'Stack messages'**
  String get tryStack;

  /// No description provided for @bookmarkAdded.
  ///
  /// In en, this message translates to:
  /// **'Bookmark added'**
  String get bookmarkAdded;

  /// No description provided for @progressSaved.
  ///
  /// In en, this message translates to:
  /// **'Progress updated'**
  String get progressSaved;

  /// No description provided for @syncPreview.
  ///
  /// In en, this message translates to:
  /// **'Simulated sync complete'**
  String get syncPreview;

  /// No description provided for @importPreview.
  ///
  /// In en, this message translates to:
  /// **'Import sample'**
  String get importPreview;

  /// No description provided for @imported.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get imported;

  /// No description provided for @sort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sort;

  /// No description provided for @unread.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get unread;

  /// No description provided for @totalBooks.
  ///
  /// In en, this message translates to:
  /// **'Books read'**
  String get totalBooks;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @filterTags.
  ///
  /// In en, this message translates to:
  /// **'Filter by tag'**
  String get filterTags;

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous period'**
  String get previous;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next period'**
  String get next;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @allPeriods.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get allPeriods;

  /// No description provided for @allTime.
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get allTime;

  /// No description provided for @streak.
  ///
  /// In en, this message translates to:
  /// **'Reading streak'**
  String get streak;

  /// No description provided for @best.
  ///
  /// In en, this message translates to:
  /// **'Personal best'**
  String get best;

  /// No description provided for @highlight.
  ///
  /// In en, this message translates to:
  /// **'Daily highlight'**
  String get highlight;

  /// No description provided for @completion.
  ///
  /// In en, this message translates to:
  /// **'Almost finished'**
  String get completion;

  /// No description provided for @weekTrend.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get weekTrend;

  /// No description provided for @monthTrend.
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get monthTrend;

  /// No description provided for @activeDays.
  ///
  /// In en, this message translates to:
  /// **'Active days'**
  String get activeDays;

  /// No description provided for @daysUnit.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get daysUnit;

  /// No description provided for @recordRemoved.
  ///
  /// In en, this message translates to:
  /// **'Record removed'**
  String get recordRemoved;

  /// No description provided for @previewAbout.
  ///
  /// In en, this message translates to:
  /// **'About Anx Reader'**
  String get previewAbout;

  /// No description provided for @sampleTitles.
  ///
  /// In en, this message translates to:
  /// **'A Letter from Winter,Into the Valley,By the River'**
  String get sampleTitles;

  /// No description provided for @sampleAuthors.
  ///
  /// In en, this message translates to:
  /// **'Qin He,Ye Sheng,Lin Jing'**
  String get sampleAuthors;

  /// No description provided for @tagNames.
  ///
  /// In en, this message translates to:
  /// **'Fiction,Essays,Science,No tags'**
  String get tagNames;

  /// No description provided for @previewToggleOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get previewToggleOn;

  /// No description provided for @previewToggleOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get previewToggleOff;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @shelfSearch.
  ///
  /// In en, this message translates to:
  /// **'Search books or notes'**
  String get shelfSearch;

  /// No description provided for @moreSettings.
  ///
  /// In en, this message translates to:
  /// **'More Settings'**
  String get moreSettings;

  /// No description provided for @ascending.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get ascending;

  /// No description provided for @descending.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get descending;

  /// No description provided for @since.
  ///
  /// In en, this message translates to:
  /// **'To Present'**
  String get since;

  /// No description provided for @doneFilter.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get doneFilter;

  /// No description provided for @readingFilter.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get readingFilter;

  /// No description provided for @week.
  ///
  /// In en, this message translates to:
  /// **'week'**
  String get week;

  /// No description provided for @month.
  ///
  /// In en, this message translates to:
  /// **'month'**
  String get month;

  /// No description provided for @year.
  ///
  /// In en, this message translates to:
  /// **'year'**
  String get year;

  /// No description provided for @sortFields.
  ///
  /// In en, this message translates to:
  /// **'Title,Author,Last Read Time,Progress,Import Time'**
  String get sortFields;

  /// No description provided for @interactions.
  ///
  /// In en, this message translates to:
  /// **'Gestures'**
  String get interactions;

  /// No description provided for @covers.
  ///
  /// In en, this message translates to:
  /// **'Covers'**
  String get covers;

  /// No description provided for @reorder.
  ///
  /// In en, this message translates to:
  /// **'Reorder'**
  String get reorder;

  /// No description provided for @popover.
  ///
  /// In en, this message translates to:
  /// **'Popover'**
  String get popover;

  /// No description provided for @chartSample.
  ///
  /// In en, this message translates to:
  /// **'Chart'**
  String get chartSample;

  /// No description provided for @importBook.
  ///
  /// In en, this message translates to:
  /// **'Import book'**
  String get importBook;

  /// No description provided for @previousBook.
  ///
  /// In en, this message translates to:
  /// **'Previous book'**
  String get previousBook;

  /// No description provided for @nextBook.
  ///
  /// In en, this message translates to:
  /// **'Next book'**
  String get nextBook;

  /// No description provided for @moveChapter.
  ///
  /// In en, this message translates to:
  /// **'Reorder chapter'**
  String get moveChapter;

  /// No description provided for @readingQueue.
  ///
  /// In en, this message translates to:
  /// **'Play queue'**
  String get readingQueue;

  /// No description provided for @surfaceTab.
  ///
  /// In en, this message translates to:
  /// **'Surfaces'**
  String get surfaceTab;

  /// No description provided for @calendarView.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarView;

  /// No description provided for @heatmapView.
  ///
  /// In en, this message translates to:
  /// **'Heat map'**
  String get heatmapView;

  /// No description provided for @extras.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get extras;

  /// No description provided for @bookTitle.
  ///
  /// In en, this message translates to:
  /// **'Book title'**
  String get bookTitle;

  /// No description provided for @requiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter a book title'**
  String get requiredTitle;

  /// No description provided for @addTag.
  ///
  /// In en, this message translates to:
  /// **'Add a tag'**
  String get addTag;

  /// No description provided for @duplicateTag.
  ///
  /// In en, this message translates to:
  /// **'This tag already exists'**
  String get duplicateTag;

  /// No description provided for @removeTag.
  ///
  /// In en, this message translates to:
  /// **'Remove tag'**
  String get removeTag;

  /// No description provided for @previousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get previousPage;

  /// No description provided for @nextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get nextPage;

  /// No description provided for @pickFiles.
  ///
  /// In en, this message translates to:
  /// **'Choose books'**
  String get pickFiles;

  /// No description provided for @pickSamples.
  ///
  /// In en, this message translates to:
  /// **'Try sample files'**
  String get pickSamples;

  /// No description provided for @previewFiles.
  ///
  /// In en, this message translates to:
  /// **'File preview'**
  String get previewFiles;

  /// No description provided for @pickFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the file picker'**
  String get pickFailed;

  /// No description provided for @previewOnly.
  ///
  /// In en, this message translates to:
  /// **'Preview only. Files stay out of your library.'**
  String get previewOnly;

  /// No description provided for @unsupportedFile.
  ///
  /// In en, this message translates to:
  /// **'Unsupported format'**
  String get unsupportedFile;

  /// No description provided for @groupHint.
  ///
  /// In en, this message translates to:
  /// **'Hold a title and drop it on another to group them.'**
  String get groupHint;

  /// No description provided for @editCards.
  ///
  /// In en, this message translates to:
  /// **'Edit cards'**
  String get editCards;

  /// No description provided for @folder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folder;

  /// No description provided for @readingFormat.
  ///
  /// In en, this message translates to:
  /// **'Reading formats'**
  String get readingFormat;

  /// No description provided for @paperBook.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get paperBook;

  /// No description provided for @digitalBook.
  ///
  /// In en, this message translates to:
  /// **'E-book'**
  String get digitalBook;

  /// No description provided for @audioBook.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get audioBook;

  /// No description provided for @editBook.
  ///
  /// In en, this message translates to:
  /// **'Edit details'**
  String get editBook;

  /// No description provided for @searchChapter.
  ///
  /// In en, this message translates to:
  /// **'Search chapters'**
  String get searchChapter;

  /// No description provided for @dayBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Daily activity'**
  String get dayBreakdown;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @loadingDemo.
  ///
  /// In en, this message translates to:
  /// **'Preview loading'**
  String get loadingDemo;
}

class _StringsDelegate extends LocalizationsDelegate<Strings> {
  const _StringsDelegate();

  @override
  Future<Strings> load(Locale locale) {
    return SynchronousFuture<Strings>(lookupStrings(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_StringsDelegate old) => false;
}

Strings lookupStrings(Locale locale) {
  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.countryCode) {
          case 'CN':
            return StringsZhCn();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return StringsEn();
    case 'zh':
      return StringsZh();
  }

  throw FlutterError(
    'Strings.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
