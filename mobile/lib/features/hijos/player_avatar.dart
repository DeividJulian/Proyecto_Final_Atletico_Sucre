import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/player.dart';
import '../../ui/theme.dart';
import '../../ui/tokens.dart';
import 'children_providers.dart';

/// Round photo of the child, or their initials when there is no photo.
class PlayerAvatar extends ConsumerWidget {
  const PlayerAvatar({super.key, required this.player, this.size = AppSizes.avatar});

  final Player player;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ClubPalette.of(context);
    final photo = player.hasPhoto ? ref.watch(childPhotoProvider(player.id)).valueOrNull : null;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Semantics(
      label: 'Foto de ${player.firstNames}',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: palette.dark,
          border: Border.all(color: palette.gold, width: AppSpace.xs - 1),
          // Decoded at the shown size (not the camera size): less memory on low-end phones
          image: photo == null
              ? null
              : DecorationImage(image: ResizeImage(MemoryImage(photo), width: pixels), fit: BoxFit.cover),
        ),
        alignment: Alignment.center,
        child: photo == null
            ? ExcludeSemantics(
                child: Text(
                  player.initials,
                  textScaler: TextScaler.noScaling, // the circle has a fixed size
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: palette.goldLight, fontSize: size * 0.34),
                ),
              )
            : null,
      ),
    );
  }
}
