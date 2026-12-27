// Opens every page while the server fails, while the phone is offline and on
// an account with nothing in it, on a small phone, in both languages and with
// large text. No page may crash, overflow, or stay on a spinner for ever.
// ignore_for_file: unused_import
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:friend_user/features/auth/auth_controller.dart';
import 'package:friend_user/features/auth/login_screen.dart';
import 'package:friend_user/features/auth/register_screen.dart';
import 'package:friend_user/features/auth/two_factor_setup_screen.dart';
import 'package:friend_user/features/auth/welcome_screen.dart';
import 'package:friend_user/features/auth/onboarding_screen.dart';
import 'package:friend_user/features/auth/assessment_screen.dart';
import 'package:friend_user/features/auth/onboarding_prefs.dart';
import 'package:friend_user/features/discovery/discovery_screen.dart';
import 'package:friend_user/features/discovery/professional_detail_screen.dart';
import 'package:friend_user/features/booking/booking_screen.dart';
import 'package:friend_user/features/booking/appointments_screen.dart';
import 'package:friend_user/features/community/community_screen.dart';
import 'package:friend_user/features/community/community_feed_screen.dart';
import 'package:friend_user/features/goals_habits/goals_habits_screen.dart';
import 'package:friend_user/features/payments/wallet_screen.dart';
import 'package:friend_user/features/vents/vents_screen.dart';
import 'package:friend_user/features/session_room/session_room_screen.dart';
import 'package:friend_user/features/messaging/conversations_screen.dart';
import 'package:friend_user/features/messaging/conversation_screen.dart';
import 'package:friend_user/features/journal/journal_list_screen.dart';
import 'package:friend_user/features/journal/journal_editor_screen.dart';
import 'package:friend_user/features/journal/mood_log_screen.dart';
import 'package:friend_user/features/journal/mood_analytics_screen.dart';
import 'package:friend_user/features/profile/my_details.dart';
import 'package:friend_user/features/profile/profile_screen.dart';
import 'package:friend_user/features/shell/main_shell.dart';
import 'package:friend_user/features/today/today_screen.dart';
import 'package:friend_user/features/groups/groups_screen.dart';
import 'package:friend_user/features/family/family_screen.dart';
import 'package:friend_user/features/cooking/recipe_screen.dart';
import 'package:friend_user/features/live/live_screens.dart';
import 'package:friend_user/features/worksheets/worksheets_screen.dart';
import 'package:friend_user/features/worksheets/worksheet_detail_screen.dart';
import 'package:friend_user/features/crisis/crisis_screen.dart';
import 'package:friend_user/features/crisis/safety_plan_screen.dart';
import 'package:friend_user/features/assessments/screenings.dart';
import 'package:friend_user/features/assessments/symptom_tracker_screen.dart';
import 'package:friend_user/features/notifications/notifications_screen.dart';
import 'package:friend_user/features/settings/settings_screen.dart';
import 'package:friend_user/features/settings/subscription_screen.dart';
import 'package:friend_user/features/settings/switch_therapist_screen.dart';
import 'package:friend_user/l10n/tr.dart';

enum _Mode { failing, offline, empty }

