import 'dart:math' as math;
import 'package:flutter/material.dart';

enum NoteAlign { left, center, right }

class NoteSpanStyle {
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final String? fontFamily;
  final double? fontSize;
  final String? colorHex;

  const NoteSpanStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.fontFamily,
    this.fontSize,
    this.colorHex,
  });

  NoteSpanStyle copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strikethrough,
    String? fontFamily,
    bool clearFontFamily = false,
    double? fontSize,
    bool clearFontSize = false,
    String? colorHex,
    bool clearColorHex = false,
  }) {
    return NoteSpanStyle(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      strikethrough: strikethrough ?? this.strikethrough,
      fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
      fontSize: clearFontSize ? null : (fontSize ?? this.fontSize),
      colorHex: clearColorHex ? null : (colorHex ?? this.colorHex),
    );
  }

  TextStyle toTextStyle(TextStyle? base, {bool forceUnderline = false}) {
    final decorations = <TextDecoration>[];
    if (underline || forceUnderline) decorations.add(TextDecoration.underline);
    if (strikethrough) decorations.add(TextDecoration.lineThrough);

    Color? color = base?.color;
    if (colorHex != null && colorHex!.isNotEmpty) {
      color = _parseHexColor(colorHex!) ?? color;
    }

    String? mappedFont;
    if (fontFamily != null && fontFamily!.isNotEmpty) {
      mappedFont = _mapCssFontToFlutter(fontFamily!);
    }

    return (base ?? const TextStyle()).copyWith(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      decoration: decorations.isEmpty
          ? TextDecoration.none
          : TextDecoration.combine(decorations),
      fontFamily: mappedFont ?? base?.fontFamily,
      fontSize: fontSize ?? base?.fontSize,
      color: color,
    );
  }

  static Color? _parseHexColor(String hex) {
    final cleaned = hex.trim().replaceFirst('#', '');
    if (cleaned.length == 6) {
      final v = int.tryParse('FF$cleaned', radix: 16);
      return v != null ? Color(v) : null;
    }
    if (cleaned.length == 8) {
      final v = int.tryParse(cleaned, radix: 16);
      return v != null ? Color(v) : null;
    }
    return null;
  }

  static String? _mapCssFontToFlutter(String cssFont) {
    final lower = cssFont.toLowerCase();
    if (lower.contains('mono') || lower.contains('courier') || lower.contains('consolas')) {
      return 'monospace';
    }
    if (lower.contains('merriweather') ||
        lower.contains('lora') ||
        lower.contains('georgia') ||
        lower.contains('times') ||
        lower.contains('serif')) {
      return 'serif';
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is NoteSpanStyle &&
            other.bold == bold &&
            other.italic == italic &&
            other.underline == underline &&
            other.strikethrough == strikethrough &&
            other.fontFamily == fontFamily &&
            other.fontSize == fontSize &&
            other.colorHex == colorHex);
  }

  @override
  int get hashCode => Object.hash(
        bold,
        italic,
        underline,
        strikethrough,
        fontFamily,
        fontSize,
        colorHex,
      );
}

class RichNoteEditingController extends TextEditingController {
  final List<NoteSpanStyle> _charStyles = <NoteSpanStyle>[];
  NoteSpanStyle _activeStyle = const NoteSpanStyle();
  NoteAlign _alignment = NoteAlign.left;
  String _defaultFontFamily = 'Inter';
  double _defaultFontSize = 15;
  String _lastText = '';
  bool _internalMutating = false;

  RichNoteEditingController({String? text}) : super(text: text ?? '') {
    _lastText = this.text;
    for (var i = 0; i < _lastText.length; i++) {
      _charStyles.add(const NoteSpanStyle());
    }
  }

  NoteSpanStyle get activeStyle => _activeStyle;
  NoteAlign get alignment => _alignment;
  String get defaultFontFamily => _defaultFontFamily;
  double get defaultFontSize => _defaultFontSize;

  @override
  set value(TextEditingValue newValue) {
    if (!_internalMutating && newValue.text != _lastText) {
      _syncStylesOnTextChange(_lastText, newValue.text);
      _lastText = newValue.text;
    }
    super.value = newValue;
    if (!_internalMutating) {
      _refreshActiveStyleFromSelection(newValue.selection);
    }
  }

