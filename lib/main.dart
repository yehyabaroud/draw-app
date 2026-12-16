import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'ads.dart';
import 'app_colors.dart';
import 'l10n.dart';
import 'splash_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(AdPlacements.start());
  runApp(const DrawApp());
}

class DrawApp extends StatefulWidget {
  const DrawApp({super.key});

  @override
  State<DrawApp> createState() => _DrawAppState();
}

class _DrawAppState extends State<DrawApp> {
  final LocaleController _locale = LocaleController();

  @override
  void initState() {
    super.initState();
    _locale.addListener(_onLocale);
    _locale.load();
  }

  @override
  void dispose() {
    _locale.removeListener(_onLocale);
    _locale.dispose();
    super.dispose();
  }

  void _onLocale() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.accent,
          surface: AppColors.paper,
        ).copyWith(
          primary: AppColors.accent,
          onPrimary: Colors.white,
          surface: AppColors.paper,
        );
    final rtl = _locale.isRtl;

    return LocaleScope(
      controller: _locale,
      child: MaterialApp(
        title: 'Draw: Ar Easy Draw',
        debugShowCheckedModeBanner: false,
        locale: Locale(_locale.code),
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: scheme,
          scaffoldBackgroundColor: AppColors.paper,
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        builder: (context, child) {
          return Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          );
        },
        home: const SplashPage(),
      ),
    );
  }
}
