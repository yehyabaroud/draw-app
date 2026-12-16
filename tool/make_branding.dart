import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  const sourcePath =
      r'C:\Users\GF63\.cursor\projects\c-Users-GF63-Desktop-Draw-app\assets\Gemini_Generated_Image_emeu8oemeu8oemeu-30fe6d70-cf03-4b2d-8f22-34a73ccec5af.jpg';
  final decoded = img.decodeImage(File(sourcePath).readAsBytesSync());
  if (decoded == null) {
    stderr.writeln('Could not read the icon image.');
    exit(1);
  }

  final source = img.bakeOrientation(decoded);
  final background = source.getPixel(1, 1);
  var minX = source.width;
  var minY = source.height;
  var maxX = 0;
  var maxY = 0;

  bool isArtwork(img.Pixel pixel) {
    final red = pixel.r.toInt();
    final green = pixel.g.toInt();
    final blue = pixel.b.toInt();
    final maxChannel = red > green
        ? (red > blue ? red : blue)
        : (green > blue ? green : blue);
    final minChannel = red < green
        ? (red < blue ? red : blue)
        : (green < blue ? green : blue);
    final saturation = maxChannel - minChannel;
    final luma = (red + green + blue) / 3;
    return saturation > 22 || luma < 198;
  }

  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      if (!isArtwork(source.getPixel(x, y))) continue;
      if (x < minX) minX = x;
      if (y < minY) minY = y;
      if (x > maxX) maxX = x;
      if (y > maxY) maxY = y;
    }
  }

  const margin = 18;
  minX = (minX - margin).clamp(0, source.width - 1);
  minY = (minY - margin).clamp(0, source.height - 1);
  maxX = (maxX + margin).clamp(0, source.width - 1);
  maxY = (maxY + margin).clamp(0, source.height - 1);

  final crop = img.copyCrop(
    source,
    x: minX,
    y: minY,
    width: maxX - minX + 1,
    height: maxY - minY + 1,
  );
  final side = crop.width > crop.height ? crop.width : crop.height;
  final square = img.Image(width: side, height: side, numChannels: 4);
  img.fill(
    square,
    color: img.ColorRgba8(
      background.r.toInt(),
      background.g.toInt(),
      background.b.toInt(),
      255,
    ),
  );
  img.compositeImage(
    square,
    crop,
    dstX: (side - crop.width) ~/ 2,
    dstY: (side - crop.height) ~/ 2,
  );

  stdout.writeln(
    'crop ${crop.width}x${crop.height} at $minX,$minY '
    'background ${background.r.toInt()},${background.g.toInt()},${background.b.toInt()}',
  );

  final root = Directory.current.path;
  void write(String relativePath, img.Image image) {
    final file = File('$root${Platform.pathSeparator}$relativePath');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(img.encodePng(image));
  }

  img.Image sized(int size) {
    return img.copyResize(
      square,
      width: size,
      height: size,
      interpolation: img.Interpolation.cubic,
    );
  }

  img.Image foreground(int size) {
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 0));
    final iconSize = (size * 0.74).round();
    final icon = sized(iconSize);
    img.compositeImage(
      canvas,
      icon,
      dstX: (size - iconSize) ~/ 2,
      dstY: (size - iconSize) ~/ 2,
    );
    return canvas;
  }

  const launchers = {
    'android/app/src/main/res/mipmap-mdpi/ic_launcher.png': 48,
    'android/app/src/main/res/mipmap-hdpi/ic_launcher.png': 72,
    'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png': 96,
    'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png': 144,
    'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png': 192,
  };
  launchers.forEach((path, size) => write(path, sized(size)));

  const adaptive = {
    'android/app/src/main/res/mipmap-mdpi/ic_launcher_foreground.png': 108,
    'android/app/src/main/res/mipmap-hdpi/ic_launcher_foreground.png': 162,
    'android/app/src/main/res/mipmap-xhdpi/ic_launcher_foreground.png': 216,
    'android/app/src/main/res/mipmap-xxhdpi/ic_launcher_foreground.png': 324,
    'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png': 432,
  };
  adaptive.forEach((path, size) => write(path, foreground(size)));

  const splash = {
    'android/app/src/main/res/drawable-mdpi/splash_icon.png': 160,
    'android/app/src/main/res/drawable-hdpi/splash_icon.png': 240,
    'android/app/src/main/res/drawable-xhdpi/splash_icon.png': 320,
    'android/app/src/main/res/drawable-xxhdpi/splash_icon.png': 480,
    'android/app/src/main/res/drawable-xxxhdpi/splash_icon.png': 640,
  };
  splash.forEach((path, size) => write(path, sized(size)));

  write('assets/brand/icon.png', sized(512));
  write('web/favicon.png', sized(32));
  write('web/icons/Icon-192.png', sized(192));
  write('web/icons/Icon-512.png', sized(512));
  write('web/icons/Icon-maskable-192.png', foreground(192));
  write('web/icons/Icon-maskable-512.png', foreground(512));

  const ios = {
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@1x.png': 20,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png': 40,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@3x.png': 60,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@1x.png': 29,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@2x.png': 58,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@3x.png': 87,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@1x.png': 40,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@2x.png': 80,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@3x.png': 120,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@2x.png': 120,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png': 180,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@1x.png': 76,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@2x.png': 152,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-83.5x83.5@2x.png':
        167,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png':
        1024,
  };
  ios.forEach((path, size) => write(path, sized(size)));

  write(
    'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage.png',
    sized(200),
  );
  write(
    'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@2x.png',
    sized(400),
  );
  write(
    'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png',
    sized(600),
  );

  final windowsIcon = File(
    '$root${Platform.pathSeparator}windows${Platform.pathSeparator}runner${Platform.pathSeparator}resources${Platform.pathSeparator}app_icon.ico',
  );
  windowsIcon.writeAsBytesSync(img.encodeIco(sized(256)));
}