  void setDefaults({String? fontFamily, double? fontSize}) {
    if (fontFamily != null && fontFamily.isNotEmpty) {
      _defaultFontFamily = fontFamily;
    }
    if (fontSize != null && fontSize >= 10 && fontSize <= 36) {
      _defaultFontSize = fontSize;
    }
    notifyListeners();
  }

  void loadFromHtml(
    String html, {
    String fontFamily = 'Inter',
    double fontSize = 15,
  }) {
    _internalMutating = true;
    try {
      _defaultFontFamily = fontFamily;
      _defaultFontSize = fontSize;
      _charStyles.clear();
      _alignment = NoteAlign.left;
      final buffer = StringBuffer();
      _parseHtmlIntoBuffer(html, buffer, _charStyles);
      final parsedText = buffer.toString();
      _lastText = parsedText;
      _activeStyle = const NoteSpanStyle();
      super.value = TextEditingValue(
        text: parsedText,
        selection: TextSelection.collapsed(offset: parsedText.length),
      );
    } finally {
      _internalMutating = false;
      notifyListeners();
    }
  }

  String toHtml() {
    final currentText = text;
    if (currentText.isEmpty) return '';

    final lines = currentText.split('\n');
    final out = StringBuffer();
    var lineStartOffset = 0;
    var activeListTag = '';

    void closeOpenList() {
      if (activeListTag.isNotEmpty) {
        out.write('</$activeListTag>');
        activeListTag = '';
      }
    }

    for (var lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      final line = lines[lineIdx];
      final numberedMatch = RegExp(r'^(\d+)\.\s+(.*)$').firstMatch(line);
      final isBullet = line.startsWith('• ');

      String tag;
      int prefixLen;
      if (isBullet) {
        if (activeListTag != 'ul') {
          closeOpenList();
          out.write('<ul>');
          activeListTag = 'ul';
        }
        tag = 'li';
        prefixLen = 2;
      } else if (numberedMatch != null) {
        if (activeListTag != 'ol') {
          closeOpenList();
          out.write('<ol>');
          activeListTag = 'ol';
        }
        tag = 'li';
        prefixLen = line.length - numberedMatch.group(2)!.length;
      } else {
        closeOpenList();
        tag = 'p';
        prefixLen = 0;
      }

      final alignAttr = (tag == 'p' && _alignment != NoteAlign.left)
          ? ' style="text-align: ${_alignment.name}"'
          : '';
      out.write('<$tag$alignAttr>');

      final contentStart = lineStartOffset + prefixLen;
      final contentEnd = lineStartOffset + line.length;
      if (contentStart >= contentEnd) {
        if (tag == 'p') out.write('<br>');
      } else {
        _writeStyledSliceHtml(out, currentText, contentStart, contentEnd);
      }
      out.write('</$tag>');

      lineStartOffset += line.length + 1; // include \n
    }
    closeOpenList();
    return out.toString();
  }

  void toggleBold() => _toggleSelectionStyle((s) => s.copyWith(bold: !s.bold));
  void toggleItalic() =>
      _toggleSelectionStyle((s) => s.copyWith(italic: !s.italic));
  void toggleUnderline() =>
      _toggleSelectionStyle((s) => s.copyWith(underline: !s.underline));
  void toggleStrikethrough() =>
      _toggleSelectionStyle((s) => s.copyWith(strikethrough: !s.strikethrough));

  void setFontFamily(String family) {
    _defaultFontFamily = family;
    if (selection.isValid && !selection.isCollapsed) {
      _applyToSelection((s) => s.copyWith(fontFamily: family));
    } else {
      _activeStyle = _activeStyle.copyWith(fontFamily: family);
      notifyListeners();
    }
  }

  void setFontSize(double size) {
    _defaultFontSize = size;
    if (selection.isValid && !selection.isCollapsed) {
      _applyToSelection((s) => s.copyWith(fontSize: size));
    } else {
      _activeStyle = _activeStyle.copyWith(fontSize: size);
      notifyListeners();
    }
  }

  void setTextColor(String? hex) {
    if (hex == null) {
      _applyOrSetActive((s) => s.copyWith(clearColorHex: true));
    } else {
      _applyOrSetActive((s) => s.copyWith(colorHex: hex));
    }
  }

