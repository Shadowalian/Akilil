import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_user/l10n/tr.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_fields.dart';

String _isoDay(DateTime d) => d.toIso8601String().substring(0, 10);

Future<DateTime?> _pickBirthDate(BuildContext context, DateTime? current) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: current ?? DateTime(now.year - 25),
    firstDate: DateTime(1900),
    lastDate: now,
    helpText: tr('Your date of birth'),
    // Nobody wants to page back 25 years, month by month.
    initialDatePickerMode: DatePickerMode.year,
    initialEntryMode: DatePickerEntryMode.calendarOnly,
  );
}

/// Runs [request]. If all that is missing is a date of birth, asks for it on
/// the spot, says [why], and then finishes what the person asked for.
Future<T> withBirthDate<T>(BuildContext context, Future<T> Function() request, {required String why}) async {
  try {
    return await request();
  } on DioException catch (e) {
    final data = e.response?.data;
    if (data is! Map || data['code'] != 'date_of_birth_required' || !context.mounted) rethrow;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _BirthDateSheet(why: why),
    );
    if (saved != true) rethrow;
    return request();
  }
}

String get birthDateForMoney => trx(
      'Only adults can book and pay on Akilil, so we need your date of birth once.',
      'በአኪሊል ቀጠሮ መያዝ እና መክፈል የሚችሉት አዋቂዎች ብቻ ስለሆኑ የትውልድ ቀንዎን አንድ ጊዜ ያስፈልገናል።',
    );

String get birthDateForGroups => trx(
      'Groups have an age limit, so we need your date of birth once.',
      'ቡድኖች የዕድሜ ገደብ ስላላቸው የትውልድ ቀንዎን አንድ ጊዜ ያስፈልገናል።',
    );

class _BirthDateSheet extends ConsumerStatefulWidget {
  const _BirthDateSheet({required this.why});
  final String why;

  @override
  ConsumerState<_BirthDateSheet> createState() => _BirthDateSheetState();
}

