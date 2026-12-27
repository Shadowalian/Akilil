import 'package:friend_user/l10n/tr.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:core/core.dart';

/// Interactive Box Breathing Exercise (4s Inhale, 4s Hold, 4s Exhale, 4s Hold)
/// The sun over the lake rises as you breathe in and sets as you breathe out,
/// and every full cycle lights a lantern.
class BoxBreathingDialog extends StatefulWidget {
  const BoxBreathingDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (_) => const BoxBreathingDialog(),
    );
  }

  @override
  State<BoxBreathingDialog> createState() => _BoxBreathingDialogState();
}

class _BoxBreathingDialogState extends State<BoxBreathingDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  int _cycleCount = 0;
  String _phaseLabel = 'Inhale';
  String _phaseHint = tr('Breathe in slowly through the nose');
  Timer? _tickTimer;
  int _secondsInPhase = 4;

  @override
  void initState() {
    super.initState();
    // 16 seconds total box cycle (4s * 4 phases)
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..addListener(_onTick);

    _controller.repeat();
    _startSecondTimer();
  }

  void _startSecondTimer() {
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_secondsInPhase > 1) {
          _secondsInPhase--;
        } else {
          _secondsInPhase = 4;
        }
      });
    });
  }

  void _onTick() {
    final val = _controller.value;
    String newPhase;
    String newHint;

    if (val < 0.25) {
      newPhase = 'Inhale';
      newHint = tr('Fill your lungs with cool, gentle air');
    } else if (val < 0.50) {
      newPhase = 'Hold';
      newHint = tr('Rest in stillness. Keep shoulders soft');
    } else if (val < 0.75) {
      newPhase = 'Exhale';
      newHint = tr('Release slowly through parted lips');
    } else {
      newPhase = 'Hold';
      newHint = tr('Wait peacefully for the natural breath');
    }

    if (newPhase != _phaseLabel) {
      setState(() {
        _phaseLabel = newPhase;
        _phaseHint = newHint;
        _secondsInPhase = 4;
        if (newPhase == 'Inhale') {
          _cycleCount++;
        }
      });
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// 0 with empty lungs, 1 with full ones.
  late final Animation<double> _breath = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 1),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 1),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 1),
  ]).animate(_controller);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Material(
      color: FriendColors.background,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  // The sun, or the moon, is the pacer.
                  Positioned.fill(child: QuietCity(breath: _breath, lanterns: _cycleCount, calm: 100)),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('Box Breathing'), style: theme.titleLarge?.copyWith(color: Colors.white)),
                                  Text(tr('Slows your heart and calms your body'), style: theme.bodySmall?.copyWith(color: Colors.white)),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const WovenBand(),
            SafeArea(
              top: false,
              child: FriendContentWidth(
                maxWidth: 440,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(_phaseName, textAlign: TextAlign.center, style: theme.displayMedium),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _phaseHint,
                        textAlign: TextAlign.center,
                        style: theme.bodyMedium?.copyWith(color: FriendColors.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      // One bead for each second of the phase.
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < 4; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              width: 14,
                              height: 14,
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i <= 4 - _secondsInPhase ? FriendColors.accent : FriendColors.surfaceContainerHigh,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        trx('Completed cycles: $_cycleCount', 'የተጠናቀቁ ዙሮች፦ $_cycleCount'),
                        textAlign: TextAlign.center,
                        style: theme.labelMedium?.copyWith(color: FriendColors.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      FriendGlowButton(
                        label: tr('Done Breathing'),
                        expanded: true,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _phaseName => switch (_phaseLabel) {
        'Inhale' => trx('Breathe in', 'ወደ ውስጥ ይተንፍሱ'),
        'Exhale' => trx('Breathe out', 'ወደ ውጭ ይተንፍሱ'),
        _ => trx('Hold', 'ይያዙ'),
      };
}
