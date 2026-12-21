bool _cameraFlag(dynamic v) {
  if (v == true || v == 1) return true;
  if (v is String) {
    final s = v.trim().toLowerCase();
    return s == '1' || s == 'true' || s == 'yes' || s == 'on';
  }
  return false;
}

String? _cameraStr(dynamic v) {
  if (v == null) return null;
  if (v is Map || v is List) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

dynamic _cameraPick(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    if (!j.containsKey(k)) continue;
    final v = j[k];
    if (v == null) continue;
    return v;
  }
  return null;
}

Map<String, dynamic> _cameraJson(Map<String, dynamic> j) {
  final out = Map<String, dynamic>.from(j);
  final extra = j['other_details'] ?? j['otherDetails'];
  if (extra is Map) {
    extra.forEach((k, v) {
      final key = k.toString();
      if (v == null) return;
      if (!out.containsKey(key) || out[key] == null) out[key] = v;
    });
  }
  return out;
}

class Camera {
  Camera({
    required this.id,
    required this.name,
    this.groupId,
    this.groupName,
    this.location,
    this.isPtz = false,
    this.status = '',
    this.rtspMain,
    this.rtspSub,
    this.lat,
    this.lng,
    this.siteId = '',
    this.siteName = '',
    this.lastActivity = '',
    this.description,
    this.adminUser,
    this.hasAdminPassword = false,
    this.criticality,
    this.recordingUrl,
    this.analytics = false,
    this.onvif = false,
    this.hostnameFlag = false,
    this.is5g = false,
    this.vlmAnalysis = false,
    this.cameraPort,
    this.hostIp,
    this.recordingFps,
    this.snapshotUri,
    this.device5gName,
    this.ntpServer,
    this.dnsServer,
    this.supportedCapabilities,
    this.supportedStreams,
    this.recordingBandwidth,
  });

  final int id;
  final String name;
  final int? groupId;
  final String? groupName;
  final String? location;
  final bool isPtz;
  final String status;
  final String? rtspMain;
  final String? rtspSub;
  final double? lat;
  final double? lng;
  final String siteId;
  final String siteName;
  final String lastActivity;
  final String? description;
  final String? adminUser;
  final bool? hasAdminPassword;
  final String? criticality;
  final String? recordingUrl;
  final bool? analytics;
  final bool? onvif;
  final bool? hostnameFlag;
  final bool? is5g;
  final bool? vlmAnalysis;
  final String? cameraPort;
  final String? hostIp;
  final String? recordingFps;
  final String? snapshotUri;
  final String? device5gName;
  final String? ntpServer;
  final String? dnsServer;
  final String? supportedCapabilities;
  final String? supportedStreams;
  final String? recordingBandwidth;

  String get playerKey => '${siteId.isEmpty ? '_' : siteId}|$id';

  bool get isOff => status.toLowerCase() == 'off' || status.toLowerCase() == 'offline';

  Camera copyWith({String? siteId, String? siteName, int? groupId, String? groupName, String? location, String? status, String? lastActivity}) => Camera(
        id: id,
        name: name,
        groupId: groupId ?? this.groupId,
        groupName: groupName ?? this.groupName,
        location: location ?? this.location,
        isPtz: isPtz,
        status: status ?? this.status,
        rtspMain: rtspMain,
        rtspSub: rtspSub,
        lat: lat,
        lng: lng,
        siteId: siteId ?? this.siteId,
        siteName: siteName ?? this.siteName,
        lastActivity: lastActivity ?? this.lastActivity,
        description: description,
        adminUser: adminUser,
        hasAdminPassword: hasAdminPassword == true,
        criticality: criticality,
        recordingUrl: recordingUrl,
        analytics: analytics == true,
        onvif: onvif == true,
        hostnameFlag: hostnameFlag == true,
        is5g: is5g == true,
        vlmAnalysis: vlmAnalysis == true,
        cameraPort: cameraPort,
        hostIp: hostIp,
        recordingFps: recordingFps,
        snapshotUri: snapshotUri,
        device5gName: device5gName,
        ntpServer: ntpServer,
        dnsServer: dnsServer,
        supportedCapabilities: supportedCapabilities,
        supportedStreams: supportedStreams,
        recordingBandwidth: recordingBandwidth,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cameraName': name,
        'group': groupId,
        'groupDetail': {'group': groupName, 'location': location, 'id': groupId},
        'isPtz': isPtz,
        'status': status,
        'rtspurlmain': rtspMain,
        'rtspurlsub1': rtspSub,
        'latitude': lat,
        'longitude': lng,
        'siteId': siteId,
        'siteName': siteName,
        'lastActivity': lastActivity,
        'camera_description': description,
        'username': adminUser,
        'hasAdminPassword': hasAdminPassword == true,
        'criticality': criticality,
        'recording_url': recordingUrl,
        'analytics': analytics == true,
        'onvif': onvif == true,
        'hostname': hostnameFlag == true,
        'is_5g': is5g == true,
        'vlm_analysis': vlmAnalysis == true,
        'camera_port': cameraPort,
        'host_ip': hostIp,
        'recording_fps': recordingFps,
        'snapshot_uri': snapshotUri,
        'device_5g_name': device5gName,
        'ntp_server': ntpServer,
        'dns_server': dnsServer,
        'supported_capabilities': supportedCapabilities,
        'supported_streams': supportedStreams,
        'recording_bandwidth': recordingBandwidth,
      };

