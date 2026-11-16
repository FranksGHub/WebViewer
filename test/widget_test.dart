import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_device_viewer/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('normalizes local addresses and rejects invalid schemes', () {
    expect(normalizeAddress('192.168.1.20')?.toString(), 'http://192.168.1.20');
    expect(
      normalizeAddress('https://device.local/status')?.toString(),
      'https://device.local/status',
    );
    expect(normalizeAddress('ftp://device.local'), isNull);
    expect(normalizeAddress(''), isNull);
  });

  testWidgets('shows five favorites and an editable address field', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const DeviceViewerApp());
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.byKey(const ValueKey('addressField')), findsOneWidget);
  });

  testWidgets('long-pressing a favorite opens its editor', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const DeviceViewerApp());
    await tester.pumpAndSettle();

    await tester.longPress(find.text('1'));
    await tester.pumpAndSettle();

    expect(find.text('Edit favorite'), findsOneWidget);
    final labelField = find
        .descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(EditableText),
        )
        .first;
    await tester.enterText(labelField, 'TOOLONG');
    await tester.pump();
    expect(tester.widget<EditableText>(labelField).controller.text.length, 3);
  });
}
