import 'zoomable_view.dart';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/models.dart';
import '../theme/shapes.dart';
import '../util/viewfinder_math.dart';

/// Decoded photos kept in memory, so a tile that is rebuilt (the strip tile
/// turning into a stack, R-C.75) shows its photo in the same frame instead of
/// waiting for the database. The same `Uint8List` is handed out each time, so
/// the decoded image is shared too. Holds the 80 newest photos.
abstract final class PhotoCache {
  static final _items = <String, StoredPhoto>{};

  static StoredPhoto? get(String id) => _items[id];

  static void put(StoredPhoto photo) {
    _items.remove(photo.id);
    _items[photo.id] = photo;
    while (_items.length > 80) {
      _items.remove(_items.keys.first);
    }
  }

  static void remove(String id) => _items.remove(id);
}

/// A stored photo cut to the framing mask of its step (the bright area of the
/// viewfinder), filling the space it is given. The saved photo is not changed.
/// Bundled sample photos have no size on record and show whole.
class MaskedPhoto extends ConsumerWidget {
  const MaskedPhoto({
    super.key,
    required this.id,
    required this.insets,
    this.cacheWidth,
    this.wholeOverBlur = false,
  });

  /// Show the whole cut-out inside the box (contain) and fill what is left
  /// with a blurred, darkened copy of the same cut-out (Figma 306:11652).
  final bool wholeOverBlur;

  final String id;

  /// The step's mask as fractions of the camera view (`CaptureStepInfo.frame`).
  final EdgeInsets insets;

  /// Decode width of the whole photo; keep it a few times the tile width.
  final int? cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (id.startsWith('asset:') && !wholeOverBlur) {
      return Image.asset(id.substring(6), fit: BoxFit.cover, cacheWidth: cacheWidth);
    }
    final cached = PhotoCache.get(id);
    if (cached != null) {
      return MaskedPhotoView(
        photo: cached,
        insets: insets,
        cacheWidth: cacheWidth,
        wholeOverBlur: wholeOverBlur,
      );
    }
    return FutureBuilder<StoredPhoto?>(
      future: id.startsWith('asset:') ? _asset(id) : ref.read(repositoryProvider).getPhoto(id),
      builder: (context, snap) {
        final photo = snap.data;
        if (photo == null) return const SizedBox.shrink();
        PhotoCache.put(photo);
        return MaskedPhotoView(
          photo: photo,
          insets: insets,
          cacheWidth: cacheWidth,
          wholeOverBlur: wholeOverBlur,
        );
      },
    );
  }

  /// A bundled sample photo, sized so it can be cut like a stored one.
  static Future<StoredPhoto?> _asset(String id) async {
    final bytes = (await rootBundle.load(id.substring(6))).buffer.asUint8List();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final photo = StoredPhoto(id: id, jpeg: bytes, width: image.width, height: image.height);
    image.dispose();
    codec.dispose();
    return photo;
  }
}

class MaskedPhotoView extends StatelessWidget {
  const MaskedPhotoView({
    super.key,
    required this.photo,
    required this.insets,
    required this.cacheWidth,
    required this.wholeOverBlur,
  });
  final StoredPhoto photo;
  final EdgeInsets insets;
  final int? cacheWidth;
  final bool wholeOverBlur;

  @override
  Widget build(BuildContext context) {
    final crop = maskCropOfPhoto(photo.width, photo.height, insets);
    return LayoutBuilder(
      builder: (context, box) {
        final cropW = crop.width * photo.width;
        final cropH = crop.height * photo.height;
        final coverScale = (box.maxWidth / cropW) > (box.maxHeight / cropH)
            ? box.maxWidth / cropW
            : box.maxHeight / cropH;
        final containScale = (box.maxWidth / cropW) < (box.maxHeight / cropH)
            ? box.maxWidth / cropW
            : box.maxHeight / cropH;

        // The crop centred in the box at [scale], the rest of the photo clipped.
        Widget layer(double scale) {
          final fullW = photo.width * scale;
          final fullH = photo.height * scale;
          final left = -crop.left * fullW + (box.maxWidth - cropW * scale) / 2;
          final top = -crop.top * fullH + (box.maxHeight - cropH * scale) / 2;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: left,
                top: top,
                width: fullW,
                height: fullH,
                child: Image.memory(
                  photo.jpeg,
                  fit: BoxFit.fill,
                  cacheWidth: cacheWidth,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ],
          );
        }

        if (!wholeOverBlur) return layer(coverScale);
        // Figma 306:11652: the blurred copy fills the box, a 50% black layer
        // darkens it, and the sharp cut-out sits whole on top.
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12, tileMode: TileMode.clamp),
                child: layer(coverScale),
              ),
            ),
            const ColoredBox(color: Color(0x80000000)),
            layer(containScale),
          ],
        );
      },
    );
  }
}

/// The square a photo sheet shows its picture in (Figma 871:56305: 372 px wide,
/// 24 px corners). It is always square and takes the most the space allows;
/// [child] is a photo cut to the framing mask, so what shows is what the
/// camera view framed. [blur] softens it (a blurry capture, R-C.12); [overlays]
/// sit on the square, such as a delete button.
class SquareFrame extends StatelessWidget {
  const SquareFrame({
    super.key,
    required this.child,
    this.radius = 24,
    this.blur = false,
    this.overlays = const [],
  });

  final Widget child;
  final double radius;
  final bool blur;
  final List<Widget> overlays;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: Corners.all(radius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                // The photo can be zoomed in place (R-X.18).
                if (blur)
                  ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                    child: ZoomableView(child: child),
                  )
                else
                  ZoomableView(child: child),
              ],
            ),
          ),
          ...overlays,
        ],
      ),
    ),
  );
}
