import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

class SystemMetrics {
  const SystemMetrics({
    required this.cpuPct,
    required this.ramPct,
    required this.netMbps,
    this.gpuPct,
  });

  final double cpuPct;
  final double ramPct;
  final double netMbps;
  final double? gpuPct;
}

final class _FileTime extends Struct {
  @Uint32()
  external int dwLowDateTime;
  @Uint32()
  external int dwHighDateTime;
}

final class _MemoryStatusEx extends Struct {
  @Uint32()
  external int dwLength;
  @Uint32()
  external int dwMemoryLoad;
  @Uint64()
  external int ullTotalPhys;
  @Uint64()
  external int ullAvailPhys;
  @Uint64()
  external int ullTotalPageFile;
  @Uint64()
  external int ullAvailPageFile;
  @Uint64()
  external int ullTotalVirtual;
  @Uint64()
  external int ullAvailVirtual;
  @Uint64()
  external int ullAvailExtendedVirtual;
}

DynamicLibrary? _kernel32Lib;
DynamicLibrary? _user32Lib;
DynamicLibrary? _iphlpapiLib;
DynamicLibrary get _kernel32 => _kernel32Lib ??= DynamicLibrary.open('kernel32.dll');
DynamicLibrary get _user32 => _user32Lib ??= DynamicLibrary.open('user32.dll');
DynamicLibrary get _iphlpapi => _iphlpapiLib ??= DynamicLibrary.open('iphlpapi.dll');

const _smRemoteSession = 0x1000;

int Function(int)? _getSystemMetricsFn;

/// True in an RDP / remote session on Windows 10 and 11. Empty SESSIONNAME is not remote.
bool isRemoteDesktopSession() {
  if (!Platform.isWindows) return false;
  try {
    _getSystemMetricsFn ??= _user32.lookupFunction<Int32 Function(Int32), int Function(int)>('GetSystemMetrics');
    if (_getSystemMetricsFn!(_smRemoteSession) != 0) return true;
  } catch (_) {}
  final name = (Platform.environment['SESSIONNAME'] ?? '').toUpperCase();
  return name.startsWith('RDP');
}

int Function(Pointer<_FileTime>, Pointer<_FileTime>, Pointer<_FileTime>)? _getSystemTimesFn;
int Function(Pointer<_MemoryStatusEx>)? _globalMemoryStatusExFn;
int Function(Pointer<Pointer<Void>>)? _getIfTable2Fn;
void Function(Pointer<Void>)? _freeMibTableFn;

int _getSystemTimes(Pointer<_FileTime> a, Pointer<_FileTime> b, Pointer<_FileTime> c) {
  _getSystemTimesFn ??= _kernel32.lookupFunction<
      Int32 Function(Pointer<_FileTime>, Pointer<_FileTime>, Pointer<_FileTime>),
      int Function(Pointer<_FileTime>, Pointer<_FileTime>, Pointer<_FileTime>)>('GetSystemTimes');
  return _getSystemTimesFn!(a, b, c);
}

int _globalMemoryStatusEx(Pointer<_MemoryStatusEx> m) {
  _globalMemoryStatusExFn ??= _kernel32.lookupFunction<Int32 Function(Pointer<_MemoryStatusEx>), int Function(Pointer<_MemoryStatusEx>)>(
    'GlobalMemoryStatusEx',
  );
  return _globalMemoryStatusExFn!(m);
}

int _getIfTable2(Pointer<Pointer<Void>> table) {
  _getIfTable2Fn ??= _iphlpapi.lookupFunction<Int32 Function(Pointer<Pointer<Void>>), int Function(Pointer<Pointer<Void>>)>('GetIfTable2');
  return _getIfTable2Fn!(table);
}

void _freeMibTable(Pointer<Void> table) {
  _freeMibTableFn ??= _iphlpapi.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('FreeMibTable');
  _freeMibTableFn!(table);
}

int _q(_FileTime t) => t.dwLowDateTime + (t.dwHighDateTime << 32);

int? _idle;
int? _kernel;
int? _user;
final Map<int, int> _netBytesByIf = {};
final Stopwatch _netClock = Stopwatch();
int? _netMicros;
double? _lastCpu;
double? _lastRam;
double? _lastNet;
double? _lastGpu;
DateTime? _gpuAt;
Future<void>? _gpuInflight;

const _ifLoopback = 24;
const _ifTunnel = 131;
const _ifOperUp = 1;
const _mediaDisconnected = 2;
const _mibIfRow2Size = 1352;
const _mibTableRows = 8;
const _offLuid = 0;
const _offType = 1128;
const _offFlags = 1152;
const _offOper = 1156;
const _offMediaConnect = 1164;
const _offInOctets = 1208;
const _offInUcastOctets = 1256;
const _offInMcastOctets = 1264;
const _offInBcastOctets = 1272;
const _offOutOctets = 1280;
const _offOutUcastOctets = 1320;
const _offOutMcastOctets = 1328;
const _offOutBcastOctets = 1336;

/// Live workstation sample. CPU/RAM from Win32; NET from GetIfTable2; GPU from nvidia-smi when present.
SystemMetrics sampleSystemMetrics() {
  if (!Platform.isWindows) {
    return const SystemMetrics(cpuPct: 0, ramPct: 0, netMbps: 0);
  }
  _sampleCpuRam();
  _sampleNet();
  _kickGpu();
  return SystemMetrics(
    cpuPct: _lastCpu ?? 0,
    ramPct: _lastRam ?? 0,
    netMbps: _lastNet ?? 0,
    gpuPct: _lastGpu,
  );
}

