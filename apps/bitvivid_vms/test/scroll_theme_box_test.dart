import 'package:bitvivid_vms/api/models.dart';
import 'package:bitvivid_vms/screens/playback/playback_explorer.dart';
import 'package:bitvivid_vms/screens/devices_page.dart';
import 'package:bitvivid_vms/state/app_state.dart';
import 'package:bitvivid_vms/widgets/app_seg_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DevicesPage.debugBuildCount = 0;
  });

  testWidgets('Devices list does not rebuild when unrelated AppState notifies', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false);
    state.cameras = [
      Camera(id: 1, name: 'Lobby', siteId: 's1', siteName: 'HQ', status: 'on'),
      Camera(id: 2, name: 'Gate', siteId: 's1', siteName: 'HQ', status: 'on'),
    ];
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(
          home: Scaffold(body: DevicesPage()),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Lobby'), findsOneWidget);
    final afterFirst = DevicesPage.debugBuildCount;
    expect(afterFirst, greaterThan(0));

    state.bump();
    await tester.pump();
    expect(DevicesPage.debugBuildCount, afterFirst);

    state.cameras = [
      ...state.cameras,
      Camera(id: 3, name: 'Roof', siteId: 's1', siteName: 'HQ', status: 'on'),
    ];
    state.bump();
    await tester.pump();
    expect(DevicesPage.debugBuildCount, greaterThan(afterFirst));
    expect(find.text('Roof'), findsOneWidget);
  });

  testWidgets('Playback filter uses AppSegBar All/Recorded/Offline', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(
          home: Scaffold(body: PlaybackExplorer()),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(AppSegBar), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Recorded'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is SegmentedButton), findsNothing);
  });
}
