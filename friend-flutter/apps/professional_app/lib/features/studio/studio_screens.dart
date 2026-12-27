import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// A saved thing that would not load: say so and go back, never show it empty.
void _couldNotOpen(BuildContext context) {
  _toast(context, trx("Couldn't load it. Check your connection and try again.", 'መጫን አልተቻለም። ግንኙነትዎን ያረጋግጡና እንደገና ይሞክሩ።'));
  FriendBackButton.goBack(context);
}

void _toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

final myProfileProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/me/professional-profile');
  return res.data ?? const {};
});

final myRecipesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/recipes');
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

final _myStreamsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/live-streams', queryParameters: {'mine': 1});
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

/* ───────────────────────────── Recipes (chefs) ───────────────────────────── */

/// A chef's recipes. Every cooking session must point at a published one.
class RecipesScreen extends ConsumerWidget {
  const RecipesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myRecipesProvider);
    return Scaffold(
      backgroundColor: FriendColors.background,
      appBar: AppBar(title: Text(tr('My recipes'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/recipes/new');
          ref.invalidate(myRecipesProvider);
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('New recipe')),
      ),
      body: async.when(
        loading: () => const FriendLoader(),
        error: (e, _) => FriendEmptyState(
          icon: e is DioException && e.response?.statusCode == 403 ? Icons.restaurant_menu_rounded : Icons.cloud_off_outlined,
          title: e is DioException && e.response?.statusCode == 403
              ? tr('Recipes are for chefs')
              : trx("Couldn't load your recipes", 'የምግብ አዘገጃጀቶችዎን መጫን አልተቻለም'),
          message: e is DioException && e.response?.data is Map ? apiErrorMessage(e.response?.data) : null,
          ctaLabel: tr('Try again'),
          onCta: () => ref.invalidate(myRecipesProvider),
        ),
        data: (list) => list.isEmpty
            ? FriendEmptyState(
                icon: Icons.restaurant_menu_rounded,
                title: tr('No recipes yet'),
                message: tr('Clients need a published recipe to book you, so they can shop before cooking with you.'),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                children: [
                  for (final r in list)
                    Card(
                      child: ListTile(
                        title: Text((r['title'] ?? '').toString()),
                        subtitle: RecipeMetaRow(recipe: r),
                        trailing: FriendStatusChip(
                          label: (r['status'] ?? '').toString(),
                          color: r['status'] == 'published' ? FriendColors.primary : FriendColors.textMuted,
                        ),
                        onTap: () async {
                          await context.push('/recipes/${r['id']}');
                          ref.invalidate(myRecipesProvider);
                        },
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Create or edit a recipe: details, ingredients, steps, publish.
class RecipeEditorScreen extends ConsumerStatefulWidget {
  const RecipeEditorScreen({super.key, this.recipeId});
  final String? recipeId;

  @override
  ConsumerState<RecipeEditorScreen> createState() => _RecipeEditorScreenState();
}

class _IngredientRow {
  final name = TextEditingController();
  final quantity = TextEditingController();
  final unit = TextEditingController();
  final substitute = TextEditingController();
  bool optional = false;

  void dispose() {
    name.dispose();
    quantity.dispose();
    unit.dispose();
    substitute.dispose();
  }
}

class _RecipeEditorScreenState extends ConsumerState<RecipeEditorScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _servings = TextEditingController(text: '2');
  final _prep = TextEditingController(text: '15');
  final _cook = TextEditingController(text: '30');
  final _allergens = TextEditingController();
  final _equipment = TextEditingController();
  final List<_IngredientRow> _ingredients = [];
  final List<TextEditingController> _steps = [];
  String _status = 'draft';
  bool _loading = false;
  bool _saving = false;

  Dio get _dio => ref.read(dioProvider);

  @override
  void initState() {
    super.initState();
    if (widget.recipeId != null) {
      _loading = true;
      _load();
    } else {
      _ingredients.add(_IngredientRow());
      _steps.add(TextEditingController());
    }
  }

  Future<void> _load() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/recipes/${widget.recipeId}');
      final r = (res.data?['recipe'] as Map?)?.cast<String, dynamic>() ?? const {};
      _title.text = (r['title'] ?? '').toString();
      _description.text = (r['description'] ?? '').toString();
      _servings.text = '${r['servings'] ?? 2}';
      _prep.text = '${r['prep_minutes'] ?? 0}';
      _cook.text = '${r['cook_minutes'] ?? 0}';
      _allergens.text = ((r['allergens'] as List?) ?? const []).join(', ');
      _equipment.text = ((r['equipment'] as List?) ?? const []).join(', ');
      _status = (r['status'] ?? 'draft').toString();
      for (final i in (r['ingredients'] as List?) ?? const []) {
        final row = _IngredientRow()
          ..name.text = (i['name'] ?? '').toString()
          ..quantity.text = (i['quantity'] ?? '').toString()
          ..unit.text = (i['unit'] ?? '').toString()
          ..substitute.text = (i['substitute'] ?? '').toString()
          ..optional = i['is_optional'] == true;
        _ingredients.add(row);
      }
      for (final s in (r['steps'] as List?) ?? const []) {
        _steps.add(TextEditingController(text: (s['instruction'] ?? '').toString()));
      }
    } catch (_) {
      // Never offer an empty form over a saved recipe: saving would wipe it.
      if (mounted) _couldNotOpen(context);
      return;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _servings, _prep, _cook, _allergens, _equipment, ..._steps]) {
      c.dispose();
    }
    for (final i in _ingredients) {
      i.dispose();
    }
    super.dispose();
  }

  List<String> _csv(String text) => text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  Future<void> _save({required bool publish}) async {
    setState(() => _saving = true);
    final payload = {
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      'servings': int.tryParse(_servings.text) ?? 2,
      'prep_minutes': int.tryParse(_prep.text) ?? 0,
      'cook_minutes': int.tryParse(_cook.text) ?? 0,
      'allergens': _csv(_allergens.text),
      'equipment': _csv(_equipment.text),
      'ingredients': [
        for (final i in _ingredients)
          if (i.name.text.trim().isNotEmpty)
            {
              'name': i.name.text.trim(),
              'quantity': i.quantity.text.trim(),
              'unit': i.unit.text.trim(),
              'substitute': i.substitute.text.trim(),
              'is_optional': i.optional,
            },
      ],
      'steps': [
        for (final s in _steps)
          if (s.text.trim().isNotEmpty) {'instruction': s.text.trim()},
      ],
      'publish': publish,
    };
    try {
      if (widget.recipeId == null) {
        await _dio.post('/recipes', data: payload);
      } else {
        await _dio.put('/recipes/${widget.recipeId}', data: payload);
      }
      if (!mounted) return;
      _toast(context, publish ? trx('Published', 'ታትሟል') : tr('Saved'));
      context.pop();
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(context, apiErrorMessage(e.response?.data, tr('Could not save')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Scaffold(body: FriendLoader());
    Widget num(TextEditingController c, String label) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: label),
          ),
        );

    return Scaffold(
      backgroundColor: FriendColors.background,
      appBar: AppBar(title: Text(widget.recipeId == null ? trx('New recipe', 'አዲስ የምግብ አሰራር') : tr('Edit recipe'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => _save(publish: false),
                  child: Text(_status == 'published' ? tr('Save') : tr('Save draft')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _saving ? null : () => _save(publish: true),
                  child: Text(_status == 'published' ? trx('Update', 'አዘምን') : tr('Publish')),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _title, decoration: InputDecoration(labelText: tr('Dish name'))),
          const SizedBox(height: 10),
          TextField(
            controller: _description,
            maxLines: 3,
            decoration: InputDecoration(labelText: tr('What people will learn')),
          ),
          const SizedBox(height: 10),
          Row(children: [
            num(_servings, tr('Serves')),
            const SizedBox(width: 8),
            num(_prep, tr('Prep min')),
            const SizedBox(width: 8),
            num(_cook, tr('Cook min')),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _allergens,
            decoration: InputDecoration(labelText: tr('Allergens (comma separated)'), hintText: tr('gluten, nuts')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _equipment,
            decoration: InputDecoration(labelText: tr('Equipment (comma separated)'), hintText: tr('large pot, mitad')),
          ),
          const SizedBox(height: 20),
          Text(tr('Ingredients'), style: theme.textTheme.titleMedium),
          Text(
            tr('This is the shopping list participants see. It locks 24 hours before a session that uses it.'),
            style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
          ),
          for (var i = 0; i < _ingredients.length; i++)
            Card(
              margin: const EdgeInsets.only(top: 8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                child: Column(
                  children: [
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _ingredients[i].name,
                          decoration: InputDecoration(labelText: trx('Ingredient ${i + 1}', 'ግብዓት ${i + 1}')),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Remove'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _ingredients.removeAt(i).dispose()),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _ingredients[i].quantity,
                          decoration: InputDecoration(labelText: tr('Amount')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _ingredients[i].unit,
                          decoration: InputDecoration(labelText: tr('Unit')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text(tr('Optional')),
                        showCheckmark: false,
                        selected: _ingredients[i].optional,
                        onSelected: (v) => setState(() => _ingredients[i].optional = v),
                      ),
                      const SizedBox(width: 8),
                    ]),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: TextField(
                        controller: _ingredients[i].substitute,
                        decoration: InputDecoration(labelText: tr('Substitute if hard to find (optional)')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _ingredients.add(_IngredientRow())),
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('Add ingredient')),
          ),
          const SizedBox(height: 12),
          Text(tr('Method'), style: theme.textTheme.titleMedium),
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                controller: _steps[i],
                maxLines: null,
                decoration: InputDecoration(
                  labelText: trx('Step ${i + 1}', 'ደረጃ ${i + 1}'),
                  suffixIcon: IconButton(
                    tooltip: tr('Remove'),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _steps.removeAt(i).dispose()),
                  ),
                ),
              ),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _steps.add(TextEditingController())),
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('Add step')),
          ),
        ],
      ),
    );
  }
}

/// Lets the host pick one of their published recipes. Returns its id.
Future<int?> pickPublishedRecipe(BuildContext context, WidgetRef ref) async {
  List<Map<String, dynamic>> recipes = const [];
  try {
    final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/recipes', queryParameters: {'status': 'published'});
    recipes = ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
  } on DioException catch (e) {
    if (context.mounted) {
      _toast(context, apiErrorMessage(e.response?.data, trx("Couldn't load your recipes.", 'የምግብ አሰራሮችዎን መጫን አልተቻለም።')));
    }
    return null;
  }
  if (!context.mounted) return null;
  if (recipes.isEmpty) {
    _toast(context, tr('Publish a recipe first — cooking sessions need one.'));
    context.push('/recipes');
    return null;
  }
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(tr('Which recipe will you cook?'))),
          for (final r in recipes)
            ListTile(
              leading: const Icon(Icons.restaurant_menu_rounded),
              title: Text((r['title'] ?? '').toString()),
              subtitle: RecipeMetaRow(recipe: r),
              onTap: () => Navigator.pop(sheet, (r['id'] as num).toInt()),
            ),
        ],
      ),
    ),
  );
}

