import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/options.dart';
import '../../core/validators.dart';
import '../../data/models/registration.dart';
import '../../data/repositories/public_repository.dart';
import '../../ui/form_fields.dart';
import '../../ui/tokens.dart';

const _gap = SizedBox(height: AppSpace.md);

/// Text field bound to a value of the draft (keeps what the family typed when moving between steps).
class DraftTextField extends StatelessWidget {
  const DraftTextField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.validator,
    this.keyboardType,
    this.hint,
    this.maxLines = 1,
    this.capitalization = TextCapitalization.none,
    this.enabled = true,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final String? hint;
  final int maxLines;
  final TextCapitalization capitalization;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value,
      enabled: enabled,
      onChanged: onChanged,
      validator: validator,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      maxLines: maxLines,
      minLines: 1,
      textInputAction: maxLines == 1 ? TextInputAction.next : TextInputAction.newline,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }
}

String? _optionalPhone(String? value) => Validators.phone(value, optional: true);
String? _required(String? value) => Validators.required(value);
String? _requiredChoice(Object? value) => value == null ? 'Este campo es obligatorio.' : null;

/// Fields of the guardian. [withDocument] is false in "Mis datos" (the document is not editable).
class GuardianFields extends StatelessWidget {
  const GuardianFields({super.key, required this.data, this.withDocument = true});

  final GuardianData data;
  final bool withDocument;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DraftTextField(
          label: 'Nombres *',
          value: data.firstNames,
          onChanged: (v) => data.firstNames = v,
          validator: Validators.personName,
          capitalization: TextCapitalization.words,
        ),
        _gap,
        DraftTextField(
          label: 'Apellidos *',
          value: data.lastNames,
          onChanged: (v) => data.lastNames = v,
          validator: Validators.personName,
          capitalization: TextCapitalization.words,
        ),
        if (withDocument) ...[
          _gap,
          SelectField<String>(
            label: 'Tipo de documento *',
            items: SelectField.fromOptions(Options.guardianDocuments),
            value: data.documentType,
            onChanged: (v) => data.documentType = v ?? 'CC',
          ),
          _gap,
          DraftTextField(
            label: 'Número de documento *',
            value: data.documentNumber,
            onChanged: (v) => data.documentNumber = v,
            validator: Validators.document,
            keyboardType: TextInputType.number,
            hint: 'Sin puntos',
          ),
        ],
        _gap,
        DraftTextField(
          label: 'Celular (WhatsApp) *',
          value: data.phone,
          onChanged: (v) => data.phone = v,
          validator: Validators.phone,
          keyboardType: TextInputType.phone,
          hint: '321 854 3957',
        ),
        _gap,
        DraftTextField(
          label: 'Otro celular (opcional)',
          value: data.altPhone,
          onChanged: (v) => data.altPhone = v,
          validator: _optionalPhone,
          keyboardType: TextInputType.phone,
        ),
        _gap,
        DraftTextField(
          label: 'Dirección *',
          value: data.address,
          onChanged: (v) => data.address = v,
          validator: _required,
          keyboardType: TextInputType.streetAddress,
        ),
        _gap,
        DraftTextField(label: 'Barrio (opcional)', value: data.neighborhood, onChanged: (v) => data.neighborhood = v),
        _gap,
        DraftTextField(label: 'Ciudad *', value: data.city, onChanged: (v) => data.city = v, validator: _required),
        _gap,
        SelectField<String>(
          label: 'Parentesco con el deportista *',
          items: SelectField.fromOptions(Options.relationships),
          value: data.relationship,
          onChanged: (v) => data.relationship = v,
          validator: _requiredChoice,
        ),
      ],
    );
  }
}

/// Fields of one child, with the jersey selector (free numbers of the category its birth date and sex give).
class PlayerFields extends StatefulWidget {
  const PlayerFields({super.key, required this.data, this.reserved = const [], this.refresh = 0, this.onChanged, this.today});

  final PlayerData data;

  /// Numbers that brothers or sisters of this form already picked in the same category.
  final List<int> reserved;

  /// Increase it to reload the free numbers (after a 409).
  final int refresh;

  /// Called when the jersey number or its category changes (the parent form recomputes the reserved numbers).
  final VoidCallback? onChanged;
  final DateTime? today;

  @override
  State<PlayerFields> createState() => _PlayerFieldsState();
}