class _BirthDateSheetState extends ConsumerState<_BirthDateSheet> {
  DateTime? _dob;
  String? _error;
  bool _busy = false;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).put('/me', data: {'date_of_birth': _isoDay(_dob!)});
      ref.read(authControllerProvider).refreshUser().ignore();
      if (mounted) Navigator.pop(context, true);
    } on DioException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = apiErrorMessage(e.response?.data, trx("Couldn't save. Try again.", 'ማስቀመጥ አልተቻለም። እንደገና ይሞክሩ።'));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(trx('When were you born?', 'መቼ ተወለዱ?'), style: theme.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(widget.why, style: theme.textTheme.bodyMedium?.copyWith(color: FriendColors.textSecondary)),
            const SizedBox(height: 20),
            AuthPickerField(
              label: tr('Date of birth'),
              value: _dob == null ? null : trDate('d MMMM yyyy', _dob!),
              placeholder: trx('Tap to choose', 'ለመምረጥ ይንኩ'),
              helper: trx('We ask only once. Nobody else sees it.', 'የምንጠይቀው አንድ ጊዜ ብቻ ነው። ሌላ ማንም አያየውም።'),
              onTap: () async {
                final picked = await _pickBirthDate(context, _dob);
                if (picked != null && mounted) setState(() => _dob = picked);
              },
            ),
            if (_error != null) ...[const SizedBox(height: 14), AuthError(message: _error!)],
            const SizedBox(height: 20),
            FriendGlowButton(
              label: trx('Save and continue', 'አስቀምጥና ቀጥል'),
              expanded: true,
              onPressed: _dob == null || _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

/// The person's own details: name, phone, gender and date of birth.
class MyDetailsScreen extends ConsumerStatefulWidget {
  const MyDetailsScreen({super.key});

  @override
  ConsumerState<MyDetailsScreen> createState() => _MyDetailsScreenState();
}

class _MyDetailsScreenState extends ConsumerState<MyDetailsScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _gender;
  DateTime? _dob;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final me = ref.read(currentUserProvider);
    _name.text = me?.name ?? '';
    _phone.text = me?.phone ?? '';
    _gender = me?.gender;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).put('/me', data: {
        'name': _name.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'gender': _gender,
        if (_dob != null) 'date_of_birth': _isoDay(_dob!),
      });
      await ref.read(authControllerProvider).refreshUser();
      if (!mounted) return;
      setState(() => _dob = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Saved'))));
    } on DioException catch (e) {
      if (mounted) {
        setState(() => _error = apiErrorMessage(e.response?.data, trx("Couldn't save. Try again.", 'ማስቀመጥ አልተቻለም። እንደገና ይሞክሩ።')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final known = me?.dateOfBirth;
    final day = _dob ?? known;
    return FriendPageScaffold(
      eyebrow: tr('Account'),
      title: trx('My details', 'የእኔ መረጃ'),
      subtitle: trx('Only you and the professionals you book can see your name. The rest stays with us.',
          'ስምዎን የሚያዩት እርስዎ እና ቀጠሮ የያዙላቸው ባለሙያዎች ብቻ ናቸው። ሌላው በእኛ ዘንድ ይቆያል።'),
      body: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthField(
              label: tr('Full name'),
              controller: _name,
              textInputAction: TextInputAction.next,
              validator: (v) => (v ?? '').trim().length < 2 ? trx('Enter your name.', 'ስምዎን ያስገቡ።') : null,
            ),
            const SizedBox(height: 18),
            AuthPickerField(
              label: tr('Date of birth'),
              value: day == null ? null : trDate('d MMMM yyyy', day),
              placeholder: trx('Tap to add', 'ለመጨመር ይንኩ'),
              icon: known == null ? Icons.calendar_today_outlined : Icons.lock_outline_rounded,
              helper: known == null
                  ? trx('Needed to book sessions and to join broadcasts and groups. You can set it once.',
                      'ቀጠሮ ለመያዝ እና ቀጥታ ስርጭቶችንና ቡድኖችን ለመቀላቀል ያስፈልጋል። አንድ ጊዜ ብቻ ነው የሚያስገቡት።')
                  : trx('Set once, because it decides what you can join. Our team can correct a mistake.',
                      'መቀላቀል የሚችሉትን ስለሚወስን አንድ ጊዜ ብቻ ይገባል። ስህተት ካለ ቡድናችን ያስተካክላል።'),
              onTap: known != null
                  ? null
                  : () async {
                      final picked = await _pickBirthDate(context, _dob);
                      if (picked != null && mounted) setState(() => _dob = picked);
                    },
            ),
            const SizedBox(height: 18),
            AuthField(
              label: tr('Phone number'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              hint: '09…',
            ),
            const SizedBox(height: 18),
            AuthLabel(trx('Gender', 'ጾታ')),
            DropdownButtonFormField<String>(
              initialValue: _gender,
              isExpanded: true,
              hint: Text(trx('Choose', 'ይምረጡ')),
              items: [
                DropdownMenuItem(value: 'female', child: Text(trx('Female', 'ሴት'))),
                DropdownMenuItem(value: 'male', child: Text(trx('Male', 'ወንድ'))),
                DropdownMenuItem(value: 'non_binary', child: Text(trx('Another gender', 'ሌላ'))),
                DropdownMenuItem(value: 'prefer_not_to_say', child: Text(trx('Prefer not to say', 'መናገር አልፈልግም'))),
              ],
              onChanged: (v) => setState(() => _gender = v),
            ),
            const SizedBox(height: 18),
            AuthLabel(tr('Email')),
            InputDecorator(
              decoration: InputDecoration(suffixIcon: const Icon(Icons.lock_outline_rounded, size: 20), helperText: trx('You sign in with this.', 'የሚገቡት በዚህ ነው።')),
              child: Text(me?.email ?? '', style: Theme.of(context).textTheme.bodyLarge),
            ),
            if (_error != null) ...[const SizedBox(height: 16), AuthError(message: _error!)],
            const SizedBox(height: 26),
            FriendGlowButton(label: trx('Save', 'አስቀምጥ'), expanded: true, onPressed: _busy ? null : _save),
          ],
        ),
      ),
    );
  }
}