/// Date + time picker on the professional's own clock, 12-hour.
Future<DateTime?> pickDateTime(BuildContext context, {required DateTime earliest}) async {
  final first = earliest.toLocal();
  final firstDay = DateTime(first.year, first.month, first.day);
  final date = await showDatePicker(
    context: context,
    initialDate: firstDay,
    firstDate: firstDay,
    lastDate: firstDay.add(const Duration(days: 120)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: first.hour, minute: first.minute),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
      child: child!,
    ),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/* ───────────────────────────── Going live ───────────────────────────── */

/// The host's broadcasts: go live now (spiritual guides), schedule one,
/// start a scheduled one.
class LiveStudioScreen extends ConsumerWidget {
  const LiveStudioScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref, Map<String, dynamic> profile) async {
    final made = await showModalBottomSheet<({Object? id, bool now})>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _NewBroadcastSheet(isChef: profile['is_chef'] == true),
    );
    ref.invalidate(_myStreamsProvider);
    if (made == null || !context.mounted) return;
    if (!made.now) return _toast(context, trx('Scheduled. Tap Start when it is time.', 'ታቅዷል። ሰዓቱ ሲደርስ ጀምር የሚለውን ይንኩ።'));
    await context.push('/live/${made.id}/host');
    ref.invalidate(_myStreamsProvider);
  }

  /// Ends a broadcast that is on air, or cancels one that has not started.
  Future<void> _close(BuildContext context, WidgetRef ref, Map<String, dynamic> s) async {
    final live = s['status'] == 'live';
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(live ? tr('End the broadcast?') : trx('Cancel this broadcast?', 'ስርጭቱ ይሰረዝ?')),
        content: live ? Text(tr('Everyone watching will be disconnected.')) : null,
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(trx('Go back', 'ተመለስ'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(live ? tr('End') : trx('Cancel it', 'ሰርዝ'))),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await ref.read(dioProvider).post('/live-streams/${s['id']}/end');
    } catch (e) {
      if (context.mounted) _toast(context, _whyNot(e));
    }
    ref.invalidate(_myStreamsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull ?? const {};
    final async = ref.watch(_myStreamsProvider);
    final canGoLive = profile['can_go_live'] == true;

    return Scaffold(
      backgroundColor: FriendColors.background,
      appBar: AppBar(title: Text(tr('Go live'))),
      floatingActionButton: canGoLive
          ? FloatingActionButton.extended(
              onPressed: () => _create(context, ref, profile),
              icon: const Icon(Icons.sensors_rounded),
              label: Text(tr('New broadcast')),
            )
          : null,
      body: !canGoLive && profile.isNotEmpty
          ? FriendEmptyState(
              icon: Icons.lock_outline_rounded,
              title: tr('Live is for spiritual guides and chefs'),
              message: tr('Clinical sessions are private and are never broadcast.'),
            )
          : async.when(
              loading: () => const FriendLoader(),
              error: (_, _) => FriendEmptyState(
                icon: Icons.cloud_off_outlined,
                title: trx("Couldn't load broadcasts", 'ስርጭቶችን መጫን አልተቻለም'),
                ctaLabel: tr('Try again'),
                onCta: () => ref.invalidate(_myStreamsProvider),
              ),
              data: (list) => list.isEmpty
                  ? FriendEmptyState(
                      icon: Icons.sensors_rounded,
                      title: tr('No broadcasts yet'),
                      message: tr('Go live to teach, reflect or cook with many people at once. Viewers can send gifts.'),
                    )
                  : RefreshIndicator(
                      onRefresh: () async => ref.invalidate(_myStreamsProvider),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                        children: [
                          for (final s in list)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _BroadcastCard(
                                stream: s,
                                onOpen: () async {
                                  await context.push('/live/${s['id']}/host');
                                  ref.invalidate(_myStreamsProvider);
                                },
                                onClose: () => _close(context, ref, s),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
    );
  }
}

String _whyNot(Object e) {
  final fallback = trx("That didn't go through. Check your connection and try again.", 'አልተሳካም። ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።');
  return e is DioException && e.response != null ? apiErrorMessage(e.response?.data, fallback) : fallback;
}

/// Title, then "Go live now" or a time. Anything missing or refused is said
/// right here; the form never closes without having done something.
class _NewBroadcastSheet extends ConsumerStatefulWidget {
  const _NewBroadcastSheet({required this.isChef});
  final bool isChef;

  @override
  ConsumerState<_NewBroadcastSheet> createState() => _NewBroadcastSheetState();
}

class _NewBroadcastSheetState extends ConsumerState<_NewBroadcastSheet> {
  final _title = TextEditingController();
  String? _titleError;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool now}) async {
    final title = _title.text.trim();
    setState(() {
      _error = null;
      _titleError = title.length < 3
          ? trx('Write a title first, at least 3 letters. Viewers see it.', 'መጀመሪያ ቢያንስ 3 ፊደል ያለው ርዕስ ይጻፉ። ተመልካቾች ያዩታል።')
          : null;
    });
    if (_titleError != null) return;
    int? recipeId;
    DateTime? when;
    if (widget.isChef) {
      recipeId = await pickPublishedRecipe(context, ref);
      if (recipeId == null || !mounted) return;
    }
    if (!now) {
      when = await pickDateTime(context, earliest: DateTime.now().add(widget.isChef ? const Duration(hours: 25) : const Duration(minutes: 30)));
      if (when == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final res = await ref.read(dioProvider).post<Map<String, dynamic>>('/live-streams', data: {
        'title': title,
        if (when != null) 'scheduled_at': when.toUtc().toIso8601String(),
        if (recipeId != null) 'recipe_id': recipeId,
      });
      if (mounted) Navigator.pop(context, (id: (res.data?['stream'] as Map?)?['id'], now: now));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _whyNot(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 22, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.isChef ? trx('Schedule a live cook-along', 'የቀጥታ ምግብ ማብሰያ ያቅዱ') : tr('New live broadcast'), style: theme.titleLarge),
            const SizedBox(height: 6),
            Text(
              widget.isChef
                  ? tr('Viewers need time to shop, so cook-alongs are announced at least 24 hours ahead with their recipe.')
                  : tr('Go live now, or pick a time so people can plan to join.'),
              style: theme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: true,
              maxLength: 160,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
              decoration: InputDecoration(labelText: tr('Title'), errorText: _titleError, errorMaxLines: 3, counterText: ''),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: theme.bodyMedium?.copyWith(color: FriendColors.error)),
            ],
            const SizedBox(height: 18),
            if (!widget.isChef) ...[
              FriendGlowButton(
                label: tr('Go live now'),
                icon: Icons.sensors_rounded,
                expanded: true,
                busy: _busy,
                onPressed: () => _submit(now: true),
              ),
              const SizedBox(height: 10),
            ],
            FriendGlowButton(
              label: trx('Pick a time', 'ሰዓት ይምረጡ'),
              icon: Icons.event_rounded,
              expanded: true,
              secondary: !widget.isChef,
              onPressed: _busy ? null : () => _submit(now: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _BroadcastCard extends StatelessWidget {
  const _BroadcastCard({required this.stream, required this.onOpen, required this.onClose});
  final Map<String, dynamic> stream;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final status = '${stream['status']}';
    final live = status == 'live';
    final (label, color) = switch (status) {
      'live' => (trx('Live now', 'አሁን በቀጥታ'), FriendColors.live),
      'scheduled' => (tr('Upcoming'), FriendColors.success),
      'cancelled' => (tr('Cancelled'), FriendColors.error),
      _ => (tr('Ended'), FriendColors.textSecondary),
    };
    final gifts = formatMoney(stream['gifts_total_cents'] as num?);
    return CandyCard(
      tint: live ? FriendColors.live : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('${stream['title'] ?? ''}', style: theme.titleMedium)),
              const SizedBox(width: 8),
              FriendStatusChip(label: label, color: color),
            ],
          ),
          if (DateTime.tryParse('${stream['scheduled_at']}') case final at?)
            Text(trDate('EEE d MMM, h:mm a', at), style: theme.bodySmall),
          if (status == 'ended')
            Text(
              trx('${stream['total_viewers'] ?? 0} viewers · gifts $gifts', '${stream['total_viewers'] ?? 0} ተመልካቾች · ስጦታ $gifts'),
              style: theme.bodySmall,
            ),
          if (live || status == 'scheduled') ...[
            const SizedBox(height: 12),
            FriendGlowButton(
              label: live ? trx('Rejoin', 'ተመልሰው ይግቡ') : tr('Start'),
              icon: Icons.sensors_rounded,
              onPressed: onOpen,
            ),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: FriendColors.error),
              onPressed: onClose,
              child: Text(live ? trx('End broadcast', 'ስርጭቱን ጨርስ') : trx('Cancel it', 'ሰርዝ')),
            ),
          ],
        ],
      ),
    );
  }
}

