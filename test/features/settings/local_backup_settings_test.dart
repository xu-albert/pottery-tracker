import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/transfer_key_backup.dart';
import 'package:pottery_tracker/features/settings/screens/settings_screen.dart';
import 'package:pottery_tracker/features/settings/widgets/local_backup_consent_sheet.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/local_backup_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/providers/transfer_provider.dart';
import 'package:pottery_tracker/services/icloud_vault_service.dart';
import 'package:pottery_tracker/services/portable_backup_service.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _IdleSyncNotifier extends SyncNotifier {
  _IdleSyncNotifier(Ref ref) : super(ref, SyncQueue(), _NoOpSyncService()) {
    state = const SyncState(status: SyncStatus.idle);
  }
}

class _NoOpSyncService implements SyncService {
  @override
  Future<String?> getLocalDataOwner() async => null;

  @override
  Future<bool> getDeviceContested() async => false;

  @override
  Future<Set<String>> pendingPhotoUploadIds() async => const <String>{};

  @override
  Future<DateTime?> getLastPulledAt(String uid) async => null;

  @override
  Future<void> checkServerReachability(String uid) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FixedLocalBackupNotifier extends LocalBackupNotifier {
  _FixedLocalBackupNotifier(super.ref, LocalBackupState initial) {
    state = initial;
  }

  bool declinedCalled = false;
  bool exportCalled = false;
  PortableBackupExportResult? stubExportResult;

  @override
  Future<void> refreshFromPrefs() async {}

  @override
  Future<void> declineLocalBackup() async {
    declinedCalled = true;
    state = state.copyWith(choice: LocalBackupChoice.declined, loaded: true);
  }

  @override
  Future<PortableBackupExportResult?> exportPortableArchive() async {
    exportCalled = true;
    return stubExportResult;
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('pt_local_settings_test_');
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Widget wrap(Widget child, List<Override> overrides) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  testWidgets(
    'LocalBackupConsentSheet on iOS shows iCloud opt-in, offline waiting limit, and Keep on this phone only decline',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      late _FixedLocalBackupNotifier notifier;

      await tester.pumpWidget(
        wrap(const Scaffold(body: LocalBackupConsentSheet()), [
          localBackupStateProvider.overrideWith((ref) {
            notifier = _FixedLocalBackupNotifier(
              ref,
              const LocalBackupState(loaded: true),
            );
            return notifier;
          }),
        ]),
      );

      expect(find.text('Back up your pottery journal'), findsOneWidget);
      expect(find.text('Turn on iCloud Drive backup'), findsOneWidget);
      expect(
        find.textContaining('protected by your Apple iCloud account'),
        findsOneWidget,
      );
      expect(find.textContaining('iOS Transfer Passphrase'), findsOneWidget);
      expect(
        find.textContaining('wait for a connection and are not yet protected'),
        findsOneWidget,
      );
      expect(
        find.textContaining('permanently unrecoverable if this phone is lost'),
        findsOneWidget,
      );
      expect(find.text('Export backup archive'), findsOneWidget);
      expect(find.text('Keep on this phone only'), findsOneWidget);

      await tester.tap(find.text('Keep on this phone only'));
      await tester.pumpAndSettle();
      expect(notifier.declinedCalled, isTrue);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'LocalBackupConsentSheet on Android never offers iCloud Drive backup',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      await tester.pumpWidget(
        wrap(const Scaffold(body: LocalBackupConsentSheet()), [
          localBackupStateProvider.overrideWith(
            (ref) => _FixedLocalBackupNotifier(
              ref,
              const LocalBackupState(loaded: true),
            ),
          ),
        ]),
      );

      expect(find.text('Turn on iCloud Drive backup'), findsNothing);
      expect(find.text('Export backup archive'), findsOneWidget);
      expect(find.text('Keep on this phone only'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'SettingsScreen shows Not backed up when declined and Portable Archive for local-only iOS',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await tester.pumpWidget(
        wrap(const SettingsScreen(), [
          authProvider.overrideWith(
            (ref) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          transferKeyBackupProvider.overrideWithValue(
            TransferKeyBackup(documentsDir: tempDir),
          ),
          trashedItemCountProvider.overrideWith((ref) => Stream.value(0)),
          accountDeletionOwedForSessionProvider.overrideWithValue(false),
          localPhotoBackupSummaryProvider.overrideWith(
            (ref) =>
                Stream.value(const LocalPhotoBackupSummary(totalPhotos: 3)),
          ),
          localBackupStateProvider.overrideWith(
            (ref) => _FixedLocalBackupNotifier(
              ref,
              const LocalBackupState(
                choice: LocalBackupChoice.declined,
                loaded: true,
              ),
            ),
          ),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Not backed up'), 200);
      expect(find.text('Not backed up'), findsOneWidget);
      expect(find.textContaining('Kept on this phone only'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Export backup archive'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Export backup archive'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Restore from backup archive'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Restore from backup archive'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'SettingsScreen shows honest iCloud status and offline waiting limit when enabled on iOS',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await tester.pumpWidget(
        wrap(const SettingsScreen(), [
          authProvider.overrideWith(
            (ref) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          transferKeyBackupProvider.overrideWithValue(
            TransferKeyBackup(documentsDir: tempDir),
          ),
          trashedItemCountProvider.overrideWith((ref) => Stream.value(0)),
          accountDeletionOwedForSessionProvider.overrideWithValue(false),
          localPhotoBackupSummaryProvider.overrideWith(
            (ref) => Stream.value(
              const LocalPhotoBackupSummary(
                totalPhotos: 4,
                backedUpCount: 2,
                pendingCount: 2,
              ),
            ),
          ),
          localBackupStateProvider.overrideWith(
            (ref) => _FixedLocalBackupNotifier(
              ref,
              const LocalBackupState(
                choice: LocalBackupChoice.icloudVault,
                lastErrorCode: 'offline_waiting',
                loaded: true,
              ),
            ),
          ),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('iCloud Drive backup'), 200);
      expect(find.text('iCloud Drive backup'), findsOneWidget);
      expect(
        find.textContaining(
          'Waiting for connection — not yet protected against phone loss',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('2 of 4 photos backed up to iCloud Drive'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Restore from iCloud Drive'),
        200,
      );
      expect(find.text('Restore from iCloud Drive'), findsOneWidget);

      // Turn Off opens confirmation dialog and disables iCloud Drive backup.
      await tester.ensureVisible(find.text('Turn Off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn Off'));
      await tester.pumpAndSettle();
      expect(find.text('Turn off iCloud Drive backup?'), findsOneWidget);
      await tester.tap(find.text('Turn Off').last);
      await tester.pumpAndSettle();
      expect(find.text('Not backed up'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'SettingsScreen shows unencrypted export confirmation dialog and reports skipped unreadable photos',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      late _FixedLocalBackupNotifier notifier;

      await tester.pumpWidget(
        wrap(const SettingsScreen(), [
          authProvider.overrideWith(
            (ref) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          transferKeyBackupProvider.overrideWithValue(
            TransferKeyBackup(documentsDir: tempDir),
          ),
          trashedItemCountProvider.overrideWith((ref) => Stream.value(0)),
          accountDeletionOwedForSessionProvider.overrideWithValue(false),
          localPhotoBackupSummaryProvider.overrideWith(
            (ref) =>
                Stream.value(const LocalPhotoBackupSummary(totalPhotos: 3)),
          ),
          localBackupStateProvider.overrideWith((ref) {
            notifier =
                _FixedLocalBackupNotifier(
                    ref,
                    const LocalBackupState(loaded: true),
                  )
                  ..stubExportResult = PortableBackupExportResult(
                    archiveFile: File('${tempDir.path}/out.zip'),
                    pieceCount: 1,
                    photoCount: 2,
                    skippedUnreadablePhotos: 1,
                    exportedAt: DateTime.utc(2026, 6, 15),
                  );
            return notifier;
          }),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Export backup archive'), 200);
      await tester.tap(find.text('Export backup archive'));
      await tester.pumpAndSettle();

      expect(find.text('Export unencrypted backup?'), findsOneWidget);
      expect(notifier.exportCalled, isFalse);

      await tester.tap(find.text('Export Archive'));
      await tester.pumpAndSettle();

      expect(notifier.exportCalled, isTrue);
      expect(find.textContaining('1 unreadable skipped'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'SettingsScreen on local-only Android never offers iCloud Drive backup',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      await tester.pumpWidget(
        wrap(const SettingsScreen(), [
          authProvider.overrideWith(
            (ref) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          transferKeyBackupProvider.overrideWithValue(
            TransferKeyBackup(documentsDir: tempDir),
          ),
          trashedItemCountProvider.overrideWith((ref) => Stream.value(0)),
          accountDeletionOwedForSessionProvider.overrideWithValue(false),
          localPhotoBackupSummaryProvider.overrideWith(
            (ref) =>
                Stream.value(const LocalPhotoBackupSummary(totalPhotos: 2)),
          ),
          localBackupStateProvider.overrideWith(
            (ref) => _FixedLocalBackupNotifier(
              ref,
              const LocalBackupState(loaded: true),
            ),
          ),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Not backed up'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Not backed up'), findsOneWidget);
      expect(find.text('iCloud Drive backup'), findsNothing);
      expect(find.text('Restore from iCloud Drive'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Export backup archive'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Export backup archive'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'SettingsScreen for signed-in iOS users offers Portable Archive but never local-only iCloud Drive backup',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await tester.pumpWidget(
        wrap(const SettingsScreen(), [
          authProvider.overrideWith(
            (ref) => AuthNotifier.withState(
              const AuthState(
                status: AuthStatus.authenticated,
                uid: 'user-1',
                displayName: 'Potter',
              ),
            ),
          ),
          transferKeyBackupProvider.overrideWithValue(
            TransferKeyBackup(documentsDir: tempDir),
          ),
          trashedItemCountProvider.overrideWith((ref) => Stream.value(0)),
          accountDeletionOwedForSessionProvider.overrideWithValue(false),
          photoBackupSummaryProvider.overrideWith(
            (ref) => Stream.value(
              const PhotoBackupSummary(totalPhotos: 2, backedUpCount: 2),
            ),
          ),
          syncStateProvider.overrideWith((ref) => _IdleSyncNotifier(ref)),
          localBackupStateProvider.overrideWith(
            (ref) => _FixedLocalBackupNotifier(
              ref,
              const LocalBackupState(loaded: true),
            ),
          ),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Export backup archive'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Export backup archive'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Restore from backup archive'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Restore from backup archive'), findsOneWidget);
      expect(find.text('iCloud Drive backup'), findsNothing);
      expect(find.text('Restore from iCloud Drive'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
