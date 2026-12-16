import 'package:draw_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('home explains how to trace a photo', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const DrawApp());
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(find.text('صور من التطبيق'), findsOneWidget);
    expect(find.text('صوري'), findsOneWidget);
    expect(find.text('قطة'), findsOneWidget);

    await tester.tap(find.text('صوري'));
    await tester.pumpAndSettle();
    expect(find.text('اختيار صورة من المعرض'), findsOneWidget);
    expect(find.text('قطة'), findsNothing);
    expect(find.text('صور من التطبيق'), findsOneWidget);

    await tester.tap(find.text('صور من التطبيق'));
    await tester.pumpAndSettle();
    expect(find.text('قطة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings can switch language and open legal pages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const DrawApp());
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('سياسة الخصوصية'), findsOneWidget);
    expect(find.text('الشروط والأحكام'), findsOneWidget);
    expect(find.text('من نحن'), findsOneWidget);
    expect(find.text('اتصل بنا'), findsOneWidget);

    await tester.tap(find.text('سياسة الخصوصية'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Draw: Ar Easy Draw'), findsWidgets);
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('اللغة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').first);
    await tester.pumpAndSettle();
    expect(find.text('Choose language'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Terms & Conditions'), findsOneWidget);
    expect(find.text('About us'), findsOneWidget);
    expect(find.text('Contact us'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('From the app'), findsOneWidget);
    expect(find.text('My photos'), findsOneWidget);
    expect(find.text('Cat'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Cat'))),
      TextDirection.ltr,
    );
    expect(tester.takeException(), isNull);
  });
}
