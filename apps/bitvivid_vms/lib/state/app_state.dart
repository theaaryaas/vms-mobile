import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../api/alert_logic.dart';
import '../api/local_account.dart';
import '../api/models.dart';
import '../api/os_notify.dart';
import '../api/site_store.dart';
import '../api/system_metrics.dart';
import '../api/vms_client.dart';
import '../layout/wall_presets.dart';
import '../playback/playback_logic.dart';
import '../playback/stream_debug.dart';
import '../playback/stream_policy.dart';
import '../theme.dart';
import '../theme_transition/theme_transition_settings.dart';
import '../update/release_config.dart';
import '../update/semver.dart';
import '../update/update_logic.dart';
import '../update/update_models.dart';
import '../update/update_service.dart';
import '../widgets/live_player.dart';

enum SiteHealth { checking, online, offline }

class AppState extends ChangeNotifier {
  AppState({
    bool startBoot = true,
    bool? initialDark,
    int? initialThemeId,
    bool? initialFollowSystem,
    ThemeTransitionPrefs? initialTransition,
  }) {
    if (initialDark != null) darkMode = initialDark;
    if (initialThemeId != null) themeId = initialThemeId;
    if (initialFollowSystem != null) themeFollowSystem = initialFollowSystem;
    if (initialTransition != null) themeTransition = initialTransition;
    Midnight.apply(darkMode: darkMode, themeId: themeId);
    if (startBoot) _boot();
  }

  final SiteStore store = SiteStore();
  bool booting = true;
  bool connecting = false;
  String bootMessage = 'Initializing BitVivid VMS';
  static const _minSplash = Duration(milliseconds: 2600);
  Completer<void>? _splashPainted;
  bool _splashSeen = false;
  int bootStep = 0;
  final List<String> bootSteps = const [
    'Initializing BitVivid VMS',
    'Loading branding and client assets',
    'Reading saved site profiles',
    'Restoring secure session',
    'Contacting VMS services',
    'Loading cameras, groups and views',
    'Preparing monitor workspace',
  ];

  double get bootProgress =>
      bootSteps.isEmpty ? 0 : ((bootStep + 0.35) / bootSteps.length).clamp(0.0, 1.0);
  final Map<String, VmsClient> sessions = {};
  final Set<String> wallSiteIds = {};
  final Map<String, SiteHealth> siteHealth = {};
  final Map<String, int> _probeFails = {};
  final Map<String, List<Camera>> _siteCameras = {};
  final Map<String, List<GroupNode>> _siteGroups = {};
  final Map<String, List<SavedView>> _siteViews = {};
  String? focusedSiteId;
  Timer? _healthTimer;

  VmsClient? get client {
    if (focusedSiteId != null && sessions.containsKey(focusedSiteId)) {
      return sessions[focusedSiteId];
    }
    for (final id in wallSiteIds) {
      final c = sessions[id];
      if (c != null) return c;
    }
    return sessions.isEmpty ? null : sessions.values.first;
  }

  VmsClient? clientFor(Camera? cam) {
    if (cam != null && cam.siteId.isNotEmpty && sessions.containsKey(cam.siteId)) {
      return sessions[cam.siteId];
    }
    return client;
  }

  bool signedIn = false;
  bool localUnlocked = false;
  bool localBusy = false;
  String localStatus = '';
  final localAccounts = LocalAccountStore();
  LocalAccountRecord? localAccount;
  bool get hasLocalAccount => localAccount != null;
  String get localUser => localAccount?.user ?? '';
  String status = 'Add a site to get started.';
  String userName = 'systemadmin';
  String siteName = 'HQ Plant';

  String get siteLabel {
    final names = [
      for (final site in store.sites)
        if (wallSiteIds.contains(site.id)) site.name,
    ];
    if (names.isEmpty) return siteName;
    if (names.length == 1) return names.single;
    if (names.length == 2) return '${names[0]} + ${names[1]}';
    return '${names.length} sites';
  }
  static const pageMonitor = 0;
  static const pageAlerts = 1;
  static const pageMaps = 2;
  static const pageDevices = 3;
  static const pageSites = 4;
  static const pageReports = 5;
  static const pageSettings = 6;
  static const pagePlayback = 7;
  static const pageStats = 8;
  static const pageDownloads = 9;

  int page = pageMonitor;
  int themeId = 0;
  int? previewThemeId;
  bool darkMode = true;
  bool themeFollowSystem = false;
  ThemeTransitionPrefs themeTransition = const ThemeTransitionPrefs();
  final Map<String, bool> viewFollowTheme = {
    'monitor': true,
    'sites': true,
    'alerts': false,
    'maps': true,
    'playback': true,
  };

  int get effectiveThemeId => previewThemeId ?? themeId;
  bool get isThemePreviewing => previewThemeId != null;
  bool showSidebar = true;
  bool showPtz = false;
  bool showLayout = false;
  bool showNotifs = false;
  bool treeTab = true;
  bool serverTree = true;
  String treeFilter = '';
  String layoutLabel = '2×2 · Fill';
  String layoutPresetId = '2x2';
  String wallAspect = 'fill';
  int layoutCols = 2;
  int layoutRows = 2;
  List<WallCell> wallCells = const [
    WallCell(col: 0, row: 0),
    WallCell(col: 1, row: 0),
    WallCell(col: 0, row: 1),
    WallCell(col: 1, row: 1),
  ];
  int wallPage = 1;
  int wallPages = 1;

  int get wallSize {
    final n = wallCells.isEmpty ? layoutCols * layoutRows : wallCells.length;
    return n.clamp(1, 100);
  }

  WallPreset get wallPreset {
    return findWallPreset(layoutPresetId) ??
        WallPreset(
          id: layoutPresetId,
          label: layoutLabel.split(' · ').first,
          category: WallPreset.catCustom,
          columns: layoutCols,
          rows: layoutRows,
          cells: wallCells,
        );
  }

  TileSlot _emptySlot() => TileSlot(aspect: wallAspect);

  TileSlot _liveSlot(Camera cam) {
    final t = TileSlot(camera: cam, aspect: wallAspect, mode: 'live');
    _fillResolved(t);
    return t;
  }

  String resolvedStream(Camera cam) {
    return resolveLiveQuality(
      preferred: defaultStream,
      override: cameraStreamOverride[cam.id],
      remembered: streamPolicy.rememberedQuality(cam.id),
      rememberedAt: streamPolicy.rememberedAt(cam.id),
    );
  }

  void _fillResolved(TileSlot t) {
    final cam = t.camera;
    if (cam == null) return;
    final ov = cameraStreamOverride[cam.id];
    t.source = resolvedStream(cam);
    t.sourceLocked = ov != null;
    t.qualityReason = streamReason(
      active: t.source,
      override: ov,
      remembered: streamPolicy.rememberedQuality(cam.id),
      rememberedAt: streamPolicy.rememberedAt(cam.id),
    );
  }

  String get effectiveStream => defaultStream;

  String get streamSourceLabel => defaultStream == 'sub' ? 'Sub' : 'Main';
  int selectedTile = 0;
  int? focusedTile;
  /// House default live quality. `'main'` or `'sub'`.
  String defaultStream = 'main';
  String get streamSource => defaultStream;
  final Map<int, String> cameraStreamOverride = {};
  final StreamPolicy streamPolicy = StreamPolicy();
  Timer? _qualityRetryTimer;
  int instantSeconds = 30;
  int rtspFallbackMs = 1500;
  /// `'auto' | 'performance' | 'quality'`.
  String playbackProfile = 'auto';
  bool get isPlaybackConstrained => playbackConstrained(playbackProfile);
  String idBuffer = '';
  String notifySound = 'bell';
  bool desktopNotifications = true;
  bool streamDebugger = false;
  final Map<String, List<StreamDebugEntry>> _streamDebug = {};
  int settingsTab = 0;
  String appVersion = '0.1.0';
  String appBuildNumber = '1';
  UpdateChannel updateChannel = UpdateChannel.stable;
  bool autoUpdateChecks = true;
  DateTime? lastUpdateCheckAt;
  String snoozedReleaseTag = '';
  String githubStatus = '';
  String _assetPat = '';
  String updateError = '';
  bool updateChecking = false;
  bool updateDownloading = false;
  double updateProgress = 0;
  bool showUpdateToast = false;
  String siteToastTitle = '';
  String siteToastBody = '';
  bool siteToastError = true;
  Timer? _siteToastTimer;
  GithubRelease? pendingUpdate;
  GithubReleaseAsset? pendingAsset;
  RollbackSnapshot? rollbackSnapshot;
  Timer? _updateTimer;
  bool _updateCheckBusy = false;
  final UpdateService updateService = UpdateService();
  bool _alertsPrimed = false;
  bool _pollBusy = false;
  String alertsSyncError = '';
  DateTime? lastAlertSync;
  List<AlertGroup> alertGroups = [];
  final List<NotifItem> siteAlerts = [];
  final Set<String> _openSiteAlertKeys = {};
  final Set<String> _seenEventGroups = {};

  List<Camera> cameras = [];
  List<GroupNode> groups = [];
  List<SavedView> views = [];
  List<SavedView> localViews = [];
  List<TileSlot> tiles = List.generate(4, (_) => TileSlot());
  final Map<int, List<TileSlot>> pageTiles = {};
  List<BookmarkItem> bookmarks = [];
  List<String> customGroupOrder = [];
  Set<String> expandedGroups = {};
  Set<String> expandedLocations = {};
  Set<String> expandedSites = {};
  Camera? playbackCam;
  DateTime playbackDay = DateTime.now();
  bool playbackInstant = true;
  String playbackTab = 'recording';
  String playbackSearch = '';
  PlaybackFilter playbackFilter = PlaybackFilter.all;
  double playbackRate = 1;
  String playbackAspect = '16:9';
  bool showTlRecording = true;
  bool showTlDetections = true;
  bool showTlAi = true;
  bool showTlAlerts = true;
  String exportDir = '';
  int exportMaxJobs = 2;
  int exportSegParallel = 4;
  final List<ExportJob> exportJobs = [];
  (int, int)? playbackRange;
  final Map<String, int> playbackSegmentCounts = {};
  int playbackLoadGen = 0;
  String playbackRes = '';
  String playbackProto = '';
  bool focusedPlayback = false;
  bool playbackExporting = false;
  bool playbackScrubbing = false;
  (int, int)? bookmarkWindow;
  String mapQuery = '';
  String mapLayer = 'online';
  bool mapSatellite = false;
  bool mapAutofit = true;
  bool liteOpen = false;
  List<TileSlot> liteTiles = List.generate(4, (_) => TileSlot());
  double _timelineT = 0;
  final playheadTick = ValueNotifier<double>(0);
  double get timelineT => _timelineT;
  set timelineT(double v) {
    final n = v.clamp(0.0, 1.0);
    _timelineT = n;
    if (playheadTick.value != n) playheadTick.value = n;
  }
  bool timelinePlaying = true;
  bool playbackSync = true;
  int apiUnread = 0;
  List<DateTime> recordingDays = [];
  List<(double start, double dur)> vodSegments = [];
  List<RecordingDaySummary> recordingSummary = [];
  final Map<String, List<RecordingDaySummary>> wallCamSummary = {};
  final Map<String, List<MotionBucket>> wallCamMotion = {};
  int wallLoadGen = 0;
  List<MotionBucket> reviewMotionBuckets = [];
  List<ReviewEvent> playbackReviewEvents = [];
  List<VlmLog> playbackVlmLogs = [];
  (int, int)? playbackVodWindow;
  int rssBytes = 0;
  double cpuPct = 0;
  double ramPct = 0;
  double netMbps = 0;
  double? gpuPct;
  Timer? _metricsTimer;
  static const aspectCycle = ['16:9', '4:3', '1:1', '9:16', 'fill'];
  Timer? _poll;
  final Set<String> _seenAlerts = {};
  String lastSnapshot = '';

  List<NotifItem> notifs = [
    NotifItem(
      title: 'Motion detected · delhiptzcam2',
      body: 'Perimeter zone B crossed on HQ Plant',
      time: '03:51',
    ),
    NotifItem(
      title: 'Video loss · bsnlcam1',
      body: 'RTSP stream disconnected from Delhi · PTZ',
      time: '03:41',
    ),
    NotifItem(
      title: 'Storage threshold · hq-nvr01',
      body: 'Recording pool reached 78% capacity',
      time: '03:18',
      category: 'system',
    ),
    NotifItem(
      title: 'Bookmark saved · exam1',
      body: 'Clip marked at 02:14:08 by systemadmin',
      time: '02:15',
      unread: false,
      category: 'system',
    ),
  ];

  bool get hasSiteToast => siteToastTitle.isNotEmpty || siteToastBody.isNotEmpty;

  void dismissSiteToast() {
    _siteToastTimer?.cancel();
    _siteToastTimer = null;
    if (siteToastTitle.isEmpty && siteToastBody.isEmpty) return;
    siteToastTitle = '';
    siteToastBody = '';
    notifyListeners();
  }

  void showSiteToast({required String title, required String body, bool error = true}) {
    _siteToastTimer?.cancel();
    siteToastTitle = title;
    siteToastBody = body;
    siteToastError = error;
    notifyListeners();
    _siteToastTimer = Timer(const Duration(seconds: 5), dismissSiteToast);
  }

  void bump() => notifyListeners();

