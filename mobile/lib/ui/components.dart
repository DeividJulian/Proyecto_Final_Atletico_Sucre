import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/server_status.dart';
import 'theme.dart';
import 'tokens.dart';

// ---------------------------------------------------------------- buttons

/// Main action (red). Full width by default; [busy] shows a small spinner and blocks double taps.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onPressed, this.icon, this.busy = false, this.expand = true});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final child = _ButtonContent(label: label, icon: icon, busy: busy, color: Theme.of(context).colorScheme.onPrimary);
    final button = FilledButton(onPressed: busy ? null : onPressed, child: child);
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Secondary action (black outline).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, this.onPressed, this.icon, this.expand = true});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final button = OutlinedButton(onPressed: onPressed, child: _ButtonContent(label: label, icon: icon));
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Green WhatsApp action (wa.me links).
class WhatsAppButton extends StatelessWidget {
  const WhatsAppButton({super.key, required this.label, required this.onPressed, this.expand = true});

  final String label;
  final VoidCallback onPressed;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = ClubPalette.of(context);
    final button = FilledButton(
      style: FilledButton.styleFrom(backgroundColor: palette.whatsapp, foregroundColor: Colors.white),
      onPressed: onPressed,
      child: _ButtonContent(label: label, icon: Icons.chat_outlined),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({required this.label, this.icon, this.busy = false, this.color});

  final String label;
  final IconData? icon;
  final bool busy;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final leading = busy
        ? SizedBox.square(
            dimension: AppSizes.spinner,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
          )
        : (icon == null ? null : Icon(icon, size: 20));
    // Long labels and big text scales wrap instead of overflowing
    final text = Flexible(child: Text(label, textAlign: TextAlign.center, softWrap: true));
    if (leading == null) return Row(mainAxisSize: MainAxisSize.min, children: [text]);
    return Row(mainAxisSize: MainAxisSize.min, children: [leading, const SizedBox(width: AppSpace.sm), text]);
  }
}

// ---------------------------------------------------------------- status badge

enum BadgeKind { success, warning, danger, neutral }

/// Small coloured label: pending, approved, up to date, overdue…
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.kind});

  final String label;
  final BadgeKind kind;

  /// Enrollment status of a child.
  factory StatusBadge.enrollment(String status, String label) => StatusBadge(
        label: label,
        kind: switch (status) {
          'approved' => BadgeKind.success,
          'pending' => BadgeKind.warning,
          'rejected' || 'inactive' => BadgeKind.danger,
          _ => BadgeKind.neutral,
        },
      );

  /// Payment situation.
  factory StatusBadge.account({required bool upToDate}) => StatusBadge(
        label: upToDate ? 'Al día' : 'En mora',
        kind: upToDate ? BadgeKind.success : BadgeKind.danger,
      );

  @override
  Widget build(BuildContext context) {
    final palette = ClubPalette.of(context);
    final (background, foreground) = switch (kind) {
      BadgeKind.success => (palette.successContainer, palette.success),
      BadgeKind.warning => (palette.warningContainer, palette.warning),
      BadgeKind.danger => (palette.dangerContainer, palette.danger),
      BadgeKind.neutral => (palette.neutralContainer, palette.neutral),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm + AppSpace.xxs, vertical: AppSpace.xxs + 1),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: foreground),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

// ---------------------------------------------------------------- texts

/// Uppercase section title inside cards ("HORARIO Y SEDE").
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Text(text.toUpperCase(), style: Theme.of(context).textTheme.titleLarge),
    );
  }
}

/// Label above its value (player sheet). Long values wrap.
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs + AppSpace.xxs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: text.labelMedium),
          const SizedBox(height: AppSpace.xxs),
          Text(value, style: text.titleSmall),
        ],
      ),
    );
  }
}

/// Card with the standard inner padding.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.color, this.padding = const EdgeInsets.all(AppSpace.lg)});

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Card(color: color, child: onTap == null ? content : InkWell(onTap: onTap, child: content));
  }
}

