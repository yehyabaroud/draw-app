import 'package:draw_app/guide_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('outline follows the edge of a solid shape', () async {
    final canvas = img.Image(width: 100, height: 100, numChannels: 3);
    img.fill(canvas, color: img.ColorRgb8(250, 250, 250));
    img.fillRect(
      canvas,
      x1: 25,
      y1: 25,
      x2: 75,
      y2: 75,
      color: img.ColorRgb8(10, 10, 10),
    );

    final guide = await buildGuide(
      img.encodePng(canvas),
      detail: 0.45,
      thickness: 1,
    );

    expect(guide.width, 100);
    expect(guide.height, 100);
    expect(guide.photo, isNotEmpty);

    final outline = img.decodePng(guide.outline);
    expect(outline, isNotNull);

    var opaque = 0;
    var edgeHits = 0;
    var centerHits = 0;
    for (var y = 0; y < outline!.height; y++) {
      for (var x = 0; x < outline.width; x++) {
        if (outline.getPixel(x, y).a == 0) continue;
        opaque++;
        final onEdge =
            (x - 25).abs() <= 6 ||
            (x - 75).abs() <= 6 ||
            (y - 25).abs() <= 6 ||
            (y - 75).abs() <= 6;
        final inside = x > 36 && x < 64 && y > 36 && y < 64;
        if (onEdge) edgeHits++;
        if (inside) centerHits++;
      }
    }

    expect(opaque, greaterThan(40));
    expect(edgeHits, greaterThan(opaque * 0.7));
    expect(centerHits, lessThan(opaque * 0.1));
  });
}