  void _notifyAfterFrame() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle || phase == SchedulerPhase.postFrameCallbacks) {
      notifyListeners();
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (hasListeners) notifyListeners();
    });
  }

  void toggleLocation(String loc) {
    if (expandedLocations.contains(loc)) {
      expandedLocations.remove(loc);
    } else {
      expandedLocations.add(loc);
    }
    notifyListeners();
  }

  void toggleGroup(String key) {
    if (expandedGroups.contains(key)) {
      expandedGroups.remove(key);
    } else {
      expandedGroups.add(key);
    }
    notifyListeners();
  }

  void toggleSiteFolder(String siteId) {
    if (expandedSites.contains(siteId)) {
      expandedSites.remove(siteId);
    } else {
      expandedSites.add(siteId);
    }
    notifyListeners();
  }

  SiteHealth healthOf(String siteId) => siteHealth[siteId] ?? SiteHealth.checking;

  bool isWallSite(String siteId) => wallSiteIds.contains(siteId);

  String siteStatusLabel(SavedSite site) {
    final health = healthOf(site.id);
    if (health == SiteHealth.offline) return 'Offline';
    if (isWallSite(site.id)) return 'Connected';
    if (health == SiteHealth.online) return 'Online';
    return 'Checking';
  }

  bool siteStatusOk(SavedSite site) {
    if (healthOf(site.id) == SiteHealth.offline) return false;
    return healthOf(site.id) == SiteHealth.online || isWallSite(site.id);
  }

  int get unread {
    final siteUnread = siteAlerts.where((n) => n.unread).length;
    final camera = apiUnread > 0
        ? apiUnread
        : alertGroups.where((g) => g.unread).fold<int>(0, (n, g) => n + g.count);
    return camera + siteUnread;
  }

  List<AlertGroup> get displayedAlertGroups {
    final site = groupAlerts(siteAlerts);
    if (alertGroups.isNotEmpty) return [...site, ...alertGroups];
    if (lastAlertSync != null || site.isNotEmpty) return site;
    return groupAlerts(notifs);
  }
  int get liveCount => tiles.where((t) => !t.empty && t.mode == 'live').length;
  int get vodCount => tiles.where((t) => !t.empty && t.mode == 'vod').length;

  List<int> get wallVodIndexes {
    final out = <int>[];
    for (var i = 0; i < tiles.length; i++) {
      if (tiles[i].empty || tiles[i].mode != 'vod' || tiles[i].camera == null) continue;
      out.add(i);
      if (out.length >= maxWallVodCameras) break;
    }
    return out;
  }

  List<VodBlock> wallBlocksFor(Camera cam) =>
      summaryBlocksForLocalDay(wallCamSummary[cam.playerKey] ?? const [], playbackDay);

  List<(double, double)> wallHeatFor(Camera cam) =>
      motionHeatmapForLocalDay(wallCamMotion[cam.playerKey] ?? const [], playbackDay);

  double playheadForTile(int i) {
    if (playbackSync) return timelineT;
    if (i < 0 || i >= tiles.length) return timelineT;
    return tiles[i].timelineT.clamp(0.0, 1.0);
  }

  List<SavedSite> get savedSites => store.sites;

  /// First splash frame has painted. Boot must not dismiss until this fires.
  void markSplashPainted() {
    if (_splashSeen || !booting) return;
    _splashSeen = true;
    final pending = _splashPainted;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  Future<void> _waitForSplashToShow(DateTime started) async {
    final remaining = _minSplash - DateTime.now().difference(started);
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }
    if (!_splashSeen) {
      _splashPainted ??= Completer<void>();
      await _splashPainted!.future.timeout(const Duration(seconds: 8), onTimeout: () {});
    }
    try {
      await SchedulerBinding.instance.endOfFrame;
      await SchedulerBinding.instance.endOfFrame;
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  Future<void> _advanceBoot(int index, String message) async {
    bootStep = index;
    bootMessage = message;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 380));
  }

  Future<void> _boot() async {
    final started = DateTime.now();
    await Future<void>.delayed(Duration.zero);
    await updateService.neutralizeStaleApply();
    unawaited(updateService.ensureHelperInstalled());
    await _advanceBoot(0, 'Initializing BitVivid VMS');
    await _loadPackageInfo();
    await _advanceBoot(1, 'Loading branding and client assets');
    await _loadGithubPat();
    await _advanceBoot(2, 'Reading saved site profiles');
    await store.load();
    for (final site in store.sites) {
      siteHealth[site.id] = SiteHealth.offline;
    }
    await loadClientPrefs();
    localAccount = await localAccounts.load();
    localUnlocked = false;
    final installed = versionWithBuild(appVersion, appBuildNumber);
    final recovered = updateService.recoverRollbackSnapshot(
      currentVersion: installed,
      existing: rollbackSnapshot,
    );
    if (recovered != null) {
      rollbackSnapshot = recovered;
      unawaited(saveClientPrefs());
    }
    updateService.ensureCurrentPackageStored(installed);
    updateService.cleanupInstallCache(keepPackageVersion: installed);
    final applyErr = updateService.readApplyError();
    if (applyErr != null && applyErr.isNotEmpty) {
      updateError = 'Last install failed: $applyErr';
      githubStatus = updateError;
    }
    _startHealthProbe();
    unawaited(updateService.gcExpiredBackups(DateTime.now().toUtc()));
    await _advanceBoot(3, localAccount == null ? 'Waiting for local operator account' : 'Waiting for local sign-in');
    bootStep = bootSteps.length;
    bootMessage = 'Ready';
    notifyListeners();
    await _waitForSplashToShow(started);
    booting = false;
    notifyListeners();
    _startUpdateChecks();
  }

  Future<void> createLocalOperator({
    required String user,
    required String password,
    required String confirm,
  }) async {
    final name = user.trim();
    if (name.isEmpty) {
      localStatus = 'Choose a username for this PC.';
      notifyListeners();
      return;
    }
    if (password.length < localAccountMinPasswordLength) {
      localStatus = 'Password must be at least $localAccountMinPasswordLength characters.';
      notifyListeners();
      return;
    }
    if (password != confirm) {
      localStatus = 'Passwords do not match.';
      notifyListeners();
      return;
    }
    localBusy = true;
    localStatus = 'Creating local account…';
    notifyListeners();
    try {
      localAccount = await localAccounts.create(user: name, password: password);
      await _unlockLocal();
    } catch (e) {
      localStatus = 'Could not create the local account.';
    } finally {
      localBusy = false;
      notifyListeners();
    }
  }

  Future<void> loginLocal({required String user, required String password}) async {
    localBusy = true;
    localStatus = '';
    notifyListeners();
    try {
      localAccount ??= await localAccounts.load();
      final rec = localAccount;
      if (rec == null) {
        localStatus = 'No local account on this PC.';
        return;
      }
      final ok = await verifyLocalAccount(user: user, password: password, record: rec);
      if (!ok) {
        localStatus = 'Wrong username or password.';
        return;
      }
      await _unlockLocal();
    } finally {
      localBusy = false;
      notifyListeners();
    }
  }

  Future<void> _unlockLocal() async {
    localUnlocked = true;
    localStatus = '';
    notifyListeners();
    await _restoreSitesAfterUnlock();
  }

  void lockLocal() {
    localUnlocked = false;
    localStatus = '';
    page = pageMonitor;
    notifyListeners();
  }

  Future<void> resetLocalPc() async {
    localBusy = true;
    notifyListeners();
    try {
      await localAccounts.clear();
      localAccount = null;
      localUnlocked = false;
      store.wipeSecrets();
      await store.persist();
      signOut();
      localStatus = 'This PC was reset. Create a new local account, then sign in to sites again.';
    } finally {
      localBusy = false;
      notifyListeners();
    }
  }

  Future<void> _restoreSitesAfterUnlock() async {
    if (signedIn) return;
    final last = store.last;
    final canRestore = last != null && (last.refreshToken.isNotEmpty || last.password.isNotEmpty);
    if (canRestore) {
      connecting = true;
      status = 'Restoring ${last.name}…';
      notifyListeners();
      await connectSite(last);
    }
    if (store.sites.isNotEmpty && !signedIn) {
      _enterClient();
      if (last != null) unawaited(_connectOtherSavedSites(exceptId: last.id));
    }
  }

  Future<void> _loadGithubPat() async {
    _assetPat = await loadGithubPatFromAssets();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) appVersion = info.version;
      if (info.buildNumber.isNotEmpty) appBuildNumber = info.buildNumber;
    } catch (_) {}
  }

  Future<void> connectSite(SavedSite site) async {
    if (site.refreshToken.isNotEmpty) {
      connecting = true;
      status = 'Refreshing session…';
      notifyListeners();
      final c = VmsClient(
        apiBase: site.api,
        keycloakUrl: site.keycloak,
        realm: site.realm,
        clientId: site.clientId.isEmpty ? 'vmsfe' : site.clientId,
        clientSecret: site.secret.isEmpty ? null : site.secret,
      )..onSessionChanged = () => persistSession(site, sessions[site.id]);
      c.restoreSession(
        user: site.user,
        access: site.accessToken,
        refresh: site.refreshToken,
        expiresAtMs: site.expiresAtMs,
      );
      try {
        await c.ensureFresh();
        _registerSession(site, c);
        persistSession(site, c);
        await store.persist();
        await loadTreesFor(site);
        connecting = false;
        notifyListeners();
        return;
      } catch (_) {
        // Access expired and refresh failed — try stored password next.
      }
    }
    if (site.password.isNotEmpty) {
      await login(
        name: site.name,
        api: site.api,
        keycloak: site.keycloak,
        realm: site.realm,
        clientId: site.clientId,
        secret: site.secret,
        user: site.user,
        pass: site.password,
        existingId: site.id,
      );
      return;
    }
    connecting = false;
    _failSavedSite(
      site,
      title: 'Could not connect',
      body: 'Session expired for ${site.name}. Sign in again to store a refresh token.',
    );
  }

  void _registerSession(SavedSite site, VmsClient c) {
    sessions[site.id] = c;
    wallSiteIds.add(site.id);
    focusedSiteId = site.id;
    signedIn = true;
    userName = site.user;
    siteName = site.name;
    store.lastId = site.id;
    siteHealth[site.id] = SiteHealth.online;
    _probeFails[site.id] = 0;
    _clearOpenSiteAlertKeys(site.id);
    expandedSites.add(site.id);
    c.onSessionChanged = () => persistSession(site, c);
  }

  void persistSession(SavedSite site, [VmsClient? from]) {
    final c = from ?? sessions[site.id] ?? client;
    if (c == null) return;
    site.accessToken = c.accessToken ?? '';
    site.refreshToken = c.refreshToken ?? site.refreshToken;
    site.expiresAtMs = c.expiresAt?.millisecondsSinceEpoch ?? 0;
    store.upsert(site);
    store.persist();
  }

  Future<void> updateSite({
    required SavedSite site,
    required String name,
    required String api,
    required String user,
    required String pass,
  }) async {
    final apiChanged = api.trim() != site.api.trim();
    final userChanged = user.trim() != site.user.trim();
    final passChanged = pass.isNotEmpty && pass != site.password;
    if (!apiChanged && !userChanged && !passChanged) {
      var siteLabel = name.trim();
      if (siteLabel.isEmpty) {
        try {
          siteLabel = Uri.parse(api).host;
        } catch (_) {
          siteLabel = site.name;
        }
        if (siteLabel.isEmpty) siteLabel = site.name;
      }
      site.name = siteLabel;
      store.upsert(site);
      await store.persist();
      _restampSiteName(site.id, site.name);
      if (focusedSiteId == site.id) siteName = site.name;
      notifyListeners();
      return;
    }
    await login(
      name: name,
      api: api,
      keycloak: '',
      realm: '',
      clientId: site.clientId.isEmpty ? 'vmsfe' : site.clientId,
      secret: site.secret.isEmpty ? null : site.secret,
      user: user,
      pass: pass.isEmpty ? site.password : pass,
      existingId: site.id,
    );
  }

  void _restampSiteName(String siteId, String label) {
    final cams = _siteCameras[siteId];
    if (cams != null) {
      _siteCameras[siteId] = [for (final c in cams) c.copyWith(siteName: label)];
    }
    final nodes = _siteGroups[siteId];
    if (nodes != null) {
      _siteGroups[siteId] = [
        for (final g in nodes)
          GroupNode(
            id: g.id,
            name: g.name,
            location: g.location,
            siteId: g.siteId,
            siteName: label,
            cameras: [for (final c in g.cameras) c.copyWith(siteName: label)],
          ),
      ];
    }
    _rebuildCatalog();
    for (final t in tiles) {
      if (t.camera?.siteId == siteId) t.camera = t.camera!.copyWith(siteName: label);
    }
    if (playbackCam?.siteId == siteId) playbackCam = playbackCam!.copyWith(siteName: label);
  }

  Future<void> removeSite(String id) async {
    wallSiteIds.remove(id);
    sessions.remove(id);
    _siteCameras.remove(id);
    _siteGroups.remove(id);
    _siteViews.remove(id);
    siteHealth.remove(id);
    _probeFails.remove(id);
    siteAlerts.removeWhere((n) => n.id.startsWith('site|$id|'));
    _clearOpenSiteAlertKeys(id);
    if (focusedSiteId == id) focusedSiteId = wallSiteIds.isEmpty ? null : wallSiteIds.first;
    _clearTilesForSite(id);
    _rebuildCatalog();
    await store.remove(id);
    signedIn = wallSiteIds.isNotEmpty;
    notifyListeners();
  }

  void _clearTilesForSite(String siteId) {
    void wipe(List<TileSlot> list) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].camera?.siteId == siteId) {
          list[i] = TileSlot(aspect: list[i].aspect);
        }
      }
    }
    wipe(tiles);
    for (final page in pageTiles.values) {
      wipe(page);
    }
    wipe(liteTiles);
    if (playbackCam?.siteId == siteId) playbackCam = null;
  }

  Future<void> toggleWallSite(String id) async {
    if (wallSiteIds.contains(id)) {
      wallSiteIds.remove(id);
      if (focusedSiteId == id) focusedSiteId = wallSiteIds.isEmpty ? null : wallSiteIds.first;
      _rebuildCatalog();
      signedIn = wallSiteIds.isNotEmpty || sessions.isNotEmpty;
      if (wallSiteIds.isEmpty) signedIn = sessions.isNotEmpty;
      status = wallSiteIds.isEmpty ? 'No sites on the wall' : '${cameras.length} cameras';
      notifyListeners();
      return;
    }
    SavedSite? site;
    for (final s in store.sites) {
      if (s.id == id) site = s;
    }
    if (site != null) await connectSite(site);
  }

  void signOut() {
    _qualityRetryTimer?.cancel();
    _qualityRetryTimer = null;
    _poll?.cancel();
    _poll = null;
    _metricsTimer?.cancel();
    _metricsTimer = null;
    _pollBusy = false;
    _alertsPrimed = false;
    _seenEventGroups.clear();
    alertsSyncError = '';
    signedIn = false;
    sessions.clear();
    wallSiteIds.clear();
    focusedSiteId = null;
    _siteCameras.clear();
    _siteGroups.clear();
    _siteViews.clear();
    cameras = [];
    groups = [];
    views = [];
    tiles = List.generate(wallSize, (_) => _emptySlot());
    status = 'Signed out. Saved sites stay on this client.';
    page = 0;
    notifyListeners();
  }

  Future<void> login({
    required String name,
    required String api,
    required String keycloak,
    required String realm,
    required String clientId,
    String? secret,
    required String user,
    required String pass,
    String? existingId,
  }) async {
    final api0 = api.trim();
    final user0 = user.trim();
    if (api0.isEmpty || user0.isEmpty) {
      connecting = false;
      status = 'Enter the VMS API URL and username.';
      showSiteToast(title: 'Site not added', body: status);
      return;
    }
    status = 'Signing in…';
    connecting = true;
    notifyListeners();
    var kc = keycloak;
    var realm0 = realm;
    var cid = clientId;
    var probeFailed = false;
    final probe = VmsClient(
      apiBase: api0,
      keycloakUrl: kc,
      realm: realm0,
      clientId: cid.isEmpty ? 'vmsfe' : cid,
      clientSecret: secret,
    );
    try {
      if (kc.trim().isEmpty) {
        final cfg = await probe.bootstrap();
        kc = (cfg['keycloakBaseUrl'] ?? cfg['keycloak_base_url'] ?? '').toString();
        realm0 = (cfg['keycloakRealm'] ?? cfg['keycloak_realm'] ?? realm0).toString();
        if (cid.isEmpty) {
          cid = (cfg['feClientId'] ?? cfg['fe_client_id'] ?? 'vmsfe').toString();
        }
      }
    } catch (e) {
      probeFailed = true;
      status = 'Could not probe API: $e';
      notifyListeners();
    }
    String siteLabel = name.trim();
    if (siteLabel.isEmpty) {
      try {
        siteLabel = Uri.parse(api0).host;
      } catch (_) {
        siteLabel = 'Site';
      }
      if (siteLabel.isEmpty) siteLabel = 'Site';
    }
    final saved = SavedSite(
      id: existingId ?? '',
      name: siteLabel,
      api: api0,
      keycloak: kc,
      realm: realm0,
      clientId: cid.isEmpty ? 'vmsfe' : cid,
      secret: secret ?? '',
      user: user0,
      password: pass,
    );
    final stored = store.upsert(saved);
    final inserted = store.lastUpsertWasInsert;
    await store.persist();
    siteHealth.putIfAbsent(stored.id, () => SiteHealth.checking);
    notifyListeners();

    if (probeFailed && kc.trim().isEmpty) {
      _failSavedSite(
        stored,
        title: 'Could not connect',
        body: 'Could not reach ${stored.api}. The site was saved as Offline.',
      );
      return;
    }

    final c = VmsClient(
      apiBase: stored.api,
      keycloakUrl: kc,
      realm: realm0,
      clientId: cid.isEmpty ? 'vmsfe' : cid,
      clientSecret: secret,
    );
    try {
      await c.login(user0, pass);
      _registerSession(stored, c);
      persistSession(stored, c);
      await store.persist();
      status = 'Connected. Loading cameras…';
      if (!inserted) {
        showSiteToast(
          title: 'Site updated',
          body: 'Updated existing site ${stored.name} instead of adding a duplicate.',
          error: false,
        );
      }
      notifyListeners();
      await loadTreesFor(stored);
    } catch (e) {
      _failSavedSite(
        stored,
        title: 'Could not connect',
        body: _loginFailReason(e, name: stored.name, api: stored.api),
      );
    } finally {
      connecting = false;
      notifyListeners();
    }
  }

  bool _connectingOthers = false;

  void _enterClient({bool showAlerts = false}) {
    signedIn = true;
    connecting = false;
    if (showAlerts) page = pageAlerts;
    _startPoll();
    notifyListeners();
  }

  Future<void> _connectOtherSavedSites({required String exceptId}) async {
    if (_connectingOthers) return;
    _connectingOthers = true;
    try {
      final others = [
        for (final site in store.sites)
          if (site.id != exceptId &&
              !sessions.containsKey(site.id) &&
              (site.password.isNotEmpty || site.refreshToken.isNotEmpty))
            site,
      ];
      for (final site in others) {
        if (sessions.containsKey(site.id)) continue;
        await connectSite(site);
      }
    } finally {
      _connectingOthers = false;
    }
  }

  void _failSavedSite(SavedSite site, {required String title, required String body}) {
    siteHealth[site.id] = SiteHealth.offline;
    _probeFails[site.id] = 2;
    status = body;
    connecting = false;
    _recordSiteAlert(site: site, title: title, body: body, reason: title);
    showSiteToast(title: title, body: body);
    final fromGate = !signedIn;
    _enterClient(showAlerts: fromGate);
    if (fromGate) unawaited(_connectOtherSavedSites(exceptId: site.id));
    notifyListeners();
  }

  void _recordSiteAlert({
    required SavedSite site,
    required String title,
    required String body,
    required String reason,
  }) {
    final key = 'site|${site.id}|$reason';
    if (!_openSiteAlertKeys.add(key)) return;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    siteAlerts.insert(
      0,
      NotifItem(
        id: '$key|${now.millisecondsSinceEpoch}',
        title: title,
        body: body,
        time: '$hh:$mm',
        category: 'site',
        eventType: title,
        siteName: site.name,
      ),
    );
    if (siteAlerts.length > 50) {
      siteAlerts.removeRange(50, siteAlerts.length);
    }
  }

  void _clearOpenSiteAlertKeys(String siteId) {
    _openSiteAlertKeys.removeWhere((k) => k.startsWith('site|$siteId|'));
  }

  String _loginFailReason(Object e, {required String name, required String api}) {
    final raw = e.toString().toLowerCase();
    if (raw.contains('could not probe') ||
        raw.contains('socket') ||
        raw.contains('timed out') ||
        raw.contains('timeout') ||
        raw.contains('failed host lookup') ||
        raw.contains('connection refused') ||
        raw.contains('connection failed') ||
        raw.contains('network is unreachable') ||
        raw.contains('clientexception')) {
      return 'Could not reach $api. The site was saved as Offline.';
    }
    if (raw.contains('invalid_grant') ||
        raw.contains('invalid_user') ||
        raw.contains('invalid user') ||
        raw.contains('unauthorized') ||
        raw.contains('401') ||
        raw.contains('invalid_password') ||
        raw.contains('invalid credentials')) {
      return 'Could not sign in to $name. Check the username and password.';
    }
    var clip = e.toString();
    if (clip.startsWith('Exception: ')) clip = clip.substring(11);
    if (clip.length > 140) clip = '${clip.substring(0, 140)}…';
    return 'Could not sign in to $name. $clip The site was saved as Offline.';
  }

  Future<String> probe(String api) async {
    final c = VmsClient(
      apiBase: api,
      keycloakUrl: '',
      realm: '',
      clientId: 'vmsfe',
    );
    final cfg = await c.bootstrap();
    return [
      (cfg['keycloakBaseUrl'] ?? '').toString(),
      (cfg['keycloakRealm'] ?? '').toString(),
      (cfg['feClientId'] ?? 'vmsfe').toString(),
    ].join('\n');
  }

  Future<void> loadTrees() async {
    final id = focusedSiteId;
    if (id == null) return;
    SavedSite? site;
    for (final s in store.sites) {
      if (s.id == id) site = s;
    }
    if (site != null) await loadTreesFor(site);
  }

  Future<void> loadTreesFor(SavedSite site) async {
    final c = sessions[site.id];
    if (c == null) return;
    try {
      final rawGroups = await c.groups();
      final rawCams = await c.cameras();
      final rawViews = await c.views();
      _siteCameras[site.id] = [for (final cam in rawCams) cam.copyWith(siteId: site.id, siteName: site.name)];
      _siteGroups[site.id] = [
        for (final g in rawGroups)
          GroupNode(
            id: g.id,
            name: g.name,
            location: g.location,
            siteId: site.id,
            siteName: site.name,
            cameras: [
              for (final cam in g.cameras) cam.copyWith(siteId: site.id, siteName: site.name, groupId: cam.groupId ?? g.id),
            ],
          ),
      ];
      _siteViews[site.id] = rawViews;
      expandedSites.add(site.id);
      for (final g in _siteGroups[site.id]!) {
        expandedLocations.add(g.locationKey);
        expandedGroups.add(g.key);
      }
      _rebuildCatalog();
      status = '${cameras.length} cameras';
      try {
        bookmarks = await c.fetchBookmarks(site.user.isEmpty ? userName : site.user);
      } catch (_) {}
      wallPages = (liveUnique.length / wallSize).ceil().clamp(1, 99);
      showWallPage();
      _startPoll();
    } catch (e) {
      status = 'Tree load failed (${site.name}): $e';
      notifyListeners();
    }
  }

  void _rebuildCatalog() {
    cameras = [for (final id in wallSiteIds) ...(_siteCameras[id] ?? const <Camera>[])];
    groups = [for (final id in wallSiteIds) ...(_siteGroups[id] ?? const <GroupNode>[])];
    views = [for (final id in wallSiteIds) ...(_siteViews[id] ?? const <SavedView>[])];
  }

  List<SavedSite> get wallSiteList => [
        for (final s in store.sites)
          if (wallSiteIds.contains(s.id)) s,
      ];

  bool reportStatusBusy = false;
  String cameraReportStatus = '';
  String lastSavedReportPath = '';
  List<CameraReportExport> cameraReportExports = [];

  int unreadForSite(String siteId) {
    var label = siteId;
    for (final s in store.sites) {
      if (s.id == siteId) label = s.name;
    }
    var n = 0;
    for (final g in displayedAlertGroups) {
      if (g.siteName == label || g.siteName == siteId) {
        if (g.unread) n += g.count;
      }
    }
    return n;
  }

  String _siteLabel(String siteId) {
    for (final s in store.sites) {
      if (s.id == siteId) return s.name;
    }
    return siteId;
  }

  String _safeFileName(String name) => name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');

  Future<File> _reportDestFile(String fallback) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}BitVivid${Platform.pathSeparator}Reports');
    await dir.create(recursive: true);
    final suggested = _safeFileName(fallback.trim().isEmpty ? 'report.bin' : fallback);
    var dest = File('${dir.path}${Platform.pathSeparator}$suggested');
    if (await dest.exists()) {
      final dot = suggested.lastIndexOf('.');
      final stem = dot <= 0 ? suggested : suggested.substring(0, dot);
      final ext = dot <= 0 ? '' : suggested.substring(dot);
      dest = File('${dir.path}${Platform.pathSeparator}${stem}_${DateTime.now().millisecondsSinceEpoch}$ext');
    }
    return dest;
  }

  void openLastReportFolder() {
    final path = lastSavedReportPath;
    if (path.isEmpty) return;
    if (Platform.isWindows) {
      Process.start('explorer.exe', ['/select,', path.replaceAll('/', '\\')]);
      return;
    }
    Process.start('xdg-open', [File(path).parent.path]);
  }

  void cancelReportDownload() {
    for (final c in sessions.values) {
      c.cancelDownloadToFile();
    }
    cameraReportStatus = 'Download cancelled.';
    notifyListeners();
  }

  Future<void> loadCameraReportExports({String? siteId}) async {
    final ids = siteId == null || siteId.isEmpty ? wallSiteIds.toList() : [siteId];
    final out = <CameraReportExport>[];
    final errors = <String>[];
    for (final id in ids) {
      final c = sessions[id];
      if (c == null) continue;
      final name = _siteLabel(id);
      try {
        final list = await c.listCameraReportExports();
        for (final e in list) {
          out.add(e.tagged(siteId: id, siteName: name));
        }
      } catch (e) {
        errors.add('$name: $e');
      }
    }
    cameraReportExports = out;
    if (errors.isNotEmpty && !cameraReportStatus.startsWith('Saved')) {
      cameraReportStatus = 'Could not load exports (${errors.join('; ')})';
    } else if (cameraReportStatus.startsWith('Could not load')) {
      cameraReportStatus = '';
    }
  }

  Future<int?> downloadCameraActivityReport({
    required String siteId,
    required String cameraName,
    required String date,
    required String fileType,
  }) async {
    final c = sessions[siteId];
    if (c == null) {
      cameraReportStatus = 'Select a connected site.';
      notifyListeners();
      return null;
    }
    reportStatusBusy = true;
    cameraReportStatus = 'Downloading activity report…';
    notifyListeners();
    try {
      final dest = await _reportDestFile('${_siteLabel(siteId)}-activity.$fileType');
      final bytes = await c.downloadCameraActivityToFile(
        cameraName: cameraName,
        date: date,
        fileType: fileType,
        dest: dest,
      );
      lastSavedReportPath = dest.path;
      cameraReportStatus = 'Saved ${dest.path}';
      await loadCameraReportExports();
      return bytes;
    } catch (e) {
      cameraReportStatus = e.toString().replaceFirst('Exception: ', '');
      if (!cameraReportStatus.toLowerCase().contains('cancel') && !cameraReportStatus.toLowerCase().contains('timed out')) {
        cameraReportStatus = 'Activity report failed: $cameraReportStatus';
      }
      return null;
    } finally {
      reportStatusBusy = false;
      notifyListeners();
    }
  }

  Future<int?> downloadDetailedCameraReport({
    required String siteId,
    required String fileType,
    String reportType = '',
    String columns = '',
  }) async {
    final c = sessions[siteId];
    if (c == null) {
      cameraReportStatus = 'Select a connected site.';
      notifyListeners();
      return null;
    }
    reportStatusBusy = true;
    cameraReportStatus = 'Downloading camera report…';
    notifyListeners();
    try {
      final kind = reportType.trim().isEmpty ? 'report' : reportType.trim();
      final dest = await _reportDestFile('${_siteLabel(siteId)}-$kind.$fileType');
      final bytes = await c.downloadCameraReportToFile(
        fileType: fileType,
        reportType: reportType,
        columns: columns,
        dest: dest,
      );
      lastSavedReportPath = dest.path;
      cameraReportStatus = 'Saved ${dest.path}';
      await loadCameraReportExports();
      return bytes;
    } catch (e) {
      cameraReportStatus = e.toString().replaceFirst('Exception: ', '');
      if (!cameraReportStatus.toLowerCase().contains('cancel') && !cameraReportStatus.toLowerCase().contains('timed out')) {
        cameraReportStatus = 'Camera report failed: $cameraReportStatus';
      }
      return null;
    } finally {
      reportStatusBusy = false;
      notifyListeners();
    }
  }

  Future<void> downloadCameraReportExportFile(CameraReportExport row) async {
    final c = sessions[row.siteId];
    if (c == null) {
      cameraReportStatus = 'Site is not connected.';
      notifyListeners();
      return;
    }
    if (row.id.isEmpty) {
      cameraReportStatus = 'Export has no id.';
      notifyListeners();
      return;
    }
    reportStatusBusy = true;
    cameraReportStatus = 'Downloading export…';
    notifyListeners();
    try {
      final ext = row.name.contains('.') ? row.name.split('.').last : 'bin';
      final fallback = row.name.trim().isNotEmpty
          ? row.name
          : '${row.siteName.isEmpty ? _siteLabel(row.siteId) : row.siteName}-${row.kind.isEmpty ? 'export' : row.kind}.$ext';
      final dest = await _reportDestFile(fallback);
      await c.downloadCameraReportExportToFile(row.id, dest);
      lastSavedReportPath = dest.path;
      cameraReportStatus = 'Saved ${dest.path}';
    } catch (e) {
      cameraReportStatus = e.toString().replaceFirst('Exception: ', '');
      if (!cameraReportStatus.toLowerCase().contains('cancel') && !cameraReportStatus.toLowerCase().contains('timed out')) {
        cameraReportStatus = 'Export download failed: $cameraReportStatus';
      }
    } finally {
      reportStatusBusy = false;
      notifyListeners();
    }
  }

  Future<void> deleteCameraReportExportFile(CameraReportExport row) async {
    final c = sessions[row.siteId];
    if (c == null) {
      cameraReportStatus = 'Site is not connected.';
      notifyListeners();
      return;
    }
    if (row.id.isEmpty) {
      cameraReportStatus = 'Export has no id.';
      notifyListeners();
      return;
    }
    reportStatusBusy = true;
    cameraReportStatus = 'Deleting export…';
    notifyListeners();
    try {
      await c.deleteCameraReportExport(row.id);
      cameraReportStatus = 'Deleted ${row.name}';
      await loadCameraReportExports();
    } catch (e) {
      cameraReportStatus = 'Delete failed: $e';
    } finally {
      reportStatusBusy = false;
      notifyListeners();
    }
  }

  Future<void> refreshReportStatus() async {
    if (reportStatusBusy) return;
    reportStatusBusy = true;
    notifyListeners();
    try {
      for (final id in wallSiteIds.toList()) {
        final c = sessions[id];
        if (c == null) continue;
        final overlay = await c.cameraStatusAll();
        if (overlay.isEmpty) continue;
        final list = _siteCameras[id];
        if (list == null) continue;
        _siteCameras[id] = [
          for (final cam in list) cam.copyWith(status: overlay[cam.id] ?? cam.status),
        ];
      }
      _rebuildCatalog();
      await loadCameraReportExports();
    } finally {
      reportStatusBusy = false;
      notifyListeners();
    }
  }

  void _startHealthProbe() {
    _healthTimer?.cancel();
    _healthTimer = Timer.periodic(const Duration(seconds: 15), (_) => probeAllSites());
    unawaited(probeAllSites());
  }

  Future<void> probeAllSites() async {
    if (store.sites.isEmpty) return;
    await Future.wait(store.sites.map(_probeOne));
    _notifyAfterFrame();
  }

  Future<void> _probeOne(SavedSite site) async {
    if (!sessions.containsKey(site.id)) {
      siteHealth[site.id] = SiteHealth.offline;
      return;
    }
    siteHealth.putIfAbsent(site.id, () => SiteHealth.checking);
    try {
      await sessions[site.id]!.ensureFresh().timeout(const Duration(seconds: 8));
      _probeFails[site.id] = 0;
      siteHealth[site.id] = SiteHealth.online;
      _clearOpenSiteAlertKeys(site.id);
    } catch (_) {
      final n = (_probeFails[site.id] ?? 0) + 1;
      _probeFails[site.id] = n;
      if (n >= 2) {
        final wasOffline = siteHealth[site.id] == SiteHealth.offline;
        siteHealth[site.id] = SiteHealth.offline;
        if (!wasOffline) {
          final body = '${site.name} lost its session. The site is Offline until you reconnect.';
          _recordSiteAlert(site: site, title: 'Site offline', body: body, reason: 'offline');
          showSiteToast(title: 'Site offline', body: body);
        }
      }
    }
  }

  List<Camera> get liveUnique {
    final seen = <String>{};
    final out = <Camera>[];
    for (final c in cameras) {
      if (c.isOff || c.id == 0 || !seen.add(c.playerKey)) continue;
      out.add(c);
    }
    return out;
  }

  List<Camera> get allUnique {
    final seen = <String>{};
    return [for (final c in cameras) if (c.id != 0 && seen.add(c.playerKey)) c];
  }

  List<Camera> camerasInGroup(GroupNode g, {bool onlineOnly = false}) {
    final catalog = cameras.where((c) => c.groupId == g.id && (g.siteId.isEmpty || c.siteId == g.siteId));
    final raw = catalog.isNotEmpty ? catalog : g.cameras;
    final seen = <String>{};
    return [
      for (final c in raw)
        if (c.id != 0 && seen.add(c.playerKey) && (!onlineOnly || !c.isOff)) c,
    ];
  }

  List<Camera> camerasInLocation(String loc, {bool onlineOnly = false, String? siteId}) {
    final seen = <String>{};
    final out = <Camera>[];
    for (final g in groups.where((g) => (g.location ?? 'Site') == loc && (siteId == null || g.siteId == siteId))) {
      for (final c in camerasInGroup(g, onlineOnly: onlineOnly)) {
        if (seen.add(c.playerKey)) out.add(c);
      }
    }
    if (out.isEmpty) {
      for (final c in cameras) {
        if (c.id == 0) continue;
        if (siteId != null && c.siteId != siteId) continue;
        if (onlineOnly && c.isOff) continue;
        if ((c.location == loc || c.groupName == loc) && seen.add(c.playerKey)) out.add(c);
      }
    }
    return out;
  }

  void dropCamera(int tileIndex, Camera cam) => dropBatch(tileIndex, [cam]);

  void dropBatch(int tileIndex, List<Camera> incoming) {
    persistCurrentPage();
    final assigned = _allAssigned();
    final occupied = {for (final t in assigned) t.camera!.playerKey};
    final batch = [
      for (final c in incoming)
        if (!c.isOff && c.id != 0 && occupied.add(c.playerKey)) c,
    ];
    if (batch.isEmpty) {
      status = 'Skipped offline or already-open cameras';
      notifyListeners();
      return;
    }
    var insertAt = assigned.length;
    if (tileIndex >= 0) {
      insertAt = ((wallPage - 1) * wallSize + tileIndex).clamp(0, assigned.length);
    }
    for (var i = 0; i < batch.length; i++) {
      assigned.insert(insertAt + i, _liveSlot(batch[i]));
    }
    _packAssigned(assigned);
    status = batch.length > wallSize - (insertAt % wallSize)
        ? 'Extra cameras moved to following pages'
        : '${batch.length} camera(s) on wall';
  }

  List<TileSlot> _allAssigned() {
    persistCurrentPage();
    final keys = pageTiles.keys.toList()..sort();
    final out = <TileSlot>[];
    final seen = <int>{};
    for (final k in keys) {
      for (final t in pageTiles[k] ?? const <TileSlot>[]) {
        final id = t.camera?.id;
        if (id != null && seen.add(id)) out.add(t.copy());
      }
    }
    return out;
  }

  void _packAssigned(List<TileSlot> assigned) {
    pageTiles.clear();
    wallPages = assigned.isEmpty ? 1 : ((assigned.length + wallSize - 1) ~/ wallSize).clamp(1, 99);
    for (var p = 1; p <= wallPages; p++) {
      pageTiles[p] = List.generate(wallSize, (i) {
        final idx = (p - 1) * wallSize + i;
        return idx < assigned.length ? assigned[idx].copy() : _emptySlot();
      });
    }
    if (wallPage > wallPages) wallPage = wallPages;
    showWallPage();
  }

  List<TileSlot> _blankPage() => List.generate(wallSize, (_) => _emptySlot());

  void persistCurrentPage() {
    pageTiles[wallPage] = tiles.map((t) => t.copy()).toList();
  }

  /// Remove one camera from the current wall page. Other tiles stay.
  void removeFeed(int i) {
    if (i < 0 || i >= tiles.length) return;
    tiles[i] = _emptySlot();
    if (focusedTile == i) focusedTile = null;
    persistCurrentPage();
    notifyListeners();
  }

  void showWallPage() {
    final stored = pageTiles[wallPage];
    if (stored == null) {
      tiles = _blankPage();
    } else {
      tiles = List.generate(wallSize, (i) => i < stored.length ? stored[i].copy() : _emptySlot());
    }
    notifyListeners();
  }

  void fillWall() {
    wallPage = 1;
    _packAssigned([for (final c in liveUnique) _liveSlot(c)]);
  }

  void clearWall() {
    pageTiles.clear();
    tiles = _blankPage();
    pageTiles[1] = tiles.map((t) => t.copy()).toList();
    wallPage = 1;
    wallPages = 1;
    focusedTile = null;
    notifyListeners();
  }

  void setWallPage(int p) {
    persistCurrentPage();
    wallPages = wallPages.clamp(1, 99);
    if (p > wallPages) wallPages = p.clamp(1, 99);
    wallPage = p.clamp(1, wallPages);
    showWallPage();
  }

  void setPage(int p) {
    page = p == pageStats ? pageMonitor : p;
    if (p == pagePlayback) {
      playbackCam ??= selectedCamera;
      playbackDay = dateOnly(playbackDay);
      if (playbackCam != null) unawaited(loadRecordingTimeline(playbackCam!, playbackDay));
    }
    if (p == pageAlerts) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (page == pageAlerts) unawaited(pollAlerts());
      });
    }
    notifyListeners();
  }

  void autoLayout() {
    final n = cameras.isEmpty ? 4 : cameras.length.clamp(1, 16);
    final preset = n <= 4
        ? uniformGrid('2x2', '2×2', WallPreset.catGrids, 2, 2)
        : n <= 9
            ? uniformGrid('3x3', '3×3', WallPreset.catGrids, 3, 3)
            : uniformGrid('4x4', '4×4', WallPreset.catGrids, 4, 4);
    wallPage = 1;
    applyWallLayout(preset, aspect: wallAspect);
    fillWall();
  }

  void setLayout(int cols, int rows, String label) {
    applyWallLayout(
      uniformGrid('${cols}x$rows', '$cols×$rows', WallPreset.catGrids, cols, rows),
      aspect: wallAspect,
    );
    layoutLabel = label;
  }

  void applyWallLayout(WallPreset preset, {String? aspect}) {
    final assigned = _allAssigned();
    layoutPresetId = preset.id;
    layoutCols = preset.columns;
    layoutRows = preset.rows;
    wallCells = List.of(preset.cells);
    if (aspect != null) {
      wallAspect = aspect;
      for (final t in assigned) {
        t.aspect = aspect;
      }
    }
    final aspectName = wallAspect == 'fill' ? 'Fill' : wallAspect;
    layoutLabel = '${preset.label} · $aspectName';
    showLayout = false;
    if (selectedTile >= wallSize) selectedTile = 0;
    if (focusedTile != null && focusedTile! >= wallSize) focusedTile = null;
    _applyStreamToUnlocked(assigned);
    _packAssigned(assigned);
  }

  void cycleStreamSource() {
    setDefaultStream(defaultStream == 'main' ? 'sub' : 'main');
  }

  void setDefaultStream(String quality) {
    final q = quality == 'sub' ? 'sub' : 'main';
    if (q == defaultStream) return;
    defaultStream = q;
    saveClientPrefs();
    final assigned = _allAssigned();
    _ingestSourceLocks(assigned);
    final reopen = <int>[];
    for (final t in assigned) {
      if (t.camera == null || t.mode != 'live') continue;
      if (cameraStreamOverride[t.camera!.id] == null) {
        streamPolicy.resetForRetry(t.camera!.id);
        t.notPlaying = false;
        t.qualityFailed = false;
        reopen.add(t.camera!.id);
      }
      _fillResolved(t);
    }
    _packAssigned(assigned);
    for (var n = 0; n < reopen.length; n++) {
      final id = reopen[n];
      Future<void>.delayed(Duration(milliseconds: qualityStaggerMs(n)), () {
        _bumpLiveGenForCamera(id);
      });
    }
  }

  void _bumpLiveGenForCamera(int id) {
    if (cameraStreamOverride[id] != null) return;
    var any = false;
    void bump(List<TileSlot> list) {
      for (final t in list) {
        if (t.camera?.id != id || t.mode != 'live') continue;
        t.liveGen++;
        any = true;
      }
    }
    bump(tiles);
    for (final page in pageTiles.values) {
      bump(page);
    }
    if (any) notifyListeners();
  }

  void followGridStream(int i) {
    if (i < 0 || i >= tiles.length) return;
    final cam = tiles[i].camera;
    if (cam == null) return;
    setCameraStreamOverride(cam.id, null);
  }

  void setCameraStreamOverride(int id, String? quality) {
    if (quality == 'main' || quality == 'sub') {
      cameraStreamOverride[id] = quality!;
    } else {
      cameraStreamOverride.remove(id);
    }
    streamPolicy.resetForRetry(id);
    saveClientPrefs();
    void apply(List<TileSlot> list) {
      for (final t in list) {
        if (t.camera?.id != id || t.mode != 'live') continue;
        _fillResolved(t);
        t.notPlaying = false;
        t.qualityFailed = false;
        t.liveGen++;
      }
    }
    apply(tiles);
    for (final page in pageTiles.values) {
      apply(page);
    }
    apply(liteTiles);
    persistCurrentPage();
    notifyListeners();
  }

  void tryOtherPinnedQuality(int i) {
    if (i < 0 || i >= tiles.length) return;
    final cam = tiles[i].camera;
    if (cam == null) return;
    setCameraStreamOverride(cam.id, otherLiveQuality(tiles[i].source));
  }

  void retryTileQuality(int i) {
    if (i < 0 || i >= tiles.length) return;
    final cam = tiles[i].camera;
    if (cam == null) return;
    streamPolicy.resetForRetry(cam.id);
    final t = tiles[i];
    t.notPlaying = false;
    t.qualityFailed = false;
    _fillResolved(t);
    t.liveGen++;
    persistCurrentPage();
    notifyListeners();
  }

  void onTileQualityFailed(int i) {
    if (i < 0 || i >= tiles.length) return;
    final t = tiles[i];
    final cam = t.camera;
    if (cam == null || t.mode != 'live' || t.notPlaying) return;
    final now = DateTime.now();
    if (cameraStreamOverride[cam.id] != null) {
      t.qualityFailed = true;
      notifyListeners();
      return;
    }
    final next = streamPolicy.nextQuality(cameraId: cam.id, current: t.source, hasOverride: false, now: now);
    if (next != null) {
      streamPolicy.markSwitched(cam.id, now);
      streamPolicy.remember(cam.id, next, now);
      t.source = next;
      t.qualityReason = 'fallback';
      t.qualityFailed = false;
      t.liveGen++;
      persistCurrentPage();
      notifyListeners();
      return;
    }
    streamPolicy.markBothFailed(cam.id);
    t.notPlaying = true;
    t.qualityFailed = false;
    _ensureQualityRetryTimer();
    persistCurrentPage();
    notifyListeners();
  }

  void onTileQualityHealthy(int i) {
    if (i < 0 || i >= tiles.length) return;
    final t = tiles[i];
    final cam = t.camera;
    if (cam == null) return;
    streamPolicy.reportSuccess(cam.id, t.source, DateTime.now());
    t.qualityFailed = false;
    t.notPlaying = false;
    notifyListeners();
  }

  void _ensureQualityRetryTimer() {
    _qualityRetryTimer ??= Timer.periodic(kQualityRetryBoth, (_) => _retryBothFailedTiles());
  }

  void _retryBothFailedTiles() {
    var any = false;
    void retry(List<TileSlot> list) {
      for (final t in list) {
        final cam = t.camera;
        if (!t.notPlaying || cam == null || t.mode != 'live') continue;
        if (cameraStreamOverride[cam.id] != null) continue;
        streamPolicy.resetForRetry(cam.id);
        t.notPlaying = false;
        t.qualityFailed = false;
        _fillResolved(t);
        t.liveGen++;
        any = true;
      }
    }
    retry(tiles);
    for (final page in pageTiles.values) {
      retry(page);
    }
    if (!any) return;
    persistCurrentPage();
    notifyListeners();
  }

  void _ingestSourceLocks(List<TileSlot> assigned) {
    final locked = <int, List<String>>{};
    for (final t in assigned) {
      final id = t.camera?.id;
      if (id == null || t.mode != 'live' || !t.sourceLocked) continue;
      locked.putIfAbsent(id, () => []).add(t.source);
    }
    final migrated = migrateSourceLocks(locked);
    var changed = false;
    for (final e in migrated.entries) {
      if (cameraStreamOverride.containsKey(e.key)) continue;
      cameraStreamOverride[e.key] = e.value;
      changed = true;
    }
    if (changed) saveClientPrefs();
  }

  void _applyStreamToUnlocked(List<TileSlot> assigned) {
    _ingestSourceLocks(assigned);
    for (final t in assigned) {
      if (t.camera == null || t.mode != 'live') continue;
      _fillResolved(t);
    }
  }

  static const int vodSliceSec = vodWindowSec;

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  int _dayStartUnix(DateTime day) => _dateOnly(day).millisecondsSinceEpoch ~/ 1000;

  /// Days that have recording (from summary), else the last 14 local days.
  List<DateTime> get recentPlaybackDays {
    if (recordingDays.isNotEmpty) return recordingDays;
    final today = _dateOnly(DateTime.now());
    return [for (var i = 0; i < 14; i++) today.subtract(Duration(days: i))];
  }

  List<(double, double)> get playbackMotionHeat => motionHeatmapForLocalDay(reviewMotionBuckets, playbackDay);

  (int, int) dayVodRange([DateTime? day]) {
    final d = day ?? DateTime.now();
    final s = _dayStartUnix(d);
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    var e = s + 86400;
    if (e > now + 30) e = now + 30;
    if (e <= s) e = s + 60;
    return (s, e);
  }

  /// 840s HLS window around the playhead — same as the web HAR VOD request.
  (int, int) vodSliceRange([DateTime? day, double? t]) {
    return vodWindowAround(day ?? playbackDay, t ?? timelineT);
  }

  (int, int) instantVodRange() {
    final end = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return (end - instantSeconds, end);
  }

  void setTileMode(int i, String mode) {
    final cam = tiles[i].camera;
    if (cam == null) return;
    if (mode == 'vod') {
      playServerRecording(i);
      return;
    }
    tiles[i].mode = 'live';
    tiles[i].instant = false;
    tiles[i].vodStart = null;
    tiles[i].vodEnd = null;
    persistCurrentPage();
    notifyListeners();
  }

  void setTileStream(int i, String source, {bool lock = true}) {
    if (i < 0 || i >= tiles.length) return;
    final cam = tiles[i].camera;
    if (cam == null) return;
    setCameraStreamOverride(cam.id, lock ? source : null);
  }

  void togglePtz({int? tile}) {
    if (tile != null) selectedTile = tile;
    showPtz = !showPtz;
    notifyListeners();
  }

  void pickCameraById(String raw) {
    final id = int.tryParse(raw.trim());
    idBuffer = '';
    if (id == null) return;
    Camera? cam;
    for (final c in cameras) {
      if (c.id == id) cam = c;
    }
    if (cam == null) {
      status = 'No camera $id';
      notifyListeners();
      return;
    }
    dropBatch(-1, [cam]);
  }

  void swapTiles(int a, int b) {
    if (a == b || a < 0 || b < 0 || a >= tiles.length || b >= tiles.length) return;
    final x = tiles[a];
    tiles[a] = tiles[b];
    tiles[b] = x;
    persistCurrentPage();
    notifyListeners();
  }

  void cycleAspect([int? i]) {
    final idx = i ?? selectedTile;
    if (idx < 0 || idx >= tiles.length) return;
    final cur = tiles[idx].aspect;
    final n = (aspectCycle.indexOf(cur) + 1) % aspectCycle.length;
    setTileAspect(idx, aspectCycle[n]);
  }

  void moveSelection(int dx, int dy) {
    if (wallCells.isEmpty) return;
    final i = selectedTile.clamp(0, wallCells.length - 1);
    final cur = wallCells[i];
    final targetCol = (cur.col + (dx > 0 ? cur.colSpan - 1 : 0) + dx).clamp(0, layoutCols - 1);
    final targetRow = (cur.row + (dy > 0 ? cur.rowSpan - 1 : 0) + dy).clamp(0, layoutRows - 1);
    for (var n = 0; n < wallCells.length; n++) {
      final c = wallCells[n];
      if (targetCol >= c.col &&
          targetCol < c.col + c.colSpan &&
          targetRow >= c.row &&
          targetRow < c.row + c.rowSpan) {
        selectedTile = n;
        notifyListeners();
        return;
      }
    }
  }

  int _liteSerial = 0;

  Future<void> toggleLite() async {
    await openLiteWindow();
  }

  Future<void> openLiteWindow() async {
    try {
      _liteSerial++;
      final c = client;
      final payload = jsonEncode({
        'kind': 'lite',
        'title': 'Lite $_liteSerial',
        'api': c?.apiBase ?? '',
        'keycloak': c?.keycloakUrl ?? '',
        'realm': c?.realm ?? '',
        'clientId': c?.clientId ?? 'vmsfe',
        'secret': c?.clientSecret ?? '',
        'access': c?.accessToken ?? '',
        'refresh': c?.refreshToken ?? '',
        'expires': c?.expiresAt?.millisecondsSinceEpoch ?? 0,
        'user': userName,
        'dark': darkMode,
        'playbackProfile': playbackProfile,
        'defaultStream': defaultStream,
        'cameraStreamOverride': encodeCameraStreamOverrides(cameraStreamOverride),
        'cameras': [for (final cam in allUnique) cam.toJson()],
      });
      final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}bitvivid_vms');
      await dir.create(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}lite_$_liteSerial.json');
      await file.writeAsString(payload, flush: true);
      final exe = Platform.resolvedExecutable;
      await Process.start(
        exe,
        ['--lite', file.path],
        workingDirectory: File(exe).parent.path,
        mode: ProcessStartMode.detached,
      );
      liteOpen = true;
      status = 'Lite $_liteSerial opened — drag cameras onto it';
    } catch (e) {
      status = 'Lite window: $e';
    }
    notifyListeners();
  }

  void setDarkMode(bool value, {bool persist = true, bool applyTokens = true}) {
    applyAppearance(dark: value, persist: persist, followSystem: themeFollowSystem, applyTokens: applyTokens);
  }

  void setThemeId(int id, {bool persist = true, bool applyTokens = true}) {
    applyAppearance(
      dark: darkMode,
      themeId: id,
      persist: persist,
      followSystem: themeFollowSystem,
      applyTokens: applyTokens,
    );
  }

  void setPreviewThemeId(int id) {
    applyAppearance(
      dark: darkMode,
      themeId: id,
      persist: false,
      followSystem: themeFollowSystem,
      preview: true,
    );
  }

  /// Single notify path for Light/Dark/System and colour-theme commits.
  void applyAppearance({
    required bool dark,
    int? themeId,
    required bool persist,
    required bool followSystem,
    bool preview = false,
    bool applyTokens = true,
  }) {
    var changed = false;
    if (themeFollowSystem != followSystem) {
      themeFollowSystem = followSystem;
      changed = true;
    }
    if (themeId != null) {
      final id = themeId.clamp(0, kAccentThemes.length - 1);
      if (preview) {
        if (previewThemeId != id) {
          previewThemeId = id;
          changed = true;
        }
      } else if (this.themeId != id || previewThemeId != null) {
        this.themeId = id;
        previewThemeId = null;
        changed = true;
      }
    }
    if (darkMode != dark) {
      darkMode = dark;
      changed = true;
    }
    if (applyTokens) {
      Midnight.apply(darkMode: darkMode, themeId: effectiveThemeId);
    }
    if (persist && !preview) saveClientPrefs();
    if (changed) notifyListeners();
  }

  void discardThemePreview() {
    previewThemeId = null;
    Midnight.apply(darkMode: darkMode, themeId: themeId);
    notifyListeners();
  }

  void applyThemePreview() {
    if (previewThemeId != null) themeId = previewThemeId!;
    previewThemeId = null;
    Midnight.apply(darkMode: darkMode, themeId: themeId);
    saveClientPrefs();
    notifyListeners();
  }

  void setViewFollowsTheme(String key, bool follow) {
    viewFollowTheme[key] = follow;
    saveClientPrefs();
    notifyListeners();
  }

  void setThemeTransition(ThemeTransitionPrefs value, {bool persist = true, bool notify = true}) {
    themeTransition = value;
    if (persist) saveClientPrefs();
    if (notify) notifyListeners();
  }

  void dropLite(int index, Camera cam) {
    if (cam.isOff || cam.id == 0) return;
    if (index < 0 || index >= liteTiles.length) return;
    liteTiles[index] = _liveSlot(cam);
    notifyListeners();
  }

  void clearLiteSlot(int index) {
    if (index < 0 || index >= liteTiles.length) return;
    liteTiles[index] = TileSlot();
    notifyListeners();
  }

  Iterable<String> get _vodPlayerIds sync* {
    for (final t in tiles) {
      if (!t.empty && t.mode == 'vod' && t.vodOk != false && t.camera != null) {
        yield t.camera!.playerKey;
      }
    }
    if (page == pagePlayback && playbackCam != null) yield playbackCam!.playerKey;
  }

  void setTimelineClock(double t) {
    timelineT = t.clamp(0.0, 1.0);
    if (playbackSync) {
      for (final i in wallVodIndexes) {
        tiles[i].timelineT = timelineT;
      }
    }
    notifyListeners();
  }

  void setTileTimelineClock(int i, double t) {
    if (i < 0 || i >= tiles.length) return;
    final v = t.clamp(0.0, 1.0);
    tiles[i].timelineT = v;
    if (playbackSync) {
      timelineT = v;
      for (final j in wallVodIndexes) {
        tiles[j].timelineT = v;
      }
    }
    notifyListeners();
  }

  bool _sliceCovers(TileSlot tile, int unix) {
    final a = tile.vodStart;
    final b = tile.vodEnd;
    if (a == null || b == null) return false;
    return unix >= a && unix <= b - 15;
  }

  Future<void> _seekVodAt(double t, {required List<int> indexes}) async {
    final unix = _dayStartUnix(playbackDay) + (t.clamp(0.0, 1.0) * 86400).round();
    final range = vodSliceRange(playbackDay, t);
    var remount = false;
    for (final i in indexes) {
      if (i < 0 || i >= tiles.length) continue;
      final tile = tiles[i];
      final cam = tile.camera;
      if (tile.empty || tile.mode != 'vod' || cam == null) continue;
      if (_sliceCovers(tile, unix)) {
        final start = tile.vodStart ?? range.$1;
        await LiveFrames.seekTo(cam.playerKey, Duration(seconds: unix - start));
      } else {
        tile.vodStart = range.$1;
        tile.vodEnd = range.$2;
        remount = true;
      }
    }
    if (remount) persistCurrentPage();
    notifyListeners();
  }

  Future<void> seekTimeline(double t) async {
    timelineT = t.clamp(0.0, 1.0);
    final idxs = playbackSync ? wallVodIndexes : [selectedTile];
    if (playbackSync) {
      for (final i in wallVodIndexes) {
        tiles[i].timelineT = timelineT;
      }
    } else if (selectedTile >= 0 && selectedTile < tiles.length) {
      tiles[selectedTile].timelineT = timelineT;
    }
    notifyListeners();
    if (wallVodIndexes.isNotEmpty) {
      await _seekVodAt(timelineT, indexes: idxs);
      return;
    }
    if (page == pagePlayback && playbackCam != null) {
      await seekPlaybackFraction(timelineT);
    }
  }

  Future<void> seekTileTimeline(int i, double t) async {
    final v = t.clamp(0.0, 1.0);
    if (i < 0 || i >= tiles.length) return;
    tiles[i].timelineT = v;
    if (playbackSync) {
      timelineT = v;
      for (final j in wallVodIndexes) {
        tiles[j].timelineT = v;
      }
      notifyListeners();
      await _seekVodAt(v, indexes: wallVodIndexes);
      return;
    }
    notifyListeners();
    await _seekVodAt(v, indexes: [i]);
  }

  Future<void> toggleTimelinePlay() async {
    timelinePlaying = !timelinePlaying;
    notifyListeners();
    if (playbackSync) {
      await LiveFrames.setPlayingMany(_vodPlayerIds, timelinePlaying);
      return;
    }
    final cam = selectedCamera ?? playbackCam;
    if (cam != null) await LiveFrames.setPlaying(cam.playerKey, timelinePlaying);
  }

  void togglePlaybackSync() {
    playbackSync = !playbackSync;
    for (final i in wallVodIndexes) {
      tiles[i].timelineT = timelineT;
    }
    notifyListeners();
  }

  Future<void> applyPlaybackDateTime(DateTime dt) async {
    playbackDay = _dateOnly(dt);
    timelineT = (dt.difference(playbackDay).inSeconds / 86400).clamp(0.0, 1.0);
    if (playbackSync && tiles.any((t) => !t.empty)) {
      await playWallRecording(day: playbackDay);
    } else {
      final i = selectedTile;
      if (i >= 0 && i < tiles.length && tiles[i].camera != null) {
        await playServerRecording(i, day: playbackDay);
      } else if (playbackCam != null) {
        await loadRecordingTimeline(playbackCam!, dt);
      }
    }
  }

  Future<void> loadClientPrefs() async {
    final p = await SharedPreferences.getInstance();
    instantSeconds = p.getInt('instantSeconds') ?? 30;
    rtspFallbackMs = (p.getInt('rtspFallbackMs') ?? 1500).clamp(500, 15000);
    final profile = p.getString('playbackProfile') ?? 'auto';
    playbackProfile = playbackProfiles.contains(profile) ? profile : 'auto';
    notifySound = p.getString('notifySound') ?? 'bell';
    exportDir = p.getString('exportDir') ?? '';
    exportMaxJobs = (p.getInt('exportMaxJobs') ?? 2).clamp(1, 4);
    exportSegParallel = (p.getInt('exportSegParallel') ?? 4).clamp(1, 8);
    desktopNotifications = p.getBool('desktopNotifications') ?? true;
    streamDebugger = p.getBool('streamDebugger') ?? false;
    defaultStream = migrateDefaultStream(p.getString('defaultStream') ?? p.getString('streamSource'));
    cameraStreamOverride
      ..clear()
      ..addAll(parseCameraStreamOverrides(p.getString('cameraStreamOverride')));
    themeId = (p.getInt('themeId') ?? 0).clamp(0, kAccentThemes.length - 1);
    themeFollowSystem = p.getBool('themeFollowSystem') ?? false;
    darkMode = p.getBool('darkMode') ?? true;
    if (themeFollowSystem) {
      darkMode = SchedulerBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    }
    Midnight.apply(darkMode: darkMode, themeId: themeId);
    final loaded = ThemeTransitionPrefs.fromStore(
      effectId: p.getString('themeTransitionEffect'),
      animationEnabled: p.getBool('themeAnimationEnabled'),
      inkDurationMs: p.getInt('themeInkDurationMs') ?? p.getInt('themeAnimationDurationMs'),
      fadeDurationMs: p.getInt('themeFadeDurationMs'),
      delayMs: p.getInt('themeAnimationDelayMs'),
      wipeDurationMs: p.getInt('themeWipeDurationMs'),
      circleDurationMs: p.getInt('themeCircleDurationMs'),
      frostDurationMs: p.getInt('themeFrostDurationMs'),
      sweepDurationMs: p.getInt('themeSweepDurationMs'),
      layeredDurationMs: p.getInt('themeLayeredDurationMs'),
      fadeEasing: p.getString('themeFadeEasing'),
      wipeEasing: p.getString('themeWipeEasing'),
      circleEasing: p.getString('themeCircleEasing'),
      frostEasing: p.getString('themeFrostEasing'),
      sweepEasing: p.getString('themeSweepEasing'),
      layeredEasing: p.getString('themeLayeredEasing'),
      originMode: p.getString('themeOriginMode'),
      direction: p.getString('themeWipeDirection'),
      wipeSoftnessPct: p.getInt('themeWipeSoftness'),
      circleSoftnessPct: p.getInt('themeCircleSoftness'),
      blurPx: p.getInt('themeFrostBlurPx'),
      gradientMode: p.getString('themeGradientMode'),
      customColorA: p.getString('themeCustomColorA'),
      customColorB: p.getString('themeCustomColorB'),
      customColorC: p.getString('themeCustomColorC'),
      bandWidthPct: p.getInt('themeBandWidthPct'),
      layerStaggerMs: p.getInt('themeLayerStaggerMs'),
      layerOrder: p.getString('themeLayerOrder'),
    );
    if (p.getInt('themeInkDurationMs') != null && loaded.inkDurationMs != p.getInt('themeInkDurationMs')) {
      debugPrint('Theme settings out of range; clamping to allowed values.');
    }
    themeTransition = loaded;
    final deferred = p.getStringList('themeDeferredViews') ?? const ['alerts'];
    for (final key in viewFollowTheme.keys.toList()) {
      viewFollowTheme[key] = !deferred.contains(key);
    }
    customGroupOrder = p.getStringList('customGroupOrder') ?? [];
    _seenAlerts
      ..clear()
      ..addAll(p.getStringList('seenAlertKeys') ?? const []);
    updateChannel = updateChannelFromId(p.getString('updateChannel'));
    autoUpdateChecks = p.getBool('autoUpdateChecks') ?? true;
    final lastCheck = p.getString('lastUpdateCheckAt');
    lastUpdateCheckAt = lastCheck == null ? null : DateTime.tryParse(lastCheck);
    snoozedReleaseTag = p.getString('snoozedReleaseTag') ?? '';
    rollbackSnapshot = RollbackSnapshot.fromPrefs(
      previousVersion: p.getString('previousVersion'),
      currentVersion: p.getString('currentAppliedVersion'),
      installedAt: p.getString('installedAt'),
      backupPath: p.getString('backupPath'),
    );
    exportJobs
      ..clear()
      ..addAll(parseStoredExportJobs(p.getString('exportJobs')));
    notifyListeners();
    unawaited(_pumpExports());
  }

  Future<void> saveClientPrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('instantSeconds', instantSeconds);
    await p.setInt('rtspFallbackMs', rtspFallbackMs);
    await p.setString('playbackProfile', playbackProfile);
    await p.setString('notifySound', notifySound);
    await p.setString('exportDir', exportDir);
    await p.setInt('exportMaxJobs', exportMaxJobs);
    await p.setInt('exportSegParallel', exportSegParallel);
    await p.setBool('desktopNotifications', desktopNotifications);
    await p.setBool('streamDebugger', streamDebugger);
    await p.setString('defaultStream', defaultStream == 'sub' ? 'sub' : 'main');
    await p.setString('cameraStreamOverride', encodeCameraStreamOverrides(cameraStreamOverride));
    await p.remove('streamSource');
    await p.setInt('themeId', themeId);
    await p.setBool('darkMode', darkMode);
    await p.setBool('themeFollowSystem', themeFollowSystem);
    for (final e in themeTransition.toStore().entries) {
      final v = e.value;
      if (v is int) {
        await p.setInt(e.key, v);
      } else if (v is bool) {
        await p.setBool(e.key, v);
      } else {
        await p.setString(e.key, '$v');
      }
    }
    await p.setStringList(
      'themeDeferredViews',
      [for (final e in viewFollowTheme.entries) if (!e.value) e.key],
    );
    await p.setStringList('customGroupOrder', customGroupOrder);
    await p.setString('updateChannel', updateChannel.name);
    await p.setBool('autoUpdateChecks', autoUpdateChecks);
    await p.remove('githubRepo');
    await p.remove('githubPat');
    if (lastUpdateCheckAt != null) {
      await p.setString('lastUpdateCheckAt', lastUpdateCheckAt!.toIso8601String());
    }
    await p.setString('snoozedReleaseTag', snoozedReleaseTag);
    final snap = rollbackSnapshot;
    if (snap != null) {
      await p.setString('previousVersion', snap.previousVersion);
      await p.setString('currentAppliedVersion', snap.currentVersion);
      await p.setString('installedAt', snap.installedAt.toIso8601String());
      await p.setString('backupPath', snap.backupPath);
    } else {
      await p.remove('previousVersion');
      await p.remove('currentAppliedVersion');
      await p.remove('installedAt');
      await p.remove('backupPath');
    }
    final seen = _seenAlerts.toList();
    if (seen.length > 400) {
      await p.setStringList('seenAlertKeys', seen.sublist(seen.length - 400));
    } else {
      await p.setStringList('seenAlertKeys', seen);
    }
    await p.setString('exportJobs', encodeExportJobs(exportJobs));
  }

  Future<void> _persistExportJobs() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('exportJobs', encodeExportJobs(exportJobs));
  }

  List<GroupNode> get orderedGroups {
    if (customGroupOrder.isEmpty) return groups;
    final byKey = {for (final g in groups) g.key: g};
    final out = <GroupNode>[];
    for (final key in customGroupOrder) {
      final g = byKey.remove(key);
      if (g != null) out.add(g);
    }
    out.addAll(byKey.values);
    return out;
  }

  void reorderCustomGroup(int oldIndex, int newIndex) {
    final list = orderedGroups.where((g) => camerasInGroup(g).isNotEmpty).map((g) => g.key).toList();
    final id = list.removeAt(oldIndex);
    list.insert(newIndex, id);
    customGroupOrder = list;
    saveClientPrefs();
    notifyListeners();
  }

  void setInstantSeconds(int seconds) {
    instantSeconds = seconds.clamp(5, 60);
    saveClientPrefs();
    notifyListeners();
  }

  void setRtspFallbackMs(int ms) {
    rtspFallbackMs = ms.clamp(500, 15000);
    saveClientPrefs();
    notifyListeners();
  }

  void setPlaybackProfile(String profile) {
    playbackProfile = playbackProfiles.contains(profile) ? profile : 'auto';
    saveClientPrefs();
    notifyListeners();
  }

  void setDesktopNotifications(bool value) {
    desktopNotifications = value;
    saveClientPrefs();
    notifyListeners();
  }

  void setStreamDebugger(bool value) {
    streamDebugger = value;
    saveClientPrefs();
    notifyListeners();
  }

  int get liveWallCount => tiles.where((t) => t.camera != null && t.mode != 'vod' && !t.camera!.isOff).length;

  List<StreamDebugEntry> streamDebugFor(String playerKey) =>
      List<StreamDebugEntry>.unmodifiable(_streamDebug[playerKey] ?? const []);

  void logStreamDebug({
    required String playerKey,
    required String cameraName,
    required StreamDebugLevel level,
    required String message,
    bool includeHealth = false,
    StreamDebugKind kind = StreamDebugKind.ok,
  }) {
    if (!streamDebugger) return;
    _pushStreamDebug(
      StreamDebugEntry(
        at: DateTime.now(),
        playerKey: playerKey,
        cameraName: cameraName,
        level: level,
        message: message,
        kind: streamDebugKindFor(level, kind: kind),
      ),
    );
    if (includeHealth) {
      final extra = streamDebugHealthNote(
        netMbps: netMbps,
        liveTiles: liveWallCount,
        constrained: isPlaybackConstrained,
      );
      if (extra != null) {
        _pushStreamDebug(
          StreamDebugEntry(
            at: DateTime.now(),
            playerKey: playerKey,
            cameraName: cameraName,
            level: extra.$1,
            message: extra.$2,
            kind: StreamDebugKind.warn,
          ),
        );
      }
    }
    notifyListeners();
  }

  void _pushStreamDebug(StreamDebugEntry entry) {
    _streamDebug[entry.playerKey] = appendStreamDebug(_streamDebug[entry.playerKey] ?? const [], entry);
  }

  String get effectivePat => resolveGithubPat(
        settingsPat: '',
        packagedPat: ReleaseConfig.packagedPat,
        assetPat: _assetPat,
      );

  String get effectiveRepo => ReleaseConfig.defaultRepo;

  bool get rollbackIsEligible => rollbackEligible(
        rollbackSnapshot,
        DateTime.now().toUtc(),
        backupExists: rollbackSnapshot != null && updateService.backupExists(rollbackSnapshot!.backupPath),
      );

  int get rollbackDaysRemaining {
    final snap = rollbackSnapshot;
    if (snap == null) return 0;
    return rollbackDaysLeft(snap, DateTime.now().toUtc());
  }

  bool get canInstallUpdates => kReleaseMode && Platform.isWindows;

  void setSettingsTab(int tab) {
    settingsTab = tab.clamp(0, 3);
    notifyListeners();
  }

  void openUpdatesSettings() {
    settingsTab = 2;
    page = pageSettings;
    showUpdateToast = false;
    notifyListeners();
  }

  void setUpdateChannel(UpdateChannel channel) {
    if (updateChannel == channel) return;
    updateChannel = channel;
    pendingUpdate = null;
    pendingAsset = null;
    showUpdateToast = false;
    saveClientPrefs();
    notifyListeners();
    unawaited(checkForUpdates(userInitiated: true));
  }

  void setAutoUpdateChecks(bool value) {
    autoUpdateChecks = value;
    saveClientPrefs();
    notifyListeners();
    _startUpdateChecks();
  }

  void snoozePendingUpdate() {
    snoozedReleaseTag = pendingUpdate?.tagName ?? '';
    showUpdateToast = false;
    saveClientPrefs();
    notifyListeners();
  }

  void _startUpdateChecks() {
    _updateTimer?.cancel();
    _updateTimer = null;
    if (!autoUpdateChecks) return;
    _updateTimer = Timer.periodic(kUpdateCheckInterval, (_) {
      unawaited(checkForUpdates());
    });
    unawaited(Future<void>.delayed(const Duration(seconds: 8), () {
      if (autoUpdateChecks && !booting) unawaited(checkForUpdates());
    }));
  }

  Future<void> checkForUpdates({bool userInitiated = false}) async {
    if (_updateCheckBusy) return;
    _updateCheckBusy = true;
    updateChecking = true;
    updateError = '';
    if (userInitiated) githubStatus = 'Checking GitHub…';
    notifyListeners();
    try {
      unawaited(updateService.gcExpiredBackups(DateTime.now().toUtc()));
      final pat = effectivePat;
      if (pat.isEmpty) {
        throw GithubReleasesException(
          'Put a Contents:Read PAT in assets/github_defines.json and run again.',
        );
      }
      final releases = await updateService.fetchReleases(repo: effectiveRepo, pat: pat);
      lastUpdateCheckAt = DateTime.now();
      githubStatus = 'Connected · ${releases.length} release${releases.length == 1 ? '' : 's'}';
      final latest = pickLatestForChannel(releases, updateChannel);
      final offer = shouldOfferUpdate(
        latest: latest,
        currentVersion: versionWithBuild(appVersion, appBuildNumber),
        channel: updateChannel,
      );
      if (offer && latest != null) {
        pendingUpdate = latest;
        pendingAsset = pickWindowsAsset(latest);
        if (userInitiated) {
          showUpdateToast = false;
        } else {
          showUpdateToast = true;
          snoozedReleaseTag = '';
          if (desktopNotifications) {
            final preview = changelogPreview(latest.body, maxLines: 2).replaceAll('\n', ' ');
            await showOsNotification(
              'Update ${latest.tagName} available',
              preview.isEmpty ? 'A new BitVivid VMS build is ready.' : preview,
            );
          }
        }
      } else {
        pendingUpdate = null;
        pendingAsset = null;
        showUpdateToast = false;
        if (userInitiated && latest != null) {
          githubStatus = 'Up to date · latest ${updateChannel.name} is ${latest.tagName}';
        } else if (userInitiated) {
          githubStatus = 'No ${updateChannel.name} releases found.';
        }
      }
      await saveClientPrefs();
    } on GithubReleasesException catch (e) {
      updateError = e.message;
      githubStatus = e.message;
    } catch (_) {
      updateError = 'Update check failed.';
      githubStatus = updateError;
    } finally {
      updateChecking = false;
      _updateCheckBusy = false;
      notifyListeners();
    }
  }

  Future<void> applyPendingUpdate() async {
    final release = pendingUpdate;
    final asset = pendingAsset ?? (release == null ? null : pickWindowsAsset(release));
    if (release == null) {
      updateError = 'No update is available.';
      notifyListeners();
      return;
    }
    if (asset == null) {
      updateError = 'This release has no Windows MSIX (${ReleaseConfig.windowsAssetName}).';
      notifyListeners();
      return;
    }
    if (!Platform.isWindows) {
      updateError = 'Installing updates is only supported on Windows.';
      notifyListeners();
      return;
    }
    if (!kReleaseMode) {
      updateError = 'Installing updates is available in release builds only.';
      notifyListeners();
      return;
    }
    updateDownloading = true;
    updateProgress = 0;
    updateError = '';
    githubStatus = 'Downloading update…';
    notifyListeners();
    var quitting = false;
    try {
      final package = await updateService.downloadAndStage(
        repo: effectiveRepo,
        pat: effectivePat,
        release: release,
        asset: asset,
        onProgress: (p) {
          updateProgress = p;
          notifyListeners();
        },
      );
      githubStatus = 'Closing to install update…';
      notifyListeners();
      rollbackSnapshot = await updateService.startApplyHelper(
        currentVersion: versionWithBuild(appVersion, appBuildNumber),
        newVersion: release.versionLabel,
        package: package,
      );
      await saveClientPrefs();
      quitting = true;
      await _quitForInstall();
    } on GithubReleasesException catch (e) {
      updateError = e.message;
      githubStatus = e.message;
    } catch (e) {
      updateError = 'Update failed: $e';
      githubStatus = updateError;
    } finally {
      if (!quitting) {
        updateDownloading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _quitForInstall() async {
    await LiveFrames.disposeAll();
    try {
      if (Platform.isWindows) {
        await windowManager.hide();
        await windowManager.destroy();
      }
    } catch (_) {}
    exit(0);
  }

  Future<void> rollbackUpdate() async {
    final snap = rollbackSnapshot;
    if (snap == null || !rollbackIsEligible) {
      updateError = 'No rollback available.';
      notifyListeners();
      return;
    }
    if (!kReleaseMode) {
      updateError = 'Rollback is available in release builds only.';
      notifyListeners();
      return;
    }
    updateDownloading = true;
    updateError = '';
    githubStatus = 'Closing to roll back…';
    notifyListeners();
    var quitting = false;
    try {
      await updateService.startRollbackHelper(snap: snap);
      rollbackSnapshot = null;
      await saveClientPrefs();
      quitting = true;
      await _quitForInstall();
    } catch (e) {
      updateError = 'Rollback failed: $e';
      githubStatus = updateError;
    } finally {
      if (!quitting) {
        updateDownloading = false;
        notifyListeners();
      }
    }
  }

  void setTileAspect(int i, String aspect) {
    if (i < 0 || i >= tiles.length) return;
    tiles[i].aspect = aspect;
    persistCurrentPage();
    notifyListeners();
  }

  Future<void> instantPlayback(int i) async {
    if (i < 0 || i >= tiles.length || tiles[i].empty) return;
    tiles[i].mode = 'live';
    tiles[i].instant = true;
    persistCurrentPage();
    notifyListeners();
    final cam = tiles[i].camera;
    if (cam != null) await LiveFrames.seekBack(cam.playerKey, instantSeconds.clamp(5, 60));
  }

  void resumeLive(int i) {
    if (i < 0 || i >= tiles.length) return;
    tiles[i].mode = 'live';
    tiles[i].instant = false;
    tiles[i].liveGen++;
    persistCurrentPage();
    notifyListeners();
  }

  Future<void> playServerRecording(int i, {DateTime? day}) async {
    final cam = tiles[i].camera;
    if (cam == null) return;
    if (tiles[i].mode != 'vod' && vodCount >= maxWallVodCameras) {
      status = 'Recording playback is limited to $maxWallVodCameras cameras. Return one to Live first.';
      notifyListeners();
      return;
    }
    if (day != null) playbackDay = _dateOnly(day);
    final r = vodSliceRange(playbackDay, timelineT);
    tiles[i].mode = 'vod';
    tiles[i].instant = false;
    tiles[i].vodStart = r.$1;
    tiles[i].vodEnd = r.$2;
    tiles[i].timelineT = timelineT;
    tiles[i].vodOk = cam.groupId == null ? false : true;
    tiles[i].vodReason = cam.groupId == null
        ? 'No recording group on this camera — recording needs a group id.'
        : '';
    persistCurrentPage();
    notifyListeners();
    unawaited(_probeTile(i, r));
    unawaited(_loadWallCamerasMeta());
  }

  Future<void> playWallRecording({DateTime? day}) async {
    if (day != null) playbackDay = _dateOnly(day);
    final r = vodSliceRange(playbackDay, timelineT);
    timelinePlaying = true;
    var started = 0;
    var skipped = 0;
    for (var i = 0; i < tiles.length; i++) {
      if (tiles[i].empty || tiles[i].camera == null) continue;
      if (started >= maxWallVodCameras) {
        skipped++;
        continue;
      }
      final cam = tiles[i].camera!;
      tiles[i].mode = 'vod';
      tiles[i].instant = false;
      tiles[i].vodStart = r.$1;
      tiles[i].vodEnd = r.$2;
      tiles[i].timelineT = timelineT;
      tiles[i].vodOk = cam.groupId == null ? false : true;
      tiles[i].vodReason = cam.groupId == null
          ? 'No recording group on this camera — recording needs a group id.'
          : '';
      started++;
    }
    if (skipped > 0) {
      status = 'Recording playback limited to $maxWallVodCameras cameras ($skipped left live).';
    }
    persistCurrentPage();
    notifyListeners();
    unawaited(_loadWallCamerasMeta());
    for (final i in wallVodIndexes) {
      unawaited(_probeTile(i, r));
    }
  }

  Future<void> _probeTile(int i, (int, int) r) async {
    final cam = tiles[i].camera;
    if (cam == null) return;
    final p = await clientFor(cam)?.probeVod(cam, r.$1, r.$2);
    if (i >= tiles.length || tiles[i].camera?.playerKey != cam.playerKey) return;
    if (tiles[i].mode != 'vod') return;
    if (p == null) {
      tiles[i].vodOk = false;
      tiles[i].vodReason = 'Not signed in — cannot load recording.';
      notifyListeners();
      return;
    }
    if (p.deny) {
      tiles[i].vodOk = false;
      tiles[i].vodReason = p.reason;
      persistCurrentPage();
      notifyListeners();
      return;
    }
    tiles[i].vodOk = true;
    if (p.ok) {
      tiles[i].vodReason =
          '${p.segments} recording segments · ${(p.durationSec / 60).clamp(1, 999).toStringAsFixed(0)} min window';
    }
    persistCurrentPage();
    notifyListeners();
  }

  void resumeAllLive() {
    for (var i = 0; i < tiles.length; i++) {
      if (tiles[i].empty) continue;
      tiles[i].mode = 'live';
      tiles[i].instant = false;
      tiles[i].vodOk = null;
      tiles[i].vodReason = '';
      tiles[i].liveGen++;
    }
    persistCurrentPage();
    notifyListeners();
  }

  void playBookmarkClip(BookmarkItem b) {
    Camera? cam;
    for (final c in cameras) {
      if ((b.cameraId != null && c.id == b.cameraId) || c.name == b.cameraName) cam = c;
    }
    if (cam == null) return;
    playbackCam = cam;
    page = pagePlayback;
    playbackTab = 'bookmark';
    playbackInstant = false;
    final t = b.at.millisecondsSinceEpoch ~/ 1000;
    bookmarkWindow = (t - 5, t + 5);
    notifyListeners();
  }

  Future<void> snapshotTile(int i) async {
    final cam = i >= 0 && i < tiles.length ? tiles[i].camera : selectedCamera;
    if (cam == null) return;
    Uint8List? bytes = await LiveFrames.grab(cam.playerKey);
    if (bytes == null || bytes.isEmpty) {
      status = 'No frame to capture';
      notifyListeners();
      return;
    }
    final pics = await getApplicationDocumentsDirectory();
    final dir = Directory('${pics.path}${Platform.pathSeparator}BitVivid${Platform.pathSeparator}Pictures');
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}${cam.name}_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await file.writeAsBytes(bytes);
    lastSnapshot = file.path;
    status = 'Snapshot saved';
    notifyListeners();
  }

  void openPlaybackPage([Camera? cam]) {
    playbackCam = cam ?? selectedCamera;
    playbackDay = dateOnly(DateTime.now());
    playbackInstant = true;
    page = pagePlayback;
    focusedPlayback = false;
    notifyListeners();
    if (playbackCam != null) unawaited(loadRecordingTimeline(playbackCam!, playbackDay));
  }

  List<Camera> get playbackCameras => filterPlaybackCameras(
        allUnique,
        query: playbackSearch,
        filter: playbackFilter,
        segmentCounts: playbackSegmentCounts,
      );

  String get playbackSiteLabel {
    final names = <String>{};
    for (final id in sessions.keys) {
      for (final s in store.sites) {
        if (s.id == id) names.add(s.name);
      }
    }
    if (playbackCam != null && playbackCam!.siteName.isNotEmpty) return playbackCam!.siteName;
    if (names.length == 1) return names.first;
    if (names.isEmpty) return '';
    return '${names.length} sites';
  }

  (int, int) get playbackHlsRange {
    if (playbackTab == 'bookmark' && bookmarkWindow != null) return bookmarkWindow!;
    return playbackVodWindow ?? vodSliceRange(playbackDay, timelineT);
  }

  List<VodBlock> get playbackBlocks {
    final fromSummary = summaryBlocksForLocalDay(recordingSummary, playbackDay);
    if (fromSummary.isNotEmpty) return fromSummary;
    return groupVodSegments(vodSegments);
  }

  List<BookmarkItem> get playbackCamBookmarks {
    final cam = playbackCam;
    if (cam == null) return const [];
    return [
      for (final b in bookmarks)
        if (b.cameraId == cam.id || b.cameraName == cam.name) b,
    ];
  }

  List<NotifItem> get playbackCamMotions {
    final cam = playbackCam;
    if (cam == null) return const [];
    final name = cam.name.toLowerCase();
    final all = <NotifItem>[...notifs, ...siteAlerts];
    for (final g in displayedAlertGroups) {
      if (g.camera.toLowerCase() != name) continue;
      all.add(NotifItem(title: g.title, body: g.body, time: g.time, cameraName: g.camera, eventType: g.title, siteName: g.siteName));
    }
    final seen = <String>{};
    final out = <NotifItem>[];
    for (final n in all) {
      if (n.cameraName.toLowerCase() != name) continue;
      final k = '${n.eventType}|${n.time}|${n.title}';
      if (!seen.add(k)) continue;
      final at = parseEventTime(n.time, playbackDay);
      if (at != null && !sameCalendarDay(at, playbackDay)) continue;
      out.add(n);
    }
    return out;
  }

  void setPlaybackFilter(PlaybackFilter f) {
    playbackFilter = f;
    notifyListeners();
  }

  void setPlaybackSearch(String q) {
    playbackSearch = q;
    notifyListeners();
  }

  void setPlaybackTab(String tab) {
    playbackTab = tab;
    if (tab != 'bookmark') bookmarkWindow = null;
    notifyListeners();
  }

  void setPlaybackRate(double rate) {
    playbackRate = clampPlaybackRate(rate);
    notifyListeners();
    unawaited(_applyPlaybackRate());
  }

  void togglePlaybackFill() {
    playbackAspect = playbackAspect == 'fill' ? '16:9' : 'fill';
    notifyListeners();
  }

  void setTimelineLayer({bool? recording, bool? detections, bool? ai, bool? alerts}) {
    if (recording != null) showTlRecording = recording;
    if (detections != null) showTlDetections = detections;
    if (ai != null) showTlAi = ai;
    if (alerts != null) showTlAlerts = alerts;
    notifyListeners();
  }

  void setExportDir(String path) {
    exportDir = path;
    saveClientPrefs();
    notifyListeners();
  }

  void setExportMaxJobs(int n) {
    exportMaxJobs = n.clamp(1, 4);
    saveClientPrefs();
    notifyListeners();
    unawaited(_pumpExports());
  }

  void setExportSegParallel(int n) {
    exportSegParallel = n.clamp(1, 8);
    saveClientPrefs();
    notifyListeners();
  }

  Future<void> _applyPlaybackRate() async {
    final ids = <String>{
      for (final id in _vodPlayerIds) id,
      if (playbackCam != null) playbackCam!.playerKey,
    };
    await Future.wait(ids.map((id) => LiveFrames.setRate(id, playbackRate)));
  }

  void setPlaybackMeta(String res, String proto) {
    if (playbackRes == res && playbackProto == proto) return;
    playbackRes = res;
    playbackProto = proto;
    notifyListeners();
  }

  void setPlaybackRange(int startUnix, int endUnix) {
    var a = startUnix;
    var b = endUnix;
    if (b < a) {
      final t = a;
      a = b;
      b = t;
    }
    if (b - a < 1) b = a + 1;
    playbackRange = (a, b);
    notifyListeners();
  }

  void clearPlaybackRange() {
    playbackRange = null;
    notifyListeners();
  }

  Future<void> selectPlaybackCamera(Camera cam) async {
    playbackCam = cam;
    playbackTab = 'recording';
    bookmarkWindow = null;
    playbackRange = null;
    playbackRes = '';
    playbackProto = '';
    notifyListeners();
    await loadRecordingTimeline(cam, playbackDay);
  }

  Future<void> seekPlaybackFraction(double t) async {
    timelineT = t.clamp(0.0, 1.0);
    final unix = timelineTToUnix(playbackDay, timelineT);
    final win = playbackVodWindow ?? vodSliceRange(playbackDay, timelineT);
    if (windowCoversUnix(win.$1, win.$2, unix)) {
      notifyListeners();
      final cam = playbackCam;
      if (cam != null) await LiveFrames.seekTo(cam.playerKey, Duration(seconds: unix - win.$1));
      return;
    }
    playbackVodWindow = vodSliceRange(playbackDay, timelineT);
    notifyListeners();
  }

  void syncPlaybackPlayhead(Duration pos) {
    if (playbackScrubbing || page != pagePlayback) return;
    final win = playbackVodWindow ?? vodSliceRange(playbackDay, timelineT);
    final unix = win.$1 + pos.inSeconds;
    final t = unixToTimelineT(playbackDay, unix);
    if ((t - timelineT).abs() < 0.000005) return;
    timelineT = t;
  }

  Future<void> skipPlayback(int seconds) async {
    final cam = playbackCam;
    if (cam == null) return;
    final next = (timelineT + seconds / 86400).clamp(0.0, 1.0);
    await seekPlaybackFraction(next);
  }

  Future<void> togglePlaybackPlaying() async {
    timelinePlaying = !timelinePlaying;
    notifyListeners();
    final cam = playbackCam;
    if (cam != null) await LiveFrames.setPlaying(cam.playerKey, timelinePlaying);
  }

  void jumpToDaySeconds(double startSec, {double? durationSec}) {
    final dayStart = dateOnly(playbackDay).millisecondsSinceEpoch ~/ 1000;
    timelineT = (startSec / 86400).clamp(0.0, 1.0);
    if (durationSec != null && durationSec > 0) {
      playbackRange = (dayStart + startSec.round(), dayStart + (startSec + durationSec).round());
    }
    playbackTab = 'recording';
    bookmarkWindow = null;
    unawaited(seekPlaybackFraction(timelineT));
  }

  Future<void> snapshotPlayback() async {
    final cam = playbackCam;
    if (cam == null) return;
    final bytes = await LiveFrames.grab(cam.playerKey);
    if (bytes == null || bytes.isEmpty) {
      status = 'No frame to capture';
      notifyListeners();
      return;
    }
    final pics = await getApplicationDocumentsDirectory();
    final dir = Directory('${pics.path}${Platform.pathSeparator}BitVivid${Platform.pathSeparator}Pictures');
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}${cam.name}_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await file.writeAsBytes(bytes);
    lastSnapshot = file.path;
    status = 'Snapshot saved';
    notifyListeners();
  }

  Future<void> addPlaybackBookmark() async {
    final cam = playbackCam;
    if (cam == null) return;
    final at = dateOnly(playbackDay).add(Duration(milliseconds: (timelineT.clamp(0, 1) * 86400 * 1000).round()));
    final dup = bookmarks.any((b) =>
        (b.cameraId == cam.id || b.cameraName == cam.name) && b.at.difference(at).inSeconds.abs() < 2);
    if (dup) {
      status = 'Bookmark already exists at this time';
      notifyListeners();
      return;
    }
    bookmarks.insert(0, BookmarkItem(cameraName: cam.name, at: at, cameraId: cam.id));
    notifyListeners();
    try {
      await clientFor(cam)?.createBookmark(username: userName, camera: cam, at: at);
      status = 'Bookmark saved · ${cam.name} ±5s';
    } catch (e) {
      status = 'Bookmark local only: $e';
    }
    notifyListeners();
  }

  Future<void> enqueueExport({required int startUnix, required int endUnix, required String name, bool goToDownloads = true}) async {
    final cam = playbackCam;
    if (cam == null) {
      status = 'Select a camera first';
      notifyListeners();
      return;
    }
    final dur = endUnix - startUnix;
    if (dur < 1) {
      status = 'Select a time range on the timeline first';
      notifyListeners();
      return;
    }
    if (dur > exportMaxSec) {
      status = 'You can export up to $exportMaxHours hours at a time.';
      notifyListeners();
      return;
    }
    final job = ExportJob(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? '${cam.name}_$startUnix' : name.trim(),
      cameraName: cam.name,
      playerKey: cam.playerKey,
      startUnix: startUnix,
      endUnix: endUnix,
      siteId: cam.siteId,
      siteName: cam.siteName,
    );
    exportJobs.insert(0, job);
    if (goToDownloads) page = pageDownloads;
    status = 'Export queued · ${job.name}';
    notifyListeners();
    unawaited(_persistExportJobs());
    unawaited(_pumpExports());
  }

  Future<void> enqueueExportForCamera(Camera cam, {required int startUnix, required int endUnix, String name = ''}) async {
    playbackCam = cam;
    await enqueueExport(startUnix: startUnix, endUnix: endUnix, name: name, goToDownloads: false);
  }

  void openLiveView(Camera cam) {
    persistCurrentPage();
    for (var i = 0; i < tiles.length; i++) {
      if (tiles[i].camera?.playerKey == cam.playerKey) {
        selectedTile = i;
        page = pageMonitor;
        notifyListeners();
        return;
      }
    }
    var idx = selectedTile.clamp(0, tiles.isEmpty ? 0 : tiles.length - 1);
    for (var i = 0; i < tiles.length; i++) {
      if (tiles[i].empty) {
        idx = i;
        break;
      }
    }
    if (tiles.isEmpty) {
      page = pageMonitor;
      notifyListeners();
      return;
    }
    tiles[idx] = _liveSlot(cam);
    selectedTile = idx;
    persistCurrentPage();
    page = pageMonitor;
    notifyListeners();
  }

  void acknowledgeAlert(String key) {
    for (final g in alertGroups) {
      if (g.key == key) g.unread = false;
    }
    for (final n in siteAlerts) {
      if (eventGroupKey(n) == key) n.unread = false;
    }
    for (final n in notifs) {
      if (eventGroupKey(n) == key) n.unread = false;
    }
    notifyListeners();
  }

  void toggleNotifySound() {
    notifySound = notifySound == 'off' ? 'bell' : 'off';
    unawaited(saveClientPrefs());
    notifyListeners();
  }

  final List<ExportJob> _exportTrash = [];
  final Map<String, String> _exportCancelUndo = {};

  void trashExports(Iterable<String> ids) {
    if (_exportTrash.isNotEmpty) {
      final old = List<ExportJob>.from(_exportTrash);
      _exportTrash.clear();
      unawaited(_purgeExportJobs(old));
    }
    final want = ids.toSet();
    final kept = <ExportJob>[];
    var moved = 0;
    for (final j in exportJobs) {
      if (want.contains(j.id)) {
        j.cancel = true;
        _exportTrash.add(j);
        moved++;
      } else {
        kept.add(j);
      }
    }
    if (moved == 0) return;
    exportJobs
      ..clear()
      ..addAll(kept);
    notifyListeners();
    unawaited(_persistExportJobs());
  }

  void restoreTrashedExports() {
    if (_exportTrash.isEmpty) return;
    for (final j in _exportTrash.reversed) {
      j.cancel = false;
      exportJobs.insert(0, j);
    }
    _exportTrash.clear();
    notifyListeners();
    unawaited(_persistExportJobs());
    unawaited(_pumpExports());
  }

  Future<void> commitTrashedExports() async {
    if (_exportTrash.isEmpty) return;
    final trash = List<ExportJob>.from(_exportTrash);
    _exportTrash.clear();
    await _purgeExportJobs(trash);
  }

  Future<void> _purgeExportJobs(List<ExportJob> jobs) async {
    for (final job in jobs) {
      await _deleteExportTmp(job);
      final path = job.path;
      if (path.isEmpty) continue;
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    unawaited(_persistExportJobs());
  }

  void pauseExport(String id) {
    for (final j in exportJobs) {
      if (j.id != id) continue;
      if (applyPause(j)) {
        notifyListeners();
        unawaited(_persistExportJobs());
      }
      return;
    }
  }

  void resumeExport(String id) {
    for (final j in exportJobs) {
      if (j.id != id) continue;
      if (applyResume(j)) {
        notifyListeners();
        unawaited(_persistExportJobs());
        unawaited(_pumpExports());
      }
      return;
    }
  }

  void cancelExport(String id) {
    for (final j in exportJobs) {
      if (j.id != id) continue;
      _exportCancelUndo[id] = j.status;
      j.cancel = true;
      j.pause = false;
      if (j.status == 'queued' || j.status == 'paused') {
        j.status = 'cancelled';
        unawaited(_deleteExportTmp(j));
      }
      notifyListeners();
      unawaited(_persistExportJobs());
      return;
    }
  }

  void retryExport(String id) {
    for (final j in exportJobs) {
      if (j.id != id) continue;
      if (j.status != 'failed' && j.status != 'cancelled') return;
      j.cancel = false;
      j.pause = false;
      j.error = '';
      j.status = 'queued';
      j.progress = 0;
      j.speedBps = 0;
      notifyListeners();
      unawaited(_persistExportJobs());
      unawaited(_pumpExports());
      return;
    }
  }

  void undoCancelExport(String id) {
    final prev = _exportCancelUndo.remove(id);
    if (prev == null) return;
    for (final j in exportJobs) {
      if (j.id != id) continue;
      j.cancel = false;
      j.pause = false;
      j.status = prev == 'running' || prev == 'paused' ? 'queued' : prev;
      notifyListeners();
      unawaited(_persistExportJobs());
      unawaited(_pumpExports());
      return;
    }
  }

  Future<void> deleteExport(String id) async {
    ExportJob? job;
    for (final j in exportJobs) {
      if (j.id == id) job = j;
    }
    if (job == null) return;
    job.cancel = true;
    job.pause = false;
    exportJobs.removeWhere((j) => j.id == id);
    notifyListeners();
    unawaited(_persistExportJobs());
    await _deleteExportTmp(job);
    final path = job.path;
    if (path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  void clearCompletedExports() {
    trashExports([for (final j in exportJobs) if (j.status == 'done') j.id]);
  }

  Future<void> refreshExportSizes() async {
    for (final j in exportJobs) {
      if (j.status != 'done' || j.path.isEmpty) continue;
      try {
        final n = await File(j.path).length();
        j.bytesTotal = n;
        j.bytesDone = n;
      } catch (_) {}
    }
    notifyListeners();
    unawaited(_persistExportJobs());
  }

  Future<void> _pumpExports() async {
    while (true) {
      final running = runningExportCount(exportJobs.map((j) => j.status));
      if (!canStartAnotherExport(running, exportMaxJobs)) return;
      ExportJob? next;
      for (final j in exportJobs.reversed) {
        if (j.status == 'queued') {
          next = j;
          break;
        }
      }
      if (next == null) return;
      next.status = 'running';
      next.pause = false;
      notifyListeners();
      unawaited(_runExport(next).whenComplete(_pumpExports));
    }
  }

  Future<void> _deleteExportTmp(ExportJob job) async {
    final p = job.tmpPath;
    job.tmpPath = '';
    if (p.isEmpty) return;
    try {
      final d = Directory(p);
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }

  Future<void> _runExport(ExportJob job) async {
    Directory? tmp;
    try {
      Camera? cam;
      for (final c in allUnique) {
        if (c.playerKey == job.playerKey) cam = c;
      }
      cam ??= playbackCam;
      final client = cam == null ? null : clientFor(cam);
      if (cam == null || client == null) {
        job.status = 'failed';
        job.error = 'Camera or session gone';
        return;
      }
      final url = client.vodUrl(cam, start: job.startUnix, end: job.endUnix);
      if (url == null) {
        job.status = 'failed';
        job.error = 'No recording URL';
        return;
      }
      final body = await client.fetchUrlText(url) ?? await client.fetchVodPlaylist(cam, job.startUnix, job.endUnix);
      if (body == null || !body.contains('#EXTINF')) {
        job.status = 'failed';
        job.error = 'Empty playlist for this range';
        return;
      }
      if (job.cancel) {
        job.status = 'cancelled';
        await _deleteExportTmp(job);
        return;
      }
      if (job.pause) {
        job.status = 'paused';
        return;
      }
      final files = parseHlsMediaFiles(body, url);
      if (files.urls.isEmpty) {
        job.status = 'failed';
        job.error = 'No segments in playlist';
        return;
      }
      final dir = await _exportDirectory();
      await dir.create(recursive: true);
      tmp = Directory('${dir.path}${Platform.pathSeparator}.${job.id}');
      await tmp.create(recursive: true);
      job.tmpPath = tmp.path;
      unawaited(_persistExportJobs());
      final parts = List<File?>.filled(files.urls.length, null);
      var done = 0;
      job.bytesDone = 0;
      for (var idx = 0; idx < files.urls.length; idx++) {
        final f = File('${tmp.path}${Platform.pathSeparator}$idx.bin');
        if (!await f.exists()) continue;
        parts[idx] = f;
        done++;
        job.bytesDone += await f.length();
      }
      job.segmentsDone = done;
      job.segmentCount = files.urls.length;
      if (done > 0) {
        job.bytesTotal = ((job.bytesDone / done) * files.urls.length).round();
        job.progress = done / files.urls.length * 0.9;
      }
      job.resetSpeedMark();
      notifyListeners();
      var i = 0;
      Future<void> worker() async {
        while (true) {
          if (job.cancel || job.pause) return;
          var idx = i++;
          while (idx < files.urls.length && parts[idx] != null) {
            idx = i++;
          }
          if (idx >= files.urls.length) return;
          final bytes = await client.fetchUrlBytes(files.urls[idx]);
          if (bytes == null) throw Exception('Segment ${idx + 1} failed');
          if (job.cancel) return;
          final f = File('${tmp!.path}${Platform.pathSeparator}$idx.bin');
          await f.writeAsBytes(bytes, flush: true);
          parts[idx] = f;
          done++;
          job.noteBytes(bytes.length, done, files.urls.length);
          notifyListeners();
        }
      }
      final n = exportSegParallel.clamp(1, files.urls.length);
      await Future.wait(List.generate(n, (_) => worker()));
      if (job.cancel) {
        job.status = 'cancelled';
        await _deleteExportTmp(job);
        return;
      }
      if (job.pause) {
        job.status = 'paused';
        return;
      }
      final safe = job.name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final out = File('${dir.path}${Platform.pathSeparator}$safe.mp4');
      final sink = out.openWrite();
      for (final f in parts) {
        if (f == null) throw Exception('Missing segment');
        await sink.addStream(f.openRead());
      }
      await sink.close();
      await tmp.delete(recursive: true);
      job.path = out.path;
      var fileBytes = 0;
      try {
        fileBytes = await out.length();
      } catch (_) {
        fileBytes = job.bytesDone;
      }
      job.markComplete(fileBytes);
      status = 'Export ready · ${out.path}';
    } catch (e) {
      job.status = job.cancel ? 'cancelled' : (job.pause ? 'paused' : 'failed');
      if (job.status != 'paused') {
        job.error = '$e';
        status = 'Export failed: $e';
        if (job.cancel) await _deleteExportTmp(job);
      }
    } finally {
      notifyListeners();
      unawaited(_persistExportJobs());
    }
  }

  Future<Directory> _exportDirectory() async {
    if (exportDir.isNotEmpty) return Directory(exportDir);
    final pics = await getApplicationDocumentsDirectory();
    return Directory('${pics.path}${Platform.pathSeparator}BitVivid${Platform.pathSeparator}Exports');
  }

  Future<void> addBookmark() async {
    final cam = selectedCamera ?? playbackCam;
    if (cam == null) return;
    final at = DateTime.now();
    bookmarks.insert(0, BookmarkItem(cameraName: cam.name, at: at, cameraId: cam.id));
    notifyListeners();
    try {
      await clientFor(cam)?.createBookmark(username: userName, camera: cam, at: at);
      status = 'Bookmark saved · ${cam.name} ±5s';
    } catch (e) {
      status = 'Bookmark local only: $e';
    }
    notifyListeners();
  }

  void saveLocalView(String name) {
    localViews.add(SavedView(id: DateTime.now().millisecondsSinceEpoch, name: name, summary: 'Local · ${tiles.where((t) => !t.empty).length} cameras'));
    notifyListeners();
  }

  void openView(SavedView v) {
    page = pageMonitor;
    notifyListeners();
  }

  bool get showTimeline => page == pagePlayback || tiles.any((t) => !t.empty && t.mode == 'vod');

  double ptzSpeed = 8;
  int ptzTab = 0;
  final List<String> ptzPresets = [];
  String ptzStatus = '';

  Camera? get selectedCamera {
    if (tiles.isEmpty) return null;
    return tiles[selectedTile.clamp(0, tiles.length - 1)].camera;
  }

  Future<void> loadRecordingTimeline(Camera cam, DateTime day) async {
    final gen = ++playbackLoadGen;
    playbackCam = cam;
    playbackDay = dateOnly(day);
    playbackTab = 'recording';
    vodSegments = [];
    recordingSummary = [];
    recordingDays = [];
    reviewMotionBuckets = [];
    playbackReviewEvents = [];
    playbackVlmLogs = [];
    playbackVodWindow = vodSliceRange(playbackDay, timelineT);
    notifyListeners();
    await _loadTimelineMeta(cam, playbackDay, gen: gen);
  }

  Future<void> _loadWallCamerasMeta() async {
    final gen = ++wallLoadGen;
    final idxs = wallVodIndexes;
    final keys = <String>{};
    for (final i in idxs) {
      final cam = tiles[i].camera;
      if (cam == null) continue;
      keys.add(cam.playerKey);
    }
    wallCamSummary.removeWhere((k, _) => !keys.contains(k));
    wallCamMotion.removeWhere((k, _) => !keys.contains(k));
    await Future.wait([
      for (final i in idxs)
        if (tiles[i].camera != null) _loadOneWallCam(tiles[i].camera!, playbackDay, gen),
    ]);
    if (gen != wallLoadGen) return;
    final days = unionRecordingDays(wallCamSummary.values);
    if (days.isNotEmpty) recordingDays = days;
    notifyListeners();
  }

  Future<void> _loadOneWallCam(Camera cam, DateTime day, int gen) async {
    final c = clientFor(cam);
    if (c == null) return;
    final after = _dayStartUnix(day);
    final before = after + 86400;
    final results = await Future.wait<dynamic>([
      c.recordingsSummary(cam),
      c.reviewMotion(cam, after: after, before: before),
    ]);
    if (gen != wallLoadGen) return;
    wallCamSummary[cam.playerKey] = parseRecordingsSummary(results[0]);
    wallCamMotion[cam.playerKey] = parseReviewMotion(results[1]);
    final hours = wallCamSummary[cam.playerKey]!.fold<int>(0, (n, d) => n + d.hours.where((h) => h.duration > 0).length);
    playbackSegmentCounts[cam.playerKey] = hours;
    notifyListeners();
  }

  Future<void> _loadTimelineMeta(Camera cam, DateTime day, {int? gen}) async {
    final started = gen ?? playbackLoadGen;
    final c = clientFor(cam);
    if (c == null) return;
    final after = _dayStartUnix(day);
    final before = after + 86400;
    final from = DateTime.fromMillisecondsSinceEpoch(after * 1000);
    final to = DateTime.fromMillisecondsSinceEpoch(before * 1000 - 1);
    final summaryFut = c.recordingsSummary(cam);
    final motionFut = c.reviewMotion(cam, after: after, before: before);
    final eventsFut = c.reviewEvents(cam, after: after, before: before);
    final vlmFut = c.mqttVlmLogs(cam, from: from, to: to);
    try {
      final summary = await summaryFut;
      if (started == playbackLoadGen) {
        recordingSummary = parseRecordingsSummary(summary);
        recordingDays = summaryLocalDays(recordingSummary);
        var hours = 0;
        for (final d in recordingSummary) {
          hours += d.hours.where((h) => h.duration > 0).length;
        }
        playbackSegmentCounts[cam.playerKey] = hours;
        notifyListeners();
      }
    } catch (_) {}
    try {
      final extras = await Future.wait<dynamic>([motionFut, eventsFut, vlmFut]);
      if (started != playbackLoadGen) return;
      reviewMotionBuckets = parseReviewMotion(extras[0]);
      playbackReviewEvents = parseReviewEvents(extras[1]);
      playbackVlmLogs = parseVlmLogs(extras[2]);
      notifyListeners();
    } catch (_) {}
  }

  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => pollAlerts());
    pollAlerts();
    _startMetrics();
  }

  void _startMetrics() {
    _metricsTimer?.cancel();
    refreshStats();
    _metricsTimer = Timer.periodic(const Duration(seconds: 1), (_) => refreshStats());
  }

  Future<void> pollAlerts() async {
    if (sessions.isEmpty || _pollBusy) return;
    _pollBusy = true;
    try {
      var unreadSum = 0;
      final merged = <NotifItem>[];
      var anyOk = false;
      for (final id in wallSiteIds) {
        final c = sessions[id];
        if (c == null) continue;
        String siteLabel = id;
        for (final s in store.sites) {
          if (s.id == id) siteLabel = s.name;
        }
        try {
          unreadSum += await c.unreadCount();
          final list = await c.fetchNotifications();
          if (list == null) continue;
          anyOk = true;
          for (final n in list) {
            merged.add(NotifItem(
              id: n.id,
              title: n.title,
              body: n.body,
              time: n.time,
              unread: n.unread,
              cameraName: n.cameraName,
              eventType: n.eventType,
              siteName: siteLabel,
            ));
          }
        } catch (_) {}
      }
      if (!anyOk) {
        alertsSyncError = 'Could not refresh alerts — retrying.';
        _notifyAfterFrame();
        return;
      }
      alertsSyncError = '';
      lastAlertSync = DateTime.now();
      apiUnread = unreadSum;
      notifs = merged;
      alertGroups = groupAlerts(merged);
      _notifyAfterFrame();
      await _emitDesktopAlerts(alertGroups);
    } catch (_) {
      alertsSyncError = 'Could not refresh alerts — retrying.';
      _notifyAfterFrame();
    } finally {
      _pollBusy = false;
    }
  }

  Future<void> markAllAlertsRead() async {
    for (final id in wallSiteIds) {
      try {
        await sessions[id]?.markAllNotificationsRead();
      } catch (_) {}
    }
    apiUnread = 0;
    for (final n in notifs) {
      n.unread = false;
    }
    for (final n in siteAlerts) {
      n.unread = false;
    }
    for (final g in alertGroups) {
      g.unread = false;
    }
    notifyListeners();
    unawaited(pollAlerts());
  }

  Future<void> _emitDesktopAlerts(List<AlertGroup> groups) async {
    if (groups.isEmpty) {
      _alertsPrimed = true;
      return;
    }
    final prefix = client?.apiBase ?? '';
    final fresh = <AlertGroup>[];
    for (final g in groups) {
      if (_seenEventGroups.add('$prefix|${g.key}')) fresh.add(g);
    }
    for (final n in notifs) {
      _seenAlerts.add('$prefix|${n.id.isEmpty ? eventGroupKey(n) : n.id}');
    }
    unawaited(saveClientPrefs());
    final firstWave = !_alertsPrimed;
    _alertsPrimed = true;
    if (!desktopNotifications) return;
    if (firstWave) {
      final n = unread > 0 ? unread : groups.fold<int>(0, (a, g) => a + g.count);
      await showOsNotification(
        'BitVivid VMS',
        n == 1 ? '1 unread alert' : '$n unread alerts',
      );
      return;
    }
    if (fresh.isEmpty) return;
    if (notifySound != 'off') {
      SystemSound.play(SystemSoundType.alert);
    }
    if (fresh.length > 3) {
      await showOsNotification('BitVivid VMS', '${fresh.length} new alert types');
      return;
    }
    for (final g in fresh) {
      await showOsNotification(
        g.headline,
        g.body.isEmpty ? '${g.count} detection${g.count == 1 ? '' : 's'}' : g.body,
      );
    }
  }

  void refreshStats() {
    rssBytes = ProcessInfo.currentRss;
    try {
      final m = sampleSystemMetrics();
      cpuPct = m.cpuPct;
      ramPct = m.ramPct;
      netMbps = m.netMbps;
      gpuPct = m.gpuPct;
    } catch (_) {}
    notifyListeners();
  }

  Future<void> sendPtz(String action) async {
    final cam = selectedCamera;
    final c = clientFor(cam);
    if (cam == null || c == null) {
      ptzStatus = 'Select a PTZ camera first';
      notifyListeners();
      return;
    }
    try {
      await c.ptz(cam.id, action, (ptzSpeed / 8).clamp(0.1, 1.0));
      ptzStatus = '${cam.name} · $action';
    } catch (e) {
      ptzStatus = 'PTZ failed: $e';
    }
    notifyListeners();
  }
}
