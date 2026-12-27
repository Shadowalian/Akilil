import 'package:friend_user/l10n/tr.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../profile/my_details.dart';

/// Family: your own date of birth (if missing), the children you book and
/// pay for, and invitations to couples / family sessions.
class FamilyScreen extends ConsumerStatefulWidget {
  const FamilyScreen({super.key});

  @override
  ConsumerState<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends ConsumerState<FamilyScreen> {
  List<Map<String, dynamic>> _children = const [];
  List<Map<String, dynamic>> _invites = const [];
  bool _needsDob = false;
  bool _loading = true;
  bool _failed = false;

  Dio get _dio => ref.read(dioProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = await _dio.get<Map<String, dynamic>>('/me');
      final deps = await _dio.get<Map<String, dynamic>>('/dependents');
      final inv = await _dio.get<Map<String, dynamic>>('/appointment-invites');
      if (!mounted) return;
      final meData = (me.data?['data'] as Map?) ?? me.data ?? const {};
      setState(() {
        _needsDob = meData['needs_date_of_birth'] == true;
        _children = ((deps.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _invites = ((inv.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // Never "no children" when we simply could not look.
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(Future<void> Function() action, String ok) async {
    try {
      await action();
      if (!mounted) return;
      _toast(ok);
      await _load();
    } on DioException catch (e) {
      if (mounted) _toast(apiErrorMessage(e.response?.data));
    }
  }

  Future<DateTime?> _pickChildBirthDate(BuildContext context, DateTime? current) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 8),
      firstDate: DateTime(now.year - 18),
      lastDate: now,
      helpText: tr('Date of birth'),
      initialDatePickerMode: DatePickerMode.year,
    );
  }

  Future<void> _removeChild(Map<String, dynamic> child) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(trx('Remove ${child['name']}?', '${child['name']} ይወገድ?')),
        content: Text(trx('You will not be able to book for them any more. You can add them again later.',
            'ከዚህ በኋላ ለእነሱ ቀጠሮ መያዝ አይችሉም። በኋላ እንደገና መጨመር ይችላሉ።')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Remove child'))),
        ],
      ),
    );
    if (sure == true) await _run(() => _dio.delete('/dependents/${child['id']}'), trx('Removed', 'ተወግዷል'));
  }

  Future<void> _addChild() async {
    final name = TextEditingController();
    DateTime? dob;
    var relationship = 'parent';
    var consent = false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Add a child'), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                // The button below waits for a name.
                onChanged: (_) => setSheet(() {}),
                decoration: InputDecoration(labelText: trx("Child's name", 'የልጁ ስም')),
              ),
              SizedBox(height: 10),
              OutlinedButton.icon(
                icon: Icon(Icons.cake_outlined, size: 18),
                label: Text(dob == null ? tr('Date of birth') : trDate('d MMMM yyyy', dob!)),
                onPressed: () async {
                  final d = await _pickChildBirthDate(context, dob);
                  if (d != null) setSheet(() => dob = d);
                },
              ),
              SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: relationship,
                decoration: InputDecoration(labelText: tr('I am their')),
                items: [
                  DropdownMenuItem(value: 'parent', child: Text(tr('Parent'))),
                  DropdownMenuItem(value: 'legal_guardian', child: Text(tr('Legal guardian'))),
                  DropdownMenuItem(value: 'grandparent', child: Text(tr('Grandparent'))),
                  DropdownMenuItem(value: 'other_relative', child: Text(tr('Other relative'))),
                ],
                onChanged: (v) => setSheet(() => relationship = v ?? 'parent'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: consent,
                onChanged: (v) => setSheet(() => consent = v ?? false),
                title: Text(
                  tr('I am this child\'s parent or legal guardian and I consent to them receiving care on Akilil. I will book and pay for their sessions.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              FilledButton(
                onPressed: consent && dob != null && name.text.trim().length >= 2
                    ? () => Navigator.pop(sheet, true)
                    : null,
                child: Text(tr('Add child')),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || dob == null) return;
    await _run(
      () => withBirthDate(context, why: birthDateForMoney, () => _dio.post('/dependents', data: {
        'name': name.text.trim(),
        'date_of_birth': dob!.toIso8601String().substring(0, 10),
        'relationship': relationship,
        'guardian_consent': true,
      })),
      tr('Child added'),
    );
  }

  Future<void> _teenLogin(Map<String, dynamic> child) async {
    final email = TextEditingController();
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(trx('Login for ${child['name']}', 'ለ${child['name']} መግቢያ')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('They can join sessions and message their professional. You still book and pay.')),
            TextField(controller: email, decoration: InputDecoration(labelText: tr('Their email'))),
            TextField(
              controller: pass,
              obscureText: true,
              decoration: InputDecoration(labelText: tr('Password (8+, upper, lower, number)')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Create'))),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      () => _dio.post('/dependents/${child['id']}/teen-login', data: {
        'email': email.text.trim(),
        'password': pass.text,
        'password_confirmation': pass.text,
      }),
      tr('Login created'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FriendPageScaffold(
      eyebrow: tr('Family'),
      title: tr('People you care for'),
      subtitle: tr('Book and pay for your children, and join sessions you are invited to.'),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(40),
              child: FriendLoader(),
            )
          : _failed
          ? FriendEmptyState(
              icon: Icons.cloud_off_outlined,
              title: trx("Couldn't load your family", 'ቤተሰብዎን መጫን አልተቻለም'),
              message: tr('Check your connection and try again.'),
              ctaLabel: tr('Try again'),
              onCta: () {
                setState(() => _loading = true);
                _load();
              },
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_needsDob)
                  CandyCard(
                    
                    onTap: () async {
                      await context.push('/my-details');
                      if (mounted) _load();
                    },
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.cake_outlined),
                      title: Text(tr('Add your date of birth')),
                      subtitle: Text(tr('Needed before you can book or pay.')),
                    ),
                  ),
                for (final i in _invites)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: CandyCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            trx(
                              '${i['invited_by']} invited you to a ${i['care_format'] == 'couples' ? 'couples' : 'family'} session',
                              '${i['invited_by']} ወደ ${i['care_format'] == 'couples' ? 'የጥንዶች' : 'የቤተሰብ'} ቆይታ ጋብዘውዎታል',
                            ),
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(trx('with ${i['professional']}', 'ከ${i['professional']} ጋር'), style: theme.textTheme.bodySmall),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              FilledButton(
                                onPressed: () => _run(
                                  () => _dio.post('/appointment-invites/accept', data: {'invite_id': i['id']}),
                                  tr('Added to your sessions'),
                                ),
                                child: Text(tr('Accept')),
                              ),
                              TextButton(
                                onPressed: () => _run(
                                  () => _dio.post('/appointment-invites/decline', data: {'invite_id': i['id']}),
                                  tr('Declined'),
                                ),
                                child: Text(tr('Decline')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(tr('My children'), style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (_children.isEmpty)
                  Text(
                    tr('Children under 18 cannot have their own account. Add them here and you can book sessions with professionals who work with their age group.'),
                    style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
                  ),
                for (final c in _children)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.child_care_rounded)),
                      title: Text('${c['name']} · ${c['age']}'),
                      subtitle: Text(c['has_teen_login'] == true ? trx('Has their own login', 'የራሳቸው መግቢያ አላቸው') : tr('Joins with you')),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'login') _teenLogin(c);
                          if (v == 'revoke') {
                            _run(() => _dio.delete('/dependents/${c['id']}/teen-login'), trx('Login removed', 'መግቢያው ተወግዷል'));
                          }
                          if (v == 'remove') _removeChild(c);
                        },
                        itemBuilder: (_) => [
                          if (c['can_have_teen_login'] == true && c['has_teen_login'] != true)
                            PopupMenuItem(value: 'login', child: Text(tr('Create their own login'))),
                          if (c['has_teen_login'] == true)
                            PopupMenuItem(value: 'revoke', child: Text(tr('Remove their login'))),
                          PopupMenuItem(value: 'remove', child: Text(tr('Remove child'))),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                FriendGlowButton(label: tr('Add a child'), icon: Icons.add_rounded, onPressed: _addChild, expanded: true),
              ],
            ),
    );
  }
}
