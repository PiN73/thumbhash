import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_thumbhash/flutter_thumbhash.dart';

// A 4x4 orange square with a transparent left half.
const _hash = '5fuCBQBYWEB2d4UHRxiGkJAIcHuIiId4eA==';

void main() {
  testWidgets('preserves transparency and premultiplies partial alpha',
      (tester) async {
    final provider = ThumbHash.fromBase64(_hash).toImage();
    await tester.precache(provider);
    await tester.pumpWidget(Image(image: provider));
    final image = tester.widget<RawImage>(find.byType(RawImage)).image;
    if (image == null) fail('Expected the cached image');
    final bytes = await tester.runAsync(image.toByteData);
    if (bytes == null) fail('Could not read the decoded pixels');

    List<int> pixel(int x) {
      final offset = (image.height ~/ 2 * image.width + x) * 4;
      return bytes.buffer.asUint8List(bytes.offsetInBytes + offset, 4);
    }

    // Sample the transparent side, the soft edge and the opaque side.
    expect(pixel(8), [0, 0, 0, 0]);
    expect(pixel(15), [125, 63, 32, 125]);
    expect(pixel(24), [254, 129, 66, 255]);
  });

  testWidgets('equal hashes reuse the cached image on the first frame',
      (tester) async {
    await tester.precache(ThumbHash.fromBase64(_hash).toImage());
    final hash = ThumbHash.fromIntList(base64.decode(_hash));
    await tester.pumpWidget(Image(image: hash.toImage()));

    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });

  testWidgets('invalid dimensions reach the error builder and leave the cache',
      (tester) async {
    final provider = ThumbHash.fromBytes(Uint8List(24)).toImage();
    await tester.pumpWidget(Image(
      image: provider,
      errorBuilder: (context, error, stackTrace) {
        expect(error, isA<FormatException>());
        return const SizedBox.shrink();
      },
    ));
    await tester.pumpAndSettle();

    expect(find.byType(SizedBox), findsOneWidget);
    final status = await provider.obtainCacheStatus(
      configuration: ImageConfiguration.empty,
    );
    expect(status?.untracked, isTrue);
  });

  test('cache keys use only the supplied byte view and survive mutation',
      () async {
    final bytes = base64.decode(_hash);
    final buffer = Uint8List.fromList([0, ...bytes, 0]);
    final view = ByteData.view(buffer.buffer, 1, bytes.length);
    final provider = ThumbHash.fromBytes(view).toImage();
    final key = await provider.obtainKey(ImageConfiguration.empty);
    buffer.fillRange(0, buffer.length, 0);

    final same = ThumbHash.fromBytes(bytes).toImage();
    bytes[0] ^= 1;
    final other = ThumbHash.fromBytes(bytes).toImage();
    expect(key, await same.obtainKey(ImageConfiguration.empty));
    expect(key, isNot(await other.obtainKey(ImageConfiguration.empty)));
  });
}

extension on WidgetTester {
  Future<void> precache(ImageProvider provider) async {
    await pumpWidget(const SizedBox());
    final context = element(find.byType(SizedBox));
    await runAsync(() => precacheImage(provider, context));
    await pump(); // Let precacheImage remove its listener.
  }
}
