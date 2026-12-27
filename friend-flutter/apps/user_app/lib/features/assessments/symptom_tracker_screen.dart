import 'dart:async';

import 'package:friend_user/l10n/tr.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../crisis/help_request.dart';
import '../core_data/seed_data.dart';
import 'screenings.dart';

class SymptomTrackerScreen extends ConsumerStatefulWidget {
  const SymptomTrackerScreen({super.key});

  @override
  ConsumerState<SymptomTrackerScreen> createState() => _SymptomTrackerScreenState();
}

class _SymptomTrackerScreenState extends ConsumerState<SymptomTrackerScreen> {
  bool _teamAlerted = false;
  String _activeAssessment = 'gad7';
  // Nothing is pre-answered: a screener only means something if you fill it in.
  final Map<int, int> _gad7Answers = {};
  final Map<int, int> _phq9Answers = {};
  bool _busy = false;

  /// Names this attempt, so a retry is not saved twice.
  String _attempt = newMessageId();

  static List<String> get _scaleLabels => [
    tr('Not at all (0)'),
    tr('Several days (1)'),
    tr('More than half the days (2)'),
    tr('Nearly every day (3)'),
  ];

  int _calculateScore(Map<int, int> answers) {
    return answers.values.fold(0, (sum, val) => sum + val);
  }

  static String _severity(String type, int score) => switch (score) {
        <= 4 => 'minimal',
        <= 9 => 'mild',
        <= 14 => 'moderate',
        <= 19 when type == 'phq9' => 'moderately_severe',
        _ => 'severe',
      };

