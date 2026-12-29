import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:awnak/api.dart';
import 'package:awnak/main.dart';
import 'package:awnak/recorder.dart';
import 'package:awnak/store.dart';
import 'package:awnak/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    for (final name in ['Inter', 'Cairo']) {
      await (FontLoader(name)..addFont(rootBundle.load('assets/fonts/$name.ttf'))).load();
    }
  });

  test('every text exists in both languages with matching placeholders', () {
    for (final MapEntry(:key, value: (en, ar)) in texts.entries) {
      expect(ar.trim(), isNotEmpty, reason: key);
      expect('{}'.allMatches(ar).length, '{}'.allMatches(en).length, reason: key);
    }
  });

  test('server errors become codes the app can explain', () async {
    Api api(int status, String body) => Api('https://x', client: MockClient((_) async => http.Response(body, status)));
    Matcher fails(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));
    await expectLater(api(409, jsonEncode({'error': 'watch_taken'})).request('POST', '/watches'), fails('watch_taken'));
    await expectLater(api(502, '<html>').request('GET', '/me'), fails('server_error'));
    final down = Api('https://x', client: MockClient((_) async => throw http.ClientException('down')));
    await expectLater(down.request('GET', '/me'), fails('network'));
  });

  test('recordings come out at the same level, without distortion or long silence', () {
    Int16List spoken(double volume) => Int16List.fromList([
      for (var i = 0; i < 40000; i++)
        (i > 12000 && i < 28000 ? volume * sin(i / 3) * (0.6 + 0.4 * sin(i / 700)) : volume / 200 * sin(i / 5)).round(),
    ]);
    int top(Int16List v) => v.fold(0, (m, x) => max(m, x.abs()));
    final quiet = polish(spoken(1500)), loud = polish(spoken(30000));
    expect(top(quiet) / top(loud), closeTo(1, 0.05));
    expect(top(loud), lessThan(0.71 * 32767));
    expect(quiet.length, inInclusiveRange(16000, 21000));
    expect(() => polish(Int16List(16000)), throwsA(isA<ApiException>()));
    expect(() => polish(Int16List(0)), throwsA(isA<ApiException>()));
  });

  // A layout overflow fails the test, so this covers a small phone with large text.
  for (final language in ['en', 'ar']) {
    testWidgets('demo works on a small phone with large text ($language)', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      SharedPreferences.setMockInitialValues({'language': language});
      final store = Store(await SharedPreferences.getInstance());
      final s = S(language == 'ar');
      await tester.pumpWidget(AwnakApp(store: store));

      await tester.ensureVisible(find.text(s('tryDemo')));
      await tester.tap(find.text(s('tryDemo')));
      await tester.pumpAndSettle();
      expect(find.text(s('alert_sos')), findsOneWidget);
      await tester.tap(find.text(s('markSeen')));
      await tester.pumpAndSettle();
      expect(find.text(s('alert_sos')), findsNothing);
      await tester.scrollUntilVisible(find.text(s('notMedical')), 200, scrollable: find.byType(Scrollable).first);

      Finder list() => find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first;

      Future<void> tap(Finder finder) async {
        if (finder.evaluate().isEmpty) await tester.scrollUntilVisible(finder, 120, scrollable: list());
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      /// Opens an entry of the More tab.
      Future<void> more(String title) async {
        await tester.scrollUntilVisible(find.text(s(title)), 120, scrollable: find.byType(Scrollable).first);
        await tap(find.text(s(title)));
      }

      Future<void> back() async {
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }

      await tap(find.byIcon(Icons.notifications));
      expect(find.text(s('alert_sos')), findsOneWidget);
      await back();

      await tap(find.text(s('reports')));
      expect(find.text('2315'), findsOneWidget);
      await tester.scrollUntilVisible(find.text(s('notMedical')), 200, scrollable: find.byType(Scrollable).first);

      await tap(find.byIcon(Icons.menu));
      await more('sosNumbers');
      await tester.enterText(find.byType(TextField).at(1), '0791111111');
      await tap(find.text(s('last911')));
      expect(find.text(s('confirm911Title')), findsOneWidget);
      await tap(find.text(s('cancel')));
      expect(find.widgetWithText(TextField, s('lastNumber')), findsOneWidget, reason: 'still the default');
      await tap(find.text(s('last911')));
      await tap(find.text(s('use911')));
      await tap(find.text(s('save')));
      expect(find.textContaining('0790000000, 0791111111, 911'), findsOneWidget);

      await more('zones');
      await tap(find.text(s('addZone')));
      await tester.enterText(find.byType(TextField), 'Park');
      await tap(find.text(s('save')));
      expect(find.text('Park'), findsOneWidget);
      await back();

      await more('reminders');
      await tap(find.text(s('addReminder')));
      await tap(find.text(s('remind_water')));
      await tap(find.text(s.dayName(5)));
      await tap(find.text(s('save')));
      expect(find.textContaining(s('remind_water')), findsOneWidget);
      await tap(find.byType(Switch).first);

      // Record a message for the first reminder, go back to the default, and record again.
      final calls = <String>[];
      final tone = Int16List.fromList([for (var i = 0; i < 16000; i++) (3000 * sin(i / 3)).round()]);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('awnak/recorder'), (c) async {
        calls.add(c.method);
        return switch (c.method) {
          'stop' => tone.buffer.asUint8List(),
          'encode' => c.arguments as Uint8List,
          _ => null,
        };
      });
      Future<void> record(String button) async {
        final start = find.text(s(button));
        if (start.evaluate().isEmpty) await tester.scrollUntilVisible(start, 120, scrollable: list());
        await tester.ensureVisible(start);
        await tester.pumpAndSettle();
        await tester.tap(start);
        // The time moves while recording, so it never settles.
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(s('recording')), findsOneWidget);
        await tester.ensureVisible(find.text(s('stopRecording')));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.text(s('stopRecording')));
        await tester.pumpAndSettle();
      }

      await tap(find.textContaining('08:00').first);
      await record('record');
      expect(calls, ['start', 'stop', 'encode']);
      await tap(find.text(s('tryVoice')));
      await tap(find.text(s('useDefault')));
      expect(find.text(s('listen')), findsNothing);
      await record('record');
      await record('recordAgain');
      await tap(find.text(s('save')));
      expect(find.textContaining(s('clipOwn')), findsOneWidget);
      await back();

      await more('voiceTitle');
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      await back();

      await more('contacts');
      await tap(find.text(s('addContact')));
      await tester.enterText(find.byType(TextField).first, 'Omar');
      await tester.enterText(find.byType(TextField).last, '0792222222');
      await tap(find.text(s('save')));
      expect(find.text('Omar'), findsOneWidget);
      await back();

      await more('caregivers');
      await tap(find.text(s('invite')));
      await tap(find.byType(Checkbox));
      await tap(find.text(s('createCode')));
      expect(find.textContaining('DEMO-2345'), findsOneWidget);
      await back();
      await back();

      await more('trackingMode');
      await tap(find.text(s('mode_saving')));
      expect(find.text(s('mode_saving')), findsOneWidget);
      await more('fall');
      await tap(find.text(s('fall_high')));
      expect(find.textContaining(s('fallConfirmed')), findsOneWidget);
      await back();
      await more('measureEvery');
      await tap(find.text(s('every_60')));
      expect(find.text(s('every_60')), findsOneWidget);
      await more('ranges');
      await tester.scrollUntilVisible(find.text(s('notMedical')), 200, scrollable: list());
      await back();
      store.dispose();
    });
  }
}