  factory Camera.fromJson(Map<String, dynamic> j) {
    int? asInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v);
      if (v is Map && v['id'] != null) return asInt(v['id']);
      return null;
    }

    final group = j['group'] ?? j['group_id'];
    final detail = j['groupDetail'] ?? j['group_detail'] ?? j['group_details'];
    String? gname;
    String? loc;
    int? gid = asInt(group);
    if (detail is Map) {
      gname = _cameraStr(detail['group']);
      loc = _cameraStr(detail['location'] ?? detail['city']);
      gid ??= asInt(detail['id']);
    }
    double? asD(dynamic v) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v);
      return null;
    }

    final src = _cameraJson(j);
    final password = _cameraStr(
      _cameraPick(src, ['adminpassword', 'admin_password', 'adminPassword', 'password']),
    );
    return Camera(
      id: asInt(src['id']) ?? 0,
      name: _cameraStr(_cameraPick(src, ['camera_name', 'cameraName', 'name'])) ?? '',
      groupId: gid,
      groupName: gname,
      location: loc ?? _cameraStr(_cameraPick(src, ['location', 'city'])),
      isPtz: _cameraFlag(_cameraPick(src, ['isptz', 'isPtz', 'is_ptz', 'ptz'])),
      status: _cameraStr(_cameraPick(src, ['status', 'currentstatus'])) ?? '',
      rtspMain: _cameraStr(_cameraPick(src, ['rtspurlmain', 'rtspUrlMain', 'rtsp_url_main'])),
      rtspSub: _cameraStr(_cameraPick(src, ['rtspurlsub1', 'rtspUrlSub1', 'rtsp_url_sub1'])),
      lat: asD(_cameraPick(src, ['latitude', 'lat', 'gpsLat'])),
      lng: asD(_cameraPick(src, ['longitude', 'lng', 'lon', 'gpsLng'])),
      siteId: _cameraStr(_cameraPick(src, ['siteId', 'site_id'])) ?? '',
      siteName: _cameraStr(_cameraPick(src, ['siteName', 'site_name'])) ?? '',
      lastActivity: _cameraStr(
            _cameraPick(src, [
              'last_activity',
              'lastActivity',
              'last_seen',
              'lastSeen',
              'last_on_time',
              'lastOnTime',
              'updated_at',
              'lastOnline',
              'last_online',
            ]),
          ) ??
          '',
      description: _cameraStr(_cameraPick(src, ['camera_description', 'cameraDescription', 'description'])),
      adminUser: _cameraStr(
        _cameraPick(src, ['adminuser', 'admin_user', 'adminUser', 'username', 'userName']),
      ),
      hasAdminPassword: src['hasAdminPassword'] == true || password != null,
      criticality: _cameraStr(src['criticality']),
      recordingUrl: _cameraStr(_cameraPick(src, ['recording_url', 'recordingUrl'])),
      analytics: _cameraFlag(_cameraPick(src, ['isanalytics', 'is_analytics', 'analytics'])),
      onvif: _cameraFlag(_cameraPick(src, ['isonvif', 'is_onvif', 'onvif'])),
      hostnameFlag: _cameraFlag(_cameraPick(src, ['ishostname', 'is_hostname', 'hostname_flag', 'hostnameFlag'])),
      is5g: _cameraFlag(_cameraPick(src, ['is5g', 'is_5g', '5g'])),
      vlmAnalysis: _cameraFlag(_cameraPick(src, ['vlm_analysis', 'vlmAnalysis', 'vlm'])),
      cameraPort: _cameraStr(_cameraPick(src, ['camera_port', 'cameraPort', 'port'])),
      hostIp: _cameraStr(_cameraPick(src, ['host_ip', 'hostIp', 'camera_ip'])),
      recordingFps: _cameraStr(_cameraPick(src, ['recordingfps', 'recording_fps', 'recordingFps', 'fps'])),
      snapshotUri: _cameraStr(_cameraPick(src, ['snapshoturi', 'snapshot_uri', 'snapshotUri', 'snapshot_url'])),
      device5gName: _cameraStr(_cameraPick(src, ['device5gname', 'device_5g_name', 'device5gName'])),
      ntpServer: _cameraStr(_cameraPick(src, ['ntpserver', 'ntp_server', 'ntpServer'])),
      dnsServer: _cameraStr(_cameraPick(src, ['dnsserver', 'dns_server', 'dnsServer'])),
      supportedCapabilities: _cameraStr(
        _cameraPick(src, ['supportedcapabilities', 'supported_capabilities', 'supportedCapabilities']),
      ),
      supportedStreams: _cameraStr(
        _cameraPick(src, ['supportedstreams', 'supported_streams', 'supportedStreams']),
      ),
      recordingBandwidth: _cameraStr(
        _cameraPick(src, ['recordingbandwidth', 'recording_bandwidth', 'recordingBandwidth']),
      ),
    );
  }
}

