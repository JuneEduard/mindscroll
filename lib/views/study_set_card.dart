import 'package:flutter/material.dart';

import '../models/mastery.dart';
import '../models/questions.dart';
import '../theme/mindscroll_theme.dart';

/// Actions offered by the card's overflow menu (Sprint 2 edit/delete).
enum StudySetAction { rename, editQuestions, delete }

/// Study set tile shared by the dashboard and the folder detail screen.
class StudySetCard extends StatelessWidget {
  const StudySetCard({
    super.key,
    required this.studySet,
    required this.onStart,
    this.onAction,
    this.mastery,
  });

  final StudySet studySet;
  final VoidCallback onStart;

  /// 0.0–1.0 persisted set mastery; null means no question was attempted yet.
  final double? mastery;

  /// Overflow-menu callback; when null the menu button is hidden.
  final ValueChanged<StudySetAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isAi = studySet.source != StudySetSource.manual;
    final badge = masteryBadgeFor(mastery);
    final badgeColors = switch (badge) {
      MasteryBadge.novice => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      MasteryBadge.intermediate => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      MasteryBadge.advanced => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      MasteryBadge.expert => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
    };

    return Container(
      constraints: const BoxConstraints(minHeight: 132),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  studySet.title,
                  style: inter(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    // AI badge: primaryContainer/onPrimaryContainer;
                    // manual badge: surfaceContainerHigh/onSurfaceVariant.
                    color: isAi
                        ? colors.primaryContainer
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    studySet.source.label,
                    style: inter(
                      color: isAi
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                      fontSize: 11,
                      height: 14 / 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${studySet.questions.length} Questions',
                  style: inter(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.5,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  studySet.lastReviewed,
                  style: inter(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      'Mastery',
                      style: inter(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColors.$1,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        badge.label,
                        style: inter(
                          color: badgeColors.$2,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: mastery ?? 0,
                    minHeight: 4,
                    backgroundColor: colors.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      mastery != null && mastery! >= 0.75
                          ? const Color(0xFF4CAF50)
                          : colors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 78,
                height: 36,
                // primary/onPrimary from the ColorScheme (onPrimary text).
                child: FilledButton(
                  onPressed: onStart,
                  style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                  child: Text(
                    '▶ Start',
                    style: inter(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (onAction != null)
                PopupMenuButton<StudySetAction>(
                  tooltip: 'Study set options',
                  icon: Icon(
                    Icons.more_vert,
                    color: colors.onSurfaceVariant,
                    size: 20,
                  ),
                  onSelected: onAction,
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: StudySetAction.rename,
                      child: Text('Rename'),
                    ),
                    PopupMenuItem(
                      value: StudySetAction.editQuestions,
                      child: Text('Edit questions'),
                    ),
                    PopupMenuItem(
                      value: StudySetAction.delete,
                      child: Text('Delete'),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
