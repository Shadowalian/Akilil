import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:core/core.dart';

/// Hours and breaks are minutes after midnight on the professional's clock.
typedef Span = ({int start, int end});

/// The week as people think of it. A day that is missing is a day off;
/// breaks count on every working day.
class WeekPlan {
  const WeekPlan({this.hours = const {}, this.breaks = const []});

  factory WeekPlan.fromJson(Map<String, dynamic> json) {
    Span span(Map m) => (start: _parse(m['start']), end: _parse(m['end']));
    return WeekPlan(
      hours: {for (final h in (json['hours'] as List? ?? const []).cast<Map>()) (h['day'] as num).toInt(): span(h)},
      breaks: [for (final b in (json['breaks'] as List? ?? const []).cast<Map>()) span(b)],
    );
  }

  final Map<int, Span> hours;
  final List<Span> breaks;

  bool get sameEveryDay => hours.values.toSet().length <= 1;

  Map<String, dynamic> toJson() => {
        'hours': [
          for (final day in hours.keys.toList()..sort())
            {'day': day, 'start': _wire(hours[day]!.start), 'end': _wire(hours[day]!.end)},
        ],
        'breaks': [for (final b in breaks) {'start': _wire(b.start), 'end': _wire(b.end)}],
        'timezone': tzOffsetFor(),
      };

  static int _parse(Object? t) {
    final p = '$t'.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  static String _wire(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

const _nineToSix = (start: 9 * 60, end: 18 * 60);

String _clock(int minutes) => time12(minutes ~/ 60, minutes % 60);

String _spanText(Span s) => '${_clock(s.start)} – ${_clock(s.end)}';

String _dayName(int day) => [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')][day - 1];

Future<int?> _pickTime(BuildContext context, int minutes) async {
  final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
  return t == null ? null : t.hour * 60 + t.minute;
}

/// Moves one end of a span. The other end follows when they would cross, so
/// changing "9 to 6" into "7 PM to 10 PM" never hits an error halfway.
Span _moved(Span s, {int? start, int? end}) {
  const last = 23 * 60 + 59;
  final length = s.end - s.start;
  if (start != null) {
    final from = start.clamp(0, last - 1);
    return (start: from, end: s.end > from ? s.end : (from + length).clamp(from + 1, last));
  }
  final to = end!.clamp(1, last);
  return (start: s.start < to ? s.start : (to - length).clamp(0, to - 1), end: to);
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Shown inside the sheet: a snackbar would be hidden behind it.
Widget _sheetError(BuildContext context, String message) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: FriendColors.error)),
      ),
    );

/// When clients can book: from–to, breaks, and time off. One page, and every
/// change is saved as it is made.
class AvailabilityScreen extends ConsumerStatefulWidget {
  const AvailabilityScreen({super.key});