  void setAlignment(NoteAlign align) {
    _alignment = align;
    notifyListeners();
  }

  void clearFormatting() {
    _applyOrSetActive((_) => const NoteSpanStyle());
  }

  void toggleBulletList() => _toggleLinePrefix(bullet: true);
  void toggleNumberedList() => _toggleLinePrefix(bullet: false);

  void _toggleSelectionStyle(NoteSpanStyle Function(NoteSpanStyle) updater) {
    final next = updater(_activeStyle);
    _activeStyle = next;
    final sel = selection;
    if (sel.isValid && !sel.isCollapsed) {
      final start = math.max(0, math.min(sel.start, sel.end));
      final end = math.min(_charStyles.length, math.max(sel.start, sel.end));
      for (var i = start; i < end; i++) {
        _charStyles[i] = updater(_charStyles[i]);
      }
    }
    notifyListeners();
  }

  void _applyToSelection(NoteSpanStyle Function(NoteSpanStyle) updater) {
    final sel = selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final start = math.max(0, math.min(sel.start, sel.end));
    final end = math.min(_charStyles.length, math.max(sel.start, sel.end));
    for (var i = start; i < end; i++) {
      _charStyles[i] = updater(_charStyles[i]);
    }
    _activeStyle = updater(_activeStyle);
    notifyListeners();
  }

  void _applyOrSetActive(NoteSpanStyle Function(NoteSpanStyle) updater) {
    final sel = selection;
    if (sel.isValid && !sel.isCollapsed) {
      _applyToSelection(updater);
    } else {
      _activeStyle = updater(_activeStyle);
      notifyListeners();
    }
  }

  void _toggleLinePrefix({required bool bullet}) {
    final cur = text;
    final sel = selection;
    final cursor = sel.isValid
        ? math.max(0, math.min(cur.length, sel.baseOffset))
        : cur.length;

    final lineStart = cursor == 0 ? 0 : cur.lastIndexOf('\n', cursor - 1) + 1;
    final nextNewline = cur.indexOf('\n', cursor);
    final lineEnd = nextNewline == -1 ? cur.length : nextNewline;
    final line = cur.substring(lineStart, lineEnd);

    String nextLine;
    int delta;
    if (bullet) {
      if (line.startsWith('• ')) {
        nextLine = line.substring(2);
        delta = -2;
      } else {
        final numbered = RegExp(r'^\d+\.\s+').firstMatch(line);
        final stripped = numbered != null ? line.substring(numbered.end) : line;
        nextLine = '• $stripped';
        delta = nextLine.length - line.length;
      }
    } else {
      final numbered = RegExp(r'^\d+\.\s+').firstMatch(line);
      if (numbered != null) {
        nextLine = line.substring(numbered.end);
        delta = -numbered.end;
      } else {
        final stripped = line.startsWith('• ') ? line.substring(2) : line;
        final linesBefore =
            lineStart == 0 ? 0 : '\n'.allMatches(cur.substring(0, lineStart)).length;
        var itemNum = 1;
        if (linesBefore > 0) {
          final prevLines = cur.substring(0, lineStart - 1).split('\n');
          if (prevLines.isNotEmpty) {
            final prevNum = RegExp(r'^(\d+)\.\s+').firstMatch(prevLines.last);
            if (prevNum != null) {
              itemNum = (int.tryParse(prevNum.group(1)!) ?? 0) + 1;
            }
          }
        }
        nextLine = '$itemNum. $stripped';
        delta = nextLine.length - line.length;
      }
    }

    final updated = cur.replaceRange(lineStart, lineEnd, nextLine);
    final nextCursor = math.max(lineStart, math.min(updated.length, cursor + delta));
    value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
  }

  void _syncStylesOnTextChange(String oldText, String newText) {
    var prefix = 0;
    final minLen = math.min(oldText.length, newText.length);
    while (prefix < minLen && oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < (minLen - prefix) &&
        oldText.codeUnitAt(oldText.length - 1 - suffix) ==
            newText.codeUnitAt(newText.length - 1 - suffix)) {
      suffix++;
    }

    final removeEnd = math.min(_charStyles.length, oldText.length - suffix);
    if (prefix <= removeEnd) {
      _charStyles.removeRange(prefix, removeEnd);
    }
    final insertCount = newText.length - prefix - suffix;
    if (insertCount > 0) {
      final inserted = List<NoteSpanStyle>.filled(insertCount, _activeStyle);
      _charStyles.insertAll(math.min(prefix, _charStyles.length), inserted);
    }
  }

