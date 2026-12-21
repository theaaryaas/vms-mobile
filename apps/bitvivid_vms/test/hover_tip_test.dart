import 'package:bitvivid_vms/widgets/hover_tip.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('hover tip is a compact label, not a workspace-sized card', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox.expand(
            child: Align(
              alignment: Alignment.topRight,
              child: HoverTip(
                message: 'Remove feed',
                wait: Duration.zero,
                child: SizedBox(key: const Key('hud-x'), width: 28, height: 28, child: ColoredBox(color: Color(0xFF000000))),
              ),
            ),
          ),
        ),
      ),
    );

    final button = tester.getCenter(find.byKey(const Key('hud-x')));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(hoverTipCardKey), findsOneWidget);
    expect(find.text('Remove feed'), findsOneWidget);

    final tip = tester.getSize(find.byKey(hoverTipCardKey));
    expect(tip.width, lessThan(200));
    expect(tip.height, lessThan(48));
    expect(tip.width * tip.height, lessThan(800 * 1280 * 0.05));

    final rect = tester.getRect(find.byKey(hoverTipCardKey));
    final btn = tester.getRect(find.byKey(const Key('hud-x')));
    expect((rect.center - btn.center).distance, lessThan(80));

    await gesture.moveTo(const Offset(8, 8));
    await tester.pump();
    expect(find.byKey(hoverTipCardKey), findsNothing);
  });
}
