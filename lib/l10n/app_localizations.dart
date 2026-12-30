import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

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
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// The app title
  ///
  /// In en, this message translates to:
  /// **'Potter Journal'**
  String get appTitle;

  /// Home tab label
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeTab;

  /// Settings tab label
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTab;

  /// Add piece button label
  ///
  /// In en, this message translates to:
  /// **'Add Piece'**
  String get addPiece;

  /// Search bar placeholder
  ///
  /// In en, this message translates to:
  /// **'Search anything...'**
  String get searchPieces;

  /// Search bar placeholder for active pieces
  ///
  /// In en, this message translates to:
  /// **'Search Active...'**
  String get searchActive;

  /// Search bar placeholder for archived pieces
  ///
  /// In en, this message translates to:
  /// **'Search Archive...'**
  String get searchArchive;

  /// Active filter label
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get filterAll;

  /// Archive filter label
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get filterArchived;

  /// Empty state title
  ///
  /// In en, this message translates to:
  /// **'No pieces yet'**
  String get emptyStateTitle;

  /// Empty state message
  ///
  /// In en, this message translates to:
  /// **'Tap + to take a photo and start tracking your first piece!'**
  String get emptyStateMessage;

  /// Default piece title
  ///
  /// In en, this message translates to:
  /// **'Untitled Piece'**
  String get untitledPiece;

  /// Greenware stage label
  ///
  /// In en, this message translates to:
  /// **'Greenware'**
  String get stageGreenware;

  /// Bisqued stage label
  ///
  /// In en, this message translates to:
  /// **'Bisqued'**
  String get stageBisqued;

  /// Glazed stage label
  ///
  /// In en, this message translates to:
  /// **'Glazed'**
  String get stageGlazed;

  /// No stage selected
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get stageNone;

  /// Title field label
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get titleLabel;

  /// Stage field label
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get stageLabel;

  /// Clay field label
  ///
  /// In en, this message translates to:
  /// **'Clay'**
  String get clayTypeLabel;

  /// Glazes field label
  ///
  /// In en, this message translates to:
  /// **'Glazes'**
  String get glazesLabel;

  /// Notes field label
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notesLabel;

  /// Add photo button label
  ///
  /// In en, this message translates to:
  /// **'Add Photo'**
  String get addPhoto;

  /// Delete photo action
  ///
  /// In en, this message translates to:
  /// **'Delete Photo'**
  String get deletePhoto;

  /// Set cover photo action
  ///
  /// In en, this message translates to:
  /// **'Set as Cover'**
  String get setCoverPhoto;

  /// Delete piece action
  ///
  /// In en, this message translates to:
  /// **'Delete Piece'**
  String get deletePiece;

  /// Delete piece confirmation dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete Piece?'**
  String get deletePieceConfirmTitle;

  /// Delete piece confirmation message explaining 30-day Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'This piece will move to Recently Deleted for 30 days before permanent removal.'**
  String get deletePieceConfirmMessage;

  /// Cancel action
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Delete action
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Camera option
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// Photo library option
  ///
  /// In en, this message translates to:
  /// **'Photo Library'**
  String get photoLibrary;

  /// Sign in screen title
  ///
  /// In en, this message translates to:
  /// **'Potter Journal'**
  String get signInTitle;

  /// Sign in screen subtitle
  ///
  /// In en, this message translates to:
  /// **'Track your ceramic creations'**
  String get signInSubtitle;

  /// Google sign in button
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google'**
  String get signInWithGoogle;

  /// Apple sign in button
  ///
  /// In en, this message translates to:
  /// **'Sign in with Apple'**
  String get signInWithApple;

  /// Skip sign in button
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get skipForNow;

  /// Settings screen title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Account section label
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// Signed in status
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String signedInAs(String name);

  /// Signed in status when the account has no name
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get signedIn;

  /// Not signed in status
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get notSignedIn;

  /// Sign out button
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOut;

  /// Shown when user cancels sign-in
  ///
  /// In en, this message translates to:
  /// **'Sign-in cancelled'**
  String get signInCancelled;

  /// About section label
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// App version
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// Sync status label
  ///
  /// In en, this message translates to:
  /// **'Sync Status'**
  String get syncStatus;

  /// Sync coming soon message
  ///
  /// In en, this message translates to:
  /// **'Cloud sync coming soon'**
  String get syncComingSoon;

  /// Storage section label
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storage;

  /// Photo counter
  ///
  /// In en, this message translates to:
  /// **'Photo {current} of {total}'**
  String photoOf(int current, int total);

  /// No photos message
  ///
  /// In en, this message translates to:
  /// **'No photos'**
  String get noPhotos;

  /// Delete photo confirmation title
  ///
  /// In en, this message translates to:
  /// **'Delete Photo?'**
  String get deletePhotoConfirmTitle;

  /// Delete photo confirmation message explaining 30-day Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'This photo will move to Recently Deleted for 30 days before permanent removal.'**
  String get deletePhotoConfirmMessage;

  /// Archive piece action
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archivePiece;

  /// Unarchive piece action
  ///
  /// In en, this message translates to:
  /// **'Unarchive'**
  String get unarchivePiece;

  /// Last updated timestamp
  ///
  /// In en, this message translates to:
  /// **'Last updated {date}'**
  String lastUpdated(String date);

  /// Edit date tooltip
  ///
  /// In en, this message translates to:
  /// **'Edit Date'**
  String get editDate;

  /// Batch photo processing progress
  ///
  /// In en, this message translates to:
  /// **'Processing {current} of {total}...'**
  String processingPhotos(int current, int total);

  /// Batch photo failure count
  ///
  /// In en, this message translates to:
  /// **'{count} photo(s) could not be added'**
  String batchPhotoFailures(int count);

  /// Reorder photos button
  ///
  /// In en, this message translates to:
  /// **'Reorder photos'**
  String get reorderPhotos;

  /// Add new option to dropdown
  ///
  /// In en, this message translates to:
  /// **'Add New'**
  String get addNew;

  /// Create action button
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// Clay name input hint
  ///
  /// In en, this message translates to:
  /// **'Enter clay name'**
  String get enterClayName;

  /// Manage clays settings option
  ///
  /// In en, this message translates to:
  /// **'Manage Clays'**
  String get manageClays;

  /// Materials section header in settings
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get manageMaterials;

  /// Empty state for clay management
  ///
  /// In en, this message translates to:
  /// **'No clays saved yet'**
  String get noClaysYet;

  /// Edit clay name dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit clay name'**
  String get editClayName;

  /// Save action button
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Delete clay confirmation title
  ///
  /// In en, this message translates to:
  /// **'Delete Clay?'**
  String get deleteClayConfirmTitle;

  /// Delete clay confirmation message
  ///
  /// In en, this message translates to:
  /// **'Pieces using this clay will keep their current value, but it will no longer appear in the dropdown.'**
  String get deleteClayConfirmMessage;

  /// Manage glazes settings option
  ///
  /// In en, this message translates to:
  /// **'Manage Glazes'**
  String get manageGlazes;

  /// Empty state for glaze management
  ///
  /// In en, this message translates to:
  /// **'No glazes saved yet'**
  String get noGlazesYet;

  /// Glaze name input hint
  ///
  /// In en, this message translates to:
  /// **'Enter glaze name'**
  String get enterGlazeName;

  /// Edit glaze name dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit glaze name'**
  String get editGlazeName;

  /// Delete glaze confirmation title
  ///
  /// In en, this message translates to:
  /// **'Delete Glaze?'**
  String get deleteGlazeConfirmTitle;

  /// Delete glaze confirmation message
  ///
  /// In en, this message translates to:
  /// **'This glaze will be removed from all pieces that use it.'**
  String get deleteGlazeConfirmMessage;

  /// Glaze multi-select picker title
  ///
  /// In en, this message translates to:
  /// **'Select Glazes'**
  String get selectGlazes;

  /// No glazes selected
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get glazesNone;

  /// Done action button
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// Tags field label
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tagsLabel;

  /// Manage tags settings option
  ///
  /// In en, this message translates to:
  /// **'Manage Tags'**
  String get manageTags;

  /// Empty state for tag management
  ///
  /// In en, this message translates to:
  /// **'No tags saved yet'**
  String get noTagsYet;

  /// Tag name input hint
  ///
  /// In en, this message translates to:
  /// **'Enter tag name'**
  String get enterTagName;

  /// Edit tag name dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit tag name'**
  String get editTagName;

  /// Delete tag confirmation title
  ///
  /// In en, this message translates to:
  /// **'Delete Tag?'**
  String get deleteTagConfirmTitle;

  /// Delete tag confirmation message
  ///
  /// In en, this message translates to:
  /// **'This tag will be removed from all pieces that use it.'**
  String get deleteTagConfirmMessage;

  /// Tag multi-select picker title
  ///
  /// In en, this message translates to:
  /// **'Select Tags'**
  String get selectTags;

  /// No tags selected
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get tagsNone;

  /// Subtitle for manage clays screen
  ///
  /// In en, this message translates to:
  /// **'Drag to set the order the clay picker lists them in'**
  String get manageClaysSubtitle;

  /// Subtitle for manage glazes screen
  ///
  /// In en, this message translates to:
  /// **'Drag to set the order the glaze picker lists them in'**
  String get manageGlazesSubtitle;

  /// Subtitle for manage tags screen
  ///
  /// In en, this message translates to:
  /// **'Drag to set the order the tag picker lists them in'**
  String get manageTagsSubtitle;

  /// Clay search field placeholder
  ///
  /// In en, this message translates to:
  /// **'Search clays...'**
  String get searchClays;

  /// Glaze search field placeholder
  ///
  /// In en, this message translates to:
  /// **'Search glazes...'**
  String get searchGlazes;

  /// Tag search field placeholder
  ///
  /// In en, this message translates to:
  /// **'Search tags...'**
  String get searchTags;

  /// Clay picker title
  ///
  /// In en, this message translates to:
  /// **'Select Clay'**
  String get selectClay;

  /// Recent section label for pills
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recent;

  /// Add new option with pre-filled name
  ///
  /// In en, this message translates to:
  /// **'Add \"{name}\"'**
  String addNewWithName(String name);

  /// Tag color picker title
  ///
  /// In en, this message translates to:
  /// **'Tag Color'**
  String get tagColor;

  /// Snackbar message when a piece is archived
  ///
  /// In en, this message translates to:
  /// **'{title} archived'**
  String pieceArchivedWithTitle(String title);

  /// Snackbar message when a piece is unarchived
  ///
  /// In en, this message translates to:
  /// **'{title} unarchived'**
  String pieceUnarchivedWithTitle(String title);

  /// Undo action label
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// Send feedback email option in settings
  ///
  /// In en, this message translates to:
  /// **'Send Feedback'**
  String get sendFeedback;

  /// Connected accounts section header
  ///
  /// In en, this message translates to:
  /// **'Connected Accounts'**
  String get connectedAccounts;

  /// Google provider name
  ///
  /// In en, this message translates to:
  /// **'Google'**
  String get google;

  /// Apple provider name
  ///
  /// In en, this message translates to:
  /// **'Apple'**
  String get apple;

  /// Connect provider button
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// Provider is connected label
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// Google link success snackbar
  ///
  /// In en, this message translates to:
  /// **'Google account connected'**
  String get googleLinkedSuccess;

  /// Apple link success snackbar
  ///
  /// In en, this message translates to:
  /// **'Apple account connected'**
  String get appleLinkedSuccess;

  /// Account already linked error
  ///
  /// In en, this message translates to:
  /// **'This account is already linked to a different user'**
  String get accountAlreadyLinked;

  /// Subtitle when not signed in
  ///
  /// In en, this message translates to:
  /// **'Sign in to enable cloud sync'**
  String get signInToEnableSync;

  /// Coming soon placeholder
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// Provider linked status label
  ///
  /// In en, this message translates to:
  /// **'LINKED'**
  String get linked;

  /// Provider not linked status label
  ///
  /// In en, this message translates to:
  /// **'NOT LINKED'**
  String get notLinked;

  /// Disconnect provider button
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// Disconnect confirmation title
  ///
  /// In en, this message translates to:
  /// **'Disconnect {provider}?'**
  String disconnectConfirmTitle(String provider);

  /// Disconnect confirmation message
  ///
  /// In en, this message translates to:
  /// **'You can reconnect anytime from Settings.'**
  String get disconnectConfirmMessage;

  /// Google disconnect success snackbar
  ///
  /// In en, this message translates to:
  /// **'Google account disconnected'**
  String get googleDisconnected;

  /// Apple disconnect success snackbar
  ///
  /// In en, this message translates to:
  /// **'Apple account disconnected'**
  String get appleDisconnected;

  /// Sign out confirmation title
  ///
  /// In en, this message translates to:
  /// **'Sign out and erase this device?'**
  String get signOutConfirmTitle;

  /// Sign out confirmation message, warning that local data is destroyed
  ///
  /// In en, this message translates to:
  /// **'Signing out deletes every piece, photo and material stored on this device. Anything already backed up stays in your account and comes back when you sign in again — anything not backed up yet is gone for good.'**
  String get signOutConfirmMessage;

  /// Shown in the sign out confirmation when local changes have not reached the cloud; sign-out tries one last backup before erasing them
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change not backed up yet} other{{count} changes not backed up yet}}'**
  String signOutPendingChanges(int count);

  /// Destructive confirm button in the sign out dialog
  ///
  /// In en, this message translates to:
  /// **'Sign Out & Erase'**
  String get signOutAndErase;

  /// Progress message shown while the local wipe runs
  ///
  /// In en, this message translates to:
  /// **'Signing out and erasing this device…'**
  String get signingOut;

  /// Shown when Firebase still holds the session after an explicit sign-out. The app stays signed in rather than claiming a sign-out the next launch would undo
  ///
  /// In en, this message translates to:
  /// **'Could not sign out — you are still signed in. Try again.'**
  String get signOutIncomplete;

  /// Shown when Sign Out & Erase erased this device but Firebase kept the session. Says both: the erase already happened, and the account is still signed in
  ///
  /// In en, this message translates to:
  /// **'The pottery on this device was erased, but you are still signed in. Try signing out again.'**
  String get signOutIncompleteDeviceErased;

  /// Shown when Sign Out & Erase neither ended the session nor finished the wipe. Carries both outcomes in one message, since a second message would hide the first
  ///
  /// In en, this message translates to:
  /// **'Could not sign out — you are still signed in — and some data on this device could not be deleted. This device stays locked until the erase finishes; then sign out again.'**
  String get signOutIncompleteWipeFailed;

  /// Shown when Sign Out & Erase removed every row and photo but could not secure the device, and Firebase kept the session. Carries both outcomes in one message, since a second message would hide the first
  ///
  /// In en, this message translates to:
  /// **'Everything on this device was erased, but it could not be fully secured for whoever uses it next, and you are still signed in. The erase is still owed, so try again to finish it, then sign out again.'**
  String get signOutIncompleteDeviceNotSecured;

  /// Shown when the local wipe on sign-out did not finish. Names the lock rather than a later sign-in: the owed wipe locks the router, and the lock screen is what retries it
  ///
  /// In en, this message translates to:
  /// **'Signed out, but some data on this device could not be deleted. This device stays locked until the erase finishes.'**
  String get signOutWipeFailed;

  /// Explains why the last remaining provider cannot be disconnected
  ///
  /// In en, this message translates to:
  /// **'Your only sign-in method — connect another first'**
  String get lastProviderCannotDisconnect;

  /// List view mode label for accessibility
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get viewModeList;

  /// Grid view mode label for accessibility
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get viewModeGrid;

  /// Cloud backup section header
  ///
  /// In en, this message translates to:
  /// **'Cloud Backup'**
  String get cloudBackup;

  /// Sync status when everything is synced
  ///
  /// In en, this message translates to:
  /// **'All data backed up'**
  String get syncBackedUp;

  /// Sync status while syncing
  ///
  /// In en, this message translates to:
  /// **'Syncing...'**
  String get syncSyncing;

  /// Sync status for locally saved changes that have not been acknowledged by the server
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change waiting to back up} other{{count} changes waiting to back up}}'**
  String syncPending(int count);

  /// Sync error status
  ///
  /// In en, this message translates to:
  /// **'Sync error'**
  String get syncError;

  /// Caption under the sync error status when the failure was that the server could not be reached, which is the routine outcome of an offline sync
  ///
  /// In en, this message translates to:
  /// **'No connection to the server'**
  String get syncOffline;

  /// Sync disabled status
  ///
  /// In en, this message translates to:
  /// **'Sign in to enable cloud backup'**
  String get syncDisabled;

  /// Title of the lock screen when a wipe the user confirmed did not finish
  ///
  /// In en, this message translates to:
  /// **'This device still has to be erased'**
  String get deviceLockedWipeTitle;

  /// Explains the lock screen's owed-wipe reason. States the device's condition rather than attributing the request, because whichever account signs in next reads this and it may not be the one that asked
  ///
  /// In en, this message translates to:
  /// **'An erase was started on this device and did not finish. Nothing is uploaded and nothing can be changed until it completes.'**
  String get deviceLockedWipeMessage;

  /// Title of the read-only lock screen. Says nothing about who the reader is: a session-less launch on a contested device is either the owner opening the app offline or a refused account relaunching, and the lock deliberately cannot tell them apart
  ///
  /// In en, this message translates to:
  /// **'This device is locked'**
  String get deviceLockedTitle;

  /// Explains why the device is locked read-only, in terms true for either reader — it never asserts whose pottery it is
  ///
  /// In en, this message translates to:
  /// **'The pottery stored here belongs to an account that is not signed in, so it is kept read-only: nothing can be added or changed, and nothing is uploaded. Sign in as that account to carry on, or erase this device to start fresh.'**
  String get deviceLockedMessage;

  /// Shown on the lock screen when a confirmed account deletion left the account behind, naming the steps in the order the lock permits
  ///
  /// In en, this message translates to:
  /// **'Your account itself was not deleted — Firebase wanted a more recent sign-in. Erase this device first, then sign in again and use Delete Account & Data to remove it.'**
  String get deviceLockedAccountStillExists;

  /// Drops to the sign-in screen without deleting anything. Not "as another account": the reader may be the owner offline, signing in as themselves
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get deviceLockedSwitchAccount;

  /// Destructive action on the lock screen
  ///
  /// In en, this message translates to:
  /// **'Erase This Device'**
  String get deviceLockedErase;

  /// Shown when an erase was refused because a sync or wipe is running
  ///
  /// In en, this message translates to:
  /// **'Busy right now — try again in a moment.'**
  String get eraseLocalDataBusy;

  /// Shown only when an erase deleted nothing at all; a wipe that removed the rows but not every photo file uses eraseLocalDataPhotosSurvived instead
  ///
  /// In en, this message translates to:
  /// **'Could not erase this device. Nothing was deleted.'**
  String get eraseLocalDataFailed;

  /// Shown when an erase removed every row but left photo files behind, including a Delete Account & Data from a session with no account, where the local wipe is the whole action. Says what is true — the library is gone, the photographs are not, the wipe is still owed — and points at the retry the lock screen keeps offering
  ///
  /// In en, this message translates to:
  /// **'Pieces and materials were erased, but some photo files on this device could not be removed. The erase is still owed, so try again to finish it.'**
  String get eraseLocalDataPhotosSurvived;

  /// Shown when an erase removed every row, photo, watermark and stamp but could not replace the database key or delete the transfer backup that wraps it, including a Delete Account & Data from a session with no account. Says what is true — nothing was left behind, the securing is what is owed — and points at the retry the lock screen keeps offering
  ///
  /// In en, this message translates to:
  /// **'Everything on this device was erased, but it could not be fully secured for whoever uses it next. The erase is still owed, so try again to finish it.'**
  String get eraseLocalDataNotSecured;

  /// Settings tile that deletes the account and everything with it
  ///
  /// In en, this message translates to:
  /// **'Delete Account & Data'**
  String get deleteAccountTitle;

  /// Delete-account tile subtitle when nothing is outstanding
  ///
  /// In en, this message translates to:
  /// **'Permanently deletes your account and all data'**
  String get deleteAccountSubtitle;

  /// Title of the confirmation dialog for deleting the account
  ///
  /// In en, this message translates to:
  /// **'Delete Account & Data?'**
  String get deleteAccountConfirmTitle;

  /// Body of the confirmation dialog for deleting the account — names what is destroyed and that it cannot be undone
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete your account and ALL pieces, photos, and materials from this device and the cloud. This cannot be undone.'**
  String get deleteAccountConfirmMessage;

  /// Shown when an account deletion was refused because a sync is running
  ///
  /// In en, this message translates to:
  /// **'Busy right now — try again in a moment.'**
  String get deleteAccountBusy;

  /// Shown when cloud data was deleted but the auth account still exists
  ///
  /// In en, this message translates to:
  /// **'Your data was deleted, but your account could not be. Sign in again and retry to remove it.'**
  String get deleteAccountSurvived;

  /// Shown when the cloud side was deleted but the local wipe failed
  ///
  /// In en, this message translates to:
  /// **'Your cloud data and account were deleted, but the copy on this device could not be. Erase this device to finish.'**
  String get deleteAccountLocalSurvived;

  /// Shown when the cloud tree was deleted but both the auth account and the local wipe survived
  ///
  /// In en, this message translates to:
  /// **'Your cloud data was deleted. Your account and the copy on this device were not — erase this device to finish, then sign in again and retry to remove the account.'**
  String get deleteAccountAndLocalSurvived;

  /// Replaces the delete-account tile's subtitle while an account deletion the user confirmed is still outstanding
  ///
  /// In en, this message translates to:
  /// **'Your last attempt removed your data but not your account. Sign in again first if this does not work.'**
  String get deleteAccountStillExists;

  /// Shown when an account deletion failed
  ///
  /// In en, this message translates to:
  /// **'Could not delete your account. Nothing was deleted.'**
  String get deleteAccountFailed;

  /// Shown when the cloud delete stopped part way, for instance because Cloud Storage refused. Never says nothing was deleted: some cloud data may already be gone, and a retry finishes it
  ///
  /// In en, this message translates to:
  /// **'Could not finish deleting your cloud data. Your account is still active and the pottery on this device is untouched — try again to finish.'**
  String get deleteAccountCloudIncomplete;

  /// Title of the confirmation shown before erasing local data
  ///
  /// In en, this message translates to:
  /// **'Erase this device?'**
  String get eraseLocalDataConfirmTitle;

  /// Warning shown before an explicit local data erase
  ///
  /// In en, this message translates to:
  /// **'This deletes every piece, photo and material stored on this device. Anything already backed up stays in the account that owns it — anything not backed up yet is gone for good.'**
  String get eraseLocalDataConfirmMessage;

  /// Destructive confirm button for erasing local data
  ///
  /// In en, this message translates to:
  /// **'Erase'**
  String get eraseLocalDataConfirm;

  /// Manual sync button
  ///
  /// In en, this message translates to:
  /// **'Sync Now'**
  String get syncNow;

  /// Last sync timestamp
  ///
  /// In en, this message translates to:
  /// **'Last synced {date}'**
  String syncLastSynced(String date);

  /// Soft-ask dialog title
  ///
  /// In en, this message translates to:
  /// **'Enjoying Potter Journal?'**
  String get enjoymentDialogTitle;

  /// Soft-ask positive action
  ///
  /// In en, this message translates to:
  /// **'Yes, I love it!'**
  String get enjoymentDialogYes;

  /// Soft-ask negative action
  ///
  /// In en, this message translates to:
  /// **'Could be better'**
  String get enjoymentDialogNo;

  /// Feedback screen title
  ///
  /// In en, this message translates to:
  /// **'Send Feedback'**
  String get feedbackScreenTitle;

  /// Feedback category dropdown label
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get feedbackCategoryLabel;

  /// Bug category
  ///
  /// In en, this message translates to:
  /// **'Bug'**
  String get feedbackCategoryBug;

  /// Feature request category
  ///
  /// In en, this message translates to:
  /// **'Feature request'**
  String get feedbackCategoryFeature;

  /// Other category
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get feedbackCategoryOther;

  /// Praise category
  ///
  /// In en, this message translates to:
  /// **'Praise'**
  String get feedbackCategoryPraise;

  /// Feedback message field label
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get feedbackMessageLabel;

  /// Feedback message placeholder
  ///
  /// In en, this message translates to:
  /// **'What\'s on your mind?'**
  String get feedbackMessageHint;

  /// Optional reply email label
  ///
  /// In en, this message translates to:
  /// **'Reply email (optional)'**
  String get feedbackReplyEmailLabel;

  /// Optional reply email helper
  ///
  /// In en, this message translates to:
  /// **'Only if you want a reply'**
  String get feedbackReplyEmailHint;

  /// Send feedback button
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get feedbackSendButton;

  /// Toast after successful submit
  ///
  /// In en, this message translates to:
  /// **'Thanks — we read every message'**
  String get feedbackSentSuccess;

  /// Toast after failed submit
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send — try again later'**
  String get feedbackSendFailed;

  /// Title of the screen shown before the app when a database file is present but no key on this device opens it
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t open your pottery journal'**
  String get recoveryTitle;

  /// Recovery explanation when no database key is stored on this device: the backup-restore case
  ///
  /// In en, this message translates to:
  /// **'Your journal was restored from a backup, but the key that unlocks it stays on the phone it was made on and is never included in backups. That protects your pottery if a backup is ever copied — and it means this phone can\'t read the restored copy on its own.'**
  String get recoveryMessageKeyMissing;

  /// Recovery explanation when no database key is readable on Android, where the app is excluded from backups and device transfer so nothing was restored: the key itself became unreadable
  ///
  /// In en, this message translates to:
  /// **'The key that unlocks this journal is held in this phone\'s secure hardware and never leaves it, so it is never included in a backup or a phone-to-phone transfer. This phone can no longer read that key, so the journal stored here can\'t be opened on its own.'**
  String get recoveryMessageKeyMissingAndroid;

  /// Recovery explanation when a key is stored but does not decrypt the database
  ///
  /// In en, this message translates to:
  /// **'The journal on this phone was encrypted with a key this phone no longer has, so it can\'t be read on its own.'**
  String get recoveryMessageKeyMismatch;

  /// Recovery hint when the restored preferences name a synced account: pieces and photos can be downloaded again, but edits the old phone never pushed are not in the cloud
  ///
  /// In en, this message translates to:
  /// **'This journal was backed up to an account. Sign in with it to download your pieces and photos again. Changes the old phone never finished backing up are lost.'**
  String get recoveryCloudHint;

  /// Recovery hint when no synced account is recorded: the data existed on the old phone only
  ///
  /// In en, this message translates to:
  /// **'This journal was kept on the old phone only and never signed in, so there is no cloud copy to download. Without its transfer passphrase, its pieces can\'t be recovered here.'**
  String get recoveryLocalOnlyHint;

  /// Recovery hint on Android when no synced account is recorded. Says the same thing without offering the transfer passphrase, which Android does not have — see the Settings tile, which is iOS-only
  ///
  /// In en, this message translates to:
  /// **'This journal was never signed in, so there is no cloud copy to download. Pottery kept on this phone alone can\'t be recovered without its key.'**
  String get recoveryLocalOnlyHintAndroid;

  /// Heading above the passphrase field on the recovery screen, shown only when a transfer backup came with the database
  ///
  /// In en, this message translates to:
  /// **'Unlock with your transfer passphrase'**
  String get recoveryPassphraseSection;

  /// Label of the passphrase field on the recovery screen
  ///
  /// In en, this message translates to:
  /// **'Transfer passphrase'**
  String get recoveryPassphraseLabel;

  /// Button that tries the entered transfer passphrase
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get recoveryUnlock;

  /// Inline error when the transfer passphrase does not open the backup
  ///
  /// In en, this message translates to:
  /// **'That passphrase doesn\'t match.'**
  String get recoveryWrongPassphrase;

  /// Inline error when the passphrase opens the backup but the key inside does not open the database
  ///
  /// In en, this message translates to:
  /// **'The passphrase is right, but the key it protects doesn\'t open this journal.'**
  String get recoveryTransferKeyMismatch;

  /// Recovery action for a synced account: discard the unreadable copy and go to sign-in
  ///
  /// In en, this message translates to:
  /// **'Sign in and download again'**
  String get recoveryRedownload;

  /// Confirmation title before discarding an unreadable database that has a cloud copy
  ///
  /// In en, this message translates to:
  /// **'Download your pieces again?'**
  String get recoveryRedownloadConfirmTitle;

  /// Confirmation body before discarding an unreadable database that has a cloud copy; states that pieces and photos are re-downloaded and that unsynced changes from the old phone are lost
  ///
  /// In en, this message translates to:
  /// **'The unreadable copy on this phone is removed, and your pieces and photos are downloaded again once you sign in. Any changes the old phone never finished backing up are lost.'**
  String get recoveryRedownloadConfirmMessage;

  /// Confirming button of the re-download dialog
  ///
  /// In en, this message translates to:
  /// **'Remove and sign in'**
  String get recoveryRedownloadConfirm;

  /// Recovery action that deletes the restored pieces and photos and begins an empty journal
  ///
  /// In en, this message translates to:
  /// **'Start fresh without them'**
  String get recoveryStartFresh;

  /// Confirmation title before deleting an unreadable database and its photos
  ///
  /// In en, this message translates to:
  /// **'Delete the restored pieces?'**
  String get recoveryStartFreshConfirmTitle;

  /// Confirmation body before deleting an unreadable database and its photos; names the one way the data can still be recovered
  ///
  /// In en, this message translates to:
  /// **'The pieces and photos restored from your old phone are deleted from this phone. If you still have the old phone, set a transfer passphrase in its Settings and restore this phone from a new backup instead. This cannot be undone.'**
  String get recoveryStartFreshConfirmMessage;

  /// Confirmation body on Android before deleting an unreadable database and its photos. Names no recovery route because there is none: the transfer passphrase is iOS-only
  ///
  /// In en, this message translates to:
  /// **'The pieces and photos on this phone are deleted. This cannot be undone.'**
  String get recoveryStartFreshConfirmMessageAndroid;

  /// Confirming button of the start-fresh dialog
  ///
  /// In en, this message translates to:
  /// **'Delete and start fresh'**
  String get recoveryStartFreshConfirm;

  /// Shown when a recovery action itself fails
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {error}'**
  String recoveryFailed(String error);

  /// Title of the screen shown when opening the local database failed for a reason other than a missing key
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open your pottery journal'**
  String get launchFailedTitle;

  /// Body of the launch-failure screen; carries the underlying error
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed. Try again, and if this keeps happening, send feedback from a fresh install so it can be fixed.\n\n{error}'**
  String launchFailedMessage(String error);

  /// Retry button
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// Settings section header for the transfer passphrase
  ///
  /// In en, this message translates to:
  /// **'Moving to a new phone'**
  String get deviceTransfer;

  /// Settings tile title
  ///
  /// In en, this message translates to:
  /// **'Transfer passphrase'**
  String get transferPassphrase;

  /// Settings tile subtitle when a transfer backup exists
  ///
  /// In en, this message translates to:
  /// **'Set — a phone backup can carry your pottery'**
  String get transferPassphraseSet;

  /// Settings tile subtitle when no transfer backup exists
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get transferPassphraseNotSet;

  /// Settings explanation of the transfer passphrase for a user who is not signed in
  ///
  /// In en, this message translates to:
  /// **'Pottery kept only on this phone is encrypted with a key that never leaves it, so a phone backup restores the journal but can\'t open it. A transfer passphrase lets a new phone unlock it. Signing in backs pottery up to the cloud instead.'**
  String get transferExplanationLocalOnly;

  /// Settings explanation of the transfer passphrase for a signed-in user
  ///
  /// In en, this message translates to:
  /// **'Your pieces are backed up to your account and come back by signing in on a new phone. A transfer passphrase is only needed for pottery kept on this phone alone.'**
  String get transferExplanationSignedIn;

  /// Settings statement on Android, where the app opts out of backups and device transfers so there is no transfer passphrase; says plainly that local-only pottery does not move
  ///
  /// In en, this message translates to:
  /// **'Pottery kept only on this phone stays out of Android backups and phone-to-phone transfers. Export a portable backup archive or sign in to move your journal to a new phone.'**
  String get transferExplanationAndroid;

  /// Sheet title / action when no passphrase is set
  ///
  /// In en, this message translates to:
  /// **'Set transfer passphrase'**
  String get setTransferPassphrase;

  /// Action to replace the existing transfer passphrase
  ///
  /// In en, this message translates to:
  /// **'Change passphrase'**
  String get changeTransferPassphrase;

  /// Action to delete the transfer backup
  ///
  /// In en, this message translates to:
  /// **'Remove passphrase'**
  String get removeTransferPassphrase;

  /// Guidance at the top of the set-passphrase sheet; states the threat model plainly
  ///
  /// In en, this message translates to:
  /// **'Choose a passphrase you\'ll remember — you type it once, on the new phone. Anyone holding a backup of this phone can try to guess it, so make it a phrase rather than a PIN: at least {min} characters.'**
  String transferPassphraseSheetMessage(int min);

  /// First passphrase field label
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get transferPassphraseHint;

  /// Second passphrase field label
  ///
  /// In en, this message translates to:
  /// **'Repeat passphrase'**
  String get transferPassphraseConfirmHint;

  /// Validation error for a short passphrase
  ///
  /// In en, this message translates to:
  /// **'Use at least {min} characters.'**
  String transferPassphraseTooShort(int min);

  /// Validation error when the repeated passphrase differs
  ///
  /// In en, this message translates to:
  /// **'The two entries don\'t match.'**
  String get transferPassphraseMismatch;

  /// Toast after the transfer backup is written
  ///
  /// In en, this message translates to:
  /// **'Transfer passphrase set.'**
  String get transferPassphraseSaved;

  /// Toast after the transfer backup is deleted
  ///
  /// In en, this message translates to:
  /// **'Transfer passphrase removed.'**
  String get transferPassphraseRemoved;

  /// Toast when writing the transfer backup fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the passphrase: {error}'**
  String transferPassphraseFailed(String error);

  /// Toast when deleting the transfer backup fails; the passphrase is still set
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove the passphrase: {error}'**
  String transferPassphraseRemoveFailed(String error);

  /// Confirmation title before deleting the transfer backup
  ///
  /// In en, this message translates to:
  /// **'Remove the transfer passphrase?'**
  String get transferPassphraseRemoveConfirmTitle;

  /// Confirmation body before deleting the transfer backup
  ///
  /// In en, this message translates to:
  /// **'A backup of this phone will no longer be able to open your pottery on a new phone.'**
  String get transferPassphraseRemoveConfirmMessage;

  /// Generic remove button
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// Settings section header for photo backup and recovery
  ///
  /// In en, this message translates to:
  /// **'Backup & Recovery'**
  String get backupAndRecovery;

  /// Exact verified photo backup count in Backup & Recovery
  ///
  /// In en, this message translates to:
  /// **'{backedUp} of {total} photos backed up'**
  String photosBackedUpCount(int backedUp, int total);

  /// Timestamp of last verified photo backup
  ///
  /// In en, this message translates to:
  /// **'Last verified {date}'**
  String backupLastVerified(String date);

  /// Count of photos whose backup failed
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo failed to back up} other{{count} photos failed to back up}}'**
  String backupFailedCount(int count);

  /// Count of photos unreadable locally with no cloud copy
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo unreadable on this device} other{{count} photos unreadable on this device}}'**
  String backupUnrecoverableCount(int count);

  /// Manual action to verify and back up all photos
  ///
  /// In en, this message translates to:
  /// **'Verify & Back Up All'**
  String get verifyAndBackUpAll;

  /// Recently Deleted trash screen title and Settings tile
  ///
  /// In en, this message translates to:
  /// **'Recently Deleted'**
  String get recentlyDeleted;

  /// Count of items in Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Empty} =1{1 item} other{{count} items}}'**
  String recentlyDeletedCount(int count);

  /// Empty state for Recently Deleted screen
  ///
  /// In en, this message translates to:
  /// **'Nothing in Recently Deleted'**
  String get recentlyDeletedEmpty;

  /// Explains the 30-day Recently Deleted retention rule
  ///
  /// In en, this message translates to:
  /// **'Only items you delete are kept here for 30 days before permanent removal. Active pieces and photos never expire.'**
  String get recentlyDeletedExplanation;

  /// Days remaining before a trashed item expires
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Expires today} =1{1 day left} other{{days} days left}}'**
  String recentlyDeletedDaysLeft(int days);

  /// Restore item from Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// Permanently delete a trashed item
  ///
  /// In en, this message translates to:
  /// **'Delete Permanently'**
  String get deletePermanently;

  /// Permanently delete all items in Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'Empty Trash'**
  String get emptyTrash;

  /// Confirmation title before emptying Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'Empty Recently Deleted?'**
  String get emptyTrashConfirmTitle;

  /// Confirmation message before emptying Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'Every item in Recently Deleted will be permanently removed from this device and the cloud. This cannot be undone.'**
  String get emptyTrashConfirmMessage;

  /// Confirmation title before permanently deleting one trashed item
  ///
  /// In en, this message translates to:
  /// **'Delete permanently?'**
  String get deletePermanentlyConfirmTitle;

  /// Confirmation message before permanently deleting one trashed item
  ///
  /// In en, this message translates to:
  /// **'This item will be permanently removed from this device and the cloud. This cannot be undone.'**
  String get deletePermanentlyConfirmMessage;

  /// Toast shown when a piece or photo is moved to Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'Moved to Recently Deleted for 30 days'**
  String get itemMovedToTrash;

  /// Toast shown when a trashed item is restored
  ///
  /// In en, this message translates to:
  /// **'Restored to your journal'**
  String get itemRestored;

  /// Toast shown after emptying Recently Deleted
  ///
  /// In en, this message translates to:
  /// **'Recently Deleted emptied'**
  String get trashEmptied;

  /// Compact album banner when a previously signed-in user is signed out
  ///
  /// In en, this message translates to:
  /// **'Cloud backup paused — sign in to keep backing up your photos.'**
  String get bannerSignedOutMessage;

  /// Action button on signed-out album banner
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get bannerSignInAction;

  /// Compact album banner when photo uploads failed
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo couldn\'t back up} other{{count} photos couldn\'t back up}}'**
  String bannerFailedUploadsMessage(int count);

  /// Compact album banner when photos are unrecoverable
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo is unreadable on this device} other{{count} photos are unreadable on this device}}'**
  String bannerUnrecoverableMessage(int count);

  /// Retry action on failed uploads banner
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get bannerRetryAction;

  /// Details action on unrecoverable photo banner
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get bannerDetailsAction;

  /// Compact album banner for local-only users
  ///
  /// In en, this message translates to:
  /// **'Photos are stored on this phone only. Set up backup to protect them.'**
  String get bannerLocalOnlyMessage;

  /// Action on local-only backup setup banner
  ///
  /// In en, this message translates to:
  /// **'Set Up'**
  String get bannerBackupSetupAction;

  /// Warning banner when post-recovery pull returned zero remote photos
  ///
  /// In en, this message translates to:
  /// **'Cloud returned no photos. Local photo files were kept safe instead of being removed.'**
  String get bannerZeroPhotoPullMessage;

  /// Exact unbacked-up photo count shown in Sign Out & Erase confirmation
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo not backed up yet} other{{count} photos not backed up yet}}'**
  String signOutUnbackedUpPhotos(int count);

  /// Accessibility label for a photo waiting to back up
  ///
  /// In en, this message translates to:
  /// **'Waiting to back up'**
  String get photoStatusPending;

  /// Accessibility label for a photo whose backup failed
  ///
  /// In en, this message translates to:
  /// **'Backup failed'**
  String get photoStatusFailed;

  /// Accessibility label for an unrecoverable photo
  ///
  /// In en, this message translates to:
  /// **'Photo unreadable'**
  String get photoStatusUnrecoverable;

  /// Accessibility tooltip and label for dismissing a banner
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// Shown while photo backup counts are loading
  ///
  /// In en, this message translates to:
  /// **'Checking backup status...'**
  String get backupCheckingStatus;

  /// Plain-English backup error for offline or network unavailability
  ///
  /// In en, this message translates to:
  /// **'Waiting for a connection to finish backing up.'**
  String get backupErrorOffline;

  /// Plain-English backup error for upload timeout
  ///
  /// In en, this message translates to:
  /// **'Backup timed out. Try again when your connection is stronger.'**
  String get backupErrorTimeout;

  /// Plain-English backup error for unrecoverable local photo
  ///
  /// In en, this message translates to:
  /// **'A photo file can\'t be read on this phone and has no cloud copy.'**
  String get backupErrorUnreadable;

  /// Plain-English backup error for auth/permission errors
  ///
  /// In en, this message translates to:
  /// **'Sign in again to continue backing up your photos.'**
  String get backupErrorPermission;

  /// Plain-English backup error for storage quota exceeded
  ///
  /// In en, this message translates to:
  /// **'Cloud storage limit reached.'**
  String get backupErrorQuota;

  /// Plain-English fallback backup error
  ///
  /// In en, this message translates to:
  /// **'Backup couldn\'t finish. Try again in a moment.'**
  String get backupErrorGeneric;

  /// Title of the opt-in local backup consent sheet
  ///
  /// In en, this message translates to:
  /// **'Back up your pottery journal'**
  String get localBackupConsentTitle;

  /// Intro text on iOS local backup consent sheet
  ///
  /// In en, this message translates to:
  /// **'Keep automatic copies of your full-size photos and notes in your personal iCloud Drive, or save a portable backup file yourself.'**
  String get localBackupConsentIosBody;

  /// Intro text on Android local backup consent sheet
  ///
  /// In en, this message translates to:
  /// **'Local-only journals stay on this phone only. Save a portable backup archive to Google Drive or another safe location, or sign in to use cloud sync.'**
  String get localBackupConsentAndroidBody;

  /// Explains iCloud encryption, deletion semantics, and offline waiting limit in consent sheet
  ///
  /// In en, this message translates to:
  /// **'iCloud Drive copies are protected by your Apple iCloud account (not this device\'s key). Permanently deleting an item or deleting all data removes it from your iCloud Drive backup immediately. When offline, new photos wait for a connection and are not yet protected against phone loss.'**
  String get localBackupOfflineLimitNote;

  /// Guided iOS Transfer Passphrase note on local backup consent sheet
  ///
  /// In en, this message translates to:
  /// **'You can also set an iOS Transfer Passphrase in Settings to unlock an iCloud or Finder phone backup on a new iPhone.'**
  String get localBackupPassphraseHint;

  /// Confirmation title before exporting an unencrypted portable .zip archive
  ///
  /// In en, this message translates to:
  /// **'Export unencrypted backup?'**
  String get localBackupUnencryptedExportTitle;

  /// Disclosure before exporting an unencrypted portable .zip archive
  ///
  /// In en, this message translates to:
  /// **'Portable backup archives are saved as unencrypted .zip files so you always own your data. Protect the file where you store it — deleting items in Potter Journal will not delete archives you saved elsewhere.'**
  String get localBackupUnencryptedExportMessage;

  /// Confirm action in unencrypted archive export dialog
  ///
  /// In en, this message translates to:
  /// **'Export Archive'**
  String get localBackupExportAction;

  /// Toast after exporting a portable backup archive when some photos were unreadable
  ///
  /// In en, this message translates to:
  /// **'{pieces, plural, =1{Exported 1 piece} other{Exported {pieces} pieces}}, {photos, plural, =1{1 photo} other{{photos} photos}} ({skipped} unreadable skipped)'**
  String portableArchiveExportSuccessWithSkipped(
    int pieces,
    int photos,
    int skipped,
  );

  /// Button to turn off automatic iCloud Drive backup
  ///
  /// In en, this message translates to:
  /// **'Turn Off'**
  String get icloudVaultTurnOff;

  /// Confirmation title before turning off automatic iCloud Drive backup
  ///
  /// In en, this message translates to:
  /// **'Turn off iCloud Drive backup?'**
  String get icloudVaultTurnOffConfirmTitle;

  /// Confirmation message before turning off automatic iCloud Drive backup
  ///
  /// In en, this message translates to:
  /// **'New photos will stay on this phone only and will not be backed up automatically. Existing files already in your iCloud Drive are kept until you delete them.'**
  String get icloudVaultTurnOffConfirmMessage;

  /// Error when empty local DB refuses to overwrite a non-empty iCloud Drive vault
  ///
  /// In en, this message translates to:
  /// **'This phone has no pieces yet, while an older backup exists in iCloud Drive. Restore from iCloud Drive instead of overwriting it.'**
  String get icloudVaultErrorEmptyOverwrite;

  /// Error when local photos are unreadable during iCloud vault sync
  ///
  /// In en, this message translates to:
  /// **'One or more photos on this phone could not be read and were not backed up to iCloud Drive.'**
  String get icloudVaultErrorUnreadable;

  /// Concise subtitle for local-only Android backup status
  ///
  /// In en, this message translates to:
  /// **'Not backed up automatically. Export a portable backup archive below or sign in.'**
  String get androidLocalOnlyBackupSubtitle;

  /// Plain-English restore error for corrupt zip or invalid metadata
  ///
  /// In en, this message translates to:
  /// **'That backup file is damaged or not a valid Potter Journal backup.'**
  String get portableArchiveErrorCorrupt;

  /// Plain-English restore error for SHA-256 checksum mismatch
  ///
  /// In en, this message translates to:
  /// **'That backup failed verification because a photo or file was modified or incomplete.'**
  String get portableArchiveErrorChecksum;

  /// Plain-English restore error for unsupported backup schema version
  ///
  /// In en, this message translates to:
  /// **'That backup was created by a newer version of Potter Journal.'**
  String get portableArchiveErrorVersion;

  /// Plain-English restore error when archive or iCloud vault is missing
  ///
  /// In en, this message translates to:
  /// **'No Potter Journal backup was found at that location.'**
  String get portableArchiveErrorMissing;

  /// Plain-English generic restore error
  ///
  /// In en, this message translates to:
  /// **'Could not restore backup. Try again or choose another archive.'**
  String get portableArchiveErrorGeneric;

  /// Explains declined-backup risk in consent sheet
  ///
  /// In en, this message translates to:
  /// **'Keeping photos on this phone only means they are permanently unrecoverable if this phone is lost, reset, or uninstalled.'**
  String get localBackupDeclineWarning;

  /// Primary action to opt into automatic iCloud Drive vault on iOS
  ///
  /// In en, this message translates to:
  /// **'Turn on iCloud Drive backup'**
  String get localBackupEnableICloud;

  /// Decline action on local backup consent sheet
  ///
  /// In en, this message translates to:
  /// **'Keep on this phone only'**
  String get localBackupKeepOnPhoneOnly;

  /// Settings tile title for local-only iOS iCloud Drive vault
  ///
  /// In en, this message translates to:
  /// **'iCloud Drive backup'**
  String get icloudVaultTitle;

  /// Status when local-only user has not enabled or has declined backup
  ///
  /// In en, this message translates to:
  /// **'Not backed up'**
  String get icloudVaultNotBackedUp;

  /// Subtitle when user explicitly chose Keep on this phone only
  ///
  /// In en, this message translates to:
  /// **'Kept on this phone only. Permanently lost if this phone is lost, reset, or uninstalled.'**
  String get icloudVaultDeclinedSubtitle;

  /// Subtitle before user makes a local backup choice
  ///
  /// In en, this message translates to:
  /// **'Photos stay on this phone only until you turn on iCloud Drive backup or export an archive.'**
  String get icloudVaultUnsetSubtitle;

  /// Status while iCloud Drive vault sync is running
  ///
  /// In en, this message translates to:
  /// **'Backing up to iCloud Drive...'**
  String get icloudVaultSyncing;

  /// Exact photo count backed up to iCloud Drive vault
  ///
  /// In en, this message translates to:
  /// **'{backedUp} of {total} photos backed up to iCloud Drive'**
  String icloudVaultBackedUpCount(int backedUp, int total);

  /// Honest offline waiting status for iCloud Drive vault
  ///
  /// In en, this message translates to:
  /// **'Waiting for connection — not yet protected against phone loss'**
  String get icloudVaultOfflineWaiting;

  /// Error when iCloud Drive is disabled on iOS
  ///
  /// In en, this message translates to:
  /// **'iCloud Drive is turned off on this device. Enable iCloud Drive in iOS Settings to back up.'**
  String get icloudVaultErrorDisabled;

  /// Error when iCloud storage quota is exceeded
  ///
  /// In en, this message translates to:
  /// **'Your iCloud storage is full. Free up space to continue backing up.'**
  String get icloudVaultErrorQuota;

  /// Generic error for iCloud Drive backup
  ///
  /// In en, this message translates to:
  /// **'iCloud Drive backup couldn\'t finish. Try again in a moment.'**
  String get icloudVaultErrorGeneric;

  /// Button to trigger immediate iCloud Drive vault sync
  ///
  /// In en, this message translates to:
  /// **'Back Up Now'**
  String get icloudVaultBackUpNow;

  /// Button to open local backup consent sheet
  ///
  /// In en, this message translates to:
  /// **'Set Up'**
  String get icloudVaultSetUp;

  /// Settings tile to restore local-only journal from iCloud Drive vault
  ///
  /// In en, this message translates to:
  /// **'Restore from iCloud Drive'**
  String get icloudVaultRestoreTitle;

  /// Subtitle for Restore from iCloud Drive tile
  ///
  /// In en, this message translates to:
  /// **'Restore pieces and full-size photos from your iCloud Drive backup'**
  String get icloudVaultRestoreSubtitle;

  /// Settings tile to export an open .zip backup archive
  ///
  /// In en, this message translates to:
  /// **'Export backup archive'**
  String get portableArchiveExportTitle;

  /// Subtitle for Export backup archive tile
  ///
  /// In en, this message translates to:
  /// **'Save a portable .zip copy of your journal and full-size photos'**
  String get portableArchiveExportSubtitle;

  /// Settings tile to import an open .zip backup archive
  ///
  /// In en, this message translates to:
  /// **'Restore from backup archive'**
  String get portableArchiveRestoreTitle;

  /// Subtitle for Restore from backup archive tile
  ///
  /// In en, this message translates to:
  /// **'Import pieces and photos from a saved .zip backup'**
  String get portableArchiveRestoreSubtitle;

  /// Toast after exporting a portable backup archive
  ///
  /// In en, this message translates to:
  /// **'{pieces, plural, =1{Exported 1 piece} other{Exported {pieces} pieces}} and {photos, plural, =1{1 photo} other{{photos} photos}}'**
  String portableArchiveExportSuccess(int pieces, int photos);

  /// Toast after restoring a portable backup archive or iCloud vault
  ///
  /// In en, this message translates to:
  /// **'{pieces, plural, =1{Restored 1 piece} other{Restored {pieces} pieces}} and {photos, plural, =1{1 photo} other{{photos} photos}}'**
  String portableArchiveRestoreSuccess(int pieces, int photos);

  /// Confirmation title before restoring an archive into an already signed-in account
  ///
  /// In en, this message translates to:
  /// **'Restore into signed-in account?'**
  String get portableArchiveSignedInConfirmTitle;

  /// Confirmation message before restoring an archive into a signed-in account
  ///
  /// In en, this message translates to:
  /// **'This device is signed in to an account. Restoring an archive will add its pieces and photos to this account and sync them to the cloud.'**
  String get portableArchiveSignedInConfirmMessage;

  /// Error when archive restore is refused on a foreign-locked device
  ///
  /// In en, this message translates to:
  /// **'This device is locked to another account and cannot restore an archive.'**
  String get portableArchiveRestoreRefusedLocked;

  /// Error toast when archive or iCloud restore fails
  ///
  /// In en, this message translates to:
  /// **'Could not restore backup: {reason}'**
  String portableArchiveRestoreFailed(String reason);

  /// Error toast when archive export fails
  ///
  /// In en, this message translates to:
  /// **'Could not export backup archive.'**
  String get portableArchiveExportFailed;

  /// Album banner when local-only iCloud Drive backup has an error
  ///
  /// In en, this message translates to:
  /// **'iCloud Drive backup needs attention.'**
  String get bannerICloudErrorMessage;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
