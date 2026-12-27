import 'dart:collection';

import 'package:flutter/material.dart';

/// [text] cut in the middle to fit [maxLines] lines: "holiday_ph…_2024.jpg".
String middleEllipsisString(
  String text,
  double maxWidth,
  TextStyle style, {
  TextScaler textScaler = TextScaler.noScaling,
  bool keepExtension = true,
  int maxLines = 1,
}) {
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    maxLines: maxLines,
    textScaler: textScaler,
  );

  try {
    painter.text = TextSpan(text: text, style: style);
    painter.layout(maxWidth: maxWidth);

    if (!painter.didExceedMaxLines) return text;

    final dot = text.lastIndexOf('.');
    final hasExt = keepExtension && dot > 0 && dot < text.length - 1;

    final ext = hasExt ? text.substring(dot) : '';
    final base = hasExt ? text.substring(0, dot) : text;

    const ellipsis = '…';

    int low = 0;
    int high = base.length;
    String finalText = '$ellipsis$ext';

    while (low <= high) {
      final mid = (low + high) ~/ 2;
      final left = base.substring(0, (mid * 0.6).floor());
      final right = base.substring(base.length - (mid - left.length));

      final candidate = '$left$ellipsis$right$ext';

      painter.text = TextSpan(text: candidate, style: style);
      painter.layout(maxWidth: maxWidth);

      if (painter.didExceedMaxLines) {
        high = mid - 1;
      } else {
        finalText = candidate;
        low = mid + 1;
      }
    }

    return finalText;
  } finally {
    painter.dispose();
  }
}

/// [text] on up to [maxLines] lines, cut in the middle if too long.
/// Measurements are cached, so list rebuilds don't measure again.
class MiddleEllipsisText extends StatelessWidget {
  final String text;
  final TextStyle? style;

  /// Keep the part after the last dot whole; false for folder names.
  final bool keepExtension;

  final int maxLines;
  final TextAlign? textAlign;

  const MiddleEllipsisText(
    this.text, {
    super.key,
    this.style,
    this.keepExtension = true,
    this.maxLines = 1,
    this.textAlign,
  });

  static const _maxCached = 500;
  static final _cache = LinkedHashMap<_Key, String>();

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite) {
          return Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: effectiveStyle,
          );
        }

        final key = _Key(
          text,
          maxWidth,
          effectiveStyle,
          textScaler,
          keepExtension,
          maxLines,
        );
        var shown = _cache.remove(key);
        shown ??= middleEllipsisString(
          text,
          maxWidth,
          effectiveStyle,
          textScaler: textScaler,
          keepExtension: keepExtension,
          maxLines: maxLines,
        );
        _cache[key] = shown;
        if (_cache.length > _maxCached) _cache.remove(_cache.keys.first);

        return Text(
          shown,
          maxLines: maxLines,
          softWrap: maxLines > 1,
          overflow: TextOverflow.clip,
          textAlign: textAlign,
          style: effectiveStyle,
        );
      },
    );
  }
}

class _Key {
  final String text;
  final double width;
  final TextStyle style;
  final TextScaler scaler;
  final bool keepExtension;
  final int maxLines;

  const _Key(
    this.text,
    this.width,
    this.style,
    this.scaler,
    this.keepExtension,
    this.maxLines,
  );

  @override
  bool operator ==(Object other) =>
      other is _Key &&
      other.text == text &&
      other.width == width &&
      other.style == style &&
      other.scaler == scaler &&
      other.keepExtension == keepExtension &&
      other.maxLines == maxLines;

  @override
  int get hashCode =>
      Object.hash(text, width, style, scaler, keepExtension, maxLines);
}
