import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/media.dart';
import '../../data/repositories/admin_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import 'admin_screens.dart';
import 'admin_widgets.dart';

final recentGalleryProvider = FutureProvider.autoDispose<List<Json>>((ref) => ref.read(adminRepositoryProvider).recentGallery());

/// How a gallery image is loaded (the screenshot tests replace it with a bundled image: no network there).
final galleryImageProvider = Provider<ImageProvider Function(String url)>((ref) => (url) => NetworkImage(url));

/// Tags not tied to a category (the website groups the gallery with them too).
const generalTags = ['club', 'femenino', 'torneos', 'eventos'];

/// "Subir foto a la galería": camera or phone gallery, optional title and description, a tag, and the latest
/// photos with the option to delete. Ordering and editing the whole gallery stay on the website.
class AdminGalleryScreen extends ConsumerWidget {
  const AdminGalleryScreen({super.key});

  Future<void> _upload(BuildContext context, WidgetRef ref) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const GalleryUploadSheet(),
    );
    if (saved == true) {
      ref.invalidate(recentGalleryProvider);
      if (context.mounted) showMessage(context, 'Foto publicada en la galería del sitio.');
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Json item) async {
    if (!await confirmAction(context, title: 'Eliminar foto', message: '"${item['title']}" dejará de verse en el sitio.', ok: 'Eliminar')) {
      return;
    }
    try {
      await ref.read(adminRepositoryProvider).removeGalleryItem(item['id'] as int);
      ref.invalidate(recentGalleryProvider);
    } catch (error) {
      if (context.mounted) showMessage(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(recentGalleryProvider);
    final repository = ref.watch(adminRepositoryProvider);
    final image = ref.watch(galleryImageProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Galería')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(recentGalleryProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            PrimaryButton(label: 'Subir foto a la galería', icon: Icons.add_a_photo_outlined, onPressed: () => _upload(context, ref)),
            const SizedBox(height: AppSpace.sm),
            Text('Para ordenar o editar toda la galería, usa el panel del sitio web.', style: text.bodySmall),
            const SizedBox(height: AppSpace.lg),
            const SectionTitle('Últimas fotos'),
            items.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(recentGalleryProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: 'Todavía no hay fotos en la galería.', icon: Icons.photo_library_outlined)
                  : ResponsiveGrid(
                      children: [
                        for (final item in list)
                          AppCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
                                  child: AspectRatio(
                                    aspectRatio: 4 / 3,
                                    child: Image(
                                      image: image(repository.galleryImageUrl('${item['media_url']}')),
                                      fit: BoxFit.cover,
                                      semanticLabel: '${item['title']}',
                                      errorBuilder: (_, __, ___) => const ColoredBox(
                                        color: Colors.black12,
                                        child: Icon(Icons.broken_image_outlined, size: AppSizes.touch),
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.sm, AppSpace.sm),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${item['title']}', style: text.titleSmall),
                                            if (item['caption'] != null) Text('${item['caption']}', style: text.bodySmall),
                                            if (item['tag'] != null) ...[
                                              const SizedBox(height: AppSpace.xs),
                                              StatusBadge(label: '${item['tag']}', kind: BadgeKind.neutral),
                                            ],
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Eliminar foto',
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
            ),
          ],
        ),
      ),
    );
  }
}

class GalleryUploadSheet extends ConsumerStatefulWidget {
  const GalleryUploadSheet({super.key});

  @override
  ConsumerState<GalleryUploadSheet> createState() => GalleryUploadSheetState();
}

@visibleForTesting
class GalleryUploadSheetState extends ConsumerState<GalleryUploadSheet> {
  String? photoPath;
  String title = '';
  String caption = '';
  String? tag = 'club';
  bool _saving = false;
  String? _error;

  Future<void> _pick() async {
    final path = await ref.read(mediaPickerProvider).pick(context);
    if (path != null) {
      // Validate file size (max 5 MB after compression) and type
      final file = File(path);
      final bytes = await file.length();
      const maxBytes = 5 * 1024 * 1024; // 5 MB
      if (bytes > maxBytes) {
        if (mounted) setState(() => _error = 'La imagen supera 5 MB. Elige otra.');
        return;
      }
      final ext = path.split('.').last.toLowerCase();
      if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
        if (mounted) setState(() => _error = 'Solo se aceptan JPG, PNG o WEBP.');
        return;
      }
      if (mounted) setState(() {
        photoPath = path;
        _error = null;
      });
    }
  }

  Future<void> save() async {
    final path = photoPath;
    if (path == null) {
      setState(() => _error = 'Primero toma o elige la foto.');
      return;
    }
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).uploadGalleryPhoto(path, title: title, caption: caption, tag: tag);
      if (mounted) await Navigator.maybePop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(adminCategoriesProvider).valueOrNull ?? const [];
    final tags = [...generalTags, for (final c in categories) c.name];
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final path = photoPath;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + insets),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Subir foto a la galería', style: Theme.of(context).textTheme.titleLarge),
            Text('Se reduce en el celular antes de enviarla (máximo 1600 px).', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpace.md),
            if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
            if (path != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black12, child: Icon(Icons.image_outlined)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
            ],
            SecondaryButton(
              label: path == null ? 'Tomar o elegir la foto' : 'Cambiar la foto',
              icon: Icons.photo_camera_outlined,
              onPressed: _saving ? null : _pick,
            ),
            const SizedBox(height: AppSpace.md),
            TextFormField(
              onChanged: (v) => title = v,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Título (opcional)'),
            ),
            TextFormField(
              onChanged: (v) => caption = v,
              maxLength: 300,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Descripción (opcional)'),
            ),
            SelectField<String>(
              label: 'Categoría o etiqueta',
              items: [for (final t in tags) DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis))],
              value: tags.contains(tag) ? tag : null,
              onChanged: (v) => setState(() => tag = v),
            ),
            const SizedBox(height: AppSpace.lg),
            PrimaryButton(label: _saving ? 'Subiendo…' : 'Publicar foto', busy: _saving, onPressed: save),
          ],
        ),
      ),
    );
  }
}
