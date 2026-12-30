import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;

// La ruta RGBA evita texturas negras en visores web sin aceleración de vídeo.
// Flutter conserva la imagen decodificada en su caché por ruta.
class PortraitAsset extends ImageProvider<String> {
  const PortraitAsset(this.path);
  final String path;

  @override
  Future<String> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture('attra-photo/$path');

  @override
  ImageStreamCompleter loadImage(String key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    final data = await rootBundle.load(path);
    final image = img.decodeJpg(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    if (image == null) throw StateError('No se pudo leer el retrato local.');
    final result = Completer<ImageInfo>();
    ui.decodeImageFromPixels(
      image.getBytes(order: img.ChannelOrder.rgba, alpha: 255),
      image.width,
      image.height,
      ui.PixelFormat.rgba8888,
      (pixels) => result.complete(ImageInfo(image: pixels)),
    );
    return result.future;
  }
}
