import 'dart:ffi';
import 'dart:io';

/// 精确读取当前 n2n 虚拟网卡的系统级收发字节计数 `[txBytes, rxBytes]`：
/// - Windows：通过 `iphlpapi.dll` `GetIfEntry` 读取（1 字节精度，零子进程，兼容 v26 与 v2）
/// - Linux：读取 `/sys/class/net/<iface>/statistics/{tx_bytes,rx_bytes}`
/// - 其他平台或未匹配到网卡时返回 `null`，交由上层回退管理端口 `Tx/rx:`
class DesktopNetStatsReader {
  DesktopNetStatsReader();

  int? _cachedWinIfIndex;
  String? _cachedLinuxIfName;
  String _cachedTargetIp = '';

  // Windows MIB_IFROW 偏移（x64 固定 ABI）
  static const int _mibIfRowSize = 860;
  static const int _offsetDwIndex = 512;
  static const int _offsetDwInOctets = 552;
  static const int _offsetDwOutOctets = 576;

  DynamicLibrary? _iphlpapi;
  DynamicLibrary? _msvcrt;
  int Function(Pointer<Uint8>)? _getIfEntry;
  Pointer<Uint8> Function(int, int)? _calloc;
  void Function(Pointer<Uint8>)? _free;

  void reset() {
    _cachedWinIfIndex = null;
    _cachedLinuxIfName = null;
    _cachedTargetIp = '';
  }

  /// 根据虚拟 IPv4 查找并读取 `[txBytes, rxBytes]`
  Future<List<int>?> readTxRxByIp(String virtualIpOrCidr) async {
    final String ip = virtualIpOrCidr.split('/').first.trim();
    if (ip.isEmpty || ip == 'dhcp') {
      return null;
    }

    if (ip != _cachedTargetIp) {
      reset();
      _cachedTargetIp = ip;
    }

    if (Platform.isWindows) {
      return _readWindows(ip);
    }
    if (Platform.isLinux) {
      return _readLinux(ip);
    }
    return null;
  }

  Future<List<int>?> _findInterfaceIndexOrName(String targetIp) async {
    try {
      final List<NetworkInterface> list = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final NetworkInterface iface in list) {
        for (final InternetAddress addr in iface.addresses) {
          if (addr.address == targetIp) {
            _cachedWinIfIndex = iface.index;
            _cachedLinuxIfName = iface.name;
            return <int>[iface.index];
          }
        }
      }
    } catch (_) {}
    return null;
  }

  bool _ensureWindowsFfi() {
    if (_getIfEntry != null && _calloc != null && _free != null) {
      return true;
    }
    try {
      _iphlpapi ??= DynamicLibrary.open('iphlpapi.dll');
      _msvcrt ??= DynamicLibrary.open('msvcrt.dll');
      _getIfEntry = _iphlpapi!
          .lookupFunction<Uint32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>(
        'GetIfEntry',
      );
      _calloc = _msvcrt!
          .lookupFunction<Pointer<Uint8> Function(IntPtr, IntPtr), Pointer<Uint8> Function(int, int)>(
        'calloc',
      );
      _free = _msvcrt!
          .lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>(
        'free',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<int>?> _readWindows(String targetIp) async {
    if (!_ensureWindowsFfi()) {
      return null;
    }
    if (_cachedWinIfIndex == null) {
      await _findInterfaceIndexOrName(targetIp);
      if (_cachedWinIfIndex == null) {
        return null;
      }
    }

    final Pointer<Uint8> buf = _calloc!(1, _mibIfRowSize);
    try {
      final Pointer<Uint32> u32 = buf.cast<Uint32>();
      u32[_offsetDwIndex ~/ 4] = _cachedWinIfIndex!;
      final int rc = _getIfEntry!(buf);
      if (rc != 0) {
        _cachedWinIfIndex = null;
        return null;
      }
      final int rx = u32[_offsetDwInOctets ~/ 4];
      final int tx = u32[_offsetDwOutOctets ~/ 4];
      return <int>[tx, rx];
    } finally {
      _free!(buf);
    }
  }

  Future<List<int>?> _readLinux(String targetIp) async {
    if (_cachedLinuxIfName == null) {
      await _findInterfaceIndexOrName(targetIp);
      if (_cachedLinuxIfName == null) {
        return null;
      }
    }
    try {
      final String base = '/sys/class/net/$_cachedLinuxIfName/statistics';
      final File txFile = File('$base/tx_bytes');
      final File rxFile = File('$base/rx_bytes');
      if (!txFile.existsSync() || !rxFile.existsSync()) {
        _cachedLinuxIfName = null;
        return null;
      }
      final int tx = int.parse((await txFile.readAsString()).trim());
      final int rx = int.parse((await rxFile.readAsString()).trim());
      return <int>[tx, rx];
    } catch (_) {
      _cachedLinuxIfName = null;
      return null;
    }
  }
}
