import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../services/math_text_parser.dart';

/// Renders plain text and `$...$` / `$$...$$` LaTeX segments.
///
/// Plain-only input returns a normal [Text], so existing UI and `find.text`
/// behavior are unchanged. Malformed LaTeX falls back to the raw segment.
class MathText extends StatelessWidget {
  const MathText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final segments = parseMathText(text);
    if (segments.length == 1 && segments.single.kind == MathSegmentKind.text) {
      return Text(
        segments.single.text,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final hasDisplay = segments.any(
      (segment) => segment.kind == MathSegmentKind.displayMath,
    );
    if (!hasDisplay) {
      return Text.rich(
        TextSpan(children: _inlineSpans(segments, style)),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final blocks = <Widget>[];
    var pending = <MathSegment>[];

    void flushText() {
      if (pending.isEmpty) return;
      blocks.add(
        Text.rich(
          TextSpan(children: _inlineSpans(pending, style)),
          style: style,
          textAlign: textAlign,
        ),
      );
      pending = [];
    }

    for (final segment in segments) {
      if (segment.kind == MathSegmentKind.displayMath) {
        flushText();
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: _MathView(tex: segment.text, style: style, display: true),
            ),
          ),
        );
      } else {
        pending.add(segment);
      }
    }
    flushText();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks,
    );
  }
}

List<InlineSpan> _inlineSpans(List<MathSegment> segments, TextStyle? style) {
  return [
    for (final segment in segments)
      if (segment.kind == MathSegmentKind.text)
        TextSpan(text: segment.text)
      else
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _MathView(tex: segment.text, style: style, display: false),
        ),
  ];
}

class _MathView extends StatelessWidget {
  const _MathView({
    required this.tex,
    required this.style,
    required this.display,
  });

  final String tex;
  final TextStyle? style;
  final bool display;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = style ?? DefaultTextStyle.of(context).style;
    return Math.tex(
      tex,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: effectiveStyle,
      onErrorFallback: (_) =>
          Text(display ? '\$\$$tex\$\$' : '\$$tex\$', style: effectiveStyle),
    );
  }
}
