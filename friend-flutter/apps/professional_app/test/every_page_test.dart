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
import 'package:friend_professional/features/auth/auth_controller.dart';
import 'package:friend_professional/features/auth/login_screen.dart';
import 'package:friend_professional/features/auth/register_professional_screen.dart';
import 'package:friend_professional/features/auth/two_factor_setup_screen.dart';
import 'package:friend_professional/features/dashboard/dashboard_screen.dart';
import 'package:friend_professional/features/sessions/sessions_screen.dart';
import 'package:friend_professional/features/sessions/session_host_screen.dart';
import 'package:friend_professional/features/availability/availability_screen.dart';
import 'package:friend_professional/features/clients/clients_screen.dart';
import 'package:friend_professional/features/messaging/conversation_screen.dart';
import 'package:friend_professional/features/messaging/conversations_screen.dart';
import 'package:friend_professional/features/onboarding/onboarding_screen.dart';
import 'package:friend_professional/features/post_session/post_session_notes_screen.dart';
import 'package:friend_professional/features/earnings/earnings_screen.dart';
import 'package:friend_professional/features/profile/profile_screen.dart';
import 'package:friend_professional/features/shell/main_shell.dart';
import 'package:friend_professional/features/groups/groups_screen.dart';
import 'package:friend_professional/features/studio/studio_screens.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:friend_professional/features/clients/client_detail_screen.dart';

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
  'today': () => const DashboardScreen(),
  'sessions': () => const SessionsScreen(),
  'schedule': () => const AvailabilityScreen(),
  'practice': () => const CareSettingsScreen(),
  'clients': () => const ClientsScreen(),
  'client': () => const ClientDetailScreen(user: {'id': 1, 'name': 'Hana'}, sessionCount: 1),
  'chat': () => const ConversationScreen(conversationId: '1'),
  'messages': () => const ProConversationsScreen(),
  'earnings': () => const EarningsScreen(),
  'group': () => const GroupDetailScreen(groupId: '1'),
  'group call': () => const GroupMeetingHostScreen(meetingId: '1'),
  'groups': () => const GroupsScreen(),
  'live studio': () => const LiveStudioScreen(),
  'login': () => const LoginScreen(),
  'application': () => const OnboardingScreen(),
  'notes': () => const PostSessionNotesScreen(appointmentId: '1'),
  'profile': () => const ProfileScreen(),
  'new recipe': () => const RecipeEditorScreen(),
  'recipe': () => const RecipeEditorScreen(recipeId: '1'),
  'recipes': () => const RecipesScreen(),
  'register': () => const RegisterProfessionalScreen(),
  'call': () => const SessionHostScreen(appointmentId: '1'),
};

/// An "empty" account still has these: the server answers with one thing, not a
/// list, so there is no empty version of them.
const _single = {'book', 'group call', 'watch', if ('friend_professional' == 'friend_professional') 'today'};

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