  void _refreshActiveStyleFromSelection(TextSelection sel) {
    if (!sel.isValid || _charStyles.isEmpty) return;
    final idx = sel.isCollapsed
        ? math.max(0, math.min(_charStyles.length - 1, sel.baseOffset - 1))
        : math.max(0, math.min(_charStyles.length - 1, math.min(sel.start, sel.end)));
    _activeStyle = _charStyles[idx];
  }

  void _writeStyledSliceHtml(
      StringBuffer out, String fullText, int start, int end) {
    var i = start;
    while (i < end) {
      final st = i < _charStyles.length ? _charStyles[i] : const NoteSpanStyle();
      var j = i + 1;
      while (j < end &&
          j < _charStyles.length &&
          _charStyles[j] == st) {
        j++;
      }
      var chunk = _escapeHtml(fullText.substring(i, j));
      final cssParts = <String>[];
      if (st.fontFamily != null && st.fontFamily!.isNotEmpty) {
        cssParts.add('font-family: ${st.fontFamily}');
      }
      if (st.fontSize != null) {
        cssParts.add('font-size: ${st.fontSize!.round()}px');
      }
      if (st.colorHex != null && st.colorHex!.isNotEmpty) {
        cssParts.add('color: ${st.colorHex}');
      }
      if (cssParts.isNotEmpty) {
        chunk = '<span style="${cssParts.join('; ')}">$chunk</span>';
      }
      if (st.strikethrough) chunk = '<s>$chunk</s>';
      if (st.underline) chunk = '<u>$chunk</u>';
      if (st.italic) chunk = '<i>$chunk</i>';
      if (st.bold) chunk = '<b>$chunk</b>';
      out.write(chunk);
      i = j;
    }
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final cur = text;
    if (cur.isEmpty) {
      return TextSpan(style: style, text: '');
    }

    final composingRange = withComposing && value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;

    final children = <InlineSpan>[];
    var i = 0;
    while (i < cur.length) {
      final st = i < _charStyles.length ? _charStyles[i] : const NoteSpanStyle();
      final inComp = composingRange.isValid &&
          i >= composingRange.start &&
          i < composingRange.end;
      var j = i + 1;
      while (j < cur.length) {
        final nextSt =
            j < _charStyles.length ? _charStyles[j] : const NoteSpanStyle();
        final nextComp = composingRange.isValid &&
            j >= composingRange.start &&
            j < composingRange.end;
        if (nextSt != st || nextComp != inComp) break;
        j++;
      }
      children.add(
        TextSpan(
          text: cur.substring(i, j),
          style: st.toTextStyle(style, forceUnderline: inComp),
        ),
      );
      i = j;
    }

    return TextSpan(style: style, children: children);
  }

  String _escapeHtml(String s) {
    return s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }

