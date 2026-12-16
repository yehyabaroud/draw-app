import 'dart:io';
import 'dart:typed_data';

import 'package:draw_app/saved_drawings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saves an uploaded image and opens it again', () async {
    final folder = await Directory.systemTemp.createTemp('draw_saved');
    addTearDown(() => folder.delete(recursive: true));
    final store = SavedImageStore(directory: folder);
    final bytes = Uint8List.fromList(const [9, 8, 7, 6, 5]);

    final saved = await store.save(bytes);
    final listed = await store.list();

    expect(listed, hasLength(1));
    expect(listed.single.id, saved.id);
    expect(await store.load(saved), bytes);

    await store.delete(saved);
    expect(await store.list(), isEmpty);
    expect(store.load(saved), throwsA(isA<FileSystemException>()));
  });
}
