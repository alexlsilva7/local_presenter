import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/classroom_tools.dart';
import 'package:local_presenter/ui/presenter/widgets/classroom_tools_panel.dart';

void main() {
  testWidgets(
    'ClassroomToolsCard opens snippet AlertDialog with existing snippets and sends new snippet without intrinsic viewport crash',
    (tester) async {
      final tools = ClassroomTools();
      addTearDown(tools.dispose);
      tools.sendSnippet('https://example.com/aula');
      tools.sendSnippet('git status');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: ListenableBuilder(
                  listenable: tools,
                  builder: (context, _) => ClassroomToolsCard(
                    classroom: tools.snapshot,
                    classroomListenable: tools,
                    readClassroom: () => tools.snapshot,
                    onSendSnippet: tools.sendSnippet,
                    onRemoveSnippet: tools.removeSnippet,
                    onClearSnippets: tools.clearSnippets,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the snippet dialog while snippets are already present.
      await tester.tap(find.text('Enviar para a turma'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(SnippetToolSection), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('https://example.com/aula'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('git status'),
        ),
        findsOneWidget,
      );

      // Type and send a new snippet inside the AlertDialog.
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, 'flutter test');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Enviar'),
        ),
      );
      await tester.pump();

      expect(tools.snapshot.snippets.length, 3);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('flutter test'),
        ),
        findsOneWidget,
      );
      expect(find.text('Enviado para a turma'), findsOneWidget);

      // Let the 2-second feedback timer expire cleanly.
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