/// On air: the host's camera with the live chrome, takings and moderation.
class LiveHostScreen extends ConsumerStatefulWidget {
  const LiveHostScreen({super.key, required this.streamId});
  final String streamId;

  @override
  ConsumerState<LiveHostScreen> createState() => _LiveHostScreenState();
}

class _LiveHostScreenState extends ConsumerState<LiveHostScreen> {
  LiveFeedController? _feed;
  Map<String, dynamic>? _session;
  Map<String, dynamic>? _stream;
  String? _error;

  Dio get _dio => ref.read(dioProvider);
  String get _base => '/live-streams/${widget.streamId}';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    try {
      final res = await _dio.post<Map<String, dynamic>>('$_base/start');
      if (!mounted) return;
      setState(() {
        _session = (res.data?['session'] as Map?)?.cast<String, dynamic>();
        _stream = (res.data?['stream'] as Map?)?.cast<String, dynamic>();
        _feed = LiveFeedController(dio: _dio, streamId: int.parse(widget.streamId))..start();
      });
    } catch (e) {
      if (mounted) setState(() => _error = _whyNot(e));
    }
  }

  Future<void> _end() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('End the broadcast?')),
        content: Text(tr('Everyone watching will be disconnected.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Keep going'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('End'))),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await _dio.post('$_base/end');
    } catch (e) {
      // Still on air: stay, so the host can press End again.
      if (mounted) _toast(context, _whyNot(e));
      return;
    }
    if (mounted) context.pop();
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
          title: trx("Can't go live yet", 'ገና በቀጥታ መተላለፍ አይቻልም'),
          message: _error,
          ctaLabel: tr('Try again'),
          onCta: _start,
        ),
      );
    }
    final feed = _feed;
    final session = _session;
    if (feed == null || session == null) {
      return const Scaffold(backgroundColor: Colors.black, body: FriendLoader());
    }
    final stream = _stream ?? const {};
    return Scaffold(
      backgroundColor: Colors.black,
      body: LiveRoomView(
        controller: feed,
        roomUrl: session['room_url'] as String,
        jwt: session['token'] as String?,
        displayName: (stream['host'] as Map?)?['name']?.toString(),
        isHost: true,
        hostName: ((stream['host'] as Map?)?['name'] ?? tr('You')).toString(),
        title: (stream['title'] ?? '').toString(),
        recipeTitle: (stream['recipe'] as Map?)?['title']?.toString(),
        onClose: () => context.pop(),
        onEnd: _end,
        onRemoveComment: (item) => _dio.delete('/live-stream-events/${item.id}').ignore(),
        onRemoveViewer: (item) {
          if (item.userId != null) _dio.post('$_base/viewers/${item.userId}/ban').ignore();
        },
        onToggleComments: (v) => _dio.put(_base, data: {'allow_comments': v}).ignore(),
        onToggleGifts: (v) => _dio.put(_base, data: {'allow_gifts': v}).ignore(),
      ),
    );
  }
}

