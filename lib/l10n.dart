import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'translations.dart';

class AppLanguage {
  const AppLanguage({
    required this.code,
    required this.nativeName,
    required this.englishName,
    this.rtl = false,
  });

  final String code;
  final String nativeName;
  final String englishName;
  final bool rtl;
}

const appLanguages = <AppLanguage>[
  AppLanguage(code: 'ar', nativeName: 'العربية', englishName: 'Arabic', rtl: true),
  AppLanguage(code: 'en', nativeName: 'English', englishName: 'English'),
  AppLanguage(code: 'es', nativeName: 'Español', englishName: 'Spanish'),
  AppLanguage(code: 'zh', nativeName: '简体中文', englishName: 'Chinese'),
  AppLanguage(code: 'hi', nativeName: 'हिन्दी', englishName: 'Hindi'),
  AppLanguage(code: 'fr', nativeName: 'Français', englishName: 'French'),
  AppLanguage(code: 'pt', nativeName: 'Português', englishName: 'Portuguese'),
  AppLanguage(code: 'ru', nativeName: 'Русский', englishName: 'Russian'),
  AppLanguage(code: 'de', nativeName: 'Deutsch', englishName: 'German'),
  AppLanguage(code: 'ja', nativeName: '日本語', englishName: 'Japanese'),
  AppLanguage(code: 'id', nativeName: 'Bahasa Indonesia', englishName: 'Indonesian'),
  AppLanguage(code: 'tr', nativeName: 'Türkçe', englishName: 'Turkish'),
  AppLanguage(code: 'ko', nativeName: '한국어', englishName: 'Korean'),
  AppLanguage(code: 'it', nativeName: 'Italiano', englishName: 'Italian'),
  AppLanguage(code: 'vi', nativeName: 'Tiếng Việt', englishName: 'Vietnamese'),
  AppLanguage(code: 'th', nativeName: 'ไทย', englishName: 'Thai'),
  AppLanguage(code: 'pl', nativeName: 'Polski', englishName: 'Polish'),
  AppLanguage(code: 'nl', nativeName: 'Nederlands', englishName: 'Dutch'),
  AppLanguage(code: 'uk', nativeName: 'Українська', englishName: 'Ukrainian'),
  AppLanguage(code: 'fa', nativeName: 'فارسی', englishName: 'Persian', rtl: true),
];

final _languageByCode = {for (final lang in appLanguages) lang.code: lang};

bool isSupportedLanguage(String code) => _languageByCode.containsKey(code);

AppLanguage? languageForCode(String code) => _languageByCode[code];

class LocaleController extends ChangeNotifier {
  Locale locale = const Locale('ar');

  String get code => locale.languageCode;

  bool get isRtl => languageForCode(code)?.rtl ?? false;

  Future<void> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final next = (await file.readAsString()).trim();
      if (!isSupportedLanguage(next) || next == code) return;
      locale = Locale(next);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setCode(String next) async {
    if (!isSupportedLanguage(next) || next == code) return;
    locale = Locale(next);
    notifyListeners();
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(next);
    } catch (_) {}
  }

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}language.txt');
  }
}

class LocaleScope extends InheritedNotifier<LocaleController> {
  const LocaleScope({
    required LocaleController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static LocaleController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LocaleScope>();
    assert(scope != null, 'LocaleScope is missing');
    return scope!.notifier!;
  }
}

class S {
  const S(this.code);

  final String code;

  static S of(BuildContext context) => S(LocaleScope.of(context).code);

  String _v(String key) {
    return kStrings[code]?[key] ?? kStrings['en']?[key] ?? key;
  }

