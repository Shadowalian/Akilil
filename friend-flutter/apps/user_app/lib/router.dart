import 'package:core/core.dart' show FriendColors, TabStage;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/auth/two_factor_setup_screen.dart';
import 'features/auth/welcome_screen.dart';
import 'features/auth/onboarding_screen.dart';
import 'features/auth/assessment_screen.dart';
import 'features/auth/onboarding_prefs.dart';
import 'features/discovery/discovery_screen.dart';
import 'features/discovery/professional_detail_screen.dart';
import 'features/booking/booking_screen.dart';
import 'features/booking/appointments_screen.dart';
import 'features/community/community_screen.dart';
import 'features/community/community_feed_screen.dart';
import 'features/goals_habits/goals_habits_screen.dart';
import 'features/payments/wallet_screen.dart';
import 'features/vents/vents_screen.dart';
import 'features/session_room/session_room_screen.dart';
import 'features/messaging/conversations_screen.dart';
import 'features/messaging/conversation_screen.dart';
import 'features/journal/journal_list_screen.dart';
import 'features/journal/journal_editor_screen.dart';
import 'features/journal/mood_log_screen.dart';
import 'features/journal/mood_analytics_screen.dart';
import 'features/profile/my_details.dart';
import 'features/profile/profile_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/today/today_screen.dart';
import 'features/groups/groups_screen.dart';
import 'features/family/family_screen.dart';
import 'features/cooking/recipe_screen.dart';
import 'features/live/live_screens.dart';
// Clinical & care features
import 'features/worksheets/worksheets_screen.dart';
import 'features/worksheets/worksheet_detail_screen.dart';
import 'features/crisis/crisis_screen.dart';
import 'features/crisis/safety_plan_screen.dart';
import 'features/assessments/screenings.dart';
import 'features/assessments/symptom_tracker_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/settings/subscription_screen.dart';
import 'features/settings/switch_therapist_screen.dart';

/// Centralized route names — every screen imports these constants instead
/// of hardcoding strings, so renames are safe and the router/redirect
/// logic can reason about auth state without string spelunking.
class AppRoutes {
  AppRoutes._();
  static const welcome  = '/welcome';
  static const onboarding = '/onboarding';
  static const assessment = '/assessment';
  static const login    = '/login';
  static const register = '/register';
  static const setup2fa = '/2fa-setup';
  static const home     = '/';
  static const today    = '/today';
  static const appts    = '/appointments';
  static const conversations = '/messages';
  static const journalList   = '/journal';
  static const moodLog       = '/mood';
  static const moodAnalytics = '/mood/analytics';
  static const profile       = '/profile';
  static const community     = '/community';
  static const vents         = '/vents';
  static const goals         = '/goals';
  static const wallet        = '/wallet';
  static const groups        = '/groups';
  static const family        = '/family';
  static const myDetails     = '/my-details';
  static const live          = '/live';
  // Clinical & care
  static const worksheets      = '/worksheets';
  static const crisis          = '/crisis';
  static const safetyPlan      = '/crisis/safety-plan';
  static const assessments     = '/assessments';
  static const notifications   = '/notifications';
  static final settings        = '/settings';
  static final subscription    = '/settings/subscription';
  static final switchTherapist = '/settings/switch-therapist';
}

