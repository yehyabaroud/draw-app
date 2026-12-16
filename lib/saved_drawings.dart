import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class SavedDrawing {
  const SavedDrawing({required this.id, required this.savedAt});

  final String id;
  final DateTime savedAt;
}

class SavedImageStore {
  SavedImageStore({Directory? directory}) : _override = directory;

  final Directory? _override;
  Directory? _cached;

  Future<SavedDrawing> save(Uint8List bytes) async {
    final folder = await _folder();
    final drawing = SavedDrawing(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      savedAt: DateTime.now(),
    );
    await _imageFile(folder, drawing.id).writeAsBytes(bytes, flush: true);
    final images = await _readIndex(folder);
    images.add(drawing);
    images.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    await _writeIndex(folder, images);
    return drawing;
  }

  Future<List<SavedDrawing>> list() async {
    final folder = await _folder();
    final images = await _readIndex(folder);
    final existing = <SavedDrawing>[];
    for (final image in images) {
      if (await _imageFile(folder, image.id).exists()) {
        existing.add(image);
      }
    }
    existing.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return existing;
  }

  Future<Uint8List> load(SavedDrawing image) async {
    final file = _imageFile(await _folder(), image.id);
    if (!await file.exists()) {
      throw const FileSystemException('saved image is missing');
    }
    return file.readAsBytes();
  }

  Future<void> delete(SavedDrawing image) async {
    final folder = await _folder();
    final file = _imageFile(folder, image.id);
    if (await file.exists()) {
      await file.delete();
    }
    final images = await _readIndex(folder);
    images.removeWhere((item) => item.id == image.id);
    await _writeIndex(folder, images);
  }

  Future<Directory> _folder() async {
    final override = _override;
    if (override != null) {
      if (!await override.exists()) {
        await override.create(recursive: true);
      }
      return override;
    }

    final cached = _cached;
    if (cached != null) return cached;

    final folder = await _resolveFolder();
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    _cached = folder;
    return folder;
  }

  Future<Directory> _resolveFolder() async {
    for (final lookup in <Future<Directory> Function()>[
      getApplicationSupportDirectory,
      getApplicationDocumentsDirectory,
    ]) {
      try {
        final root = await lookup();
        final folder = Directory(
          '${root.path}${Platform.pathSeparator}saved_drawings',
        );
        if (await _canWrite(folder)) return folder;
      } catch (_) {}
    }

    final fallback = _fallbackFolder();
    if (await _canWrite(fallback)) return fallback;

    return Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}draw_app${Platform.pathSeparator}saved_drawings',
    );
  }

  Future<bool> _canWrite(Directory folder) async {
    try {
      if (!await folder.exists()) {
        await folder.create(recursive: true);
      }
      final probe = File(
        '${folder.path}${Platform.pathSeparator}.write_test',
      );
      await probe.writeAsString('ok', flush: true);
      if (await probe.exists()) {
        await probe.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Directory _fallbackFolder() {
    if (Platform.isWindows) {
      final base =
          Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['APPDATA'] ??
          Directory.current.path;
      return Directory(_join(base, ['DrawApp', 'saved_drawings']));
    }
    if (Platform.isAndroid) {
      return Directory(
        '/data/user/0/com.drawapp.draw_app/files/saved_drawings',
      );
    }
    if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? Directory.current.path;
      return Directory(
        _join(home, [
          'Library',
          'Application Support',
          'DrawApp',
          'saved_drawings',
        ]),
      );
    }
    final home = Platform.environment['HOME'] ?? Directory.current.path;
    return Directory(
      _join(home, ['.local', 'share', 'draw_app', 'saved_drawings']),
    );
  }

  String _join(String base, List<String> parts) {
    return [base, ...parts].join(Platform.pathSeparator);
  }

  File _imageFile(Directory folder, String id) {
    return File('${folder.path}${Platform.pathSeparator}$id.img');
  }

  File _indexFile(Directory folder) {
    return File('${folder.path}${Platform.pathSeparator}index.json');
  }

  Future<List<SavedDrawing>> _readIndex(Directory folder) async {
    final file = _indexFile(folder);
    if (!await file.exists()) return [];
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! List) return [];
      final images = <SavedDrawing>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['id'];
        final savedAt = item['savedAt'];
        if (id is! String || savedAt is! String) continue;
        final parsed = DateTime.tryParse(savedAt);
        if (parsed == null) continue;
        images.add(SavedDrawing(id: id, savedAt: parsed));
      }
      return images;
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeIndex(Directory folder, List<SavedDrawing> images) async {
    final payload = [
      for (final image in images)
        {'id': image.id, 'savedAt': image.savedAt.toUtc().toIso8601String()},
    ];
    await _indexFile(folder).writeAsString(jsonEncode(payload));
  }
}