  @override
  ConsumerState<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends ConsumerState<AvailabilityScreen> {
  WeekPlan? _plan;
  List<Map<String, dynamic>> _timeOff = const [];
  Object? _loadError;

  /// What the From and To tiles show, also while every day is off.
  Span _usual = _nineToSix;
  bool _perDay = false;
  int _saving = 0;
  int _edit = 0;
  Future<void> _queue = Future.value();

  Dio get _dio => ref.read(dioProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait([
        _dio.get<Map<String, dynamic>>('/professional/availability/schedule'),
        _dio.get<Map<String, dynamic>>('/professional/availability/blocks'),
      ]);
      if (!mounted) return;
      setState(() {
        _loadError = null;
        _show(WeekPlan.fromJson(res[0].data!));
        _timeOff = ((res[1].data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _show(WeekPlan plan) {
    _plan = plan;
    if (plan.hours.isNotEmpty) _usual = plan.hours.values.first;
    if (!plan.sameEveryDay) _perDay = true;
  }

  /// Shows the change at once and saves it. Saves run one after the other, so
  /// the last tap always wins.
  Future<void> _save(WeekPlan plan) {
    final edit = ++_edit;
    setState(() {
      _plan = plan;
      _saving++;
    });
    return _queue = _queue.then((_) async {
      try {
        final res = await _dio.put<Map<String, dynamic>>('/professional/availability/schedule', data: plan.toJson());
        if (mounted && edit == _edit) setState(() => _show(WeekPlan.fromJson(res.data!)));
      } catch (e) {
        if (mounted) {
          _snack(context, _saveError(e));
          // Never leave hours on screen that clients do not see.
          if (edit == _edit) await _load();
        }
      } finally {
        if (mounted) setState(() => _saving--);
      }
    });
  }

  void _setUsual(Span span) {
    setState(() => _usual = span);
    final plan = _plan!;
    if (plan.hours.isEmpty) return;
    _save(WeekPlan(hours: {for (final d in plan.hours.keys) d: span}, breaks: plan.breaks));
  }

  void _toggleDay(int day) {
    final plan = _plan!;
    final hours = {...plan.hours};
    if (hours.remove(day) == null) hours[day] = _usual;
    _save(WeekPlan(hours: hours, breaks: plan.breaks));
  }

  void _setDay(int day, Span span) =>
      _save(WeekPlan(hours: {..._plan!.hours, day: span}, breaks: _plan!.breaks));

  Future<void> _addBreak() async {
    final span = await showModalBottomSheet<Span>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _BreakSheet(hours: _plan!.hours.values.toList()),
    );
    if (span != null && mounted) await _save(WeekPlan(hours: _plan!.hours, breaks: [..._plan!.breaks, span]));
  }

  Future<void> _addTimeOff() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _TimeOffSheet(dio: _dio),
    );
    if (saved == true && mounted) {
      _snack(context, tr('Saved.'));
      await _load();
    }
  }

  Future<void> _removeTimeOff(Map<String, dynamic> block) async {
    if (!await _confirmRemove(context, _timeOffText(block))) return;
    try {
      await _dio.delete('/professional/availability/blocks/${block['id']}');
    } catch (e) {
      if (mounted) _snack(context, _saveError(e));
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: FriendLayout.horizontal,
        title: Text(tr('Schedule')),
        actions: [
          if (plan != null)
            Padding(
              padding: const EdgeInsets.only(right: FriendLayout.horizontal),
              child: Center(
                child: Text(
                  _saving > 0 ? tr('Saving…') : trx('Saved', 'ተቀምጧል'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: _saving > 0 ? FriendColors.textMuted : FriendColors.greenDeep,
                      ),
                ),
              ),
            ),
        ],
      ),
      body: plan == null
          ? _loadError == null
              ? const FriendLoader()
              : FriendEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: tr("Couldn't load hours."),
                  ctaLabel: tr('Try again'),
                  onCta: () {
                    setState(() => _loadError = null);
                    _load();
                  },
                )
          : RefreshIndicator(
              onRefresh: _load,
              child: FriendContentWidth(
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 8, FriendLayout.horizontal, 40),
                  children: [
                    ..._hours(plan),
                    const SizedBox(height: 28),
                    ..._breaks(plan),
                    const SizedBox(height: 28),
                    ..._daysOff(),
                  ],
                ),
              ),
            ),
    );
  }

