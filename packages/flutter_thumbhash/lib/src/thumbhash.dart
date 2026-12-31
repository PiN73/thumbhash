import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:thumbhash/thumbhash.dart' as thumbhash;

/// Represents ThumbHash instance, contains byte data for image placeholder
class ThumbHash {
  final Uint8List _data;

  ThumbHash._(this._data);

  /// Constructs ThumbHash instance from byte data
  /// ```
  /// final bytes = Uint8List.fromList([0xDC, 0xE7, 0x11, 0x25, 0x80, 0x78, 0x77, 0x78, 0x7F, 0x88, 0x87, 0x87, 0x78, 0x48, 0x77, 0x78, 0x88, 0x70, 0xFA, 0x3D, 0xC0]);
  /// final hash = ThumbHash.fromBytes(bytes);
  /// ```
  factory ThumbHash.fromBytes(TypedData bytes) {
    // Keep a stable snapshot of this view for the image cache.
    return ThumbHash.fromIntList(Uint8List.sublistView(bytes));
  }

  /// Constructs ThumbHash instance from byte data stored in `List<int>`
  /// ```
  /// final list = [0xDC, 0xE7, 0x11, 0x25, 0x80, 0x78, 0x77, 0x78, 0x7F, 0x88, 0x87, 0x87, 0x78, 0x48, 0x77, 0x78, 0x88, 0x70, 0xFA, 0x3D, 0xC0];
  /// final hash = ThumbHash.fromIntList(list);
  /// ```
  factory ThumbHash.fromIntList(List<int> list) {
    return ThumbHash._(Uint8List.fromList(list));
  }

  /// Constructs ThumbHash instance from byte data stored in base64-decoded `String`
  /// ```
  /// final str = '3OcRJYB4d3h/iIeHeEh3eIhw+j3A';
  /// final hash = ThumbHash.fromBase64(str);
  /// ```
  factory ThumbHash.fromBase64(String encoded) {
    return ThumbHash._(base64.decode(base64.normalize(encoded)));
  }

  /// Creates an [ImageProvider] that preserves transparency and shares
  /// Flutter's image cache across identical ThumbHash values.
  ///
  /// ```
  /// Image(
  ///   image: hash.toImage(),
  /// )
  /// ```
  ImageProvider toImage() => _ThumbHashImage(_data);

  /// Returns average color of the image represented by the ThumbHash instance
  Color toAverageColor() {
    final color = thumbhash.thumbHashToAverageRGBA(_data);
    return Color.fromARGB(
      color.a * 0xff ~/ 1,
      color.r * 0xff ~/ 1,
      color.g * 0xff ~/ 1,
      color.b * 0xff ~/ 1,
    );
  }

  /// Returns approximate aspect ratio of the image represented by the ThumbHash instance
  double toApproximateAspectRatio() {
    return thumbhash.thumbHashToApproximateAspectRatio(_data);
  }
}

class _ThumbHashImage extends ImageProvider<_ThumbHashImage> {
  _ThumbHashImage(this._data);

  final Uint8List _data;

  // Uint8List compares by identity. Each byte fits in one string code unit.
  late final String _key = String.fromCharCodes(_data);

  @override
  bool operator ==(Object other) =>
      other is _ThumbHashImage && other._key == _key;

  @override
  int get hashCode => _key.hashCode;

  @override
  Future<_ThumbHashImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_ThumbHashImage key, Function decode) {
    return OneFrameImageStreamCompleter(key._load());
  }

  // Flutter versions before 3.10 call load instead of loadImage.
  ImageStreamCompleter load(_ThumbHashImage key, Function decode) =>
      loadImage(key, decode);

  Future<ImageInfo> _load() async {
    try {
      return await Future<ImageInfo>(_decode);
    } catch (_) {
      // A failed decode would otherwise stay pending in the image cache.
      await evict();
      rethrow;
    }
  }

  Future<ImageInfo> _decode() {
    final pixels = thumbhash.thumbHashToRGBA(_data);
    if (pixels.width == 0 || pixels.height == 0) {
      throw const FormatException('Invalid ThumbHash dimensions');
    }

    // ThumbHash returns straight RGBA. Flutter's rgba8888 expects RGB
    // premultiplied by alpha, including zero RGB for transparent pixels.
    final rgba = pixels.rgba;
    for (var i = 0; i < rgba.length; i += 4) {
      final alpha = rgba[i + 3] / 255;
      rgba[i] = (rgba[i] * alpha).round();
      rgba[i + 1] = (rgba[i + 1] * alpha).round();
      rgba[i + 2] = (rgba[i + 2] * alpha).round();
    }

    final result = Completer<ImageInfo>();
    ui.decodeImageFromPixels(
      rgba,
      pixels.width,
      pixels.height,
      ui.PixelFormat.rgba8888,
      (image) => result.complete(ImageInfo(image: image)),
    );
    return result.future;
  }
}
