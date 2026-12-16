import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Extra built-in drawings unlocked by a rewarded ad.
class ExtraDrawingsUnlock extends ChangeNotifier {
  bool unlocked = false;

  static const ids = {
    'lion',
    'car',
    'tree',
    'heart',
    'sun',
    'boat',
  };

  bool isLocked(String id) => ids.contains(id) && !unlocked;

  Future<void> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      if ((await file.readAsString()).trim() != '1') return;
      unlocked = true;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> grant() async {
    if (unlocked) return;
    unlocked = true;
    notifyListeners();
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString('1');
    } catch (_) {}
  }

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}extra_drawings.txt');
  }
}
