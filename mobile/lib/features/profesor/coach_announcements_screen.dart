import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/links.dart';
import '../../data/models/staff.dart';
import '../../data/repositories/coach_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import 'coach_providers.dart';

/// Notices for the coach's categories (an admin can also publish for the whole club). Each one can be shared in
/// the category's WhatsApp group.
class CoachAnnouncementsScreen extends ConsumerWidget {
  const CoachAnnouncementsScreen({super.key, this.allowGeneral = false});

  /// Admins may publish notices for the whole club (no category).
  final bool allowGeneral;

  Future<void> _edit(BuildContext context, WidgetRef ref, {AnnouncementItem? item}) async {
    final categories = await ref.read(coachCategoriesProvider.future);
    if (!context.mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => AnnouncementForm(item: item, categories: categories, allowGeneral: allowGeneral),
    );
    if (saved == true) ref.invalidate(coachAnnouncementsProvider);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, AnnouncementItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar aviso'),
        content: Text('¿Eliminar "${item.title}"? Las familias dejarán de verlo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(coachRepositoryProvider).deleteAnnouncement(item.id);
    ref.invalidate(coachAnnouncementsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(coachAnnouncementsProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Avisos')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(coachAnnouncementsProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            PrimaryButton(label: 'Publicar un aviso', icon: Icons.add, onPressed: () => _edit(context, ref)),
            const SizedBox(height: AppSpace.lg),
            items.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(coachAnnouncementsProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: 'Todavía no has publicado avisos.', icon: Icons.campaign_outlined)
                  : ResponsiveGrid(
                      children: [
                        for (final item in list)
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: StatusBadge(
                                    label: item.categoryName ?? 'Todo el club',
                                    kind: item.categoryName == null ? BadgeKind.danger : BadgeKind.neutral,
                                  ),
                                ),
                                const SizedBox(height: AppSpace.sm),
                                Text(item.title, style: text.titleMedium),
                                Text(Formats.date(item.createdAt), style: text.bodySmall),
                                const SizedBox(height: AppSpace.sm),
                                Text(item.body),
                                const SizedBox(height: AppSpace.md),
                                WhatsAppButton(label: 'Compartir por WhatsApp', onPressed: () => Links.open(Links.share(item.shareText()))),
                                const SizedBox(height: AppSpace.sm),
                                Wrap(
                                  spacing: AppSpace.sm,
                                  children: [
                                    TextButton(onPressed: () => _edit(context, ref, item: item), child: const Text('Editar')),
                                    TextButton(onPressed: () => _delete(context, ref, item), child: const Text('Eliminar')),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class AnnouncementForm extends ConsumerStatefulWidget {
  const AnnouncementForm({super.key, this.item, required this.categories, this.allowGeneral = false});

  final AnnouncementItem? item;
  final List<CategoryItem> categories;
  final bool allowGeneral;

  @override
  ConsumerState<AnnouncementForm> createState() => _AnnouncementFormState();
}

class _AnnouncementFormState extends ConsumerState<AnnouncementForm> {
  final _form = GlobalKey<FormState>();
  late int? _category = widget.item?.categoryId ?? (widget.allowGeneral ? null : widget.categories.firstOrNull?.id);
  late String _title = widget.item?.title ?? '';
  late String _body = widget.item?.body ?? '';
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(coachRepositoryProvider).saveAnnouncement(id: widget.item?.id, categoryId: _category, title: _title, body: _body);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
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
              Text(widget.item == null ? 'Nuevo aviso' : 'Editar aviso', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpace.md),
              if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
              SelectField<int?>(
                label: 'Para',
                items: [
                  if (widget.allowGeneral) const DropdownMenuItem<int?>(value: null, child: Text('Todo el club')),
                  for (final c in widget.categories) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                ],
                value: _category,
                onChanged: (v) => _category = v,
                validator: (v) => v == null && !widget.allowGeneral ? 'Elige la categoría.' : null,
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                initialValue: _title,
                onChanged: (v) => _title = v,
                validator: (v) => (v ?? '').trim().length < 3 ? 'Escribe un título (mínimo 3 caracteres).' : null,
                decoration: const InputDecoration(labelText: 'Título'),
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                initialValue: _body,
                onChanged: (v) => _body = v,
                minLines: 3,
                maxLines: 8,
                validator: (v) => (v ?? '').trim().length < 3 ? 'Escribe el mensaje.' : null,
                decoration: const InputDecoration(labelText: 'Mensaje'),
              ),
              const SizedBox(height: AppSpace.lg),
              PrimaryButton(label: _saving ? 'Guardando…' : 'Publicar', busy: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
