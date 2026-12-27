import 'package:flutter/widgets.dart' show GlobalKey, NavigatorState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_professional_screen.dart';
import 'features/auth/two_factor_setup_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/sessions/sessions_screen.dart';
import 'features/sessions/session_host_screen.dart';
import 'features/availability/availability_screen.dart';
import 'features/clients/clients_screen.dart';
import 'features/messaging/conversation_screen.dart';
import 'features/messaging/conversations_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/post_session/post_session_notes_screen.dart';
import 'features/earnings/earnings_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/groups/groups_screen.dart';
import 'features/studio/studio_screens.dart';

class AppRoutes {
  AppRoutes._();
  static const login    = '/login';
  static const register = '/register';
  static const setup2fa = '/2fa-setup';
  static const onboarding = '/onboarding';
  static const home     = '/';
  static const appts    = '/sessions';
  static const availability = '/availability';
  static const clients  = '/clients';
  static const groups   = '/groups';
  static const earnings = '/earnings';
  static const profile  = '/profile';
}

final routerProvider = Provider<GoRouter>((ref) {
  // Same instance the login screen updates — a second AuthController here
  // used to swallow successful logins (router never saw the user).
  final authNotifier = ref.watch(authControllerProvider);

  // Calls, chats, notes and forms fill the screen, above the tabs. Never inside
  // one: a tab keeps its pages alive, and a call must really end when it is left.
  final root = GlobalKey<NavigatorState>();

  return GoRouter(
    navigatorKey: root,
    initialLocation: AppRoutes.home,
    debugLogDiagnostics: true,
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final isAuthRoute = state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.register ||
          state.matchedLocation == AppRoutes.setup2fa;
      if (authNotifier.mustSetup2FA) {
        return isAuthRoute ? null : AppRoutes.setup2fa;
      }
      if (authNotifier.isAuthenticated == false && !isAuthRoute) {
        return AppRoutes.login;
      }
      if (authNotifier.isAuthenticated == true && isAuthRoute && state.matchedLocation != AppRoutes.setup2fa) {
        return AppRoutes.home;
      }
      // Until an admin approves them, the application is all there is.
      if (authNotifier.isAuthenticated == true) {
        final applying = state.matchedLocation == AppRoutes.onboarding;
        if (authNotifier.mustApply && !applying) return AppRoutes.onboarding;
        if (!authNotifier.mustApply && applying) return AppRoutes.home;
      }
      return null;
    },
    routes: [
      // Auth surface — no shell.
      GoRoute(path: AppRoutes.login,    builder: (_, __) => const LoginScreen()),
      GoRoute(path: AppRoutes.register, builder: (_, __) => const RegisterProfessionalScreen()),
      GoRoute(path: AppRoutes.setup2fa, builder: (_, __) => const TwoFactorSetupScreen()),
      GoRoute(path: AppRoutes.onboarding, builder: (_, __) => const OnboardingScreen()),

      // The five tabs. Each keeps its pages, scroll place and data while the
      // others are open. Other pages open on top of the tab you are on.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: AppRoutes.home, builder: (_, __) => const DashboardScreen())]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.appts,
              builder: (_, __) => const SessionsScreen(),
              routes: [
                GoRoute(
                  path: ':id/host',
                  parentNavigatorKey: root,
                  builder: (_, s) => SessionHostScreen(appointmentId: s.pathParameters['id']!),
                ),
                GoRoute(
                  path: ':id/notes',
                  parentNavigatorKey: root,
                  builder: (_, s) => PostSessionNotesScreen(appointmentId: s.pathParameters['id']!),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.groups, builder: (_, __) => const GroupsScreen(), routes: [
              GoRoute(
                path: 'meetings/:id/host',
                parentNavigatorKey: root,
                builder: (_, s) => GroupMeetingHostScreen(meetingId: s.pathParameters['id']!),
              ),
              GoRoute(path: ':id', builder: (_, s) => GroupDetailScreen(groupId: s.pathParameters['id']!)),
            ]),
          ]),
          StatefulShellBranch(routes: [GoRoute(path: AppRoutes.availability, builder: (_, __) => const AvailabilityScreen())]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.profile, builder: (_, __) => const ProfileScreen()),
            GoRoute(path: AppRoutes.clients, builder: (_, __) => const ClientsScreen()),
            GoRoute(path: AppRoutes.earnings, builder: (_, __) => const EarningsScreen()),
            GoRoute(path: '/messages', builder: (_, __) => const ProConversationsScreen(), routes: [
              GoRoute(
                path: ':id',
                parentNavigatorKey: root,
                builder: (_, s) => ConversationScreen(conversationId: s.pathParameters['id']!),
              ),
            ]),
          ]),
        ],
      ),

      // Full-screen pages with their own bottom buttons.
      GoRoute(path: '/recipes', builder: (_, __) => const RecipesScreen(), routes: [
        GoRoute(path: 'new', builder: (_, __) => const RecipeEditorScreen()),
        GoRoute(path: ':id', builder: (_, s) => RecipeEditorScreen(recipeId: s.pathParameters['id'])),
      ]),
      GoRoute(path: '/live', builder: (_, __) => const LiveStudioScreen(), routes: [
        GoRoute(path: ':id/host', builder: (_, s) => LiveHostScreen(streamId: s.pathParameters['id']!)),
      ]),
      GoRoute(path: '/care-settings', builder: (_, __) => const CareSettingsScreen()),
    ],
  );
});