  String get saveFailed => _v('saveFailed');
  String get galleryFailed => _v('galleryFailed');
  String get unreadable => _v('unreadable');
  String get outlineFailed => _v('outlineFailed');
  String get openFailed => _v('openFailed');
  String get savedOpenFailed => _v('savedOpenFailed');
  String get deleteTitle => _v('deleteTitle');
  String get deleteBody => _v('deleteBody');
  String get cancel => _v('cancel');
  String get delete => _v('delete');
  String get deleteFailed => _v('deleteFailed');
  String get savedSheetTitle => _v('savedSheetTitle');
  String get savedSheetEmpty => _v('savedSheetEmpty');
  String get readyToTrace => _v('readyToTrace');
  String get tapToStart => _v('tapToStart');
  String get savedPhotos => _v('savedPhotos');
  String photoCount(int count) => _v('photoCount').replaceAll('{n}', '$count');
  String get back => _v('back');
  String get adjustOutline => _v('adjustOutline');
  String get previewBeforeCamera => _v('previewBeforeCamera');
  String get anotherPhoto => _v('anotherPhoto');
  String get preparing => _v('preparing');
  String get linePreview => _v('linePreview');
  String get lineDetail => _v('lineDetail');
  String get clearerLines => _v('clearerLines');
  String get moreDetail => _v('moreDetail');
  String get lineThickness => _v('lineThickness');
  String get thin => _v('thin');
  String get medium => _v('medium');
  String get thick => _v('thick');
  String get thicker => _v('thicker');
  String thickness(int value) => switch (value) {
    0 => thin,
    1 => medium,
    2 => thick,
    _ => thicker,
  };
  String get cameraTip => _v('cameraTip');
  String get openCamera => _v('openCamera');
  String get cameraBadge => _v('cameraBadge');
  String get headerHint => _v('headerHint');
  String get uploadFromDevice => _v('uploadFromDevice');
  String get stepPick => _v('stepPick');
  String get stepAdjust => _v('stepAdjust');
  String get stepDraw => _v('stepDraw');
  String get fromApp => _v('fromApp');
  String get myPhotos => _v('myPhotos');
  String get pickFromGallery => _v('pickFromGallery');
  String get pickSubtitle => _v('pickSubtitle');
  String get noUploadsYet => _v('noUploadsYet');
  String get noUploadsBody => _v('noUploadsBody');
  String get openGallery => _v('openGallery');
  String get noCamera => _v('noCamera');
  String get cameraDesktop => _v('cameraDesktop');
  String get cameraFailed => _v('cameraFailed');
  String get cameraPermission => _v('cameraPermission');
  String get cameraUsage => _v('cameraUsage');
  String get photosUsage => _v('photosUsage');
  String get flashUnavailable => _v('flashUnavailable');
  String get howToDraw => _v('howToDraw');
  String get flash => _v('flash');
  String get unlock => _v('unlock');
  String get lock => _v('lock');
  String get dragPhoto => _v('dragPhoto');
  String get dragOutline => _v('dragOutline');
  String get photoLocked => _v('photoLocked');
  String get outlineLocked => _v('outlineLocked');
  String get outlineLockedShort => _v('outlineLockedShort');
  String get outlineTools => _v('outlineTools');
  String get outlineMode => _v('outlineMode');
  String get lightPhoto => _v('lightPhoto');
  String get lightPhotoHint => _v('lightPhotoHint');
  String get outlineHint => _v('outlineHint');
  String get lineColor => _v('lineColor');
  String get photoClarity => _v('photoClarity');
  String get lineClarity => _v('lineClarity');
  String get cameraZoom => _v('cameraZoom');
  String get resetPlace => _v('resetPlace');
  String get letsDraw => _v('letsDraw');
  String get tryAgain => _v('tryAgain');
  String get settings => _v('settings');
  String get language => _v('language');
  String get chooseLanguage => _v('chooseLanguage');
  String get legal => _v('legal');
  String get support => _v('support');
  String get privacyPolicy => _v('privacyPolicy');
  String get termsAndConditions => _v('termsAndConditions');
  String get aboutUs => _v('aboutUs');
  String get contactUs => _v('contactUs');
  String get contactIntro => _v('contactIntro');
  String get sendEmail => _v('sendEmail');
  String get emailFailed => _v('emailFailed');
  String get watchAd => _v('watchAd');
  String get unlockExtrasTitle => _v('unlockExtrasTitle');
  String get unlockExtrasBody => _v('unlockExtrasBody');
  String get rewardedFailed => _v('rewardedFailed');
  String get extraUnlocked => _v('extraUnlocked');
  String get lockedBadge => _v('lockedBadge');
  String get aboutLead => _v('aboutLead');
  String get privacyBody => _v('privacyBody');
  String get termsBody => _v('termsBody');
  String get aboutBody => _v('aboutBody');

  List<String> get helpSteps => [
    _v('help1'),
    _v('help2'),
    _v('help3'),
    _v('help4'),
    _v('help5'),
  ];

  String drawing(String id) => _v('drawing_$id');
}

IconData backArrow(BuildContext context) {
  return Directionality.of(context) == TextDirection.rtl
      ? Icons.arrow_forward
      : Icons.arrow_back;
}

IconData forwardChevron(BuildContext context) {
  return Directionality.of(context) == TextDirection.rtl
      ? Icons.arrow_back_ios_new
      : Icons.arrow_forward_ios;
}