/// Coloured message box (errors, hints).
class NoticeBox extends StatelessWidget {
  const NoticeBox({super.key, required this.message, this.kind = BadgeKind.danger});

  final String message;
  final BadgeKind kind;

  @override
  Widget build(BuildContext context) {
    final palette = ClubPalette.of(context);
    final (background, foreground) = switch (kind) {
      BadgeKind.success => (palette.successContainer, palette.success),
      BadgeKind.warning => (palette.warningContainer, palette.warning),
      BadgeKind.danger => (palette.dangerContainer, palette.danger),
      BadgeKind.neutral => (palette.neutralContainer, palette.neutral),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border(left: BorderSide(color: foreground, width: AppSpace.xs)),
      ),
      child: Text(message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: foreground)),
    );
  }
}

// ---------------------------------------------------------------- loading, empty, error

/// Grey placeholder block (static: no shimmer animation, light on low-end phones).
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.height = AppSpace.lg, this.width = double.infinity, this.radius = AppRadius.sm});

  final double height;
  final double width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: ClubPalette.of(context).neutralContainer,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Skeleton of a list of cards while the data loads.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.items = 3});

  final int items;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Cargando',
      child: Column(
        children: [
          for (var i = 0; i < items; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.md),
            const AppCard(
              child: Row(
                children: [
                  SkeletonBox(height: AppSizes.avatar, width: AppSizes.avatar, radius: AppRadius.pill),
                  SizedBox(width: AppSpace.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(height: 18, width: 180),
                        SizedBox(height: AppSpace.sm),
                        SkeletonBox(height: 14, width: 110),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nothing to show yet.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message, this.icon = Icons.inbox_outlined, this.action});

  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        children: [
          Icon(icon, size: AppSizes.touch, color: scheme.onSurfaceVariant),
          const SizedBox(height: AppSpace.md),
          Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          if (action != null) ...[const SizedBox(height: AppSpace.lg), action!],
        ],
      ),
    );
  }
}

/// Error with "Reintentar".
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        children: [
          Icon(Icons.cloud_off_outlined, size: AppSizes.touch, color: scheme.onSurfaceVariant),
          const SizedBox(height: AppSpace.md),
          Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: AppSpace.lg),
          SecondaryButton(label: 'Reintentar', icon: Icons.refresh, onPressed: onRetry, expand: false),
        ],
      ),
    );
  }
}

/// "Conectando con el servidor…" while Render wakes up (above every screen, inside the status bar area).
class ServerBanner extends ConsumerWidget {
  const ServerBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(serverStatusProvider);
    if (status != ServerStatus.waking && status != ServerStatus.offline) return const SizedBox.shrink();
    final waking = status == ServerStatus.waking;
    final palette = ClubPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: palette.dark,
      child: SafeArea(
        bottom: false,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: AppSizes.touch),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: waking ? palette.gold : Theme.of(context).colorScheme.primary, width: 2),
            ),
          ),
          child: Row(
            children: [
              if (waking) ...[
                SizedBox.square(
                  dimension: AppSizes.spinner,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: palette.gold),
                ),
                const SizedBox(width: AppSpace.md),
              ],
              Expanded(
                child: Text(
                  waking
                      ? 'Conectando con el servidor… La primera vez puede tardar hasta un minuto.'
                      : 'No pudimos conectar con el servidor.',
                  style: text.bodySmall?.copyWith(color: Colors.white),
                ),
              ),
              if (!waking)
                TextButton(
                  onPressed: () => ref.read(serverStatusProvider.notifier).retry(),
                  child: Text('Reintentar', style: TextStyle(color: palette.goldLight)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The club crest (optimised 256 px WEBP).
class ClubCrest extends StatelessWidget {
  const ClubCrest({super.key, this.size = AppSizes.crest});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/escudo_256.webp',
      width: size,
      height: size,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
      semanticLabel: 'Escudo del Club Atlético Sucre',
    );
  }
}