/// The single go_router instance for the user app.
///
/// We wrap the production [GoRouter] in a Provider so it can be re-created
/// in tests (override the provider with a fresh router). The `refreshListenable`
/// is bound to the [AuthController] — when login/logout changes the auth
/// state, the router re-evaluates its `redirect` rules and pushes the
/// user to the right surface.
final routerProvider = Provider<GoRouter>((ref) {
  // Must share the same instance screens mutate — a second AuthController
  // would never see login/register notifyListeners, so redirects stall.
  final authNotifier = ref.read(authControllerProvider);
  final onboardingDone = ref.watch(onboardingDoneProvider);

  // Calls, chats and forms fill the screen, above the tabs. Never inside one:
  // a tab keeps its pages alive, and a call must really end when it is left.
  final root = GlobalKey<NavigatorState>();

  return GoRouter(
    navigatorKey: root,
    initialLocation: AppRoutes.welcome,
    debugLogDiagnostics: false,
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isPreAuth = loc == AppRoutes.welcome ||
          loc == AppRoutes.onboarding ||
          loc == AppRoutes.assessment ||
          loc == AppRoutes.login ||
          loc == AppRoutes.register ||
          loc == AppRoutes.setup2fa;

      if (authNotifier.isBootstrapping || onboardingDone == null) {
        return null;
      }

      if (authNotifier.isAuthenticated == true) {
        // Signed-in people can still open 2FA setup from Settings.
        if (isPreAuth && loc != AppRoutes.setup2fa) return AppRoutes.today;
        return null;
      }

      // Logged out
      if (onboardingDone == false) {
        if (loc == AppRoutes.welcome ||
            loc == AppRoutes.onboarding ||
            loc == AppRoutes.assessment ||
            loc == AppRoutes.login ||
            loc == AppRoutes.register) {
          return null;
        }
        return AppRoutes.welcome;
      }

      // Onboarding finished — land on auth screens only
      if (loc == AppRoutes.welcome ||
          loc == AppRoutes.onboarding ||
          loc == AppRoutes.assessment) {
        return AppRoutes.register;
      }
      if (!isPreAuth) return AppRoutes.login;
      return null;
    },
    routes: [
      GoRoute(path: AppRoutes.welcome, builder: (_, _) => WelcomeScreen()),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.assessment,
        builder: (_, _) => const AssessmentScreen(),
      ),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: AppRoutes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(path: AppRoutes.setup2fa, builder: (_, _) => const TwoFactorSetupScreen()),

      // The five tabs. Each keeps its pages, scroll place and data while the
      // others are open. Everything else opens on top of the tab you are on.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
          GoRoute(
            path: AppRoutes.today,
            builder: (_, _) => const TodayScreen(),
          ),
          ]),
          StatefulShellBranch(routes: _belowStatusBar([
          GoRoute(
            path: AppRoutes.home,
            builder: (_, _) => const DiscoveryScreen(),
            routes: [
              GoRoute(
                path: 'pros/:id',
                builder: (_, s) => ProfessionalDetailScreen(proId: s.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'book', parentNavigatorKey: root,
                    builder: (_, s) => BookingScreen(proId: s.pathParameters['id']!, at: s.uri.queryParameters['at']),
                  ),
                ],
              ),
            ],
          ),
          ])),
          StatefulShellBranch(routes: _belowStatusBar([
          GoRoute(
            path: AppRoutes.appts,
            builder: (_, _) => const AppointmentsScreen(),
            routes: [
              GoRoute(
                path: ':id/room', parentNavigatorKey: root,
                builder: (_, s) => SessionRoomScreen(appointmentId: s.pathParameters['id']!),
              ),
              GoRoute(
                path: ':id/setup', parentNavigatorKey: root,
                // The waiting room doubles as the pre-join check.
                builder: (_, s) => SessionRoomScreen(appointmentId: s.pathParameters['id']!),
              ),
            ],
          ),
          ])),
          StatefulShellBranch(routes: _belowStatusBar([
          GoRoute(
            path: AppRoutes.journalList,
            builder: (_, _) => const JournalListScreen(),
            routes: [
              GoRoute(path: 'edit', parentNavigatorKey: root,     builder: (_, _) => const JournalEditorScreen()),
              GoRoute(
                path: ':id', parentNavigatorKey: root,
                builder: (_, s) => JournalEditorScreen(entryId: s.pathParameters['id']),
              ),
            ],
          ),
          ])),
          StatefulShellBranch(routes: _belowStatusBar([
          GoRoute(
            path: AppRoutes.profile,
            builder: (_, _) => const ProfileScreen(),
          ),
          GoRoute(
            path: AppRoutes.conversations,
            builder: (_, _) => const ConversationsScreen(),
            routes: [
              GoRoute(
                path: ':id', parentNavigatorKey: root,
                builder: (_, s) => ConversationScreen(conversationId: s.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.moodLog,
            builder: (_, s) => MoodLogScreen(initialMood: int.tryParse(s.uri.queryParameters['level'] ?? '')),
            routes: [
              GoRoute(path: 'analytics', builder: (_, _) => const MoodAnalyticsScreen()),
            ],
          ),
          GoRoute(
            path: AppRoutes.community,
            builder: (_, _) => const CommunityScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, s) =>
                    CommunityFeedScreen(channelId: s.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.vents,
            builder: (_, _) => const VentsScreen(),
          ),
          GoRoute(
            path: AppRoutes.goals,
            builder: (_, _) => const GoalsHabitsScreen(),
          ),
          GoRoute(
            path: AppRoutes.groups,
            builder: (_, _) => ClientGroupsScreen(),
            routes: [
              GoRoute(
                path: 'meetings/:id/join', parentNavigatorKey: root,
                builder: (_, s) => ClientGroupMeetingScreen(
                  meetingId: s.pathParameters['id']!,
                ),
              ),
              GoRoute(
                path: ':id',
                builder: (_, s) =>
                    ClientGroupDetailScreen(groupId: s.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.live,
            builder: (_, _) => LiveListScreen(),
            routes: [
              GoRoute(
                path: ':id', parentNavigatorKey: root,
                builder: (_, s) => LiveViewerScreen(streamId: s.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.worksheets,
            builder: (_, _) => WorksheetsScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, s) =>
                    WorksheetDetailScreen(worksheetId: s.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.assessments,
            builder: (_, _) => SymptomTrackerScreen(),
            routes: [
              GoRoute(
                path: ':type',
                builder: (_, s) => ScreeningHistoryScreen(type: s.pathParameters['type'] == 'phq9' ? 'phq9' : 'gad7'),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.notifications,
            builder: (_, _) => NotificationsScreen(),
          ),
          GoRoute(
            path: AppRoutes.settings,
            builder: (_, _) => SettingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.subscription,
            builder: (_, _) => SubscriptionScreen(),
          ),
          GoRoute(
            path: AppRoutes.switchTherapist,
            builder: (_, _) => const SwitchTherapistScreen(),
          ),
          ])),
        ],
      ),

      // Also opened from a booking or a call, which are above the tabs, so
      // these have to be above them too.
      ..._belowStatusBar(root: root, [
          GoRoute(
            path: '/recipes/:id',
            builder: (_, s) => RecipeScreen(
              recipeId: s.pathParameters['id']!,
              appointmentId: s.uri.queryParameters['appointment'],
              meetingId: s.uri.queryParameters['meeting'],
            ),
          ),
          GoRoute(
            path: AppRoutes.wallet,
            builder: (_, s) => WalletScreen(neededCents: int.tryParse(s.uri.queryParameters['need'] ?? '')),
          ),
          GoRoute(
            path: AppRoutes.crisis,
            builder: (_, _) => CrisisScreen(),
          ),
          GoRoute(
            path: AppRoutes.safetyPlan,
            builder: (_, _) => SafetyPlanScreen(),
          ),
          GoRoute(path: AppRoutes.family, builder: (_, _) => FamilyScreen()),
          GoRoute(path: AppRoutes.myDetails, builder: (_, _) => const MyDetailsScreen()),
      ]),
    ],
  );
});

/// Pages that start under the status bar, at every depth. Home is left out:
/// its scene is drawn right up to the top of the screen.
List<GoRoute> _belowStatusBar(List<RouteBase> routes, {GlobalKey<NavigatorState>? root}) => [
      for (final r in routes.cast<GoRoute>())
        GoRoute(
          path: r.path,
          parentNavigatorKey: r.parentNavigatorKey ?? root,
          builder: (context, state) {
            final page = SafeArea(bottom: false, child: r.builder!(context, state));
            // Above the tabs there is no shell to draw the canvas.
            if (r.parentNavigatorKey == null && root == null) return page;
            return ColoredBox(color: FriendColors.background, child: TabStage(child: page));
          },
          routes: _belowStatusBar(r.routes, root: root),
        ),
    ];
