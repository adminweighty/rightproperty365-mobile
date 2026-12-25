import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Only the digits of what was typed or pasted (a code copied with spaces
/// or dashes), at most [length] of them.
String codeDigits(String value, int length) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  return digits.length > length ? digits.substring(0, length) : digits;
}

/// Keeps only digits, at most [length].
class _CodeFormatter extends TextInputFormatter {
  _CodeFormatter(this.length);
  final int length;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = codeDigits(newValue.text, length);
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}

/// A numeric code shown as a row of boxes, one digit each, as on the
/// website. It is one real text field laid over the boxes, so pasting, the
/// phone's "code from Messages/Mail" suggestion and screen readers work as
/// for an ordinary field. Only digits are kept; a shorter code (a test
/// server's demo code) leaves the last boxes empty and can still be sent.
class CodeBoxes extends StatefulWidget {
  const CodeBoxes({
    super.key,
    required this.controller,
    this.length = 6,
    this.label = 'Code',
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.errorText,
    this.helperText,
    this.enabled = true,
  });

  final TextEditingController controller;

  /// How many boxes: the longest code that can be typed.
  final int length;

  /// What screen readers call the field.
  final String label;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// For use in a [Form]; its message shows under the boxes.
  final FormFieldValidator<String>? validator;

  /// A message under the boxes, outside a form.
  final String? errorText;
  final String? helperText;
  final bool enabled;

  @override
  State<CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<CodeBoxes> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_redraw);
    widget.controller.addListener(_redraw);
  }

  @override
  void didUpdateWidget(CodeBoxes old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_redraw);
      widget.controller.addListener(_redraw);
    }
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _own)?.removeListener(_redraw);
      _focus.addListener(_redraw);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_redraw);
    _focus.removeListener(_redraw);
    _own?.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => FormField<String>(
    validator: widget.validator == null
        ? null
        : (_) => widget.validator!(widget.controller.text),
    builder: (state) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final error = state.errorText ?? widget.errorText;
      final digits = widget.controller.text;
      final active = digits.length.clamp(0, widget.length - 1);
      final focused = _focus.hasFocus;
      final digitStyle = theme.textTheme.headlineSmall;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              const gap = 8.0;
              final width =
                  ((box.maxWidth - gap * (widget.length - 1)) / widget.length)
                      .clamp(28.0, 52.0);
              final height = (MediaQuery.textScalerOf(context).scale(28) + 24)
                  .clamp(56.0, 96.0);
              return SizedBox(
                height: height,
                width: width * widget.length + gap * (widget.length - 1),
                child: Stack(
                  children: [
                    ExcludeSemantics(
                      child: Row(
                        children: [
                          for (var i = 0; i < widget.length; i++) ...[
                            if (i > 0) const SizedBox(width: gap),
                            Container(
                              key: Key('code-box-$i'),
                              width: width,
                              height: height,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: widget.enabled
                                    ? scheme.surface
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: error != null
                                      ? scheme.error
                                      : focused && i == active
                                      ? scheme.primary
                                      : scheme.outline,
                                  width: focused && i == active ? 2 : 1,
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  i < digits.length ? digits[i] : '',
                                  style: digitStyle,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // The real field, invisible, over the boxes.
                    Positioned.fill(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _focus,
                        autofocus: widget.autofocus,
                        enabled: widget.enabled,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [_CodeFormatter(widget.length)],
                        showCursor: false,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: const TextStyle(color: Colors.transparent),
                        cursorColor: Colors.transparent,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          // Read by screen readers; the boxes show the digits.
                          labelText: widget.label,
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                          labelStyle: const TextStyle(
                            color: Colors.transparent,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          filled: false,
                          counterText: '',
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (value) {
                          state.didChange(value);
                          widget.onChanged?.call(value);
                        },
                        onSubmitted: widget.onSubmitted,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          if (error != null || widget.helperText != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Semantics(
                liveRegion: error != null,
                child: Text(
                  error ?? widget.helperText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: error != null
                        ? scheme.error
                        : theme.textTheme.bodySmall?.color,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