class GroupNode {
  GroupNode({
    required this.id,
    required this.name,
    this.location,
    this.cameras = const [],
    this.siteId = '',
    this.siteName = '',
  });

  final int id;
  final String name;
  final String? location;
  final List<Camera> cameras;
  final String siteId;
  final String siteName;

  String get key => '${siteId.isEmpty ? '_' : siteId}|$id';
  String get locationKey => '${siteId.isEmpty ? '_' : siteId}|${location ?? 'Site'}';

  factory GroupNode.fromJson(Map<String, dynamic> j) {
    int id = 0;
    final raw = j['id'];
    if (raw is int) id = raw;
    if (raw is String) id = int.tryParse(raw) ?? 0;
    final cams = <Camera>[];
    final list = j['cameras'];
    if (list is List) {
      for (final c in list) {
        Camera cam;
        if (c is Map<String, dynamic>) {
          cam = Camera.fromJson(c);
        } else if (c is Map) {
          cam = Camera.fromJson(Map<String, dynamic>.from(c));
        } else {
          continue;
        }
        if (cam.groupId == null) {
          cams.add(cam.copyWith(groupId: id));
        } else {
          cams.add(cam);
        }
      }
    }
    return GroupNode(
      id: id,
      name: (j['group'] ?? j['name'] ?? '').toString(),
      location: j['location']?.toString(),
      cameras: cams,
    );
  }
}

class SavedView {
  SavedView({required this.id, required this.name, this.summary = ''});
  final int id;
  final String name;
  final String summary;
}

class CameraBatch {
  CameraBatch(this.cameras);
  final List<Camera> cameras;
}

class TileSlot {
  TileSlot({
    this.camera,
    this.mode = 'live',
    this.source = 'sub',
    this.sourceLocked = false,
    this.qualityReason = 'default',
    this.notPlaying = false,
    this.qualityFailed = false,
    this.vodStart,
    this.vodEnd,
    this.aspect = '16:9',
    this.instant = false,
    this.liveGen = 0,
    this.vodOk,
    this.vodReason = '',
    this.timelineT = 0,
  });
  Camera? camera;
  String mode;
  String source;
  /// When true, layout / fill / Auto mode must not change [source].
  bool sourceLocked;
  /// `default` | `override` | `fallback`.
  String qualityReason;
  bool notPlaying;
  bool qualityFailed;
  int? vodStart;
  int? vodEnd;
  String aspect;
  bool instant;
  int liveGen;
  bool? vodOk;
  String vodReason;
  double timelineT;

  bool get empty => camera == null;

  TileSlot copy() => TileSlot(
        camera: camera,
        mode: mode,
        source: source,
        sourceLocked: sourceLocked,
        qualityReason: qualityReason,
        notPlaying: notPlaying,
        qualityFailed: qualityFailed,
        vodStart: vodStart,
        vodEnd: vodEnd,
        aspect: aspect,
        instant: instant,
        liveGen: liveGen,
        vodOk: vodOk,
        vodReason: vodReason,
        timelineT: timelineT,
      );
}

class BookmarkItem {
  BookmarkItem({
    required this.cameraName,
    required this.at,
    this.note = '',
    this.cameraId,
  });
  final String cameraName;
  final DateTime at;
  final String note;
  final int? cameraId;
}

class NotifItem {
  NotifItem({
    required this.title,
    required this.body,
    required this.time,
    this.id = '',
    this.unread = true,
    this.category = 'camera',
    this.cameraName = '',
    this.eventType = '',
    this.siteName = '',
  });
  final String id;
  final String title;
  final String body;
  final String time;
  bool unread;
  final String category;
  final String cameraName;
  final String eventType;
  final String siteName;
}

class FileDownload {
  const FileDownload({required this.bytes, required this.filename});
  final List<int> bytes;
  final String filename;
}

class CameraReportExport {
  const CameraReportExport({
    required this.id,
    required this.name,
    this.kind = '',
    this.created = '',
    this.siteId = '',
    this.siteName = '',
  });

  final String id;
  final String name;
  final String kind;
  final String created;
  final String siteId;
  final String siteName;

  CameraReportExport tagged({required String siteId, required String siteName}) => CameraReportExport(
        id: id,
        name: name,
        kind: kind,
        created: created,
        siteId: siteId,
        siteName: siteName,
      );
}

class VodProbe {
  const VodProbe({
    required this.ok,
    required this.reason,
    this.body,
    this.segments = 0,
    this.durationSec = 0,
    this.deny = false,
  });
  final bool ok;
  /// True when the server said this recording must not play (no group / 401 / 404).
  /// HTTP 503 and empty playlists are not [deny] — the player still tries.
  final bool deny;
  final String reason;
  final String? body;
  final int segments;
  final double durationSec;
}
