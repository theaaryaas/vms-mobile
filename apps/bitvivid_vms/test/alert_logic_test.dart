import 'package:bitvivid_vms/api/alert_logic.dart';
import 'package:bitvivid_vms/api/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('is_read from the API is respected (does not default every row unread)', () {
    final read = notifFromJson({'id': 1, 'title': 'Motion', 'is_read': true, 'camera_name': 'cam1'});
    final unread = notifFromJson({'id': 2, 'title': 'Motion', 'is_read': false, 'camera_name': 'cam1'});
    expect(read.unread, isFalse);
    expect(unread.unread, isTrue);
  });

  test('related detections on the same camera collapse to one group', () {
    final rows = [
      NotifItem(id: '1', title: 'Motion detected · delhiptzcam2', body: '', time: '10:01', cameraName: 'delhiptzcam2', eventType: 'Motion detected'),
      NotifItem(id: '2', title: 'Motion detected · delhiptzcam2', body: '', time: '10:02', cameraName: 'delhiptzcam2', eventType: 'Motion detected'),
      NotifItem(id: '3', title: 'Motion detected · delhiptzcam2', body: '', time: '10:03', cameraName: 'delhiptzcam2', eventType: 'Motion detected'),
    ];
    final groups = groupAlerts(rows);
    expect(groups, hasLength(1));
    expect(groups.single.count, 3);
    expect(groups.single.camera, 'delhiptzcam2');
  });

  test('independent cameras and event types stay separate', () {
    final rows = [
      notifFromJson({'id': 1, 'title': 'Motion detected · camA', 'camera_name': 'camA'}),
      notifFromJson({'id': 2, 'title': 'Motion detected · camB', 'camera_name': 'camB'}),
      notifFromJson({'id': 3, 'title': 'Video loss · camA', 'camera_name': 'camA'}),
    ];
    final groups = groupAlerts(rows);
    expect(groups, hasLength(3));
    expect(groups.every((g) => g.count == 1), isTrue);
  });

  test('headline is the event title; camera goes in subtitle', () {
    final g = AlertGroup(
      key: 's|cam3|camera:',
      title: 'Camera:',
      camera: 'cam3',
      body: '',
      time: '10:01',
      count: 2,
      unread: true,
      ids: ['1'],
      siteName: 'CHARCOAL',
    );
    expect(g.headline, 'Camera:');
    expect(g.headline, isNot(contains('· cam3')));
    expect(g.subtitle, 'cam3 · CHARCOAL');
  });

  test('group key ignores unique ids so polls do not look like new types', () {
    final a = notifFromJson({'id': 10, 'title': 'Motion detected · cam1', 'camera_name': 'cam1', 'created_at': 't1'});
    final b = notifFromJson({'id': 11, 'title': 'Motion detected · cam1', 'camera_name': 'cam1', 'created_at': 't2'});
    expect(eventGroupKey(a), eventGroupKey(b));
  });
}
