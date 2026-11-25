import 'package:flutter/material.dart';

import '../controllers/streak_controller.dart';
import '../theme/mindscroll_theme.dart';

/// Bottom sheet opened from the dashboard streak pill.
class StreakDetailsSheet extends StatelessWidget {
  const StreakDetailsSheet({super.key, required this.streak});

  final StreakController streak;

  static Future<void> show(BuildContext context, StreakController streak) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => StreakDetailsSheet(streak: streak),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final streakColors = mindScrollColors(context);
    return SafeArea(
      child: ListenableBuilder(
        listenable: streak,
        builder: (context, _) {
          final current = streak.currentStreak;
          final longest = streak.longestStreak;
          final studiedToday = streak.studiedToday;
          final longestLabel = longest == 1 ? '1 day' : '$longest days';
          // Scrollable so large text scales never overflow the sheet's
          // default max height.
          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Your streak',
                    style: inter(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 20),
                  if (current > 0) ...[
                    Text(
                      '$current',
                      style: inter(
                        fontSize: 44,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: streakColors.onStreakContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'day streak',
                      style: inter(
                        fontSize: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ] else
                    Text(
                      'No active streak yet',
                      style: inter(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Icon(
                        studiedToday
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 20,
                        color: studiedToday
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          studiedToday
                              ? 'Studied today'
                              : 'Not studied yet today',
                          style: inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!studiedToday) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Finish a quiz set to count today.',
                      style: inter(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Longest streak',
                          style: inter(
                            fontSize: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        longestLabel,
                        style: inter(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'A day counts when you finish a quiz session. Consecutive '
                    'days grow your streak; a missed day resets it.',
                    style: inter(
                      fontSize: 12,
                      height: 1.4,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Got it'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