  List<Widget> _hours(WeekPlan plan) {
    final theme = Theme.of(context).textTheme;
    final days = plan.hours.keys.toList()..sort();
    return [
      FriendSectionLabel(trx('I take sessions', 'ቆይታ የምቀበለው')),
      if (!_perDay) ...[
        _SpanTiles(span: _usual, onChanged: _setUsual),
        const SizedBox(height: 14),
      ],
      Row(
        children: [
          for (var day = 1; day <= 7; day++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.5),
                child: FriendChunky(
                  onTap: () => _toggleDay(day),
                  semanticLabel: _dayName(day),
                  selected: plan.hours.containsKey(day),
                  radius: 14,
                  color: plan.hours.containsKey(day) ? FriendColors.primary : FriendColors.surface,
                  border: plan.hours.containsKey(day) ? null : FriendColors.border,
                  child: SizedBox(
                    height: 46,
                    child: Center(
                      child: FittedBox(
                        child: Text(
                          _dayName(day),
                          style: theme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: plan.hours.containsKey(day) ? Colors.white : FriendColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (_perDay)
        for (final day in days)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(width: 48, child: Text(_dayName(day), style: theme.titleSmall)),
                Expanded(child: _SpanTiles(key: ValueKey('day-$day'), span: plan.hours[day]!, compact: true, onChanged: (s) => _setDay(day, s))),
              ],
            ),
          ),
      Text(
        days.isEmpty
            ? trx('Tap the days you work. Until then, nobody can book you.', 'የሚሠሩባቸውን ቀናት ይንኩ። እስከዚያ ድረስ ማንም ቀጠሮ ሊይዝ አይችልም።')
            : trx('Clients can only book you on these days, inside these hours.', 'ደንበኞች በእነዚህ ቀናትና ሰዓታት ውስጥ ብቻ ቀጠሮ መያዝ ይችላሉ።'),
        style: theme.bodySmall?.copyWith(color: days.isEmpty ? FriendColors.error : FriendColors.textSecondary),
      ),
      if (days.length > 1)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () {
              if (!_perDay) return setState(() => _perDay = true);
              setState(() => _perDay = false);
              if (!plan.sameEveryDay) _setUsual(plan.hours[days.first]!);
            },
            child: Text(_perDay
                ? trx('Same hours every day', 'በየቀኑ ተመሳሳይ ሰዓት')
                : trx('Different hours on some days', 'በአንዳንድ ቀናት የተለየ ሰዓት')),
          ),
        ),
    ];
  }

  List<Widget> _breaks(WeekPlan plan) => [
        FriendSectionLabel(trx('Breaks, every day', 'ዕረፍት፣ በየቀኑ')),
        for (final b in plan.breaks)
          _OffRow(
            icon: Icons.free_breakfast_rounded,
            color: FriendColors.orange,
            text: _spanText(b),
            onRemove: () => _save(WeekPlan(hours: plan.hours, breaks: [...plan.breaks]..remove(b))),
          ),
        FriendGlowButton(
          label: trx('Add a break', 'ዕረፍት ይጨምሩ'),
          icon: Icons.add_rounded,
          secondary: true,
          expanded: true,
          onPressed: plan.hours.isEmpty ? null : _addBreak,
        ),
      ];

  List<Widget> _daysOff() => [
        FriendSectionLabel(tr('Time off')),
        for (final b in _timeOff)
          _OffRow(
            icon: Icons.beach_access_rounded,
            color: FriendColors.aqua,
            text: _timeOffText(b),
            onRemove: () => _removeTimeOff(b),
          ),
        FriendGlowButton(
          label: tr('Add time off'),
          icon: Icons.add_rounded,
          secondary: true,
          expanded: true,
          onPressed: _addTimeOff,
        ),
        const SizedBox(height: 10),
        Text(
          trx('Sessions already booked stay. Cancel them under Sessions if you cannot make it.',
              'አስቀድሞ የተያዙ ቆይታዎች ይቀጥላሉ። መገኘት ካልቻሉ ከቆይታዎች ገጽ ይሰርዟቸው።'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
        ),
      ];
}

/// "Fri 26 Dec, 2:00 PM – 4:00 PM", "Fri 26 Dec", or "Fri 26 Dec – Mon 29 Dec".
String _timeOffText(Map<String, dynamic> b) {
  final from = DateTime.parse(b['start_at'] as String).toLocal();
  final to = DateTime.parse(b['end_at'] as String).toLocal();
  String day(DateTime d) => trDate('EEE d MMM', d);
  final whole = from.hour == 0 && from.minute == 0 && to.hour == 23 && to.minute == 59;
  if (!DateUtils.isSameDay(from, to)) return '${day(from)} – ${day(to)}';
  return whole
      ? trx('${day(from)}, all day', '${day(from)}፣ ሙሉ ቀን')
      : '${day(from)}, ${_spanText((start: from.hour * 60 + from.minute, end: to.hour * 60 + to.minute))}';
}

/// Two tappable times next to each other.
class _SpanTiles extends StatelessWidget {
  const _SpanTiles({super.key, required this.span, required this.onChanged, this.compact = false});

  final Span span;
  final ValueChanged<Span> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Future<void> pick(bool start) async {
      final t = await _pickTime(context, start ? span.start : span.end);
      if (t != null) onChanged(start ? _moved(span, start: t) : _moved(span, end: t));
    }

    Widget small(int minutes, bool start) => FriendChunky(
          onTap: () => pick(start),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Center(
            child: Text(_clock(minutes), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontFeatures: friendTabular)),
          ),
        );
    return Row(
      children: [
        Expanded(
          child: compact
              ? small(span.start, true)
              : _TimeTile(
                  label: trx('From', 'ከ'),
                  value: _clock(span.start),
                  icon: Icons.wb_sunny_rounded,
                  color: FriendColors.accent,
                  onTap: () => pick(true),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: compact
              ? small(span.end, false)
              : _TimeTile(
                  label: trx('To', 'እስከ'),
                  value: _clock(span.end),
                  icon: Icons.nights_stay_rounded,
                  color: FriendColors.lavender,
                  onTap: () => pick(false),
                ),
        ),
      ],
    );
  }
}

class _OffRow extends StatelessWidget {
  const _OffRow({required this.icon, required this.color, required this.text, required this.onRemove});

  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: CandyCard(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              FriendIconTile(icon: icon, color: color, size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
              IconButton(
                tooltip: tr('Remove'),
                icon: const Icon(Icons.close_rounded, color: FriendColors.textMuted),
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      );
}

class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      );
}

class _BreakSheet extends StatefulWidget {
  const _BreakSheet({required this.hours});
  final List<Span> hours;

  @override
  State<_BreakSheet> createState() => _BreakSheetState();
}

class _BreakSheetState extends State<_BreakSheet> {
  Span _span = (start: 13 * 60, end: 14 * 60);

  @override
  Widget build(BuildContext context) {
    final inside = widget.hours.any((h) => _span.start < h.end && _span.end > h.start);
    return _SheetBody(
      title: trx('No sessions between', 'ቆይታ የማይኖረው'),
      children: [
        _SpanTiles(span: _span, onChanged: (s) => setState(() => _span = s)),
        const SizedBox(height: 16),
        if (!inside) _sheetError(context, trx('This is outside your working hours already.', 'ይህ ከሥራ ሰዓትዎ ውጭ ነው።')),
        FilledButton(onPressed: inside ? () => Navigator.pop(context, _span) : null, child: Text(tr('Save'))),
      ],
    );
  }
}

class _TimeOffSheet extends StatefulWidget {
  const _TimeOffSheet({required this.dio});
  final Dio dio;

  @override
  State<_TimeOffSheet> createState() => _TimeOffSheetState();
}

class _TimeOffSheetState extends State<_TimeOffSheet> {
  int _mode = 0; // 0: whole days, 1: some hours of one day
  DateTime _from = DateUtils.dateOnly(DateTime.now());
  DateTime _to = DateUtils.dateOnly(DateTime.now());
  Span _span = (start: 13 * 60, end: 15 * 60);
  bool _saving = false;
  String? _error;

  Future<DateTime?> _date(DateTime initial, DateTime first) => showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first,
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );

  Future<void> _pickFrom() async {
    final d = await _date(_from, DateUtils.dateOnly(DateTime.now()));
    if (d == null || !mounted) return;
    setState(() {
      _from = d;
      if (_to.isBefore(d)) _to = d;
    });
  }

  Future<void> _pickTo() async {
    final d = await _date(_to, _from);
    if (d != null && mounted) setState(() => _to = d);
  }

  Future<void> _save() async {
    DateTime at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
    final start = _mode == 0 ? at(_from, 0) : at(_from, _span.start);
    final end = _mode == 0 ? at(_to, 23 * 60 + 59) : at(_from, _span.end);
    if (!end.isAfter(DateTime.now())) {
      return setState(() => _error = trx('That time has already passed.', 'ይህ ሰዓት አልፏል።'));
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.dio.post('/professional/availability/blocks', data: {
        'start_at': start.toUtc().toIso8601String(),
        'end_at': end.toUtc().toIso8601String(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _saveError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget date(String label, DateTime value, VoidCallback onTap) => _TimeTile(
          label: label,
          value: trDate('EEE d MMM', value),
          icon: Icons.event_rounded,
          color: FriendColors.aqua,
          onTap: onTap,
        );
    return _SheetBody(
      title: tr('Add time off'),
      children: [
        FriendSegmented(
          labels: [trx('Whole days', 'ሙሉ ቀናት'), trx('Some hours', 'የተወሰኑ ሰዓታት')],
          index: _mode,
          onChanged: (i) => setState(() => _mode = i),
        ),
        const SizedBox(height: 16),
        if (_mode == 0)
          Row(
            children: [
              Expanded(child: date(trx('From', 'ከ'), _from, _pickFrom)),
              const SizedBox(width: 10),
              Expanded(child: date(trx('To', 'እስከ'), _to, _pickTo)),
            ],
          )
        else ...[
          date(trx('Day', 'ቀን'), _from, _pickFrom),
          const SizedBox(height: 10),
          _SpanTiles(span: _span, onChanged: (s) => setState(() => _span = s)),
        ],
        const SizedBox(height: 16),
        if (_error != null) _sheetError(context, _error!),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? tr('Saving…') : tr('Save'))),
      ],
    );
  }
}

Future<bool> _confirmRemove(BuildContext context, String what) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(trx('Remove this?', 'ይወገድ?')),
        content: Text(what),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48), backgroundColor: FriendColors.error),
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Remove')),
          ),
        ],
      ),
    ) ??
    false;


/// A big tappable time (or date) with a label.
class _TimeTile extends StatelessWidget {
  const _TimeTile({required this.label, required this.value, required this.icon, required this.color, required this.onTap});

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return FriendChunky(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Icon(icon, size: 18, color: color), const SizedBox(width: 6), Text(label, style: theme.labelMedium)]),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: theme.headlineMedium?.copyWith(fontFeatures: friendTabular))),
        ],
      ),
    );
  }
}

String _saveError(Object e) {
  if (e is! DioException) return tr("Couldn't save. Try again.");
  final data = e.response?.data;
  if (data is Map) {
    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty) return first.first.toString();
      return first.toString();
    }
    final message = data['message'];
    if (message != null && message.toString().isNotEmpty) {
      return message.toString();
    }
  }
  if (e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      e.type == DioExceptionType.sendTimeout ||
      e.type == DioExceptionType.connectionError) {
    return tr('Network error — check connection and try again.');
  }
  return tr("Couldn't save. Try again.");
}
