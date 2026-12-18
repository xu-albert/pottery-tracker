import 'dart:async';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/analytics_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/sync_provider.dart';
import '../features/auth/screens/device_locked_screen.dart';
import '../features/auth/screens/sign_in_screen.dart';
import '../features/shell/screens/shell_screen.dart';
import '../features/shell/screens/starting_screen.dart';
import '../features/album/screens/album_screen.dart';
import '../features/settings/screens/settings_screen.dart';
import '../features/settings/screens/manage_clays_screen.dart';
import '../features/settings/screens/manage_glazes_screen.dart';
import '../features/settings/screens/manage_tags_screen.dart';
import '../features/create_piece/screens/create_piece_screen.dart';
import '../features/piece_detail/screens/piece_detail_screen.dart';
import '../features/piece_detail/screens/archived_piece_detail_screen.dart';
import '../features/feedback/screens/feedback_screen.dart';

/// How long the app takes to arrive behind the departing splash mark.
///
/// The splash lifts its mark away and only then releases the router, so without
/// a transition the app would snap in the instant the mark finished going.
const _appEntryDuration = Duration(milliseconds: 420);

/// How far the incoming page rises as it arrives, as a fraction of its height.
///
/// Opacity alone is not enough here: the app and the splash share the same cream
/// ground, so the low-opacity half of a fade is invisible and the page reads as
/// appearing suddenly in the last third of its own animation. A few pixels of
/// movement are far more legible than faint alpha on a matching background.
const _appEntryRise = 0.012;

/// Sentinel attached to the [StatefulShellRoute] container page so the root
/// screen observer distinguishes it from unnamed imperative routes pushed over
/// another screen (e.g. fullscreen photo viewer).
const _shellPageMarker = Object();

/// Wraps [child] in a page that fades and rises into place.
CustomTransitionPage<T> _appEntry<T>(
  GoRouterState state,
  Widget child, {
  Object? arguments,
}) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    // Match GoRouter's default MaterialPage naming so NavigatorObservers receive
    // the route pattern on custom-transition pages instead of null.
    name: state.name ?? state.path,
    arguments: arguments,
    transitionDuration: _appEntryDuration,
    reverseTransitionDuration: _appEntryDuration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final eased = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: eased,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, _appEntryRise),
            end: Offset.zero,
          ).animate(eased),
          child: child,
        ),
      );
    },
  );
}

/// Coordinates Analytics screen-view logging across the root [Navigator] and
/// [StatefulShellRoute.indexedStack] branch navigators.
///
/// An `IndexedStack` keeps visited branch navigators mounted, so switching back
/// to an already-loaded tab fires no `didPush`/`didPop`, and popping a root
/// route back onto the shell reveals the unnamed shell page rather than the
/// active branch's page. Keeping one tracker per container across
/// `routerProvider` rebuilds logs each route and tab change once without
/// duplicate events.
class _ScreenAnalyticsTracker {
  _ScreenAnalyticsTracker(this._analytics);

  final FirebaseAnalytics _analytics;
  String? _lastLoggedScreen;
  int _activeBranchIndex = 0;
  bool _rootTopIsShell = false;
  final Map<int, String> _branchTopScreens = <int, String>{};

  NavigatorObserver createRootObserver() => _RootScreenObserver(this);

  NavigatorObserver createBranchObserver(int branchIndex) =>
      _BranchScreenObserver(this, branchIndex);

  void onActiveBranch(int branchIndex) {
    _activeBranchIndex = branchIndex;
    if (_rootTopIsShell) {
      _logActiveBranch();
    }
  }

  void _onRootPageVisible(RouteSettings settings) {
    if (identical(settings.arguments, _shellPageMarker)) {
      _rootTopIsShell = true;
      _logActiveBranch();
      return;
    }
    final name = settings.name;
    if (name == null || name.isEmpty) return;
    _rootTopIsShell = false;
    _logScreen(name);
  }

