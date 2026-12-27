import 'package:friend_user/l10n/tr.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../profile/my_details.dart';

final _liveListProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/live-streams');
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

/// What is live now and what is coming up — spiritual guides and chefs.
class LiveListScreen extends ConsumerWidget {
  const LiveListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_liveListProvider);
    final theme = Theme.of(context);
    return FriendPageScaffold(
      eyebrow: tr('Live'),
      title: tr('Watch together'),
      subtitle: tr('Reflections with spiritual guides and cook-alongs with chefs.'),
      onRefresh: () async => ref.invalidate(_liveListProvider),
      body: async.when(
        loading: () => const FriendLoader(),
        error: (_, _) => FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: trx("Couldn't load live broadcasts", 'ቀጥታ ስርጭቶችን መጫን አልተቻለም'),
          ctaLabel: tr('Try again'),
          onCta: () => ref.invalidate(_liveListProvider),
        ),
        data: (list) => list.isEmpty
            ? FriendEmptyState(
                icon: Icons.sensors_rounded,
                title: tr('Nobody is live right now'),
                message: tr('Upcoming broadcasts will appear here.'),
              )
            : ListView.separated(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final s = list[i];
                  final live = s['status'] == 'live';
                  final recipe = s['recipe'] as Map?;
                  final when = DateTime.tryParse((s['scheduled_at'] ?? '').toString())?.toLocal();
                  return CandyCard(
                    onTap: live ? () => context.push('/live/${s['id']}') : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            FriendStatusChip(
                              label: live
                                  ? trx('LIVE · ${s['viewer_count']} watching', 'በቀጥታ · ${s['viewer_count']} እየተመለከቱ')
                                  : tr('Upcoming'),
                              color: live ? FriendColors.coral : FriendColors.primary,
                            ),
                            const Spacer(),
                            Text(tr((s['category'] as Map?)?['name']?.toString() ?? ''), style: theme.textTheme.labelSmall),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text((s['title'] ?? '').toString(), style: theme.textTheme.titleMedium),
                        Text(
                          '${(s['host'] as Map?)?['name'] ?? ''}'
                          '${!live && when != null ? ' · ${trDate('EEE MMM d, h:mm a', when)}' : ''}',
                          style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
                        ),
                        if (recipe != null) ...[
                          const SizedBox(height: 8),
                          TextButton.icon(
                            style: TextButton.styleFrom(padding: EdgeInsets.zero),
                            onPressed: () => context.push('/recipes/${recipe['id']}'),
                            icon: const Icon(Icons.shopping_basket_outlined, size: 18),
                            label: Text(trx('Get the ingredients: ${recipe['title']}', 'ግብዓቶቹን ያዘጋጁ፦ ${recipe['title']}')),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Watching a live broadcast.
class LiveViewerScreen extends ConsumerStatefulWidget {
  const LiveViewerScreen({super.key, required this.streamId});
  final String streamId;

  @override
  ConsumerState<LiveViewerScreen> createState() => _LiveViewerScreenState();
}

class _LiveViewerScreenState extends ConsumerState<LiveViewerScreen> {
  LiveFeedController? _feed;
  Map<String, dynamic>? _session;
  Map<String, dynamic>? _stream;
  List<LiveGift> _gifts = const [];
  String? _currency;
  String? _displayName;
  bool _canGift = false;
  String? _error;

  Dio get _dio => ref.read(dioProvider);

  @override
  void initState() {
    super.initState();
    // After the first frame: it may have to open a sheet.
    WidgetsBinding.instance.addPostFrameCallback((_) => _join());
  }

  Future<void> _join() async {
    if (!mounted) return;
    setState(() => _error = null);
    try {
      final res = await withBirthDate(
        context,
        () => _dio.post<Map<String, dynamic>>('/live-streams/${widget.streamId}/join'),
        why: trx(
          'Broadcasts have an age limit, so we need your date of birth once.',
          'ቀጥታ ስርጭቶች የዕድሜ ገደብ ስላላቸው የትውልድ ቀንዎን አንድ ጊዜ ያስፈልገናል።',
        ),
      );
      final gifts = await _dio.get<Map<String, dynamic>>('/gifts');
      if (!mounted) return;
      final feed = LiveFeedController(dio: _dio, streamId: int.parse(widget.streamId))..start();
      setState(() {
        _session = (res.data?['session'] as Map?)?.cast<String, dynamic>();
        _stream = (res.data?['stream'] as Map?)?.cast<String, dynamic>();
        _displayName = res.data?['display_name'] as String?;
        _canGift = res.data?['can_send_gifts'] == true;
        _currency = gifts.data?['currency'] as String?;
        _gifts = ((gifts.data?['data'] as List?) ?? const [])
            .map((g) => LiveGift.fromJson(Map<String, dynamic>.from(g as Map)))
            .toList();
        _feed = feed;
      });
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e.response?.data, trx("Couldn't join the broadcast", 'ስርጭቱን መቀላቀል አልተቻለም')));
    }
  }

  void _close() {
    _dio.post('/live-streams/${widget.streamId}/leave').ignore();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/live');
    }
  }

  @override
  void dispose() {
    _feed?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: FriendEmptyState(
          icon: Icons.sensors_off_rounded,
          title: trx("Can't watch right now", 'አሁን ማየት አይቻልም'),
          message: _error,
          ctaLabel: tr('Try again'),
          onCta: _join,
        ),
      );
    }
    final feed = _feed;
    final session = _session;
    if (feed == null || session == null) {
      return const Scaffold(backgroundColor: Colors.black, body: FriendLoader());
    }
    final stream = _stream ?? const {};
    final recipe = stream['recipe'] as Map?;
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: LiveRoomView(
        controller: feed,
        roomUrl: session['room_url'] as String,
        jwt: session['token'] as String?,
        displayName: _displayName,
        isHost: false,
        hostName: ((stream['host'] as Map?)?['name'] ?? 'Host').toString(),
        title: (stream['title'] ?? '').toString(),
        gifts: _gifts,
        currency: _currency,
        canSendGifts: _canGift,
        giftsDisabledReason: tr('Gifts are for adults with a wallet. Ask your guardian.'),
        onClose: _close,
        onTopUp: () => context.push('/wallet'),
        recipeTitle: recipe?['title']?.toString(),
        onOpenRecipe: recipe == null ? null : () => context.push('/recipes/${recipe['id']}'),
      ),
    );
  }
}
