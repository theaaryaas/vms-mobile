import 'package:bitvivid_vms/widgets/cascade_menu.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host({
  required List<CascadeItem> items,
  void Function(String)? onSelect,
}) {
  return MaterialApp(
    home: Scaffold(
      body: CascadeMenuAnchor(
        items: items,
        onSelect: onSelect ?? (_) {},
        builder: (context, controller, child) {
          return GestureDetector(
            onTap: () => controller.open(position: const Offset(48, 48)),
            child: const SizedBox(width: 96, height: 96, child: Text('host')),
          );
        },
      ),
    ),
  );
}

void main() {
  testWidgets('opens and selects without throwing', (tester) async {
    String? picked;
    await tester.pumpWidget(
      _host(
        items: const [
          CascadeItem(label: 'Open live', value: 'live'),
          CascadeItem(label: 'Copy', value: 'copy'),
        ],
        onSelect: (v) => picked = v,
      ),
    );
    await tester.tap(find.text('host'));
    await tester.pump();
    expect(find.text('Open live'), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(picked, 'copy');
    expect(find.text('Open live'), findsNothing);
  });

  testWidgets('clicking outside closes the menu', (tester) async {
    await tester.pumpWidget(
      _host(items: const [CascadeItem(label: 'Open live', value: 'live')]),
    );
    await tester.tap(find.text('host'));
    await tester.pump();
    expect(find.text('Open live'), findsOneWidget);

    await tester.tapAt(const Offset(400, 400));
    await tester.pump();
    expect(find.text('Open live'), findsNothing);
  });

  testWidgets('disposing while open does not setState on a defunct element', (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    await tester.pumpWidget(
      _host(
        items: const [
          CascadeItem(label: 'Open live', value: 'live'),
          CascadeItem(
            label: 'More',
            children: [CascadeItem(label: 'Nested', value: 'n')],
          ),
        ],
      ),
    );
    await tester.tap(find.text('host'));
    await tester.pump();
    expect(find.text('Open live'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      errors.where((e) => e.exception.toString().contains('defunct')),
      isEmpty,
    );
  });
}