  void _onBranchPageVisible(int branchIndex, RouteSettings settings) {
    final name = settings.name;
    if (name == null || name.isEmpty) return;
    _branchTopScreens[branchIndex] = name;
    if (_rootTopIsShell && _activeBranchIndex == branchIndex) {
      _logScreen(name);
    }
  }

  void _logActiveBranch() {
    final name = _branchTopScreens[_activeBranchIndex];
    if (name != null) {
      _logScreen(name);
    }
  }

  void _logScreen(String screenName) {
    if (screenName == _lastLoggedScreen) return;
    _lastLoggedScreen = screenName;
    unawaited(
      Future<void>.sync(
        () => _analytics.logScreenView(screenName: screenName),
      ).catchError((_) {}),
    );
  }
}

class _RootScreenObserver extends NavigatorObserver {
  _RootScreenObserver(this._tracker);

  final _ScreenAnalyticsTracker _tracker;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) {
      _tracker._onRootPageVisible(route.settings);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PageRoute) {
      _tracker._onRootPageVisible(newRoute.settings);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute && previousRoute is PageRoute) {
      _tracker._onRootPageVisible(previousRoute.settings);
    }
  }
}

class _BranchScreenObserver extends NavigatorObserver {
  _BranchScreenObserver(this._tracker, this._branchIndex);

  final _ScreenAnalyticsTracker _tracker;
  final int _branchIndex;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) {
      _tracker._onBranchPageVisible(_branchIndex, route.settings);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PageRoute) {
      _tracker._onBranchPageVisible(_branchIndex, newRoute.settings);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute && previousRoute is PageRoute) {
      _tracker._onBranchPageVisible(_branchIndex, previousRoute.settings);
    }
  }
}

final _screenAnalyticsTrackerProvider = Provider<_ScreenAnalyticsTracker?>((
  ref,
) {
  final analytics = ref.watch(analyticsProvider);
  if (analytics == null) return null;
  return _ScreenAnalyticsTracker(analytics);
});

