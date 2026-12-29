import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lovehub/features/auth/screens/email_otp_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String? clipboardText;

  setUp(() {
    clipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        final text = clipboardText;
        return <String, dynamic>{if (text != null) 'text': text};
      }
      if (call.method == 'Clipboard.setData') return null;
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pumpOtpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: const EmailOtpScreen(
          email: 'person@example.com',
          isSignUp: true,
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> expectBoxesFilled(WidgetTester tester, String code) async {
    expect(code.length, 6);
    for (var i = 0; i < 6; i++) {
      final digit = code[i];
      expect(
        find.descendant(
          of: find.byKey(ValueKey('otp_box_$i')),
          matching: find.text(digit),
        ),
        findsOneWidget,
        reason: 'OTP box $i should contain $digit',
      );
    }
  }

  Future<void> disposeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  testWidgets('Paste code button extracts six digits from Gmail text',
      (tester) async {
    clipboardText = '''
LoveHub
Your verification code is 482916.

Enter this code in the app. It expires in 10 minutes.
''';
    await pumpOtpScreen(tester);

    await tester.tap(find.text('Paste code'));
    await tester.pump();
    await tester.pump();

    await expectBoxesFilled(tester, '482916');
    expect(find.text('Code pasted from clipboard.'), findsOneWidget);
    expect(
      find.textContaining('check your Spam folder'),
      findsOneWidget,
    );

    await disposeScreen(tester);
  });

  testWidgets('Long-pressing the OTP boxes pastes a spaced code',
      (tester) async {
    clipboardText = 'Your code is 123 456. Do not share it.';
    await pumpOtpScreen(tester);

    await tester.longPress(find.byKey(const ValueKey('otp_paste_target')));
    await tester.pump();
    await tester.pump();

    await expectBoxesFilled(tester, '123456');
    expect(find.text('Code pasted from clipboard.'), findsOneWidget);

    await disposeScreen(tester);
  });

  testWidgets('Invalid clipboard text shows an error and leaves boxes empty',
      (tester) async {
    clipboardText = 'There is no verification code here.';
    await pumpOtpScreen(tester);

    await tester.tap(find.text('Paste code'));
    await tester.pump();
    await tester.pump();

    expect(
      find.text(
        'No 6-digit code found. Copy the code from Gmail and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Code pasted from clipboard.'), findsNothing);
    for (var i = 0; i < 6; i++) {
      final box = find.byKey(ValueKey('otp_box_$i'));
      final texts = find.descendant(of: box, matching: find.byType(Text));
      expect(texts, findsNothing, reason: 'OTP box $i should stay empty');
    }

    await disposeScreen(tester);
  });
}
