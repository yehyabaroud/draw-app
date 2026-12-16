import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class GuideImage {
  const GuideImage({
    required this.outline,
    required this.photo,
    required this.width,
    required this.height,
  });

  final Uint8List outline;
  final Uint8List photo;
  final int width;
  final int height;
}

Future<GuideImage> buildGuide(
  Uint8List bytes, {
  required double detail,
  required int thickness,
}) {
  return Isolate.run(
    () => _buildGuide(
      bytes,
      detail.clamp(0, 1).toDouble(),
      thickness.clamp(0, 4).toInt(),
    ),
  );
}

GuideImage _buildGuide(Uint8List bytes, double detail, int thickness) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('unsupported image');
  }

  final prepared = _prepare(decoded);
  if (prepared.width < 2 || prepared.height < 2) {
    throw const FormatException('image is too small');
  }

  final photo = img.encodePng(prepared, level: 1, filter: img.PngFilter.none);
  final blurred = img.gaussianBlur(img.Image.from(prepared), radius: 2);
  final outline = _outlinePng(blurred, detail: detail, thickness: thickness);

  return GuideImage(
    outline: outline,
    photo: photo,
    width: prepared.width,
    height: prepared.height,
  );
}

img.Image _prepare(img.Image source) {
  final oriented = img.bakeOrientation(source);
  final fitted = _fit(oriented, 840);
  if (fitted.format == img.Format.uint8 &&
      fitted.numChannels >= 3 &&
      !fitted.hasPalette) {
    return fitted;
  }
  return fitted.convert(format: img.Format.uint8, numChannels: 3);
}

img.Image _fit(img.Image source, int maxSide) {
  final longest = math.max(source.width, source.height);
  if (longest <= maxSide) return source;
  final scale = maxSide / longest;
  return img.copyResize(
    source,
    width: math.max(1, (source.width * scale).round()),
    height: math.max(1, (source.height * scale).round()),
    interpolation: img.Interpolation.average,
  );
}

Uint8List _outlinePng(
  img.Image image, {
  required double detail,
  required int thickness,
}) {
  final width = image.width;
  final height = image.height;
  final pixels = image.toUint8List();
  final channels = image.numChannels;
  final stride = image.rowStride == 0 ? width * channels : image.rowStride;
  final count = width * height;
  final luminance = Float32List(count);

  for (var y = 0; y < height; y++) {
    final row = y * stride;
    for (var x = 0; x < width; x++) {
      final index = row + x * channels;
      final red = pixels[index];
      final green = channels == 1 ? red : pixels[index + 1];
      final blue = channels == 1 ? red : pixels[index + 2];
      luminance[y * width + x] =
          (0.299 * red + 0.587 * green + 0.114 * blue) / 255;
    }
  }

  final gradientX = Float32List(count);
  final gradientY = Float32List(count);
  final magnitude = Float32List(count);

  double sample(int x, int y) {
    if (x < 0) x = 0;
    if (y < 0) y = 0;
    if (x >= width) x = width - 1;
    if (y >= height) y = height - 1;
    return luminance[y * width + x];
  }

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final topLeft = sample(x - 1, y - 1);
      final top = sample(x, y - 1);
      final topRight = sample(x + 1, y - 1);
      final left = sample(x - 1, y);
      final right = sample(x + 1, y);
      final bottomLeft = sample(x - 1, y + 1);
      final bottom = sample(x, y + 1);
      final bottomRight = sample(x + 1, y + 1);
      final dx =
          -topLeft - 2 * left - bottomLeft + topRight + 2 * right + bottomRight;
      final dy =
          -topLeft - 2 * top - topRight + bottomLeft + 2 * bottom + bottomRight;
      final index = y * width + x;
      gradientX[index] = dx;
      gradientY[index] = dy;
      magnitude[index] = math.sqrt(dx * dx + dy * dy);
    }
  }

  final thin = Float32List(count);
  for (var y = 1; y < height - 1; y++) {
    for (var x = 1; x < width - 1; x++) {
      final index = y * width + x;
      final strength = magnitude[index];
      if (strength < 0.08) continue;
      final dx = gradientX[index];
      final dy = gradientY[index];
      final absX = dx.abs();
      final absY = dy.abs();
      late final double before;
      late final double after;
      if (absY >= absX * 1.5) {
        before = magnitude[index - width];
        after = magnitude[index + width];
      } else if (absX >= absY * 1.5) {
        before = magnitude[index - 1];
        after = magnitude[index + 1];
      } else if (dx * dy >= 0) {
        before = magnitude[index - width - 1];
        after = magnitude[index + width + 1];
      } else {
        before = magnitude[index - width + 1];
        after = magnitude[index + width - 1];
      }
      if (strength >= before && strength >= after) {
        thin[index] = strength;
      }
    }
  }

  final high = _lerp(1.15, 0.35, detail);
  final low = high * 0.42;
  final keep = Uint8List(count);
  final stack = <int>[];

  for (var y = 1; y < height - 1; y++) {
    for (var x = 1; x < width - 1; x++) {
      final index = y * width + x;
      final strength = thin[index];
      if (strength >= high) {
        keep[index] = 2;
        stack.add(index);
      } else if (strength >= low) {
        keep[index] = 1;
      }
    }
  }

  var cursor = 0;
  while (cursor < stack.length) {
    final index = stack[cursor++];
    final x = index % width;
    final y = index ~/ width;
    for (var dy = -1; dy <= 1; dy++) {
      final nextY = y + dy;
      if (nextY <= 0 || nextY >= height - 1) continue;
      for (var dx = -1; dx <= 1; dx++) {
        final nextX = x + dx;
        if (nextX <= 0 || nextX >= width - 1) continue;
        final neighbor = nextY * width + nextX;
        if (keep[neighbor] != 1) continue;
        keep[neighbor] = 2;
        stack.add(neighbor);
      }
    }
  }

  final mask = Uint8List(count);
  for (var index = 0; index < count; index++) {
    if (keep[index] == 2) mask[index] = 1;
  }
  _dilate(mask, width, height, thickness);

  final outline = img.Image(width: width, height: height, numChannels: 4);
  img.fill(outline, color: img.ColorRgba8(0, 0, 0, 0));
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (mask[y * width + x] == 0) continue;
      outline.setPixelRgba(x, y, 255, 255, 255, 255);
    }
  }

  return img.encodePng(outline, level: 1, filter: img.PngFilter.none);
}

void _dilate(Uint8List mask, int width, int height, int radius) {
  if (radius <= 0) return;
  final source = Uint8List.fromList(mask);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (source[y * width + x] == 0) continue;
      final y0 = math.max(0, y - radius);
      final y1 = math.min(height - 1, y + radius);
      final x0 = math.max(0, x - radius);
      final x1 = math.min(width - 1, x + radius);
      for (var yy = y0; yy <= y1; yy++) {
        final row = yy * width;
        for (var xx = x0; xx <= x1; xx++) {
          mask[row + xx] = 1;
        }
      }
    }
  }
}

double _lerp(double start, double end, double amount) {
  return start + (end - start) * amount;
}