class _Server implements HttpClientAdapter {
  _Server(this.mode);
  final _Mode mode;
  var calls = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    calls++;
    if (mode == _Mode.offline) throw DioException.connectionError(requestOptions: o, reason: 'offline');
    final (status, body) = mode == _Mode.failing ? (500, {'message': 'Server Error'}) : (200, {'data': []});
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

final _pages = <String, Widget Function()>{
  'sessions': () => const AppointmentsScreen(),
  'book': () => const BookingScreen(proId: '1'),
  'group call': () => const ClientGroupMeetingScreen(meetingId: '1'),
  'groups': () => const ClientGroupsScreen(),
  'community': () => const CommunityScreen(),
  'circle': () => const CommunityFeedScreen(channelId: '1'),
  'chat': () => const ConversationScreen(conversationId: '1'),
  'messages': () => const ConversationsScreen(),
  'explore': () => const DiscoveryScreen(),
  'goals': () => const GoalsHabitsScreen(),
  'new entry': () => const JournalEditorScreen(),
  'entry': () => const JournalEditorScreen(entryId: '1'),
  'journal': () => const JournalListScreen(),
  'live': () => const LiveListScreen(),
  'watch': () => const LiveViewerScreen(streamId: '1'),
  'mood trends': () => const MoodAnalyticsScreen(),
  'mood': () => const MoodLogScreen(),
  'notifications': () => const NotificationsScreen(),
  'professional': () => const ProfessionalDetailScreen(proId: '1'),
  'profile': () => const ProfileScreen(),
  'results': () => const ScreeningHistoryScreen(type: 'gad7'),
  'session room': () => const SessionRoomScreen(appointmentId: '1'),
  'settings': () => const SettingsScreen(),
  'subscription': () => const SubscriptionScreen(),
  'switch': () => const SwitchTherapistScreen(),
  'tests': () => const SymptomTrackerScreen(),
  'today': () => const TodayScreen(),
  'vents': () => const VentsScreen(),
  'worksheets': () => const WorksheetsScreen(),
  'family': () => const FamilyScreen(),
  'crisis': () => const CrisisScreen(),
  'my details': () => const MyDetailsScreen(),
  'login': () => const LoginScreen(),
  'register': () => const RegisterScreen(),
  'welcome': () => const WelcomeScreen(),
  'recipe': () => const RecipeScreen(recipeId: '1'),
  'wallet': () => const WalletScreen(),
};

/// An "empty" account still has these: the server answers with one thing, not a
/// list, so there is no empty version of them.
const _single = {'book', 'group call', 'watch', if ('friend_user' == 'friend_professional') 'today'};

/// These close themselves with a message when they cannot load.
const _closes = {'practice', 'recipe'};

const _printTexts = bool.fromEnvironment('SAY');

void main() {
  for (final amharic in [false, true]) {
    for (final mode in _Mode.values) {
      for (final page in _pages.entries) {
        if (mode == _Mode.empty && _single.contains(page.key)) continue;
        testWidgets('${page.key} · ${mode.name} · ${amharic ? 'am' : 'en'}', (tester) async {
          trAmharic = amharic;
          coreLanguageCode = amharic ? 'am' : 'en';
          addTearDown(() {
            trAmharic = false;
            coreLanguageCode = 'en';
          });
          SharedPreferences.setMockInitialValues({});
          tester.view.physicalSize = const Size(340, 640);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = amharic ? 1.3 : 1.0;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final server = _Server(mode);
          final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
          await tester.pumpWidget(ProviderScope(
            overrides: [dioProvider.overrideWithValue(dio)],
            child: MaterialApp.router(
              theme: FriendAppTheme.light(),
              routerConfig: GoRouter(initialLocation: '/page', routes: [
                GoRoute(path: '/page', builder: (_, _) => TabStage(child: page.value())),
              ], errorBuilder: (_, _) => const Text('elsewhere')),
            ),
          ));
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 150));
          }
          if (_printTexts && !amharic) {
            final words = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText() ?? '').where((t) => t.trim().isNotEmpty);
            // ignore: avoid_print
            print('SAY ${page.key} | ${mode.name} | ${server.calls} calls | ${find.byType(FriendLoader).evaluate().isNotEmpty || find.byType(CircularProgressIndicator).evaluate().isNotEmpty ? 'SPINNER ' : ''}| ${words.join(' / ')}');
          }
          final problem = tester.takeException();
          expect(problem, isNull, reason: problem is FlutterError ? problem.toStringDeep().split('\n').where((l) => l.contains('.dart:')).take(3).join(' ') : null);
          if (server.calls > 0 && !_closes.contains(page.key)) expect(find.byType(FriendLoader), findsNothing);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 30));
        });
      }
    }
  }
}
