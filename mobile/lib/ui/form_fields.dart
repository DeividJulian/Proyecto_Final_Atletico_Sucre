import 'package:flutter/material.dart';

import '../core/labels.dart';
import '../core/options.dart';
import 'tokens.dart';

/// Drop-down that validates like a text field (red message under it) and can be reset from outside
/// by changing [value] (it rebuilds with the new value).
class SelectField<T> extends StatelessWidget {
  const SelectField({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.validator,
    this.hint,
    this.enabled = true,
  });

  final String label;
  final List<DropdownMenuItem<T>> items;
  final T? value;
  final ValueChanged<T?> onChanged;
  final FormFieldValidator<T>? validator;
  final String? hint;
  final bool enabled;

  /// Items from a list of options (value + Spanish label).
  static List<DropdownMenuItem<String>> fromOptions(List<Option> options) => [
        for (final o in options)
          DropdownMenuItem(value: o.value, child: Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ];

  @override
  Widget build(BuildContext context) {
    return FormField<T>(
      key: ValueKey(value),
      initialValue: value,
      validator: validator,
      builder: (field) => InputDecorator(
        decoration: InputDecoration(labelText: label, errorText: field.errorText, enabled: enabled),
        // With a hint inside the drop-down the label floats above it (they would overlap otherwise)
        isEmpty: field.value == null && hint == null,
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            isExpanded: true,
            isDense: true,
            value: items.any((i) => i.value == field.value) ? field.value : null,
            hint: hint == null ? null : Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis),
            items: items,
            onChanged: enabled
                ? (selected) {
                    field.didChange(selected);
                    onChanged(selected);
                  }
                : null,
          ),
        ),
      ),
    );
  }
}

/// Date chosen with the calendar (never typed), validated like a text field.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.firstDate,
    required this.lastDate,
    this.validator,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime firstDate;
  final DateTime lastDate;
  final FormFieldValidator<DateTime>? validator;

  @override
  Widget build(BuildContext context) {
    return FormField<DateTime>(
      key: ValueKey(value),
      initialValue: value,
      validator: validator,
      builder: (field) => InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: field.value ?? lastDate,
            firstDate: firstDate,
            lastDate: lastDate,
            initialEntryMode: DatePickerEntryMode.calendarOnly,
          );
          if (picked != null) {
            field.didChange(picked);
            onChanged(picked);
          }
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            errorText: field.errorText,
            suffixIcon: const Icon(Icons.calendar_month_outlined),
          ),
          isEmpty: field.value == null,
          child: Text(field.value == null ? '' : Formats.date(field.value!)),
        ),
      ),
    );
  }
}

/// Choice between a few options (sex, payment method): chips that wrap on narrow screens.
class ChoiceField extends StatelessWidget {
  const ChoiceField({super.key, required this.label, required this.options, required this.value, required this.onChanged, this.validator});

  final String label;
  final List<Option> options;
  final String? value;
  final ValueChanged<String> onChanged;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FormField<String>(
      key: ValueKey(value),
      initialValue: value,
      validator: validator,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodyMedium),
          const SizedBox(height: AppSpace.xs),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final o in options)
                ChoiceChip(
                  label: Text(o.label),
                  selected: field.value == o.value,
                  onSelected: (_) {
                    field.didChange(o.value);
                    onChanged(o.value);
                  },
                ),
            ],
          ),
          if (field.errorText != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Text(field.errorText!, style: Theme.of(context).inputDecorationTheme.errorStyle),
            ),
        ],
      ),
    );
  }
}
