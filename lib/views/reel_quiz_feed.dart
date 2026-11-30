import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/quiz_controller.dart';
import '../models/questions.dart';
import '../services/feedback_sounds.dart';
import 'math_text.dart';
import 'session_summary.dart';

/// Full-screen vertical snap-scrolling quiz reel.
///
/// 60-FPS notes:
/// - `PageView.builder` lazily builds only the visible card (+1 buffer).
/// - All per-card widgets are `const` where possible; color changes are
///   cheap `AnimatedBuilder` rebuilds with no layout passes.
/// - The explanation overlay is `IgnorePointer`, so vertical swipe gestures
///   pass straight through to the PageView even while it is visible.
class ReelQuizFeed extends StatefulWidget {
  final StudySet studySet;

  /// Fired once when the user reaches the session summary page — the
  /// callers use it to mark the set as reviewed in the library.
  final VoidCallback? onCompleted;

  /// Production passes the asset-backed player; tests default to silence.
  final FeedbackSounds feedbackSounds;

  /// Called exactly once per accepted answer. The dashboard uses it to persist
  /// mastery stats without putting repository code in the controller.
  final void Function(Question question, bool correct)? onAnswered;

  const ReelQuizFeed({
    super.key,
    required this.studySet,
    this.onCompleted,
    this.feedbackSounds = const SilentFeedbackSounds(),
    this.onAnswered,
  });

  @override
  State<ReelQuizFeed> createState() => _ReelQuizFeedState();
}

class _ReelQuizFeedState extends State<ReelQuizFeed> {
  late final QuizController _controller;
  late final PageController _pageController;
  bool _completionRecorded = false;

  @override
  void initState() {
    super.initState();
    _controller = QuizController(studySet: widget.studySet);
    _pageController = PageController();
    unawaited(widget.feedbackSounds.prepare());
  }

  @override
  void dispose() {
    _pageController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    _controller.onPageChanged(index);
    if (index == _controller.questionCount && !_completionRecorded) {
      _completionRecorded = true;
      widget.onCompleted?.call();
    }
  }

  void _restartSession() {
    setState(() => _completionRecorded = false);
    _controller.restartSession();
    _pageController.jumpToPage(0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.studySet.title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical, // TikTok-style vertical reel
        // Page changes only update the current index; each card owns its
        // answer. Reaching the summary records the session completion once.
        onPageChanged: _onPageChanged,
        // One extra page after the last question: the session summary.
        itemCount: _controller.questionCount + 1,
        itemBuilder: (context, index) {
          if (index == _controller.questionCount) {
            return SessionSummary(
              controller: _controller,
              onRestart: _restartSession,
              onReviewQuestion: (i) => _pageController.jumpToPage(i),
              onClose: () => Navigator.of(context).pop(),
            );
          }
          return _QuizCard(
            key: ValueKey('quiz-card-$index'),
            controller: _controller,
            feedbackSounds: widget.feedbackSounds,
            onAnswered: widget.onAnswered,
            pageIndex: index,
            isLast: index == _controller.questionCount - 1,
          );
        },
      ),
    );
  }
}

/// One full-screen quiz card in the reel.
class _QuizCard extends StatelessWidget {
  final QuizController controller;
  final FeedbackSounds feedbackSounds;
  final void Function(Question question, bool correct)? onAnswered;
  final int pageIndex;
  final bool isLast;

  const _QuizCard({
    super.key,
    required this.controller,
    required this.feedbackSounds,
    this.onAnswered,
    required this.pageIndex,
    required this.isLast,
  });

  static const _letters = ['A', 'B', 'C', 'D'];

  static const _correctBg = Color(0xFF1B3E2B);
  static const _correctBorder = Color(0xFF4CAF50);
  static const _wrongBg = Color(0xFF3E1B1B);
  static const _wrongBorder = Color(0xFFEF5350);

  Question get _question => controller.questionAt(pageIndex);

