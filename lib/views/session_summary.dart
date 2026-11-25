import 'package:flutter/material.dart';

import '../controllers/quiz_controller.dart';
import '../theme/mindscroll_theme.dart';
import 'math_text.dart';

/// Session end screen — the extra last page of the reel's PageView, reached
/// by swiping up on the final question. Metrics are session-only (score,
/// answered count, time); attempt history is deferred to Sprint 4.
class SessionSummary extends StatelessWidget {
  const SessionSummary({
    super.key,
    required this.controller,
    required this.onRestart,
    required this.onReviewQuestion,
    required this.onClose,
  });

  final QuizController controller;
  final VoidCallback onRestart;

  /// Jump the feed back to a missed question's page.
  final ValueChanged<int> onReviewQuestion;
  final VoidCallback onClose;

  static String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = controller.questionCount;
    final correct = controller.correctCount;
    final answered = controller.answeredCount;
    final missed = controller.missedIndices;
    final elapsed = controller.elapsed;
    final avgSeconds = answered == 0 ? 0 : elapsed.inSeconds ~/ answered;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.emoji_events_rounded, size: 48, color: colors.primary),
            const SizedBox(height: 12),
            Text(
              'Set complete!',
              textAlign: TextAlign.center,
              style: inter(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 24),
            // ---- Score ring ----
            Center(
              child: SizedBox(
                width: 140,
                height: 140,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: total == 0 ? 0 : correct / total,
                        strokeWidth: 10,
                        strokeCap: StrokeCap.round,
                        backgroundColor: colors.surfaceContainerHighest,
                        // Pedagogical green — matches the correct-answer
                        // accent used across the reel.
                        valueColor: const AlwaysStoppedAnimation(
                          Color(0xFF4CAF50),
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$correct / $total',
                          style: inter(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'correct',
                          style: inter(
                            color: colors.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            // ---- Metric tiles ----
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Answered',
                    value: '$answered/$total',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricTile(
                    label: 'Time',
                    value: _formatDuration(elapsed),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricTile(
                    label: 'Avg / question',
                    value: '${avgSeconds}s',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            // ---- Review missed / skipped questions ----
            if (missed.isEmpty)
              Text(
                'Perfect score — nothing to review.',
                textAlign: TextAlign.center,
                style: inter(color: colors.onSurfaceVariant, fontSize: 13),
              )
            else ...[
              Text(
                'Review missed questions',
                style: inter(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              for (final index in missed) ...[
                _MissedQuestionTile(
                  number: index + 1,
                  prompt: controller.questionAt(index).prompt,
                  skipped: controller.results[index] == null,
                  onTap: () => onReviewQuestion(index),
                ),
                const SizedBox(height: 8),
              ],
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onClose,
              child: const Text('Back to dashboard'),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: onRestart, child: const Text('Restart set')),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: inter(fontSize: 18, fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: inter(color: colors.onSurfaceVariant, fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _MissedQuestionTile extends StatelessWidget {
  const _MissedQuestionTile({
    required this.number,
    required this.prompt,
    required this.skipped,
    required this.onTap,
  });

  final int number;
  final String prompt;
  final bool skipped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Q$number · ${skipped ? 'Skipped' : 'Incorrect'}',
                      style: inter(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    MathText(
                      prompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: inter(fontSize: 13, height: 1.4),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
