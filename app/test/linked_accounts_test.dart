import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ournet/services/proof_checks.dart';
import 'package:ournet/ui/linked_accounts.dart';
import 'package:ournet_core/ournet_core.dart';

void main() {
  testWidgets('link a Reddit account from your own details', (tester) async {
    final node = await tester.runAsync(
      () async => Node(await LocalIdentity.create(label: 'test'), Store()),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LinkedAccounts(
            node: node!,
            person: node.person,
            checks: ProofChecks(),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Link an account'));
    await tester.pumpAndSettle();
    expect(find.text(ExternalAccounts.proof(node.person)), findsOneWidget);

    await tester.tap(find.text('GitHub'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reddit').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'u/Some_One');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Link'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    expect(node.externalAccounts.of(node.person).map((a) => a.key), [
      'reddit:some_one',
    ]);
    expect(find.text('some_one'), findsOneWidget);
    // Reddit proofs can't be checked by the app.
    expect(find.byIcon(Icons.help_outline), findsOneWidget);
    await tester.runAsync(node.close);
  });

  testWidgets('someone with no linked accounts shows nothing', (
    tester,
  ) async {
    final node = await tester.runAsync(
      () async => Node(await LocalIdentity.create(label: 'test'), Store()),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LinkedAccounts(
            node: node!,
            person: 'someone-else',
            checks: ProofChecks(),
          ),
        ),
      ),
    );
    expect(find.text('Linked accounts'), findsNothing);
    await tester.runAsync(node.close);
  });
}