  /// Keeps the result, then clears the form so the test can be taken again.
  Future<void> _save({required int score, required Map<int, int> answers, required bool selfHarm}) async {
    final type = _activeAssessment;
    final other = type == 'gad7' ? 'phq9' : 'gad7';
    setState(() => _busy = true);
    var saved = false;
    try {
      await ref.read(dioProvider).post('/screenings', data: {
        'type': type,
        'answers': [for (var i = 0; i < answers.length; i++) answers[i]],
        'client_uuid': _attempt,
      });
      saved = true;
    } on DioException {
      // Told below; the answers stay on the page.
    }
    // A self-harm answer is never just stored: the safety team is told, even
    // when the result itself could not be saved.
    if (selfHarm && !_teamAlerted) {
      final ok = await sendHelpRequest(ref, reason: 'screener_self_harm');
      if (mounted) setState(() => _teamAlerted = ok);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(trx("Couldn't save your result. Your answers are still here, try again.",
            'ውጤትዎን ማስቀመጥ አልተቻለም። መልሶችዎ አሁንም እዚህ አሉ፣ እንደገና ይሞክሩ።')),
      ));
      return;
    }
    ref.invalidate(screeningsProvider);
    final (title, advice, _) = screeningMeaning(type, _severity(type, score));
    final next = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text([
          // Someone who thinks of hurting themselves is told about help
          // first, not about exercise.
          if (selfHarm)
            _teamAlerted
                ? trx('Thank you for being honest. Our safety team has been told and will contact you. If you are in danger now, call the emergency numbers.',
                    'በግልጽ ስለመለሱ እናመሰግናለን። የደህንነት ቡድናችን ተነግሮታል፣ ያገኝዎታል። አሁን አደጋ ላይ ከሆኑ የአደጋ ጊዜ ቁጥሮችን ይደውሉ።')
                : trx('Thank you for being honest. We could not reach our safety team, so please call the emergency numbers now or talk to someone you trust.',
                    'በግልጽ ስለመለሱ እናመሰግናለን። የደህንነት ቡድናችንን ማግኘት አልቻልንም፣ እባክዎ አሁን የአደጋ ጊዜ ቁጥሮችን ይደውሉ ወይም የሚያምኑትን ሰው ያነጋግሩ።'),
          trx('Your score is $score.', 'ውጤትዎ $score ነው።') + (selfHarm ? '' : ' $advice'),
          trx('It is saved with today\'s date. Take the test again whenever you like, every day if you want.',
              'ከዛሬው ቀን ጋር ተቀምጧል። በፈለጉት ጊዜ፣ ከፈለጉ በየቀኑ፣ እንደገና መውሰድ ይችላሉ።'),
        ].join('\n\n')),
        actions: [
          if (selfHarm)
            TextButton(
              onPressed: () => Navigator.pop(d, 'crisis'),
              child: Text(tr('Emergency numbers'), style: const TextStyle(color: FriendColors.error)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(d, 'other'),
            child: Text(other == 'gad7' ? trx('Anxiety test next', 'ቀጥሎ የጭንቀት ፈተና') : trx('Depression test next', 'ቀጥሎ የድብርት ፈተና')),
          ),
          TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Done'))),
        ],
      ),
    );
    if (!mounted) return;
    setState(() {
      answers.clear();
      _attempt = newMessageId();
      _teamAlerted = false;
      if (next == 'other') _activeAssessment = other;
    });
    if (next == 'crisis') unawaited(context.push('/crisis'));
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final meta = SeedData.assessments[_activeAssessment] as Map<String, dynamic>;
    final questions = (meta['questions'] as List).cast<String>().map(tr).toList();
    final answers = _activeAssessment == 'gad7' ? _gad7Answers : _phq9Answers;
    final score = _calculateScore(answers);
    final complete = answers.length == questions.length;
    final (severityTitle, severityDesc, severityColor) = complete
        ? screeningMeaning(_activeAssessment, _severity(_activeAssessment, score))
        : (trx('${answers.length} of ${questions.length} answered', 'ከ${questions.length} ጥያቄዎች ${answers.length} ተመልሰዋል'), tr('Answer every question to see your result.'), FriendColors.textMuted);
    // PHQ-9 item 9 asks about self-harm. Any answer above "not at all"
    // means we stop and offer help, whatever the total score.
    final selfHarmFlag = _activeAssessment == 'phq9' && (answers[8] ?? 0) > 0;

    return FriendPageScaffold(
      eyebrow: tr('Check-ins'),
      title: tr('How have you been?'),
      subtitle:
          tr('Two short, widely used questionnaires (GAD-7 and PHQ-9) to track anxiety and low mood over time.'),
      showBack: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreeningResultsCard(),
          const SizedBox(height: 24),
          FriendSectionLabel(trx('Take a test', 'ፈተና ይውሰዱ')),
          // Selector between GAD-7 and PHQ-9
          Row(
            children: [
              Expanded(
                child: _TabButton(
                  title: screeningName('gad7'),
                  isSelected: _activeAssessment == 'gad7',
                  onTap: () => setState(() => _activeAssessment = 'gad7'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TabButton(
                  title: screeningName('phq9'),
                  isSelected: _activeAssessment == 'phq9',
                  onTap: () => setState(() => _activeAssessment = 'phq9'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          if (selfHarmFlag) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: FriendColors.errorContainer,
                borderRadius: BorderRadius.circular(FriendRadii.card),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trx("Thank you for being honest. You don't have to carry this alone.", 'ስለ ሐቀኝነትዎ እናመሰግናለን። ይህን ብቻዎን መሸከም የለብዎትም።'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: FriendColors.onErrorContainer),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('If you might act on these thoughts, call 907 for an ambulance now, or go to the nearest hospital. '
                    'Otherwise, please talk to someone today. When you save this check-in, our safety team is told so someone can check on you.'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FriendColors.onErrorContainer),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => showHelpRequestSheet(context, ref, reason: 'screener_self_harm'),
                        style: FilledButton.styleFrom(backgroundColor: FriendColors.error),
                        icon: const Icon(Icons.support_agent_rounded),
                        label: Text(tr('Ask our team to call me')),
                      ),
                      OutlinedButton(
                        onPressed: () => context.push('/crisis'),
                        child: Text(tr('Emergency numbers')),
                      ),
                    ],
                  ),
                  if (_teamAlerted) ...[
                    const SizedBox(height: 10),
                    Text(
                      tr('Our safety team has been told and will contact you.'),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: FriendColors.onErrorContainer),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Score Summary Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: FriendColors.surface,
              borderRadius: BorderRadius.circular(FriendRadii.card),
              border: Border.all(color: severityColor.withValues(alpha: 0.4), width: 1.5),
              boxShadow: FriendElevation.card,
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: severityColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      complete ? '$score' : '–',
                      style: Theme.of(context).textTheme.headlineLarge?.copyWith(color: severityColor),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        severityTitle,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: FriendColors.textPrimary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        severityDesc,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: FriendColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          Text(
            tr(meta['subtitle'] as String? ?? ''),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: FriendColors.textSecondary),
          ),
          const SizedBox(height: 14),

          // Questionnaire List
          for (var i = 0; i < questions.length; i++) ...[
            CandyCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}. ${questions[i]}',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(color: FriendColors.textPrimary),
                  ),
                  const SizedBox(height: 12),
                  for (var val = 0; val < _scaleLabels.length; val++) ...[
                    InkWell(
                      onTap: () => setState(() => answers[i] = val),
                      borderRadius: BorderRadius.circular(FriendRadii.small),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Row(
                          children: [
                            Radio<int>(
                              value: val,
                              groupValue: answers[i],
                              activeColor: FriendColors.primary,
                              onChanged: (newVal) {
                                if (newVal != null) {
                                  setState(() => answers[i] = newVal);
                                }
                              },
                            ),
                            Expanded(
                              child: Text(
                                _scaleLabels[val],
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: answers[i] == val
                                      ? FriendColors.primaryDeep
                                      : FriendColors.textPrimary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 20),

          FriendGlowButton(
            label: complete
                ? tr('Save result')
                : trx('${questions.length - answers.length} questions left', '${questions.length - answers.length} ጥያቄዎች ይቀራሉ'),
            icon: complete ? Icons.check_circle_rounded : null,
            expanded: true,
            onPressed: !complete || _busy ? null : () => _save(score: score, answers: answers, selfHarm: selfHarmFlag),
          ),
          const SizedBox(height: 8),
          Text(
            tr('This is a screening tool, not a diagnosis.'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: FriendColors.textMuted),
          ),
          const SizedBox(height: 36),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.title,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? FriendColors.primary : FriendColors.surface,
      borderRadius: BorderRadius.circular(FriendRadii.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(FriendRadii.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(FriendRadii.pill),
            border: Border.all(
              color: isSelected ? FriendColors.primary : FriendColors.border,
            ),
          ),
          child: Center(
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: isSelected ? Colors.white : FriendColors.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}