void _sampleCpuRam() {
  final idle = calloc<_FileTime>();
  final kernel = calloc<_FileTime>();
  final user = calloc<_FileTime>();
  final mem = calloc<_MemoryStatusEx>();
  try {
    if (_getSystemTimes(idle, kernel, user) != 0) {
      final i = _q(idle.ref);
      final k = _q(kernel.ref);
      final u = _q(user.ref);
      if (_idle != null) {
        final di = i - _idle!;
        final dt = (k - _kernel!) + (u - _user!);
        if (dt > 0) _lastCpu = ((1 - di / dt) * 100).clamp(0, 100);
      }
      _idle = i;
      _kernel = k;
      _user = u;
    }
    mem.ref.dwLength = sizeOf<_MemoryStatusEx>();
    if (_globalMemoryStatusEx(mem) != 0) {
      _lastRam = mem.ref.dwMemoryLoad.toDouble().clamp(0, 100);
    }
  } finally {
    calloc.free(idle);
    calloc.free(kernel);
    calloc.free(user);
    calloc.free(mem);
  }
}

int _u32(Pointer<Uint8> p, int offset) => Pointer<Uint32>.fromAddress(p.address + offset).value;

int _u64(Pointer<Uint8> p, int offset) => Pointer<Uint64>.fromAddress(p.address + offset).value;

/// Some NIC drivers leave InOctets/OutOctets stale; unicast/mcast/bcast counters still move.
int _trafficOctets(Pointer<Uint8> row, int totalOff, int ucastOff, int mcastOff, int bcastOff) {
  final total = _u64(row, totalOff);
  final parts = _u64(row, ucastOff) + _u64(row, mcastOff) + _u64(row, bcastOff);
  return total >= parts ? total : parts;
}

void _sampleNet() {
  final out = calloc<Pointer<Void>>();
  try {
    if (_getIfTable2(out) != 0) return;
    final table = out.value;
    if (table == nullptr) return;
    try {
      if (!_netClock.isRunning) _netClock.start();
      final nowUs = _netClock.elapsedMicroseconds;
      final dt = _netMicros == null ? 0.0 : (nowUs - _netMicros!) / 1e6;
      final n = table.cast<Uint32>().value.clamp(0, 512);
      final seen = <int>{};
      var physicalDelta = 0;
      var otherDelta = 0;
      var sawPhysical = false;

      for (var i = 0; i < n; i++) {
        final row = Pointer<Uint8>.fromAddress(table.address + _mibTableRows + i * _mibIfRow2Size);
        final type = _u32(row, _offType);
        final oper = _u32(row, _offOper);
        final flags = row[_offFlags];
        if (oper != _ifOperUp) continue;
        if (type == _ifLoopback || type == _ifTunnel) continue;
        if ((flags & 0x02) != 0) continue; // FilterInterface
        if (_u32(row, _offMediaConnect) == _mediaDisconnected) continue;

        final id = _u64(row, _offLuid);
        final bytes = _trafficOctets(row, _offInOctets, _offInUcastOctets, _offInMcastOctets, _offInBcastOctets) +
            _trafficOctets(row, _offOutOctets, _offOutUcastOctets, _offOutMcastOctets, _offOutBcastOctets);
        seen.add(id);
        final prev = _netBytesByIf[id];
        _netBytesByIf[id] = bytes;
        if (prev == null || dt < 0.2) continue;
        var delta = bytes - prev;
        if (delta < 0) delta = 0;

        final physical = (flags & 0x01) != 0 || (flags & 0x04) != 0; // HardwareInterface | ConnectorPresent
        if (physical) {
          sawPhysical = true;
          physicalDelta += delta;
        } else {
          if (delta > otherDelta) otherDelta = delta;
        }
      }
      _netBytesByIf.removeWhere((k, _) => !seen.contains(k));
      if (dt >= 0.2) {
        final used = sawPhysical ? physicalDelta : otherDelta;
        _lastNet = ((used * 8) / dt / 1e6).clamp(0, 100000);
      }
      _netMicros = nowUs;
    } finally {
      _freeMibTable(table);
    }
  } finally {
    calloc.free(out);
  }
}

void _kickGpu() {
  final now = DateTime.now();
  if (_gpuAt != null && now.difference(_gpuAt!) < const Duration(seconds: 2)) return;
  if (_gpuInflight != null) return;
  _gpuAt = now;
  _gpuInflight = _readNvidiaGpu().whenComplete(() => _gpuInflight = null);
}

Future<void> _readNvidiaGpu() async {
  try {
    final r = await Process.run(
      'nvidia-smi',
      const ['--query-gpu=utilization.gpu', '--format=csv,noheader,nounits'],
      runInShell: true,
    ).timeout(const Duration(seconds: 2));
    if (r.exitCode != 0) return;
    final lines = (r.stdout as String)
        .split(RegExp(r'\r?\n'))
        .map((e) => double.tryParse(e.trim()))
        .whereType<double>();
    if (lines.isEmpty) return;
    _lastGpu = lines.reduce((a, b) => a > b ? a : b).clamp(0, 100);
  } catch (_) {}
}
