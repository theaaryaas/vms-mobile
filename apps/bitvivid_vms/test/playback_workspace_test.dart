import 'package:bitvivid_vms/api/models.dart';
import 'package:bitvivid_vms/playback/playback_logic.dart';
import 'package:bitvivid_vms/playback/stream_debug.dart';
import 'package:bitvivid_vms/playback/stream_policy.dart';
import 'package:flutter_test/flutter_test.dart';

Camera cam({
  int id = 1,
  String name = 'exam1',
  int? group,
  String status = 'online',
  String? rtspMain,
  String? rtspSub,
}) =>
    Camera(
      id: id,
      name: name,
      groupId: group,
      status: status,
      rtspMain: rtspMain,
      rtspSub: rtspSub,
    );

void main() {
  test('search matches name and id', () {
    final c = cam(id: 56, name: 'delhiptzcam2');
    expect(cameraMatchesSearch(c, 'delhi'), isTrue);
    expect(cameraMatchesSearch(c, '56'), isTrue);
    expect(cameraMatchesSearch(c, 'exam'), isFalse);
    expect(cameraMatchesSearch(c, ''), isTrue);
  });

  test('search matches tokens and names with spaces stripped', () {
    final c = cam(id: 68, name: 'channel11');
    expect(cameraMatchesSearch(c, 'chan'), isTrue);
    expect(cameraMatchesSearch(c, 'channel 11'), isTrue);
    expect(cameraMatchesSearch(c, '11'), isTrue);
  });

  test('streamLevelLabel maps height to L1 L2 L3', () {
    expect(streamLevelLabel(0), '');
    expect(streamLevelLabel(1080), 'L2');
    expect(streamLevelLabel(1440), 'L2');
    expect(streamLevelLabel(720), 'L1');
    expect(streamLevelLabel(719), 'L3');
    expect(streamLevelLabel(480), 'L3');
  });

  test('search matches RTSP host IP and ignores credentials', () {
    final c = cam(
      id: 340,
      name: 'veshnodevimandirtiraha-ptz',
      rtspMain: 'rtsp://admin:secret@192.168.1.10:554/Streaming/Channels/101',
      rtspSub: 'rtsp://192.168.1.11/sub',
    );
    expect(cameraMatchesSearch(c, '192.168.1.10'), isTrue);
    expect(cameraMatchesSearch(c, '192.168.1.10:554'), isTrue);
    expect(cameraMatchesSearch(c, '192.168.1.11'), isTrue);
    expect(cameraMatchesSearch(c, 'secret'), isFalse);
    expect(cameraMatchesSearch(c, 'admin'), isFalse);
    expect(cameraMatchesSearch(c, 'veshnode'), isTrue);
  });

  test('filterPlaybackCameras puts online cameras first', () {
    final list = [
      cam(id: 91, name: 'bsnlcam1', status: 'offline'),
      cam(id: 57, name: 'exam1', group: 1),
      cam(id: 92, name: 'examauto', group: 1),
    ];
    final found = filterPlaybackCameras(list, query: '', filter: PlaybackFilter.all);
    expect(found.first.isOff, isFalse);
    expect(found.last.isOff, isTrue);
  });

  test('filters all / recorded / offline', () {
    final live = cam(group: 3);
    final off = cam(id: 2, name: 'bsnl', status: 'offline', group: 3);
    final noVod = cam(id: 3, name: 'bare');
    expect(cameraMatchesFilter(live, PlaybackFilter.all), isTrue);
    expect(cameraMatchesFilter(off, PlaybackFilter.offline), isTrue);
    expect(cameraMatchesFilter(live, PlaybackFilter.offline), isFalse);
    expect(cameraMatchesFilter(live, PlaybackFilter.recorded), isTrue);
    expect(cameraMatchesFilter(noVod, PlaybackFilter.recorded), isFalse);
    expect(cameraMatchesFilter(noVod, PlaybackFilter.recorded, cachedSegments: 4), isTrue);
  });

  test('filterPlaybackCameras combines query and filter', () {
    final list = [
      cam(id: 56, name: 'delhiptzcam2', group: 1),
      cam(id: 91, name: 'bsnlcam1', status: 'offline'),
    ];
    final found = filterPlaybackCameras(list, query: 'delhi', filter: PlaybackFilter.all);
    expect(found, hasLength(1));
    expect(found.first.id, 56);
  });

  test('groupVodSegments merges touching clips', () {
    final blocks = groupVodSegments([(0, 10), (10, 5), (20, 4)]);
    expect(blocks, hasLength(2));
    expect(blocks.first.durationSec, 15);
    expect(blocks.last.startSec, 20);
  });

  test('parseVodPlaylist uses EXTINF offsets', () {
    const body = '#EXTM3U\n#EXTINF:6.0,\na.ts\n#EXTINF:4.0,\nb.ts\n';
    final p = parseVodPlaylist(body, DateTime(2026, 12, 11));
    expect(p.segments, hasLength(2));
    expect(p.segments.first.$2, 6);
    expect(p.usedProgramDateTime, isFalse);
    expect(p.blocks, hasLength(1));
    expect(p.blocks.first.durationSec, 10);
  });

  test('parseVodPlaylist honors PROGRAM-DATE-TIME', () {
    const body = '#EXTM3U\n#EXT-X-PROGRAM-DATE-TIME:2026-12-11T13:00:00.000\n#EXTINF:6.0,\na.ts\n';
    final p = parseVodPlaylist(body, DateTime(2026, 12, 11));
    expect(p.usedProgramDateTime, isTrue);
    expect(p.segments.first.$1, 13 * 3600);
  });

  test('range duration and format', () {
    expect(rangeDurationSec(100, 110), 10);
    expect(rangeDurationSec(110, 100), 0);
    expect(formatHms(const Duration(hours: 13, minutes: 42, seconds: 16)), '13:42:16');
    expect(formatSelectedRange(0, 10).contains('(10s)'), isTrue);
  });

  test('timeline unix conversions stay on the local day', () {
    final day = DateTime(2026, 12, 11);
    final unix = timelineTToUnix(day, 0.5);
    expect(unixToTimelineT(day, unix), closeTo(0.5, 0.0001));
  });

  test('parseEventTime accepts clock and iso, rejects junk', () {
    final day = DateTime(2026, 12, 11);
    expect(parseEventTime('13:42:16', day)?.hour, 13);
    expect(parseEventTime('2026-12-11T09:05:40', day)?.minute, 5);
    expect(parseEventTime('not-a-time', day), isNull);
    expect(parseEventTime('', day), isNull);
  });

  test('hover clock follows day fraction', () {
    expect(formatDayClock(DateTime(2026, 12, 12), 0), '00:00:00');
    expect(formatDayClock(DateTime(2026, 12, 12), 0.5).startsWith('12:'), isTrue);
  });

  test('parseHlsMediaFiles resolves MAP and segments', () {
    const body = '#EXTM3U\n#EXT-X-MAP:URI="init-v1.mp4"\n#EXTINF:10,\nseg-1-v1.m4s\n#EXTINF:10,\nseg-2-v1.m4s\n';
    final files = parseHlsMediaFiles(body, 'https://vms/api/group/6/vod/exam1/start/1/end/2/index-v1.m3u8');
    expect(files.urls, hasLength(3));
    expect(files.urls.first.endsWith('init-v1.mp4'), isTrue);
    expect(files.urls.last.endsWith('seg-2-v1.m4s'), isTrue);
  });

  test('export job cap allows another start under the limit', () {
    expect(canStartAnotherExport(1, 2), isTrue);
    expect(canStartAnotherExport(2, 2), isFalse);
    expect(runningExportCount(['running', 'queued', 'running']), 2);
    expect(runningExportCount(['running', 'paused', 'queued', 'done']), 1);
  });

  test('pause does not count as running and resume re-queues', () {
    final job = ExportJob(
      id: '1',
      name: 'clip',
      cameraName: 'cam1',
      playerKey: 's1|1',
      startUnix: 1,
      endUnix: 2,
      siteId: 's1',
      siteName: 'CHARCOAL',
    );
    expect(applyPause(job), isFalse);
    job.status = 'running';
    expect(applyPause(job), isTrue);
    expect(job.pause, isTrue);
    expect(runningExportCount([job.status]), 1);
    job.status = 'paused';
    expect(runningExportCount([job.status]), 0);
    expect(applyResume(job), isTrue);
    expect(job.status, 'queued');
    expect(job.pause, isFalse);
    expect(applyResume(job), isFalse);
  });

  test('export size and speed labels', () {
    expect(formatExportBytes(1482), '1.4 KB');
    expect(formatExportBytes(1482 * 1024), '1.4 MB');
    expect(formatExportEta(96 * 1024 * 1024, 8.4 * 1024 * 1024), 'ETA 12s');
    final job = ExportJob(
      id: '1',
      name: 'cam1_clip',
      cameraName: 'cam1',
      playerKey: 's1|1',
      startUnix: 1,
      endUnix: 2,
      siteId: 's1',
      siteName: 'CHARCOAL',
    );
    expect(job.fileName, 'cam1_clip.mp4');
    expect(job.siteCameraLabel, 'CHARCOAL - cam1');
    expect(exportSizeLabel(job), '—');
    expect(exportSpeedLabel(job), '—');
    job.status = 'running';
    job.noteBytes(1024 * 1024, 1, 2);
    expect(exportSizeLabel(job), contains('left'));
    expect(exportSizeLabel(job), contains('/'));
    job.status = 'paused';
    expect(exportSpeedLabel(job), 'Paused —');
    job.markComplete(312 * 1024 * 1024);
    expect(job.status, 'done');
    expect(exportSizeLabel(job), '312.0 MB (Completed)');
    expect(exportSpeedLabel(job), '—');
  });

  test('export jobs persist, running becomes paused, and sort by status', () {
    final running = ExportJob(
      id: '2',
      name: 'b_clip',
      cameraName: 'cam2',
      playerKey: 's2|2',
      startUnix: 1,
      endUnix: 2,
      siteId: 's2',
      siteName: 'v100',
    )..status = 'running'
      ..path = r'C:\out\b.mp4'
      ..bytesDone = 10
      ..tmpPath = r'C:\out\.2';
    final done = ExportJob(
      id: '1',
      name: 'a_clip',
      cameraName: 'cam1',
      playerKey: 's1|1',
      startUnix: 1,
      endUnix: 2,
      siteId: 's1',
      siteName: 'CHARCOAL',
    )..status = 'done'
      ..bytesDone = 100;
    final raw = encodeExportJobs([running, done]);
    final loaded = parseStoredExportJobs(raw);
    expect(loaded, hasLength(2));
    expect(loaded[0].status, 'paused');
    expect(loaded[0].tmpPath, r'C:\out\.2');
    expect(loaded[0].path, r'C:\out\b.mp4');
    expect(loaded[1].status, 'done');
    expect(parseStoredExportJobs('not-json'), isEmpty);
    expect(parseStoredExportJobs(null), isEmpty);
    loaded.sort((a, b) => compareExportJobs(a, b, ExportJobCol.progress));
    expect(loaded.first.status, 'paused');
    expect(loaded.last.status, 'done');
    loaded.sort((a, b) => compareExportJobs(a, b, ExportJobCol.fileName));
    expect(loaded.first.fileName, 'a_clip.mp4');
    expect(exportJobsPhrase(1), '1 job');
    expect(exportJobsPhrase(2), '2 jobs');
    expect(exportChannelChip(done), 'CH 01');
    expect(exportTabMatches(done, 'completed'), isTrue);
    expect(exportTabMatches(done, 'failed'), isFalse);
  });

  test('export search and site filter', () {
    final job = ExportJob(
      id: '1',
      name: 'cam1_2026',
      cameraName: 'cam1',
      playerKey: 's1|1',
      startUnix: 1,
      endUnix: 2,
      siteId: 's1',
      siteName: 'CHARCOAL',
    );
    expect(exportMatchesSearch(job, 'charcoal'), isTrue);
    expect(exportMatchesSearch(job, 'cam1'), isTrue);
    expect(exportMatchesSearch(job, 'v100'), isFalse);
    expect(exportMatchesSite(job, allSites: true, siteIds: {}, sitesEmpty: false), isTrue);
    expect(exportMatchesSite(job, allSites: false, siteIds: {'s1'}, sitesEmpty: false), isTrue);
    expect(exportMatchesSite(job, allSites: false, siteIds: {'other'}, sitesEmpty: false), isFalse);
    expect(exportMatchesSite(job, allSites: false, siteIds: {}, sitesEmpty: true), isTrue);
  });

  test('stale load gen is ignored when the generation moved on', () {
    expect(staleLoadGen(3, 3), isNull);
    expect(staleLoadGen(3, 4), 4);
  });

  test('liveStallTimedOut after two seconds of no progress', () {
    final t = DateTime.utc(2026, 12, 17, 12);
    expect(liveStallTimedOut(t, t), isFalse);
    expect(liveStallTimedOut(t, t.add(const Duration(seconds: 1))), isFalse);
    expect(liveStallTimedOut(t, t.add(const Duration(milliseconds: 1999))), isFalse);
    expect(liveStallTimedOut(t, t.add(const Duration(seconds: 2))), isTrue);
    expect(
      liveStallTimedOut(t, t.add(const Duration(seconds: 2)), timeout: const Duration(seconds: 5)),
      isFalse,
    );
  });

  test('stream debug RTSP timeout wording and filter', () {
    final t = DateTime.utc(2026, 12, 17, 12);
    expect(
      streamDebugRtspTimeoutMessage(const Duration(milliseconds: 1500)),
      contains('RTSP'),
    );
    expect(streamDebugRtspTimeoutMessage(const Duration(milliseconds: 1500)), contains('1.5 seconds'));
    expect(streamDebugStallReconnectMessage(), contains('froze'));
    expect(streamDebugLevelLabel(StreamDebugLevel.high), 'High alert');

    StreamDebugEntry e(StreamDebugLevel level, String msg, [int sec = 0]) => StreamDebugEntry(
          at: t.add(Duration(seconds: sec)),
          playerKey: 'a|1',
          cameraName: 'cam',
          level: level,
          message: msg,
        );

    final logs = [
      e(StreamDebugLevel.info, 'Connecting to the camera over RTSP.'),
      e(StreamDebugLevel.warning, streamDebugRtspTimeoutMessage(const Duration(seconds: 2)), 1),
      e(StreamDebugLevel.high, streamDebugStallReconnectMessage(), 2),
    ];
    expect(filterStreamDebug(logs, 'all').length, 3);
    expect(filterStreamDebug(logs, 'warning').single.level, StreamDebugLevel.warning);
    expect(filterStreamDebug(logs, 'high').single.level, StreamDebugLevel.high);
    expect(filterStreamDebug(logs, 'all').first.level, StreamDebugLevel.high);

    final capped = appendStreamDebug(
      List.generate(streamDebugCap, (i) => e(StreamDebugLevel.info, 'n$i', i)),
      e(StreamDebugLevel.info, 'tail', 99),
    );
    expect(capped.length, streamDebugCap);
    expect(capped.last.message, 'tail');

    final dup = appendStreamDebug([e(StreamDebugLevel.info, 'same')], e(StreamDebugLevel.info, 'same'));
    expect(dup.length, 1);

    expect(streamDebugHealthNote(netMbps: 0.1, liveTiles: 4, constrained: true)?.$1, StreamDebugLevel.high);
    expect(streamDebugHealthNote(netMbps: 0.4, liveTiles: 4, constrained: false)?.$1, StreamDebugLevel.warning);
    expect(streamDebugHealthNote(netMbps: 8, liveTiles: 4, constrained: true)?.$1, StreamDebugLevel.warning);
    expect(streamDebugHealthNote(netMbps: 8, liveTiles: 1, constrained: true), isNull);

    expect(shouldSkipRtsp(skipRtsp: false, reconnectingHttp: false), isFalse);
    expect(shouldSkipRtsp(skipRtsp: true, reconnectingHttp: false), isTrue);
    expect(shouldSkipRtsp(skipRtsp: false, reconnectingHttp: true), isTrue);

    expect(sanitizeStreamUrl('rtsp://admin:secret@192.168.1.10:554/Streaming/Channels/101'), isNot(contains('secret')));
    expect(sanitizeStreamUrl('rtsp://admin:secret@192.168.1.10:554/Streaming/Channels/101'), contains('192.168.1.10'));
    expect(sanitizeStreamUrl('https://vms.example/api/go2rtc/1/api/stream.mp4?src=cam_sub'), contains('stream.mp4'));

    final counts = streamDebugCounts(logs);
    expect(counts.all, 3);
    expect(counts.warning, 1);
    expect(counts.high, 1);
    expect(streamDebugStatusFor(const []), StreamDebugStatus.idle);
    expect(streamDebugStatusFor(logs), StreamDebugStatus.reconnecting);
    expect(
      streamDebugStatusFor([
        StreamDebugEntry(
          at: t,
          playerKey: 'a|1',
          cameraName: 'cam',
          level: StreamDebugLevel.info,
          message: streamDebugStartedRtspMessage(),
          kind: StreamDebugKind.ok,
        ),
      ]),
      StreamDebugStatus.active,
    );
  });

  test('playbackConstrainedFor Auto uses RDP or four-or-fewer cores', () {
    expect(playbackConstrainedFor(profile: 'performance', remote: false, cores: 16), isTrue);
    expect(playbackConstrainedFor(profile: 'quality', remote: true, cores: 2), isFalse);
    expect(playbackConstrainedFor(profile: 'auto', remote: true, cores: 16), isTrue);
    expect(playbackConstrainedFor(profile: 'auto', remote: false, cores: 4), isTrue);
    expect(playbackConstrainedFor(profile: 'auto', remote: false, cores: 8), isFalse);
  });

  test('playback speed includes 16x and clamps', () {
    expect(playbackSpeedChoices, containsAll([1, 2, 4, 8, 16]));
    expect(clampPlaybackRate(16), 16);
    expect(clampPlaybackRate(32), maxPlaybackRate);
    expect(maxWallVodCameras, 5);
  });

  test('unionRecordingDays merges per-camera days', () {
    final a = parseRecordingsSummary([
      {
        'day': '2026-12-11',
        'hours': [
          {'hour': '20', 'duration': 100},
        ],
      },
    ]);
    final b = parseRecordingsSummary([
      {
        'day': '2026-12-10',
        'hours': [
          {'hour': '08', 'duration': 50},
        ],
      },
    ]);
    final union = unionRecordingDays([a, b]);
    expect(union, isNotEmpty);
    expect(union.length, greaterThanOrEqualTo(1));
  });

  test('dayHasRecording matches summary calendar days', () {
    final days = [DateTime(2026, 12, 11), DateTime(2026, 12, 7), DateTime(2026, 12, 2)];
    expect(dayHasRecording(days, DateTime(2026, 12, 11, 18, 4)), isTrue);
    expect(dayHasRecording(days, DateTime(2026, 12, 12)), isFalse);
    expect(recordingDayKeys(days), contains('2026-12-7'));
    expect(formatRecordingDay(DateTime(2026, 12, 11)), '11/12/2026');
    final now = DateTime(2026, 12, 12);
    expect(recordingPickerLastDate(now), DateTime(2026, 12, 12));
    expect(recordingPickerFirstDate(now), DateTime(2026, 10, 13));
  });

  test('parseRecordingsSummary reads HAR hour bars', () {
    final parsed = parseRecordingsSummary([
      {
        'day': '2026-12-11',
        'hours': [
          {'hour': '20', 'duration': 1764, 'motion': 12.5, 'events': 1, 'objects': 0},
          {'hour': '21', 'duration': 3600, 'motion': 4, 'events': 0},
        ],
      },
      {
        'day': '2026-12-10',
        'hours': [
          {'hour': '08', 'duration': 0, 'motion': 0, 'events': 0},
        ],
      },
    ]);
    expect(parsed, hasLength(2));
    expect(parsed.first.hours.first.duration, 1764);
    expect(parsed.first.hours.first.hour, '20');
    expect(summaryDays(parsed).first, DateTime(2026, 12, 11));
    final utcHour = DateTime.utc(2026, 12, 11, 20);
    final localDay = DateTime(utcHour.toLocal().year, utcHour.toLocal().month, utcHour.toLocal().day);
    final blocks = summaryBlocksForLocalDay(parsed, localDay);
    expect(blocks, isNotEmpty);
    expect(blocks.any((b) => b.durationSec >= 1764), isTrue);
    expect(summaryLocalDays(parsed), contains(localDay));
  });

  test('parseReviewMotion reads 60s HAR buckets', () {
    final buckets = parseReviewMotion([
      {'start_time': 1797013800, 'motion': 38.05, 'camera': 'exam1'},
      {'start_time': 1797013860, 'motion': 0, 'camera': 'exam1'},
      {'start_time': 1797013920, 'motion': 12, 'camera': 'exam1'},
    ]);
    expect(buckets, hasLength(3));
    expect(buckets.first.startUnix, 1797013800);
    expect(buckets.first.motion, closeTo(38.05, 0.001));
    final day = DateTime.fromMillisecondsSinceEpoch(1797013800 * 1000);
    final local = DateTime(day.year, day.month, day.day);
    final fracs = motionFractionsForLocalDay(buckets, local);
    expect(fracs, isNotEmpty);
    final heat = motionHeatmapForLocalDay(buckets, local);
    expect(heat.length, greaterThanOrEqualTo(2));
    expect(heat.first.$2, closeTo(0.3805, 0.001));
  });

  test('840s VOD window stays inside the local day', () {
    final day = DateTime(2026, 12, 12);
    final now = DateTime(2026, 12, 12, 23).millisecondsSinceEpoch ~/ 1000;
    final mid = vodWindowAround(day, 0.5, nowUnix: now);
    expect(mid.$2 - mid.$1, vodWindowSec);
    final start = dateOnly(day).millisecondsSinceEpoch ~/ 1000;
    expect(mid.$1, greaterThanOrEqualTo(start));
    expect(mid.$2, lessThanOrEqualTo(start + 86400));
    final edge = vodWindowAround(day, 0, nowUnix: now);
    expect(edge.$1, start);
    expect(edge.$2, lessThanOrEqualTo(start + 86400));
    expect(windowCoversUnix(mid.$1, mid.$2, mid.$1 + 10), isTrue);
    expect(windowCoversUnix(mid.$1, mid.$2, mid.$2), isFalse);
  });

  test('parseReviewEvents and parseVlmLogs accept HAR-shaped JSON', () {
    expect(parseReviewEvents([]), isEmpty);
    expect(
      parseReviewEvents([
        {'camera': 'exam1', 'label': 'person', 'start_time': 1797014000, 'duration': 8},
      ]).first.label,
      'person',
    );
    expect(parseVlmLogs({'data': []}), isEmpty);
    expect(
      parseVlmLogs({
        'data': [
          {'camera_name': 'exam1', 'message': 'vehicle', 'created_at': '2026-12-12T08:00:00.000Z'},
        ],
      }).first.title,
      'vehicle',
    );
  });

  test('resolveLiveQuality is identical for every wall size', () {
    const preferred = 'main';
    for (final wall in [1, 4, 9, 16]) {
      expect(
        resolveLiveQuality(preferred: preferred),
        'main',
        reason: 'wall $wall must not pick quality',
      );
    }
    expect(resolveLiveQuality(preferred: 'sub'), 'sub');
  });

  test('camera override beats default and remembered', () {
    final now = DateTime(2026, 12, 17, 12);
    expect(
      resolveLiveQuality(
        preferred: 'main',
        override: 'sub',
        remembered: 'main',
        rememberedAt: now,
        now: now,
      ),
      'sub',
    );
    expect(
      resolveLiveQuality(preferred: 'sub', override: 'main'),
      'main',
    );
  });

  test('clear override returns preferred or remembered', () {
    final now = DateTime(2026, 12, 17, 12);
    expect(resolveLiveQuality(preferred: 'main', override: null), 'main');
    expect(
      resolveLiveQuality(
        preferred: 'main',
        remembered: 'sub',
        rememberedAt: now,
        now: now,
      ),
      'sub',
    );
  });

  test('remembered fallback only applies without override and within 15 min', () {
    final now = DateTime(2026, 12, 17, 12);
    expect(
      resolveLiveQuality(
        preferred: 'main',
        remembered: 'sub',
        rememberedAt: now.subtract(const Duration(minutes: 14)),
        now: now,
      ),
      'sub',
    );
    expect(
      resolveLiveQuality(
        preferred: 'main',
        override: 'main',
        remembered: 'sub',
        rememberedAt: now,
        now: now,
      ),
      'main',
    );
    expect(
      resolveLiveQuality(
        preferred: 'main',
        remembered: 'sub',
        rememberedAt: now.subtract(const Duration(minutes: 15)),
        now: now,
      ),
      'main',
    );
  });

  test('TTL retries preferred after remembered expires', () {
    final now = DateTime(2026, 12, 17, 12);
    expect(
      resolveLiveQuality(
        preferred: 'sub',
        remembered: 'main',
        rememberedAt: now.subtract(kQualityRetryTtl),
        now: now,
      ),
      'sub',
    );
  });

  test('both fail does not loop Main and Sub', () {
    final policy = StreamPolicy();
    final t0 = DateTime(2026, 12, 17, 12);
    expect(
      policy.nextQuality(cameraId: 7, current: 'main', hasOverride: false, now: t0),
      'sub',
    );
    policy.markSwitched(7, t0);
    policy.remember(7, 'sub', t0);
    expect(
      policy.nextQuality(cameraId: 7, current: 'sub', hasOverride: false, now: t0.add(const Duration(seconds: 12))),
      isNull,
    );
    policy.markBothFailed(7);
    expect(
      policy.nextQuality(cameraId: 7, current: 'sub', hasOverride: false, now: t0.add(const Duration(seconds: 20))),
      isNull,
    );
    expect(
      policy.nextQuality(cameraId: 7, current: 'main', hasOverride: true, now: t0),
      isNull,
    );
  });

  test('stored auto migrates to default Main', () {
    expect(migrateDefaultStream('auto'), 'main');
    expect(migrateDefaultStream(null), 'main');
    expect(migrateDefaultStream('main'), 'main');
    expect(migrateDefaultStream('sub'), 'sub');
  });

  test('override JSON round-trip and mixed source locks are dropped', () {
    final encoded = encodeCameraStreamOverrides({3: 'sub', 9: 'main', 4: 'auto'});
    final parsed = parseCameraStreamOverrides(encoded);
    expect(parsed, {3: 'sub', 9: 'main'});
    expect(migrateSourceLocks({1: ['main', 'main'], 2: ['main', 'sub']}), {1: 'main'});
  });

  test('reset remembered then preferred sub is used', () {
    final policy = StreamPolicy();
    final now = DateTime(2026, 12, 17, 12);
    policy.remember(1, 'main', now);
    expect(
      resolveLiveQuality(
        preferred: 'sub',
        remembered: policy.rememberedQuality(1),
        rememberedAt: policy.rememberedAt(1),
        now: now,
      ),
      'main',
    );
    policy.resetForRetry(1);
    expect(
      resolveLiveQuality(
        preferred: 'sub',
        remembered: policy.rememberedQuality(1),
        rememberedAt: policy.rememberedAt(1),
        now: now,
      ),
      'sub',
    );
  });

  test('search matches camera IP from RTSP and ignores credentials', () {
    final c = cam(
      id: 62,
      name: 'channel5',
      rtspMain: 'rtsp://admin:secret@10.122.5.10:554/Streaming/Channels/101',
      rtspSub: 'rtsp://admin:secret@10.122.5.10:554/Streaming/Channels/102',
    );
    expect(cameraMatchesSearch(c, '10.122.5.10'), isTrue);
    expect(cameraMatchesSearch(c, '10.122'), isTrue);
    expect(cameraMatchesSearch(c, 'channel5'), isTrue);
    expect(cameraMatchesSearch(c, 'secret'), isFalse);
    expect(cameraMatchesSearch(c, 'admin'), isFalse);
    expect(cameraRtspIps(c), ['10.122.5.10']);
  });

  test('host_ip wins over RTSP host for cameraDisplayIp', () {
    final c = Camera.fromJson({
      'id': 9,
      'cameraName': 'gate',
      'host_ip': '10.0.0.9',
      'password': 'secret',
      'rtspurlmain': 'rtsp://admin:secret@192.168.1.10:554/Streaming/Channels/101',
    });
    expect(cameraDisplayIp(c), '10.0.0.9');
    expect(cameraRtspIps(c).first, '10.0.0.9');
    expect(c.hasAdminPassword, isTrue);
    expect(cameraAdminPasswordLabel(c), '*****');
    expect(cameraAdminPasswordLabel(c).contains('secret'), isFalse);
    expect(c.toJson().containsKey('password'), isFalse);
    expect(c.toJson()['hasAdminPassword'], isTrue);
  });

  test('sanitized RTSP has no credentials', () {
    const raw = 'rtsp://admin:secret@192.168.1.10:554/Streaming/Channels/101';
    final shown = sanitizeRtspForDisplay(raw);
    expect(shown, 'rtsp://192.168.1.10:554/Streaming/Channels/101');
    expect(shown.contains('secret'), isFalse);
    expect(shown.contains('admin'), isFalse);
    expect(sanitizeRtspForDisplay(''), '');
    expect(sanitizeRtspForDisplay(null), '');
  });

  test('hostIp is searchable when RTSP is empty', () {
    final c = Camera(id: 1, name: 'gate', hostIp: '8.8.8.8');
    expect(cameraMatchesSearch(c, '8.8.8.8'), isTrue);
    expect(cameraDisplayIp(c), '8.8.8.8');
    expect(cameraAdminPasswordLabel(c), '—');
  });

  test('null camera flags do not crash options, password label, or copyWith', () {
    final c = Camera(
      id: 1,
      name: 'gate',
      analytics: null,
      onvif: null,
      hostnameFlag: null,
      is5g: null,
      vlmAnalysis: null,
      hasAdminPassword: null,
    );
    expect(cameraOptionsLabel(c), '');
    expect(cameraAdminPasswordLabel(c), '—');
    expect(c.copyWith(status: 'on').status, 'on');
    expect(c.copyWith(status: 'on').toJson()['analytics'], isFalse);
  });

  test('fromJson parses extra camera fields without storing password', () {
    final c = Camera.fromJson({
      'id': 4,
      'cameraName': 'ptz',
      'username': 'admin',
      'password': 'hunter2',
      'onvif': true,
      'isPtz': true,
      'analytics': 1,
      'host_ip': '10.2.2.2',
      'camera_port': '80',
      'vlm_analysis': 'yes',
    });
    expect(c.adminUser, 'admin');
    expect(c.hasAdminPassword, isTrue);
    expect(c.onvif, isTrue);
    expect(c.analytics, isTrue);
    expect(c.vlmAnalysis, isTrue);
    expect(c.cameraPort, '80');
    expect(cameraOptionsLabel(c), 'Analytics · Onvif · Ptz · VLM Analysis');
    expect(c.toJson()['host_ip'], '10.2.2.2');
    expect(c.toJson()['password'], isNull);
  });

  test('fromJson reads Django camera keys and masks password', () {
    final c = Camera.fromJson({
      'id': 1,
      'camera_name': 'cam1',
      'camera_description': 'Gate PTZ',
      'adminuser': 'admin',
      'adminpassword': 'hunter2',
      'criticality': 'high',
      'recording_url': 'main',
      'isanalytics': true,
      'isonvif': true,
      'ishostname': false,
      'isptz': true,
      'is5g': false,
      'camera_port': '80',
      'host_ip': '192.168.0.3',
      'recordingfps': '15',
      'snapshoturi': 'http://192.168.0.3/onvif/snapshot',
      'device5gname': '',
      'ntpserver': 'pool.ntp.org',
      'dnsserver': '8.8.8.8',
      'supportedcapabilities': 'PTZ',
      'supportedstreams': 'main,sub',
      'recordingbandwidth': '4096',
      'rtspurlmain': 'rtsp://admin:hunter2@192.168.0.3:554/Streaming/Channels/101',
    });
    expect(c.adminUser, 'admin');
    expect(cameraDisplayUsername(c), 'admin');
    expect(c.hasAdminPassword, isTrue);
    expect(cameraAdminPasswordLabel(c), '*****');
    expect(cameraAdminPasswordLabel(c).contains('hunter2'), isFalse);
    expect(c.description, 'Gate PTZ');
    expect(c.criticality, 'high');
    expect(c.recordingUrl, 'main');
    expect(c.analytics, isTrue);
    expect(c.onvif, isTrue);
    expect(c.hostnameFlag, isFalse);
    expect(c.isPtz, isTrue);
    expect(c.cameraPort, '80');
    expect(c.recordingFps, '15');
    expect(c.snapshotUri, 'http://192.168.0.3/onvif/snapshot');
    expect(c.ntpServer, 'pool.ntp.org');
    expect(c.dnsServer, '8.8.8.8');
    expect(c.supportedCapabilities, 'PTZ');
    expect(c.supportedStreams, 'main,sub');
    expect(c.recordingBandwidth, '4096');
    expect(cameraOptionsLabel(c), 'Analytics · Onvif · Ptz');
    expect(c.toJson().containsKey('password'), isFalse);
    expect(c.toJson().containsKey('adminpassword'), isFalse);
    expect(sanitizeRtspForDisplay(c.rtspMain).contains('hunter2'), isFalse);
  });

  test('username and password fall back to RTSP userinfo without exposing the secret', () {
    final c = Camera.fromJson({
      'id': 2,
      'camera_name': 'cam2',
      'rtspurlmain': 'rtsp://onvif:secretpass@10.1.1.4/stream',
    });
    expect(cameraDisplayUsername(c), 'onvif');
    expect(cameraAdminPasswordLabel(c), '*****');
    expect(sanitizeRtspForDisplay(c.rtspMain), 'rtsp://10.1.1.4/stream');
  });

  test('two stalls in two minutes fail the quality', () {
    final policy = StreamPolicy();
    final t0 = DateTime(2026, 12, 17, 12);
    expect(policy.recordStall(1, t0), isFalse);
    expect(policy.recordStall(1, t0.add(const Duration(minutes: 1))), isTrue);
    expect(policy.recordStall(1, t0.add(const Duration(minutes: 5))), isFalse);
  });
}