class _PlayerFieldsState extends State<PlayerFields> {
  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final now = widget.today ?? DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DraftTextField(
          label: 'Nombres *',
          value: data.firstNames,
          onChanged: (v) => data.firstNames = v,
          validator: Validators.personName,
          capitalization: TextCapitalization.words,
        ),
        _gap,
        DraftTextField(
          label: 'Apellidos *',
          value: data.lastNames,
          onChanged: (v) => data.lastNames = v,
          validator: Validators.personName,
          capitalization: TextCapitalization.words,
        ),
        _gap,
        SelectField<String>(
          label: 'Tipo de documento *',
          items: SelectField.fromOptions(Options.playerDocuments),
          value: data.documentType,
          onChanged: (v) => data.documentType = v ?? 'TI',
        ),
        _gap,
        DraftTextField(
          label: 'Número de documento *',
          value: data.documentNumber,
          onChanged: (v) => data.documentNumber = v,
          validator: Validators.document,
          keyboardType: TextInputType.number,
          hint: 'Sin puntos',
        ),
        _gap,
        DateField(
          label: 'Fecha de nacimiento *',
          value: data.birthDate,
          firstDate: DateTime(now.year - 20),
          lastDate: DateTime(now.year - 3, now.month, now.day),
          validator: (v) => Validators.birthDate(v, today: now),
          onChanged: (v) => setState(() => data.birthDate = v),
        ),
        _gap,
        ChoiceField(
          label: 'Sexo *',
          options: Options.sexes,
          value: data.sex,
          validator: _requiredChoice,
          onChanged: (v) => setState(() => data.sex = v),
        ),
        _gap,
        JerseySelector(
          birthDate: data.birthDate,
          sex: data.sex,
          value: data.jerseyNumber,
          reserved: widget.reserved,
          refresh: widget.refresh,
          onChanged: (number) {
            data.jerseyNumber = number;
            widget.onChanged?.call();
          },
          onCategory: (categoryId) {
            data.jerseyCategoryId = categoryId;
            widget.onChanged?.call();
          },
        ),
        _gap,
        DraftTextField(label: 'Colegio *', value: data.schoolName, onChanged: (v) => data.schoolName = v, validator: _required),
        _gap,
        SelectField<String>(
          label: 'Jornada escolar *',
          items: SelectField.fromOptions(Options.schoolShifts),
          value: data.schoolShift,
          onChanged: (v) => data.schoolShift = v,
          validator: _requiredChoice,
        ),
        _gap,
        DraftTextField(label: 'EPS *', value: data.eps, onChanged: (v) => data.eps = v, validator: _required, hint: 'Ej. Nueva EPS'),
        _gap,
        SelectField<String>(
          label: 'RH (opcional)',
          items: [for (final t in Options.bloodTypes) DropdownMenuItem(value: t, child: Text(t))],
          value: data.bloodType,
          onChanged: (v) => data.bloodType = v,
        ),
        _gap,
        DraftTextField(label: 'Alergias (opcional)', value: data.allergies, onChanged: (v) => data.allergies = v, maxLines: 3),
        _gap,
        DraftTextField(
          label: 'Condiciones médicas u observaciones (opcional)',
          value: data.medicalNotes,
          onChanged: (v) => data.medicalNotes = v,
          maxLines: 3,
        ),
        _gap,
        DraftTextField(
          label: 'Contacto de emergencia *',
          value: data.emergencyName,
          onChanged: (v) => data.emergencyName = v,
          validator: (v) => Validators.personName(v, min: 3),
          capitalization: TextCapitalization.words,
          hint: 'Nombre completo',
        ),
        _gap,
        DraftTextField(
          label: 'Celular de emergencia *',
          value: data.emergencyPhone,
          onChanged: (v) => data.emergencyPhone = v,
          validator: Validators.phone,
          keyboardType: TextInputType.phone,
        ),
      ],
    );
  }
}

/// Jersey number from the free ones (1-100) of the child's category. It appears after the birth date and sex,
/// reloads when they change, and clears a number that is no longer free.
class JerseySelector extends ConsumerStatefulWidget {
  const JerseySelector({
    super.key,
    required this.birthDate,
    required this.sex,
    required this.value,
    required this.onChanged,
    this.onCategory,
    this.reserved = const [],
    this.refresh = 0,
  });

  final DateTime? birthDate;
  final String? sex;
  final int? value;
  final ValueChanged<int?> onChanged;
  final ValueChanged<int?>? onCategory;
  final List<int> reserved;
  final int refresh;

  @override
  ConsumerState<JerseySelector> createState() => _JerseySelectorState();
}

class _JerseySelectorState extends ConsumerState<JerseySelector> {
  JerseyNumbers? _numbers;
  bool _loading = false;
  String? _error;
  Timer? _debounce;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(JerseySelector old) {
    super.didUpdateWidget(old);
    if (old.birthDate != widget.birthDate || old.sex != widget.sex || old.refresh != widget.refresh) _schedule();
    _clearIfNotOffered();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  List<int> get _options {
    final reserved = widget.reserved.toSet();
    return [for (final n in _numbers?.available ?? const <int>[]) if (!reserved.contains(n)) n];
  }

  void _schedule() {
    _debounce?.cancel();
    if (widget.birthDate == null || widget.sex == null) {
      if (_numbers != null) setState(() => _numbers = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final numbers =
          await ref.read(publicRepositoryProvider).jerseyNumbers(birthDate: widget.birthDate!, sex: widget.sex!);
      if (!mounted || request != _request) return;
      setState(() {
        _numbers = numbers;
        _loading = false;
      });
      widget.onCategory?.call(numbers.categoryId);
      _clearIfNotOffered();
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = 'No pudimos cargar los números. Toca para reintentar.';
      });
    }
  }

  void _clearIfNotOffered() {
    final value = widget.value;
    if (value != null && _numbers != null && !_options.contains(value)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (widget.birthDate == null || widget.sex == null) {
      return const SelectField<int>(
        label: 'Número de camiseta *',
        items: [],
        value: null,
        onChanged: _ignore,
        enabled: false,
        hint: 'Primero la fecha de nacimiento y el sexo',
      );
    }
    final options = _options;
    final numbers = _numbers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectField<int>(
          key: ValueKey('jersey-${numbers?.categoryId}-${options.length}-${widget.value}'),
          label: 'Número de camiseta *',
          items: [for (final n in options) DropdownMenuItem(value: n, child: Text('$n'))],
          value: options.contains(widget.value) ? widget.value : null,
          hint: _loading ? 'Buscando números libres…' : 'Elige un número',
          enabled: !_loading && options.isNotEmpty,
          validator: (v) => v == null ? 'Elige el número de camiseta.' : null,
          onChanged: widget.onChanged,
        ),
        const SizedBox(height: AppSpace.xs),
        if (_error != null)
          TextButton(onPressed: _load, child: Text(_error!))
        else if (numbers != null)
          Text(
            numbers.categoryName == null
                ? 'No hay categoría para esa fecha de nacimiento.'
                : '${options.length} números libres en ${numbers.categoryName}.',
            style: text.bodySmall,
          ),
      ],
    );
  }
}

void _ignore(int? _) {}
