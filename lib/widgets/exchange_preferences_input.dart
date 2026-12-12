import 'package:flutter/material.dart';

/// Reusable exchange preferences input with an opt-in checkbox.
///
/// By default (when the controller is empty), the checkbox is unchecked and
/// the field has no text. Checking the box fills in the standard
/// "Chętnie wymienię na inną książkę" note; unchecking clears the field.
class ExchangePreferencesInput extends StatefulWidget {
  static const String defaultExchangeText = 'Chętnie wymienię na inną książkę';

  final TextEditingController controller;
  final String labelText;
  final String hintText;
  final int maxLines;
  final EdgeInsetsGeometry? contentPadding;
  final String? Function(String?)? validator;

  const ExchangePreferencesInput({
    super.key,
    required this.controller,
    this.labelText = 'Preferencje wymiany (opcjonalnie)',
    this.hintText = 'np. chętnie wymienię na inną ciekawą powieść',
    this.maxLines = 2,
    this.contentPadding,
    this.validator,
  });

  @override
  State<ExchangePreferencesInput> createState() =>
      _ExchangePreferencesInputState();
}

class _ExchangePreferencesInputState extends State<ExchangePreferencesInput> {
  late bool _isChecked;

  @override
  void initState() {
    super.initState();
    _isChecked = widget.controller.text.trim().isNotEmpty;
  }

  void _onCheckboxChanged(bool? value) {
    final checked = value ?? false;
    setState(() {
      _isChecked = checked;
      if (checked) {
        if (widget.controller.text.trim().isEmpty) {
          widget.controller.text = ExchangePreferencesInput.defaultExchangeText;
          widget.controller.selection = TextSelection.collapsed(
            offset: widget.controller.text.length,
          );
        }
      } else {
        widget.controller.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: theme.colorScheme.primary,
          value: _isChecked,
          title: const Text(
            ExchangePreferencesInput.defaultExchangeText,
            style: TextStyle(fontSize: 13.5),
          ),
          onChanged: _onCheckboxChanged,
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: widget.controller,
          maxLines: widget.maxLines,
          minLines: 1,
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            border: const OutlineInputBorder(),
            contentPadding: widget.contentPadding,
          ),
          validator: widget.validator,
          onChanged: (value) {
            final hasText = value.trim().isNotEmpty;
            if (hasText != _isChecked) {
              setState(() => _isChecked = hasText);
            }
          },
        ),
      ],
    );
  }
}