  /// Sub-50 ms selection path: one guarded state update, then non-blocking
  /// haptic/sound feedback. Re-taps after the lock are dropped instantly.
  void _onOptionTap(int optionIndex) {
    final producedCorrectAnswer = optionIndex == _question.correctIndex;
    final accepted = controller.selectAnswer(pageIndex, optionIndex);
    if (!accepted) return; // locked page: no haptic, no sound
    onAnswered?.call(_question, producedCorrectAnswer);
    HapticFeedback.mediumImpact();
    unawaited(
      producedCorrectAnswer
          ? feedbackSounds.playCorrect()
          : feedbackSounds.playWrong(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final question = _question;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        // Read this card's own answer. During a swipe the PageView builds the
        // incoming card before onPageChanged fires, so controller-wide state
        // would briefly leak the outgoing card's explanation into this one.
        final answered = controller.isAnswered(pageIndex);
        final selected = controller.selectedAnswerFor(pageIndex);
        final colors = Theme.of(context).colorScheme;

        return Stack(
          children: [
            // ---- Main quiz content ----
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProgressHeader(
                      current: pageIndex + 1,
                      total: controller.questionCount,
                    ),
                    const SizedBox(height: 20),
                    _CategoryChip(label: question.category),
                    const SizedBox(height: 20),
                    MathText(
                      question.prompt,
                      style: const TextStyle(
                        fontSize: 22,
                        height: 1.3,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 24),
                    // ---- Options ----
                    ...List<Widget>.generate(question.options.length, (i) {
                      final isCorrect = i == question.correctIndex;
                      final isPicked = selected == i;

                      Color bg = colors.surfaceContainer;
                      Color border = colors.outlineVariant;
                      if (answered && isCorrect) {
                        bg = _correctBg;
                        border = _correctBorder;
                      } else if (answered && isPicked) {
                        bg = _wrongBg;
                        border = _wrongBorder;
                      }

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _OptionTile(
                          letter: _letters[i],
                          label: question.options[i],
                          background: bg,
                          borderColor: border,
                          locked: answered,
                          onTap: () => _onOptionTap(i),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            // ---- Sliding explanation overlay ----
            // AnimatedPositioned (a Positioned) must be a DIRECT child of
            // the Stack — IgnorePointer goes inside it. Reversing this
            // caused a ParentDataWidget exception every layout pass
            // (grey screen in profile mode, jank while swiping).
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              left: 0,
              right: 0,
              bottom: answered ? 0 : -280,
              child: IgnorePointer(
                child: _ExplanationCard(
                  question: question,
                  wasCorrect: selected == question.correctIndex,
                  isLastQuestion: isLast,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  final int current;
  final int total;

  const _ProgressHeader({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: current / total,
              minHeight: 4,
              backgroundColor: colors.surfaceContainerHighest,
              // Pedagogical green — matches the correct-answer accent.
              valueColor: const AlwaysStoppedAnimation(Color(0xFF4CAF50)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$current / $total',
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;

  const _CategoryChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: const TextStyle(
            // Pedagogical green — matches the correct-answer accent.
            color: Color(0xFF4CAF50),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String letter;
  final String label;
  final Color background;
  final Color borderColor;
  final bool locked;
  final VoidCallback onTap;

  const _OptionTile({
    required this.letter,
    required this.label,
    required this.background,
    required this.borderColor,
    required this.locked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        // Selection lock: once answered, taps are inert.
        onTap: locked ? null : onTap,
        borderRadius: BorderRadius.circular(14),
        splashColor: const Color(0x334CAF50),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.4),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: borderColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  letter,
                  style: TextStyle(
                    color: borderColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: MathText(
                  label,
                  style: const TextStyle(fontSize: 15, height: 1.25),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExplanationCard extends StatelessWidget {
  final Question question;
  final bool wasCorrect;
  final bool isLastQuestion;

  const _ExplanationCard({
    required this.question,
    required this.wasCorrect,
    required this.isLastQuestion,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      // 16px visual margin + whatever the system nav bar needs, so the
      // card never slides under the gesture bar (Android 15 edge-to-edge).
      margin: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 18,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                wasCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: wasCorrect
                    ? const Color(0xFF4CAF50)
                    : const Color(0xFFEF5350),
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                wasCorrect ? 'Correct!' : 'Not quite',
                style: TextStyle(
                  color: wasCorrect
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFFEF5350),
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              Text(
                'Answer: ${['A', 'B', 'C', 'D'][question.correctIndex]}',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 10),
          MathText(
            question.explanation,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 14,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.swipe_up_rounded,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                isLastQuestion ? 'Swipe up to finish' : 'Swipe up for next',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