  void _parseHtmlIntoBuffer(
    String rawHtml,
    StringBuffer out,
    List<NoteSpanStyle> styles,
  ) {
    if (rawHtml.trim().isEmpty) return;

    var normalized = rawHtml
        .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')
        .replaceAll(
            RegExp(r'<(script|style|iframe|svg)[^>]*>[\s\S]*?</\1>',
                caseSensitive: false),
            '');

    // Align hint from first aligned block if present
    final alignMatch =
        RegExp(r'text-align\s*:\s*(left|center|right)', caseSensitive: false)
            .firstMatch(normalized);
    if (alignMatch != null) {
      final a = alignMatch.group(1)!.toLowerCase();
      if (a == 'center') _alignment = NoteAlign.center;
      if (a == 'right') _alignment = NoteAlign.right;
    }

    final tokenPattern = RegExp(r'<([^>]+)>|([^<]+)');
    final styleStack = <NoteSpanStyle>[const NoteSpanStyle()];
    String? listMode;
    var olCounter = 1;

    void appendStyled(String s, NoteSpanStyle st) {
      for (var k = 0; k < s.length; k++) {
        out.write(s[k]);
        styles.add(st);
      }
    }

    void ensureNewline() {
      if (out.isNotEmpty && !out.toString().endsWith('\n')) {
        appendStyled('\n', const NoteSpanStyle());
      }
    }

    for (final match in tokenPattern.allMatches(normalized)) {
      final tagRaw = match.group(1);
      final textNode = match.group(2);
      if (textNode != null) {
        final decoded = _decodeHtmlEntities(textNode);
        appendStyled(decoded, styleStack.last);
        continue;
      }
      if (tagRaw == null) continue;
      final trimmed = tagRaw.trim();
      final isClosing = trimmed.startsWith('/');
      final tagNameMatch =
          RegExp(r'^/?([a-zA-Z0-9]+)').firstMatch(trimmed);
      if (tagNameMatch == null) continue;
      final tag = tagNameMatch.group(1)!.toLowerCase();

      if (isClosing) {
        if (tag == 'ul' || tag == 'ol') {
          listMode = null;
          olCounter = 1;
          ensureNewline();
        } else if (tag == 'li' ||
            tag == 'p' ||
            tag == 'div' ||
            tag == 'h1' ||
            tag == 'h2' ||
            tag == 'h3' ||
            tag == 'h4') {
          ensureNewline();
        } else if (styleStack.length > 1) {
          styleStack.removeLast();
        }
        continue;
      }

      if (tag == 'br') {
        appendStyled('\n', const NoteSpanStyle());
      } else if (tag == 'ul') {
        ensureNewline();
        listMode = 'ul';
      } else if (tag == 'ol') {
        ensureNewline();
        listMode = 'ol';
        olCounter = 1;
      } else if (tag == 'li') {
        ensureNewline();
        final prefix = listMode == 'ol' ? '${olCounter++}. ' : '• ';
        appendStyled(prefix, const NoteSpanStyle());
      } else {
        var next = styleStack.last;
        if (tag == 'b' || tag == 'strong') next = next.copyWith(bold: true);
        if (tag == 'i' || tag == 'em') next = next.copyWith(italic: true);
        if (tag == 'u') next = next.copyWith(underline: true);
        if (tag == 's' || tag == 'strike' || tag == 'del') {
          next = next.copyWith(strikethrough: true);
        }
        final styleAttr =
            RegExp(r'''style\s*=\s*(?:"([^"]*)"|'([^']*)')''', caseSensitive: false)
                .firstMatch(trimmed);
        final css = styleAttr?.group(1) ?? styleAttr?.group(2) ?? '';
        if (css.isNotEmpty) {
          final fontM = RegExp(r'font-family\s*:\s*([^;]+)', caseSensitive: false)
              .firstMatch(css);
          if (fontM != null) {
            next = next.copyWith(fontFamily: fontM.group(1)!.replaceAll("'", '').trim());
          }
          final sizeM = RegExp(r'font-size\s*:\s*(\d+)px', caseSensitive: false)
              .firstMatch(css);
          if (sizeM != null) {
            final parsedSz = double.tryParse(sizeM.group(1)!);
            if (parsedSz != null) next = next.copyWith(fontSize: parsedSz);
          }
          final colorM = RegExp(r'(?:^|;)\s*color\s*:\s*(#[0-9a-fA-F]{3,8})',
                  caseSensitive: false)
              .firstMatch(css);
          if (colorM != null) {
            next = next.copyWith(colorHex: colorM.group(1)!.trim());
          }
          if (RegExp(r'font-weight\s*:\s*(?:bold|[6-9]00)', caseSensitive: false)
              .hasMatch(css)) {
            next = next.copyWith(bold: true);
          }
          if (RegExp(r'font-style\s*:\s*italic', caseSensitive: false)
              .hasMatch(css)) {
            next = next.copyWith(italic: true);
          }
        }
        styleStack.add(next);
      }
    }

    // Trim trailing newline added by closing </p>
    while (out.toString().endsWith('\n') && styles.isNotEmpty) {
      final str = out.toString();
      out.clear();
      out.write(str.substring(0, str.length - 1));
      styles.removeLast();
    }
  }

  String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
  }
}
