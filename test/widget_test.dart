import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:correctify/services/proofreading_engine.dart';
import 'package:correctify/widgets/diff_view.dart';
import 'package:correctify/main.dart';

void main() {
  group('ProofreadingEngine Heuristic Tests', () {
    test('corrects common confusion pairs and typos', () async {
      const input = 'their going to loose the game and dont have enough money';
      final result = await ProofreadingEngine.correctText(
        text: input,
        mode: CorrectionMode.grammar,
        preferOnDeviceLlm: false,
      );

      expect(result.correctedText.contains("They're going to"), isTrue);
      expect(result.correctedText.contains('lose the game'), isTrue);
      expect(result.correctedText.endsWith('.'), isTrue);
    });

    test('concise mode trims filler phrases', () async {
      const input = 'in order to succeed, due to the fact that we tried hard';
      final result = await ProofreadingEngine.correctText(
        text: input,
        mode: CorrectionMode.concise,
        preferOnDeviceLlm: false,
      );

      expect(result.correctedText.contains('to succeed'), isTrue);
      expect(result.correctedText.contains('because we tried'), isTrue);
    });

    test('professional mode expands contractions and colloquialisms', () async {
      const input = "i don't think we're gonna make it if we can't fix it";
      final result = await ProofreadingEngine.correctText(
        text: input,
        mode: CorrectionMode.professional,
        preferOnDeviceLlm: false,
      );

      expect(result.correctedText.contains('do not'), isTrue);
      expect(result.correctedText.contains('going to'), isTrue);
      expect(result.correctedText.contains('cannot'), isTrue);
    });

    test('handles empty and whitespace-only input safely', () async {
      final result = await ProofreadingEngine.correctText(
        text: '   \n  ',
        mode: CorrectionMode.grammar,
        preferOnDeviceLlm: false,
      );

      expect(result.usedOnDeviceLlm, isFalse);
      expect(result.correctedText.trim(), isEmpty);
    });
  });

  group('DiffView Widget Tests', () {
    testWidgets('renders added and removed word counts', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DiffView(
              original: 'their going',
              corrected: "they're going",
            ),
          ),
        ),
      );

      expect(find.text('CHANGES'), findsOneWidget);
      expect(find.text('-1'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
    });
  });

  group('HomeScreen Integration Tests', () {
    testWidgets('renders Correctify home screen and corrects sample text', (WidgetTester tester) async {
      await tester.pumpWidget(const CorrectifyApp());
      expect(find.text('Correctify'), findsOneWidget);
      expect(find.text('Correct & Polish Text'), findsOneWidget);

      await tester.tap(find.text('Try Sample'));
      await tester.pump();

      await tester.tap(find.text('Correct & Polish Text'));
      await tester.pumpAndSettle();

      expect(find.text('INSTANT RULES'), findsOneWidget);
      expect(find.text('Copy Corrected Text'), findsOneWidget);
    });

    testWidgets('live debounced check updates issue pill as user types', (WidgetTester tester) async {
      await tester.pumpWidget(const CorrectifyApp());
      await tester.enterText(find.byType(TextField), 'their going to recieve it');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.textContaining('fix'), findsWidgets);
      expect(find.text('INSTANT RULES'), findsOneWidget);
    });
  });
}