/* ───────────────────────────── Who I work with ───────────────────────────── */

/// Session formats and client age groups this professional accepts.
class CareSettingsScreen extends ConsumerStatefulWidget {
  const CareSettingsScreen({super.key});

  @override
  ConsumerState<CareSettingsScreen> createState() => _CareSettingsScreenState();
}

class _CareSettingsScreenState extends ConsumerState<CareSettingsScreen> {
  Set<String> _formats = {'individual'};
  Set<String> _ages = {'adults'};
  final _couples = TextEditingController();
  final _family = TextEditingController();
  final _bio = TextEditingController();
  final _rate = TextEditingController();
  bool _accepting = true;
  String _currency = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/me/professional-profile');
      final p = res.data ?? const {};
      _formats = ((p['care_formats'] as List?) ?? const ['individual']).map((e) => '$e').toSet();
      _ages = ((p['age_groups'] as List?) ?? const ['adults']).map((e) => '$e').toSet();
      _currency = (p['currency'] ?? '').toString();
      _bio.text = (p['bio'] ?? '').toString();
      _rate.text = '${((p['hourly_rate_cents'] as num?) ?? 0) / 100}';
      _accepting = p['is_accepting_clients'] != false;
      if (p['couples_rate_cents'] != null) _couples.text = '${(p['couples_rate_cents'] as num) / 100}';
      if (p['family_rate_cents'] != null) _family.text = '${(p['family_rate_cents'] as num) / 100}';
    } catch (_) {
      // An empty form here would set the price to nothing on Save.
      if (mounted) _couldNotOpen(context);
      return;
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Akilil sets the most anyone can charge; say so before saving fails.
  String? _capText(int? capCents) {
    if (capCents == null) return null;
    final cap = (capCents / 100).toStringAsFixed(0);
    return trx('Up to $cap $_currency', 'እስከ $cap $_currency');
  }

  int? _cents(String text) {
    final v = double.tryParse(text.trim());
    return v == null ? null : (v * 100).round();
  }

  Future<void> _save() async {
    try {
      await ref.read(dioProvider).put('/me/professional-profile', data: {
        'bio': _bio.text.trim(),
        'hourly_rate_cents': _cents(_rate.text) ?? 0,
        'is_accepting_clients': _accepting,
        'care_formats': _formats.toList(),
        'age_groups': _ages.toList(),
        'couples_rate_cents': _cents(_couples.text),
        'family_rate_cents': _cents(_family.text),
      });
      if (!mounted) return;
      _toast(context, tr('Saved'));
      context.pop();
    } on DioException catch (e) {
      if (mounted) _toast(context, apiErrorMessage(e.response?.data));
    }
  }

  @override
  void dispose() {
    _couples.dispose();
    _family.dispose();
    _bio.dispose();
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Scaffold(body: FriendLoader());

    Widget chips(Map<String, String> options, Set<String> selected) => Wrap(
          spacing: 8,
          children: [
            for (final o in options.entries)
              FilterChip(
                label: Text(o.value),
                showCheckmark: false,
                selected: selected.contains(o.key),
                onSelected: (v) => setState(() => v ? selected.add(o.key) : selected.remove(o.key)),
              ),
          ],
        );

    return Scaffold(
      backgroundColor: FriendColors.background,
      appBar: AppBar(title: Text(tr('Practice profile'))),
      body: ListView(
        padding: EdgeInsets.all(16),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Accepting new clients')),
            subtitle: Text(tr('Turn off to pause new bookings')),
            value: _accepting,
            onChanged: (v) => setState(() => _accepting = v),
          ),
          TextField(
            controller: _bio,
            maxLines: 4,
            maxLength: 600,
            decoration: InputDecoration(labelText: tr('About you'), alignLabelWithHint: true),
          ),
          TextField(
            controller: _rate,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: trx('Price per session ($_currency)', 'የአንድ ቆይታ ዋጋ ($_currency)'),
              helperText: _capText(ref.watch(platformStatusProvider).valueOrNull?.maxSessionCents),
            ),
          ),
          SizedBox(height: 20),
          Text(tr('Session formats'), style: theme.textTheme.titleMedium),
          SizedBox(height: 8),
          chips({
            'individual': tr('Individual'),
            'couples': tr('Couples / marriage'),
            'family': tr('Family'),
            'child': tr('Children'),
            'teen': tr('Teens'),
          }, _formats),
          SizedBox(height: 20),
          Text(tr('Age groups'), style: theme.textTheme.titleMedium),
          SizedBox(height: 8),
          chips({'children': tr('Children (0–12)'), 'teens': tr('Teens (13–17)'), 'adults': tr('Adults')}, _ages),
          const SizedBox(height: 8),
          Text(
            tr('Only offer what you are trained and licensed for. Sessions for minors are always booked and paid for by a parent or guardian.'),
            style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _couples,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: trx('Couples session price ($_currency)', 'የጥንዶች ቆይታ ዋጋ ($_currency)'), hintText: tr('Same as individual')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _family,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: trx('Family session price ($_currency)', 'የቤተሰብ ቆይታ ዋጋ ($_currency)'), hintText: tr('Same as individual')),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _formats.isEmpty || _ages.isEmpty ? null : _save, child: Text(tr('Save'))),
        ],
      ),
    );
  }
}
