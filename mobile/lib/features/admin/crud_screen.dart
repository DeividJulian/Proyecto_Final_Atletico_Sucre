import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/options.dart';
import '../../data/repositories/admin_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import 'admin_widgets.dart';

enum FieldKind { text, multiline, number, toggle, select, time }

/// One field of a catalog form (Factory of simple CRUD screens, like the website's CrudPage).
class FieldSpec {
  const FieldSpec(this.key, this.label, {this.kind = FieldKind.text, this.required = false, this.options = const [], this.initial, this.optionsLoader});

  final String key;
  final String label;
  final FieldKind kind;
  final bool required;
  final List<Option> options;
  final Object? initial;

  /// Options that come from the API (e.g. categories and venues of a training session).
  final Future<List<Option>> Function(AdminRepository repository)? optionsLoader;
}

class CrudConfig {
  const CrudConfig({
    required this.title,
    required this.endpoint,
    required this.fields,
    required this.titleOf,
    this.subtitleOf,
    this.newLabel = 'Agregar',
  });

  final String title;
  final String endpoint;
  final List<FieldSpec> fields;
  final String Function(Json item) titleOf;
  final String Function(Json item)? subtitleOf;
  final String newLabel;
}

final crudListProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, endpoint) {
  return ref.read(adminRepositoryProvider).list(endpoint);
});

/// List + create / edit / delete of one catalog.
class CrudList extends ConsumerWidget {
  const CrudList({super.key, required this.config});

  final CrudConfig config;

  Future<void> _edit(BuildContext context, WidgetRef ref, [Json? item]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => CrudForm(config: config, item: item),
    );
    if (saved == true) ref.invalidate(crudListProvider(config.endpoint));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Json item) async {
    if (!await confirmAction(context, title: 'Eliminar', message: '¿Eliminar "${config.titleOf(item)}"?', ok: 'Eliminar')) return;
    try {
      await ref.read(adminRepositoryProvider).remove(config.endpoint, item['id'] as int);
      ref.invalidate(crudListProvider(config.endpoint));
    } catch (error) {
      if (context.mounted) showMessage(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(crudListProvider(config.endpoint));
    final text = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(crudListProvider(config.endpoint).future),
      child: PageList(
        maxWidth: AppSizes.wideContentWidth,
        children: [
          PrimaryButton(label: config.newLabel, icon: Icons.add, onPressed: () => _edit(context, ref)),
          const SizedBox(height: AppSpace.lg),
          items.when(
            loading: () => const SkeletonList(),
            error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(crudListProvider(config.endpoint))),
            data: (list) => list.isEmpty
                ? const EmptyState(message: 'Todavía no hay registros.')
                : ResponsiveGrid(
                    children: [
                      for (final item in list)
                        AppCard(
                          onTap: () => _edit(context, ref, item),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(config.titleOf(item), style: text.titleSmall),
                                    if (config.subtitleOf != null) Text(config.subtitleOf!(item), style: text.bodySmall),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Eliminar',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _delete(context, ref, item),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class CrudForm extends ConsumerStatefulWidget {
  const CrudForm({super.key, required this.config, this.item});

  final CrudConfig config;
  final Json? item;

  @override
  ConsumerState<CrudForm> createState() => _CrudFormState();
}

class _CrudFormState extends ConsumerState<CrudForm> {
  final _form = GlobalKey<FormState>();
  late final Json _values = {
    for (final f in widget.config.fields) f.key: widget.item?[f.key] ?? f.initial,
  };
  final Map<String, List<Option>> _loaded = {};
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final field in widget.config.fields) {
      final loader = field.optionsLoader;
      if (loader != null) {
        loader(ref.read(adminRepositoryProvider)).then((options) {
          if (mounted) setState(() => _loaded[field.key] = options);
        });
      }
    }
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    // Start from the stored item so fields this form does not show (e.g. a coach's credentials) are kept.
    final data = <String, dynamic>{...?widget.item}..remove('id');
    for (final f in widget.config.fields) {
      final value = _values[f.key];
      data[f.key] = switch (f.kind) {
        FieldKind.number => value == null || '$value'.trim().isEmpty ? null : int.tryParse('$value'.trim()),
        FieldKind.text || FieldKind.multiline || FieldKind.time => value == null || '$value'.trim().isEmpty ? null : '$value'.trim(),
        _ => value,
      };
    }
    try {
      await ref.read(adminRepositoryProvider).save(widget.config.endpoint, widget.item?['id'] as int?, data);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(FieldSpec f) {
    String? required(Object? v) => f.required && (v == null || '$v'.trim().isEmpty) ? 'Este campo es obligatorio.' : null;
    switch (f.kind) {
      case FieldKind.toggle:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label),
          value: _values[f.key] == true,
          onChanged: (v) => setState(() => _values[f.key] = v),
        );
      case FieldKind.select:
        final options = f.optionsLoader == null ? f.options : (_loaded[f.key] ?? const <Option>[]);
        final current = _values[f.key]?.toString();
        return SelectField<String>(
          label: f.label,
          items: SelectField.fromOptions(options),
          value: options.any((o) => o.value == current) ? current : null,
          validator: required,
          onChanged: (v) => setState(() => _values[f.key] = v == null ? null : (int.tryParse(v) ?? v)),
        );
      default:
        return TextFormField(
          initialValue: _values[f.key] == null ? '' : '${_values[f.key]}'.replaceFirst(RegExp(r':00$'), ''),
          minLines: f.kind == FieldKind.multiline ? 3 : 1,
          maxLines: f.kind == FieldKind.multiline ? 8 : 1,
          keyboardType: switch (f.kind) {
            FieldKind.number => TextInputType.number,
            FieldKind.time => TextInputType.datetime,
            FieldKind.multiline => TextInputType.multiline,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(labelText: f.label, hintText: f.kind == FieldKind.time ? '14:30' : null),
          validator: (v) {
            final missing = required(v);
            if (missing != null) return missing;
            if (f.kind == FieldKind.time && (v ?? '').isNotEmpty && !RegExp(r'^\d{1,2}:\d{2}$').hasMatch(v!.trim())) {
              return 'Escribe la hora así: 14:30';
            }
            if (f.kind == FieldKind.number && (v ?? '').trim().isNotEmpty && int.tryParse(v!.trim()) == null) {
              return 'Escribe un número.';
            }
            return null;
          },
          onChanged: (v) => _values[f.key] = v,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + insets),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.item == null ? widget.config.newLabel : 'Editar', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpace.md),
              if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
              for (final f in widget.config.fields) ...[_field(f), const SizedBox(height: AppSpace.md)],
              PrimaryButton(label: _saving ? 'Guardando…' : 'Guardar', busy: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
