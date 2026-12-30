// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Potter Journal';

  @override
  String get homeTab => 'Home';

  @override
  String get settingsTab => 'Settings';

  @override
  String get addPiece => 'Add Piece';

  @override
  String get searchPieces => 'Search anything...';

  @override
  String get searchActive => 'Search Active...';

  @override
  String get searchArchive => 'Search Archive...';

  @override
  String get filterAll => 'Active';

  @override
  String get filterArchived => 'Archive';

  @override
  String get emptyStateTitle => 'No pieces yet';

  @override
  String get emptyStateMessage =>
      'Tap + to take a photo and start tracking your first piece!';

  @override
  String get untitledPiece => 'Untitled Piece';

  @override
  String get stageGreenware => 'Greenware';

  @override
  String get stageBisqued => 'Bisqued';

  @override
  String get stageGlazed => 'Glazed';

  @override
  String get stageNone => 'None';

  @override
  String get titleLabel => 'Title';

  @override
  String get stageLabel => 'Stage';

  @override
  String get clayTypeLabel => 'Clay';

  @override
  String get glazesLabel => 'Glazes';

  @override
  String get notesLabel => 'Notes';

  @override
  String get addPhoto => 'Add Photo';

  @override
  String get deletePhoto => 'Delete Photo';

  @override
  String get setCoverPhoto => 'Set as Cover';

  @override
  String get deletePiece => 'Delete Piece';

  @override
  String get deletePieceConfirmTitle => 'Delete Piece?';

  @override
  String get deletePieceConfirmMessage =>
      'This piece will move to Recently Deleted for 30 days before permanent removal.';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get camera => 'Camera';

  @override
  String get photoLibrary => 'Photo Library';

  @override
  String get signInTitle => 'Potter Journal';

  @override
  String get signInSubtitle => 'Track your ceramic creations';

  @override
  String get signInWithGoogle => 'Sign in with Google';

  @override
  String get signInWithApple => 'Sign in with Apple';

  @override
  String get skipForNow => 'Skip for now';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get account => 'Account';

  @override
  String signedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String get signedIn => 'Signed in';

  @override
  String get notSignedIn => 'Not signed in';

  @override
  String get signOut => 'Sign Out';

  @override
  String get signInCancelled => 'Sign-in cancelled';

  @override
  String get about => 'About';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get syncStatus => 'Sync Status';

  @override
  String get syncComingSoon => 'Cloud sync coming soon';

  @override
  String get storage => 'Storage';

  @override
  String photoOf(int current, int total) {
    return 'Photo $current of $total';
  }

  @override
  String get noPhotos => 'No photos';

  @override
  String get deletePhotoConfirmTitle => 'Delete Photo?';

  @override
  String get deletePhotoConfirmMessage =>
      'This photo will move to Recently Deleted for 30 days before permanent removal.';

  @override
  String get archivePiece => 'Archive';

  @override
  String get unarchivePiece => 'Unarchive';

  @override
  String lastUpdated(String date) {
    return 'Last updated $date';
  }

  @override
  String get editDate => 'Edit Date';

  @override
  String processingPhotos(int current, int total) {
    return 'Processing $current of $total...';
  }

  @override
  String batchPhotoFailures(int count) {
    return '$count photo(s) could not be added';
  }

  @override
  String get reorderPhotos => 'Reorder photos';

  @override
  String get addNew => 'Add New';

  @override
  String get create => 'Create';

  @override
  String get enterClayName => 'Enter clay name';

  @override
  String get manageClays => 'Manage Clays';

  @override
  String get manageMaterials => 'Materials';

  @override
  String get noClaysYet => 'No clays saved yet';

  @override
  String get editClayName => 'Edit clay name';

  @override
  String get save => 'Save';

  @override
  String get deleteClayConfirmTitle => 'Delete Clay?';

  @override
  String get deleteClayConfirmMessage =>
      'Pieces using this clay will keep their current value, but it will no longer appear in the dropdown.';

  @override
  String get manageGlazes => 'Manage Glazes';

  @override
  String get noGlazesYet => 'No glazes saved yet';

  @override
  String get enterGlazeName => 'Enter glaze name';

  @override
  String get editGlazeName => 'Edit glaze name';

  @override
  String get deleteGlazeConfirmTitle => 'Delete Glaze?';

  @override
  String get deleteGlazeConfirmMessage =>
      'This glaze will be removed from all pieces that use it.';

  @override
  String get selectGlazes => 'Select Glazes';

  @override
  String get glazesNone => 'None';

  @override
  String get done => 'Done';

  @override
  String get tagsLabel => 'Tags';

  @override
  String get manageTags => 'Manage Tags';

  @override
  String get noTagsYet => 'No tags saved yet';

  @override
  String get enterTagName => 'Enter tag name';

  @override
  String get editTagName => 'Edit tag name';

  @override
  String get deleteTagConfirmTitle => 'Delete Tag?';

  @override
  String get deleteTagConfirmMessage =>
      'This tag will be removed from all pieces that use it.';

  @override
  String get selectTags => 'Select Tags';

  @override
  String get tagsNone => 'None';

  @override
  String get manageClaysSubtitle =>
      'Drag to set the order the clay picker lists them in';

  @override
  String get manageGlazesSubtitle =>
      'Drag to set the order the glaze picker lists them in';

  @override
  String get manageTagsSubtitle =>
      'Drag to set the order the tag picker lists them in';

  @override
  String get searchClays => 'Search clays...';

  @override
  String get searchGlazes => 'Search glazes...';

  @override
  String get searchTags => 'Search tags...';

  @override
  String get selectClay => 'Select Clay';

  @override
  String get recent => 'Recent';

  @override
  String addNewWithName(String name) {
    return 'Add \"$name\"';
  }

  @override
  String get tagColor => 'Tag Color';

  @override
  String pieceArchivedWithTitle(String title) {
    return '$title archived';
  }

  @override
  String pieceUnarchivedWithTitle(String title) {
    return '$title unarchived';
  }

  @override
  String get undo => 'Undo';

  @override
  String get sendFeedback => 'Send Feedback';

  @override
  String get connectedAccounts => 'Connected Accounts';

  @override
  String get google => 'Google';

  @override
  String get apple => 'Apple';

  @override
  String get connect => 'Connect';

  @override
  String get connected => 'Connected';

  @override
  String get googleLinkedSuccess => 'Google account connected';

  @override
  String get appleLinkedSuccess => 'Apple account connected';

  @override
  String get accountAlreadyLinked =>
      'This account is already linked to a different user';

  @override
  String get signInToEnableSync => 'Sign in to enable cloud sync';

  @override
  String get comingSoon => 'Coming soon';

  @override
  String get linked => 'LINKED';

  @override
  String get notLinked => 'NOT LINKED';

  @override
  String get disconnect => 'Disconnect';

  @override
  String disconnectConfirmTitle(String provider) {
    return 'Disconnect $provider?';
  }

  @override
  String get disconnectConfirmMessage =>
      'You can reconnect anytime from Settings.';

  @override
  String get googleDisconnected => 'Google account disconnected';

  @override
  String get appleDisconnected => 'Apple account disconnected';

  @override
  String get signOutConfirmTitle => 'Sign out and erase this device?';

  @override
  String get signOutConfirmMessage =>
      'Signing out deletes every piece, photo and material stored on this device. Anything already backed up stays in your account and comes back when you sign in again — anything not backed up yet is gone for good.';

  @override
  String signOutPendingChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes not backed up yet',
      one: '1 change not backed up yet',
    );
    return '$_temp0';
  }

  @override
  String get signOutAndErase => 'Sign Out & Erase';

  @override
  String get signingOut => 'Signing out and erasing this device…';

  @override
  String get signOutIncomplete =>
      'Could not sign out — you are still signed in. Try again.';

  @override
  String get signOutIncompleteDeviceErased =>
      'The pottery on this device was erased, but you are still signed in. Try signing out again.';

  @override
  String get signOutIncompleteWipeFailed =>
      'Could not sign out — you are still signed in — and some data on this device could not be deleted. This device stays locked until the erase finishes; then sign out again.';

  @override
  String get signOutIncompleteDeviceNotSecured =>
      'Everything on this device was erased, but it could not be fully secured for whoever uses it next, and you are still signed in. The erase is still owed, so try again to finish it, then sign out again.';

  @override
  String get signOutWipeFailed =>
      'Signed out, but some data on this device could not be deleted. This device stays locked until the erase finishes.';

  @override
  String get lastProviderCannotDisconnect =>
      'Your only sign-in method — connect another first';

  @override
  String get viewModeList => 'List view';

  @override
  String get viewModeGrid => 'Grid view';

  @override
  String get cloudBackup => 'Cloud Backup';

  @override
  String get syncBackedUp => 'All data backed up';

  @override
  String get syncSyncing => 'Syncing...';

  @override
  String syncPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes waiting to back up',
      one: '1 change waiting to back up',
    );
    return '$_temp0';
  }

  @override
  String get syncError => 'Sync error';

  @override
  String get syncOffline => 'No connection to the server';

  @override
  String get syncDisabled => 'Sign in to enable cloud backup';

  @override
  String get deviceLockedWipeTitle => 'This device still has to be erased';

  @override
  String get deviceLockedWipeMessage =>
      'An erase was started on this device and did not finish. Nothing is uploaded and nothing can be changed until it completes.';

  @override
  String get deviceLockedTitle => 'This device is locked';

  @override
  String get deviceLockedMessage =>
      'The pottery stored here belongs to an account that is not signed in, so it is kept read-only: nothing can be added or changed, and nothing is uploaded. Sign in as that account to carry on, or erase this device to start fresh.';

  @override
  String get deviceLockedAccountStillExists =>
      'Your account itself was not deleted — Firebase wanted a more recent sign-in. Erase this device first, then sign in again and use Delete Account & Data to remove it.';

  @override
  String get deviceLockedSwitchAccount => 'Sign In';

  @override
  String get deviceLockedErase => 'Erase This Device';

  @override
  String get eraseLocalDataBusy => 'Busy right now — try again in a moment.';

  @override
  String get eraseLocalDataFailed =>
      'Could not erase this device. Nothing was deleted.';

  @override
  String get eraseLocalDataPhotosSurvived =>
      'Pieces and materials were erased, but some photo files on this device could not be removed. The erase is still owed, so try again to finish it.';

  @override
  String get eraseLocalDataNotSecured =>
      'Everything on this device was erased, but it could not be fully secured for whoever uses it next. The erase is still owed, so try again to finish it.';

  @override
  String get deleteAccountTitle => 'Delete Account & Data';

  @override
  String get deleteAccountSubtitle =>
      'Permanently deletes your account and all data';

  @override
  String get deleteAccountConfirmTitle => 'Delete Account & Data?';

  @override
  String get deleteAccountConfirmMessage =>
      'This will permanently delete your account and ALL pieces, photos, and materials from this device and the cloud. This cannot be undone.';

  @override
  String get deleteAccountBusy => 'Busy right now — try again in a moment.';

  @override
  String get deleteAccountSurvived =>
      'Your data was deleted, but your account could not be. Sign in again and retry to remove it.';

  @override
  String get deleteAccountLocalSurvived =>
      'Your cloud data and account were deleted, but the copy on this device could not be. Erase this device to finish.';

  @override
  String get deleteAccountAndLocalSurvived =>
      'Your cloud data was deleted. Your account and the copy on this device were not — erase this device to finish, then sign in again and retry to remove the account.';

  @override
  String get deleteAccountStillExists =>
      'Your last attempt removed your data but not your account. Sign in again first if this does not work.';

  @override
  String get deleteAccountFailed =>
      'Could not delete your account. Nothing was deleted.';

  @override
  String get deleteAccountCloudIncomplete =>
      'Could not finish deleting your cloud data. Your account is still active and the pottery on this device is untouched — try again to finish.';

  @override
  String get eraseLocalDataConfirmTitle => 'Erase this device?';

  @override
  String get eraseLocalDataConfirmMessage =>
      'This deletes every piece, photo and material stored on this device. Anything already backed up stays in the account that owns it — anything not backed up yet is gone for good.';

  @override
  String get eraseLocalDataConfirm => 'Erase';

  @override
  String get syncNow => 'Sync Now';

  @override
  String syncLastSynced(String date) {
    return 'Last synced $date';
  }

  @override
  String get enjoymentDialogTitle => 'Enjoying Potter Journal?';

  @override
  String get enjoymentDialogYes => 'Yes, I love it!';

  @override
  String get enjoymentDialogNo => 'Could be better';

  @override
  String get feedbackScreenTitle => 'Send Feedback';

  @override
  String get feedbackCategoryLabel => 'Category';

  @override
  String get feedbackCategoryBug => 'Bug';

  @override
  String get feedbackCategoryFeature => 'Feature request';

  @override
  String get feedbackCategoryOther => 'Other';

  @override
  String get feedbackCategoryPraise => 'Praise';

  @override
  String get feedbackMessageLabel => 'Message';

  @override
  String get feedbackMessageHint => 'What\'s on your mind?';

  @override
  String get feedbackReplyEmailLabel => 'Reply email (optional)';

  @override
  String get feedbackReplyEmailHint => 'Only if you want a reply';

  @override
  String get feedbackSendButton => 'Send';

  @override
  String get feedbackSentSuccess => 'Thanks — we read every message';

  @override
  String get feedbackSendFailed => 'Couldn\'t send — try again later';

  @override
  String get recoveryTitle => 'This phone can\'t open your pottery journal';

  @override
  String get recoveryMessageKeyMissing =>
      'Your journal was restored from a backup, but the key that unlocks it stays on the phone it was made on and is never included in backups. That protects your pottery if a backup is ever copied — and it means this phone can\'t read the restored copy on its own.';

  @override
  String get recoveryMessageKeyMissingAndroid =>
      'The key that unlocks this journal is held in this phone\'s secure hardware and never leaves it, so it is never included in a backup or a phone-to-phone transfer. This phone can no longer read that key, so the journal stored here can\'t be opened on its own.';

  @override
  String get recoveryMessageKeyMismatch =>
      'The journal on this phone was encrypted with a key this phone no longer has, so it can\'t be read on its own.';

  @override
  String get recoveryCloudHint =>
      'This journal was backed up to an account. Sign in with it to download your pieces and photos again. Changes the old phone never finished backing up are lost.';

  @override
  String get recoveryLocalOnlyHint =>
      'This journal was kept on the old phone only and never signed in, so there is no cloud copy to download. Without its transfer passphrase, its pieces can\'t be recovered here.';

  @override
  String get recoveryLocalOnlyHintAndroid =>
      'This journal was never signed in, so there is no cloud copy to download. Pottery kept on this phone alone can\'t be recovered without its key.';

  @override
  String get recoveryPassphraseSection =>
      'Unlock with your transfer passphrase';

  @override
  String get recoveryPassphraseLabel => 'Transfer passphrase';

  @override
  String get recoveryUnlock => 'Unlock';

  @override
  String get recoveryWrongPassphrase => 'That passphrase doesn\'t match.';

  @override
  String get recoveryTransferKeyMismatch =>
      'The passphrase is right, but the key it protects doesn\'t open this journal.';

  @override
  String get recoveryRedownload => 'Sign in and download again';

  @override
  String get recoveryRedownloadConfirmTitle => 'Download your pieces again?';

  @override
  String get recoveryRedownloadConfirmMessage =>
      'The unreadable copy on this phone is removed, and your pieces and photos are downloaded again once you sign in. Any changes the old phone never finished backing up are lost.';

  @override
  String get recoveryRedownloadConfirm => 'Remove and sign in';

  @override
  String get recoveryStartFresh => 'Start fresh without them';

  @override
  String get recoveryStartFreshConfirmTitle => 'Delete the restored pieces?';

  @override
  String get recoveryStartFreshConfirmMessage =>
      'The pieces and photos restored from your old phone are deleted from this phone. If you still have the old phone, set a transfer passphrase in its Settings and restore this phone from a new backup instead. This cannot be undone.';

  @override
  String get recoveryStartFreshConfirmMessageAndroid =>
      'The pieces and photos on this phone are deleted. This cannot be undone.';

  @override
  String get recoveryStartFreshConfirm => 'Delete and start fresh';

  @override
  String recoveryFailed(String error) {
    return 'Something went wrong: $error';
  }

  @override
  String get launchFailedTitle => 'Couldn\'t open your pottery journal';

  @override
  String launchFailedMessage(String error) {
    return 'Nothing was changed. Try again, and if this keeps happening, send feedback from a fresh install so it can be fixed.\n\n$error';
  }

  @override
  String get tryAgain => 'Try again';

  @override
  String get deviceTransfer => 'Moving to a new phone';

  @override
  String get transferPassphrase => 'Transfer passphrase';

  @override
  String get transferPassphraseSet =>
      'Set — a phone backup can carry your pottery';

  @override
  String get transferPassphraseNotSet => 'Not set';

  @override
  String get transferExplanationLocalOnly =>
      'Pottery kept only on this phone is encrypted with a key that never leaves it, so a phone backup restores the journal but can\'t open it. A transfer passphrase lets a new phone unlock it. Signing in backs pottery up to the cloud instead.';

  @override
  String get transferExplanationSignedIn =>
      'Your pieces are backed up to your account and come back by signing in on a new phone. A transfer passphrase is only needed for pottery kept on this phone alone.';

  @override
  String get transferExplanationAndroid =>
      'Pottery kept only on this phone stays out of Android backups and phone-to-phone transfers. Export a portable backup archive or sign in to move your journal to a new phone.';

  @override
  String get setTransferPassphrase => 'Set transfer passphrase';

  @override
  String get changeTransferPassphrase => 'Change passphrase';

  @override
  String get removeTransferPassphrase => 'Remove passphrase';

  @override
  String transferPassphraseSheetMessage(int min) {
    return 'Choose a passphrase you\'ll remember — you type it once, on the new phone. Anyone holding a backup of this phone can try to guess it, so make it a phrase rather than a PIN: at least $min characters.';
  }

  @override
  String get transferPassphraseHint => 'Passphrase';

  @override
  String get transferPassphraseConfirmHint => 'Repeat passphrase';

  @override
  String transferPassphraseTooShort(int min) {
    return 'Use at least $min characters.';
  }

  @override
  String get transferPassphraseMismatch => 'The two entries don\'t match.';

  @override
  String get transferPassphraseSaved => 'Transfer passphrase set.';

  @override
  String get transferPassphraseRemoved => 'Transfer passphrase removed.';

  @override
  String transferPassphraseFailed(String error) {
    return 'Couldn\'t save the passphrase: $error';
  }

  @override
  String transferPassphraseRemoveFailed(String error) {
    return 'Couldn\'t remove the passphrase: $error';
  }

  @override
  String get transferPassphraseRemoveConfirmTitle =>
      'Remove the transfer passphrase?';

  @override
  String get transferPassphraseRemoveConfirmMessage =>
      'A backup of this phone will no longer be able to open your pottery on a new phone.';

  @override
  String get remove => 'Remove';

  @override
  String get backupAndRecovery => 'Backup & Recovery';

  @override
  String photosBackedUpCount(int backedUp, int total) {
    return '$backedUp of $total photos backed up';
  }

  @override
  String backupLastVerified(String date) {
    return 'Last verified $date';
  }

  @override
  String backupFailedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos failed to back up',
      one: '1 photo failed to back up',
    );
    return '$_temp0';
  }

  @override
  String backupUnrecoverableCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos unreadable on this device',
      one: '1 photo unreadable on this device',
    );
    return '$_temp0';
  }

  @override
  String get verifyAndBackUpAll => 'Verify & Back Up All';

  @override
  String get recentlyDeleted => 'Recently Deleted';

  @override
  String recentlyDeletedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'Empty',
    );
    return '$_temp0';
  }

  @override
  String get recentlyDeletedEmpty => 'Nothing in Recently Deleted';

  @override
  String get recentlyDeletedExplanation =>
      'Only items you delete are kept here for 30 days before permanent removal. Active pieces and photos never expire.';

  @override
  String recentlyDeletedDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days left',
      one: '1 day left',
      zero: 'Expires today',
    );
    return '$_temp0';
  }

  @override
  String get restore => 'Restore';

  @override
  String get deletePermanently => 'Delete Permanently';

  @override
  String get emptyTrash => 'Empty Trash';

  @override
  String get emptyTrashConfirmTitle => 'Empty Recently Deleted?';

  @override
  String get emptyTrashConfirmMessage =>
      'Every item in Recently Deleted will be permanently removed from this device and the cloud. This cannot be undone.';

  @override
  String get deletePermanentlyConfirmTitle => 'Delete permanently?';

  @override
  String get deletePermanentlyConfirmMessage =>
      'This item will be permanently removed from this device and the cloud. This cannot be undone.';

  @override
  String get itemMovedToTrash => 'Moved to Recently Deleted for 30 days';

  @override
  String get itemRestored => 'Restored to your journal';

  @override
  String get trashEmptied => 'Recently Deleted emptied';

  @override
  String get bannerSignedOutMessage =>
      'Cloud backup paused — sign in to keep backing up your photos.';

  @override
  String get bannerSignInAction => 'Sign In';

  @override
  String bannerFailedUploadsMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos couldn\'t back up',
      one: '1 photo couldn\'t back up',
    );
    return '$_temp0';
  }

  @override
  String bannerUnrecoverableMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos are unreadable on this device',
      one: '1 photo is unreadable on this device',
    );
    return '$_temp0';
  }

  @override
  String get bannerRetryAction => 'Retry';

  @override
  String get bannerDetailsAction => 'Details';

  @override
  String get bannerLocalOnlyMessage =>
      'Photos are stored on this phone only. Set up backup to protect them.';

  @override
  String get bannerBackupSetupAction => 'Set Up';

  @override
  String get bannerZeroPhotoPullMessage =>
      'Cloud returned no photos. Local photo files were kept safe instead of being removed.';

  @override
  String signOutUnbackedUpPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos not backed up yet',
      one: '1 photo not backed up yet',
    );
    return '$_temp0';
  }

  @override
  String get photoStatusPending => 'Waiting to back up';

  @override
  String get photoStatusFailed => 'Backup failed';

  @override
  String get photoStatusUnrecoverable => 'Photo unreadable';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get backupCheckingStatus => 'Checking backup status...';

  @override
  String get backupErrorOffline =>
      'Waiting for a connection to finish backing up.';

  @override
  String get backupErrorTimeout =>
      'Backup timed out. Try again when your connection is stronger.';

  @override
  String get backupErrorUnreadable =>
      'A photo file can\'t be read on this phone and has no cloud copy.';

  @override
  String get backupErrorPermission =>
      'Sign in again to continue backing up your photos.';

  @override
  String get backupErrorQuota => 'Cloud storage limit reached.';

  @override
  String get backupErrorGeneric =>
      'Backup couldn\'t finish. Try again in a moment.';

  @override
  String get localBackupConsentTitle => 'Back up your pottery journal';

  @override
  String get localBackupConsentIosBody =>
      'Keep automatic copies of your full-size photos and notes in your personal iCloud Drive, or save a portable backup file yourself.';

  @override
  String get localBackupConsentAndroidBody =>
      'Local-only journals stay on this phone only. Save a portable backup archive to Google Drive or another safe location, or sign in to use cloud sync.';

  @override
  String get localBackupOfflineLimitNote =>
      'iCloud Drive copies are protected by your Apple iCloud account (not this device\'s key). Permanently deleting an item or deleting all data removes it from your iCloud Drive backup immediately. When offline, new photos wait for a connection and are not yet protected against phone loss.';

  @override
  String get localBackupPassphraseHint =>
      'You can also set an iOS Transfer Passphrase in Settings to unlock an iCloud or Finder phone backup on a new iPhone.';

  @override
  String get localBackupUnencryptedExportTitle => 'Export unencrypted backup?';

  @override
  String get localBackupUnencryptedExportMessage =>
      'Portable backup archives are saved as unencrypted .zip files so you always own your data. Protect the file where you store it — deleting items in Potter Journal will not delete archives you saved elsewhere.';

  @override
  String get localBackupExportAction => 'Export Archive';

  @override
  String portableArchiveExportSuccessWithSkipped(
    int pieces,
    int photos,
    int skipped,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      pieces,
      locale: localeName,
      other: 'Exported $pieces pieces',
      one: 'Exported 1 piece',
    );
    String _temp1 = intl.Intl.pluralLogic(
      photos,
      locale: localeName,
      other: '$photos photos',
      one: '1 photo',
    );
    return '$_temp0, $_temp1 ($skipped unreadable skipped)';
  }

  @override
  String get icloudVaultTurnOff => 'Turn Off';

  @override
  String get icloudVaultTurnOffConfirmTitle => 'Turn off iCloud Drive backup?';

  @override
  String get icloudVaultTurnOffConfirmMessage =>
      'New photos will stay on this phone only and will not be backed up automatically. Existing files already in your iCloud Drive are kept until you delete them.';

  @override
  String get icloudVaultErrorEmptyOverwrite =>
      'This phone has no pieces yet, while an older backup exists in iCloud Drive. Restore from iCloud Drive instead of overwriting it.';

  @override
  String get icloudVaultErrorUnreadable =>
      'One or more photos on this phone could not be read and were not backed up to iCloud Drive.';

  @override
  String get androidLocalOnlyBackupSubtitle =>
      'Not backed up automatically. Export a portable backup archive below or sign in.';

  @override
  String get portableArchiveErrorCorrupt =>
      'That backup file is damaged or not a valid Potter Journal backup.';

  @override
  String get portableArchiveErrorChecksum =>
      'That backup failed verification because a photo or file was modified or incomplete.';

  @override
  String get portableArchiveErrorVersion =>
      'That backup was created by a newer version of Potter Journal.';

  @override
  String get portableArchiveErrorMissing =>
      'No Potter Journal backup was found at that location.';

  @override
  String get portableArchiveErrorGeneric =>
      'Could not restore backup. Try again or choose another archive.';

  @override
  String get localBackupDeclineWarning =>
      'Keeping photos on this phone only means they are permanently unrecoverable if this phone is lost, reset, or uninstalled.';

  @override
  String get localBackupEnableICloud => 'Turn on iCloud Drive backup';

  @override
  String get localBackupKeepOnPhoneOnly => 'Keep on this phone only';

  @override
  String get icloudVaultTitle => 'iCloud Drive backup';

  @override
  String get icloudVaultNotBackedUp => 'Not backed up';

  @override
  String get icloudVaultDeclinedSubtitle =>
      'Kept on this phone only. Permanently lost if this phone is lost, reset, or uninstalled.';

  @override
  String get icloudVaultUnsetSubtitle =>
      'Photos stay on this phone only until you turn on iCloud Drive backup or export an archive.';

  @override
  String get icloudVaultSyncing => 'Backing up to iCloud Drive...';

  @override
  String icloudVaultBackedUpCount(int backedUp, int total) {
    return '$backedUp of $total photos backed up to iCloud Drive';
  }

  @override
  String get icloudVaultOfflineWaiting =>
      'Waiting for connection — not yet protected against phone loss';

  @override
  String get icloudVaultErrorDisabled =>
      'iCloud Drive is turned off on this device. Enable iCloud Drive in iOS Settings to back up.';

  @override
  String get icloudVaultErrorQuota =>
      'Your iCloud storage is full. Free up space to continue backing up.';

  @override
  String get icloudVaultErrorGeneric =>
      'iCloud Drive backup couldn\'t finish. Try again in a moment.';

  @override
  String get icloudVaultBackUpNow => 'Back Up Now';

  @override
  String get icloudVaultSetUp => 'Set Up';

  @override
  String get icloudVaultRestoreTitle => 'Restore from iCloud Drive';

  @override
  String get icloudVaultRestoreSubtitle =>
      'Restore pieces and full-size photos from your iCloud Drive backup';

  @override
  String get portableArchiveExportTitle => 'Export backup archive';

  @override
  String get portableArchiveExportSubtitle =>
      'Save a portable .zip copy of your journal and full-size photos';

  @override
  String get portableArchiveRestoreTitle => 'Restore from backup archive';

  @override
  String get portableArchiveRestoreSubtitle =>
      'Import pieces and photos from a saved .zip backup';

  @override
  String portableArchiveExportSuccess(int pieces, int photos) {
    String _temp0 = intl.Intl.pluralLogic(
      pieces,
      locale: localeName,
      other: 'Exported $pieces pieces',
      one: 'Exported 1 piece',
    );
    String _temp1 = intl.Intl.pluralLogic(
      photos,
      locale: localeName,
      other: '$photos photos',
      one: '1 photo',
    );
    return '$_temp0 and $_temp1';
  }

  @override
  String portableArchiveRestoreSuccess(int pieces, int photos) {
    String _temp0 = intl.Intl.pluralLogic(
      pieces,
      locale: localeName,
      other: 'Restored $pieces pieces',
      one: 'Restored 1 piece',
    );
    String _temp1 = intl.Intl.pluralLogic(
      photos,
      locale: localeName,
      other: '$photos photos',
      one: '1 photo',
    );
    return '$_temp0 and $_temp1';
  }

  @override
  String get portableArchiveSignedInConfirmTitle =>
      'Restore into signed-in account?';

  @override
  String get portableArchiveSignedInConfirmMessage =>
      'This device is signed in to an account. Restoring an archive will add its pieces and photos to this account and sync them to the cloud.';

  @override
  String get portableArchiveRestoreRefusedLocked =>
      'This device is locked to another account and cannot restore an archive.';

  @override
  String portableArchiveRestoreFailed(String reason) {
    return 'Could not restore backup: $reason';
  }

  @override
  String get portableArchiveExportFailed => 'Could not export backup archive.';

  @override
  String get bannerICloudErrorMessage => 'iCloud Drive backup needs attention.';
}