/// Hoisted so it survives `routerProvider` recomputing. `GoRouter` mints a
/// fresh `GoRouter` instance (and, without this, a fresh default
/// `GlobalKey<NavigatorState>`) every time `authProvider` or
/// `splashCompleteProvider` changes. A stable navigator key lets the
/// rebuilt router reuse the existing `Navigator` element instead of
/// remounting the whole subtree — otherwise in-flight state like the splash
/// screen's draw-on animation gets discarded and replayed from zero.
final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final authStatus = ref.watch(authProvider.select((s) => s.status));
  // A device holding another account's pottery is read-only, and the lock is
  // enforced here rather than screen by screen: no route that can write is
  // reachable while it holds.
  final deviceLocked = ref.watch(deviceLockedProvider);
  // The lock is decided here, so the refusal it implies is recorded here too:
  // the shell never mounts on the lock screen, so nothing on the sync path is
  // guaranteed to run on the very path that refuses somebody.
  ref.watch(deviceRefusalRecorderProvider);
  // Whether anyone already has a stake in what is on this device, which is
  // what decides whether the redirect may pass through while auth resolves.
  final deviceStamped = ref.watch(deviceStampedProvider);
  // Which lock the user asked to leave for the sign-in screen, and which one
  // is actually up. Read here so the answer outlives the rebuild that signing
  // out causes, and compared so that consent given for one lock cannot answer
  // for another — only the foreign-pottery lock offers this way out at all.
  final lockExitRequested = ref.watch(lockExitRequestedProvider);
  final lockReason = ref.watch(deviceLockReasonProvider);
  final screenTracker = ref.watch(_screenAnalyticsTrackerProvider);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    observers: [if (screenTracker != null) screenTracker.createRootObserver()],
    redirect: (context, state) {
      final loc = state.matchedLocation;

      // While auth is resolving on a device nobody has claimed, the app simply
      // stays where it is: the splash overlay covers it and the album
      // underneath gets a head start on its query.
      //
      // On a claimed device it holds instead. The lock cannot answer yet — a
      // session-less state is both the owner offline and a refused account
      // relaunching — and passing through would mount the owner's album, and
      // leave it hit-testable under the overlay, on a device that may be
      // refused. The splash covers the holding route just the same.
      if (authStatus == AuthStatus.unknown) {
        if (!deviceStamped) return null;
        return loc == '/starting' ? null : '/starting';
      }
      if (loc == '/starting') return '/';

      final isSignedIn = authStatus == AuthStatus.authenticated;

      // The lock is answered before the session is.
      //
      // Both locked states are reachable with no session at all: a refused
      // account that force-quits the lock screen relaunches signed out, and so
      // does a sign-out whose wipe never finished. Sending those to '/sign-in'
      // while the lock sent '/sign-in' straight back left that pair with no
      // fixed point — go_router answers a cycle by replacing the app with its
      // error page, which took away both ways out at once.
      //
      // So a locked device rests on '/device-locked', which is what keeps the
      // explanation and the erase reachable with no session, and it steps
      // aside for the sign-in screen once the user has asked to leave *this*
      // lock. That request is what carries the way out across the rebuild: the
      // provider is re-read after signing out mints a new router, whereas the
      // lock screen's own navigation would be thrown away with the old one.
      // Named rather than merely matched: finishing the erase is the only way
      // out of an owed wipe, so that lock does not open this door for any
      // request at all, and a tap meant for a foreign-pottery lock cannot
      // reach past the one surface that retries the wipe.
      if (deviceLocked) {
        if (lockReason == DeviceLockReason.foreignLocalData &&
            lockExitRequested == lockReason &&
            !isSignedIn) {
          return loc == '/sign-in' ? null : '/sign-in';
        }
        if (loc != '/device-locked') return '/device-locked';
      } else if (loc == '/device-locked') {
        return '/';
      }

      if (!isSignedIn && loc != '/sign-in' && loc != '/device-locked') {
        return '/sign-in';
      }
      if (isSignedIn && loc == '/sign-in') return '/';

      return null;
    },
    routes: [
      GoRoute(
        path: '/starting',
        pageBuilder: (context, state) =>
            _appEntry(state, const StartingScreen()),
      ),
      GoRoute(
        path: '/device-locked',
        pageBuilder: (context, state) =>
            _appEntry(state, const DeviceLockedScreen()),
      ),
      GoRoute(
        path: '/sign-in',
        pageBuilder: (context, state) => _appEntry(state, const SignInScreen()),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, navigationShell) {
          screenTracker?.onActiveBranch(navigationShell.currentIndex);
          return _appEntry(
            state,
            ShellScreen(navigationShell: navigationShell),
            arguments: _shellPageMarker,
          );
        },
        branches: [
          StatefulShellBranch(
            observers: [
              if (screenTracker != null) screenTracker.createBranchObserver(0),
            ],
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const AlbumScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            observers: [
              if (screenTracker != null) screenTracker.createBranchObserver(1),
            ],
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/create',
        builder: (context, state) => const CreatePieceScreen(),
      ),
      GoRoute(
        path: '/settings/clays',
        builder: (context, state) => const ManageClaysScreen(),
      ),
      GoRoute(
        path: '/settings/glazes',
        builder: (context, state) => const ManageGlazesScreen(),
      ),
      GoRoute(
        path: '/settings/tags',
        builder: (context, state) => const ManageTagsScreen(),
      ),
      GoRoute(
        path: '/piece/:id',
        builder: (context, state) {
          final pieceId = state.pathParameters['id']!;
          final isArchived = state.uri.queryParameters['archived'] == 'true';
          if (isArchived) {
            return ArchivedPieceDetailScreen(pieceId: pieceId);
          }
          return PieceDetailScreen(pieceId: pieceId);
        },
      ),
      GoRoute(
        path: '/feedback',
        builder: (context, state) => const FeedbackScreen(),
      ),
    ],
  );
});
