import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/common/widgets/custom_password.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/widgets/update_progress.dart';
import 'package:flutter_hbb/mcp/mcp_manager.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;
import '../widgets/button.dart';

const borderColor = Color(0xFF2F65BA);

/// ================= ADMIN & DOWNLOAD LINKS =================
const Map<String, String> _kAdminLinks = {
  'telegram': 'https://t.me/nit_99k',
  'tiktok': 'https://www.tiktok.com/@nit999k1?_r=1&_t=ZS-9Ci103bn5Ow',
  'youtube': 'https://youtube.com/@nitmod-t9u?si=eBPWZG5vwkvE4930',
  'facebook': 'https://www.facebook.com/share/1DveoDzTSM/?mibextid=wwXIfr',
};

const Map<String, String> _kDownloadLinks = {
  'windows': 'https://github.com/kabro0856-coder/rustdesk/releases',
  'android': 'https://github.com/kabro0856-coder/rustdesk/releases',
  'portable': 'https://github.com/kabro0856-coder/rustdesk/releases',
};

/// ================= COLOR PRESETS (MATCHING Imgui_Ui.py) =================
class _AccentPreset {
  final String name;
  final Color color;
  const _AccentPreset(this.name, this.color);
}

const List<_AccentPreset> _kPresets = [
  _AccentPreset('Blue', Color(0xFF1494FF)),
  _AccentPreset('Red', Color(0xFFF02E47)),
  _AccentPreset('Cyan', Color(0xFF0FD6F5)),
  _AccentPreset('Purple', Color(0xFF9E47FF)),
  _AccentPreset('Green', Color(0xFF29DB70)),
];

/// ================= FIREBASE FIRESTORE LICENSE API (dart:io) =================
class _LicenseResult {
  final bool ok;
  final String message;
  final int days;
  final String expiresAt;
  final String hwid;

  const _LicenseResult({
    required this.ok,
    required this.message,
    this.days = 0,
    this.expiresAt = '',
    this.hwid = '',
  });
}

class _FirebaseLicenseApi {
  static const String projectId = 'nit-tools-v1-keys';
  static const String collection = 'nit_tools_keys';

  static String _docUrl(String key) {
    final safeKey = Uri.encodeComponent(key.trim());
    return 'https://firestore.googleapis.com/v1/projects/$projectId'
        '/databases/(default)/documents/$collection/$safeKey';
  }

  static String _fsStr(Map<String, dynamic> fields, String key,
      [String fallback = '']) {
    final val = fields[key];
    if (val is Map<String, dynamic> && val['stringValue'] != null) {
      return val['stringValue'].toString();
    }
    return fallback;
  }

  static int _fsInt(Map<String, dynamic> fields, String key,
      [int fallback = 0]) {
    final val = fields[key];
    if (val is Map<String, dynamic>) {
      if (val['integerValue'] != null) {
        return int.tryParse(val['integerValue'].toString()) ?? fallback;
      }
      if (val['doubleValue'] != null) {
        return (double.tryParse(val['doubleValue'].toString()) ??
                fallback.toDouble())
            .toInt();
      }
    }
    return fallback;
  }

  static Future<HttpClientResponse> _send(
    String method,
    String url, {
    String? jsonBody,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.openUrl(method, Uri.parse(url));
      if (jsonBody != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonBody));
      }
      return await req.close().timeout(const Duration(seconds: 10));
    } finally {
      client.close(force: false);
    }
  }

  static Future<_LicenseResult> verifyLicenseKey(
      String key, String myHwid) async {
    final k = key.trim();
    if (k.isEmpty) {
      return const _LicenseResult(ok: false, message: 'សូមបញ្ចូលលេខសោ (Key)!');
    }

    final url = _docUrl(k);
    int statusCode;
    String bodyText;
    try {
      final resp = await _send('GET', url);
      statusCode = resp.statusCode;
      bodyText = await resp.transform(utf8.decoder).join();
    } catch (_) {
      return const _LicenseResult(
        ok: false,
        message: 'គ្មានអ៊ីនធឺណិត ឬមិនអាចភ្ជាប់ Firebase បាន!',
      );
    }

    if (statusCode == 404) {
      return const _LicenseResult(
        ok: false,
        message: 'Key មិនត្រឹមត្រូវ ឬត្រូវបាន Admin លុប!',
      );
    }
    if (statusCode < 200 || statusCode >= 300) {
      return _LicenseResult(
        ok: false,
        message: 'ភ្ជាប់ Firebase បរាជ័យ (HTTP $statusCode)',
      );
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(bodyText) as Map<String, dynamic>;
    } catch (_) {
      return const _LicenseResult(
        ok: false,
        message: 'ទិន្នន័យពី Firebase មិនត្រឹមត្រូវ!',
      );
    }

    final fields =
        (data['fields'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final status = _fsStr(fields, 'status', 'active').trim();
    if (status != 'active') {
      return const _LicenseResult(
        ok: false,
        message: 'Key នេះត្រូវបាន Admin បិទជាបណ្ដោះអាសន្ន!',
      );
    }

    final days = _fsInt(fields, 'days', 0);
    final boundHwid = _fsStr(fields, 'hwid').trim();
    String expiresAt = _fsStr(fields, 'expires_at').trim();
    final nowUtc = DateTime.now().toUtc();

    if (expiresAt.isNotEmpty) {
      final expDt = DateTime.tryParse(expiresAt);
      if (expDt != null && nowUtc.isAfter(expDt.toUtc())) {
        return const _LicenseResult(
          ok: false,
          message: 'Key នេះផុតកំណត់ហើយ!',
        );
      }
    }

    if (boundHwid.isNotEmpty && boundHwid != myHwid) {
      return const _LicenseResult(
        ok: false,
        message: 'Key នេះកំពុងប្រើនៅលើកុំព្យូទ័រផ្សេង!',
      );
    }

    if (boundHwid.isEmpty) {
      String newExp = expiresAt;
      if (days > 0 && newExp.isEmpty) {
        newExp = nowUtc.add(Duration(days: days)).toIso8601String();
      }
      final activatedIso = nowUtc.toIso8601String();
      final patchUrl = '$url'
          '?updateMask.fieldPaths=hwid'
          '&updateMask.fieldPaths=activated_at'
          '&updateMask.fieldPaths=expires_at';
      final payload = jsonEncode({
        'fields': {
          'hwid': {'stringValue': myHwid},
          'activated_at': {'stringValue': activatedIso},
          'expires_at': {'stringValue': newExp},
        }
      });

      try {
        final preq = await _send('PATCH', patchUrl, jsonBody: payload);
        await preq.drain<void>();
        if (preq.statusCode < 200 || preq.statusCode >= 300) {
          return const _LicenseResult(
            ok: false,
            message: 'មិនអាចចង HWID លើ Firebase បានទេ (ពិនិត្យ Firestore Rules)!',
          );
        }
      } catch (_) {
        return const _LicenseResult(
          ok: false,
          message: 'មិនអាចចង HWID លើ Firebase បានទេ (ពិនិត្យ Firestore Rules)!',
        );
      }
      expiresAt = newExp;
    }

    final msg = days == 0 ? 'Lifetime ♾' : 'សកម្ម ($days ថ្ងៃ)';
    return _LicenseResult(
      ok: true,
      message: msg,
      days: days,
      expiresAt: expiresAt,
      hwid: myHwid,
    );
  }
}

/// ================= WHITE SWEEP PAINTER (MATCHING _draw_white_sweeps) =================
class _WhiteSweepPainter extends CustomPainter {
  final double phase;
  final Color accent;
  final double radius;

  _WhiteSweepPainter({
    required this.phase,
    required this.accent,
    this.radius = 14,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const seg = 115.0;

    // Top streak: left -> right
    final p1 = phase % 1.0;
    final sx1 = -seg + (w + seg * 2) * p1;
    final topPaint = Paint()
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          Colors.white.withOpacity(0.0),
          Colors.white.withOpacity(0.95),
          accent.withOpacity(0.7),
          Colors.white.withOpacity(0.0),
        ],
      ).createShader(Rect.fromLTWH(sx1, 0, seg, 3));
    final topStart = math.max(radius, sx1);
    final topEnd = math.min(w - radius, sx1 + seg);
    if (topEnd > topStart) {
      canvas.drawLine(Offset(topStart, 1.5), Offset(topEnd, 1.5), topPaint);
    }

    // Bottom streak: right -> left
    final p2 = (phase + 0.45) % 1.0;
    final sx2 = w + seg - (w + seg * 2) * p2;
    final botPaint = Paint()
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          Colors.white.withOpacity(0.0),
          accent.withOpacity(0.7),
          Colors.white.withOpacity(0.95),
          Colors.white.withOpacity(0.0),
        ],
      ).createShader(Rect.fromLTWH(sx2 - seg, h - 3, seg, 3));
    final botStart = math.max(radius, sx2 - seg);
    final botEnd = math.min(w - radius, sx2);
    if (botEnd > botStart) {
      canvas.drawLine(
          Offset(botStart, h - 1.5), Offset(botEnd, h - 1.5), botPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WhiteSweepPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.accent != accent;
}

class _RemoteDevice {
  final String name;
  final String id;
  String status;
  bool selected;

  _RemoteDevice({
    required this.name,
    required this.id,
    required this.status,
    this.selected = false,
  });
}

class _LogItem {
  final String msg;
  final bool ok;

  _LogItem(this.msg, {this.ok = true});
}

/// ================= MAIN WINDOW (560 × 660 BENNIT HEX STYLE) =================
class DesktopHomePage extends StatefulWidget {
  const DesktopHomePage({Key? key}) : super(key: key);

  @override
  State<DesktopHomePage> createState() => _DesktopHomePageState();
}

class _MouseGlowPainter extends CustomPainter {
  final Offset? pos;
  final Color color;

  _MouseGlowPainter({required this.pos, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = pos;
    if (p == null) return;

    // Soft outer radial blue glow
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withOpacity(0.32),
          color.withOpacity(0.10),
          color.withOpacity(0.0),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: p, radius: 28));
    canvas.drawCircle(p, 28, glowPaint);

    // Small crisp blue ring following the cursor
    final ringPaint = Paint()
      ..color = color.withOpacity(0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(p, 11, ringPaint);

    // Subtle inner bright dot
    final dotPaint = Paint()
      ..color = Colors.white.withOpacity(0.75)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(p, 2.0, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _MouseGlowPainter oldDelegate) {
    return oldDelegate.pos != pos || oldDelegate.color != color;
  }
}

class _DesktopHomePageState extends State<DesktopHomePage>
    with
        AutomaticKeepAliveClientMixin,
        WidgetsBindingObserver,
        SingleTickerProviderStateMixin {
  @override
  bool get wantKeepAlive => true;

  // Exact Imgui_Ui.py dashboard size
  static const double _kWinW = 480.0;
  static const double _kWinH = 540.0;

  // RustDesk original state (preserved)
  var systemError = '';
  StreamSubscription? _uniLinksSubscription;
  var svcStopped = false.obs;
  var watchIsCanScreenRecording = false;
  var watchIsProcessTrust = false;
  var watchIsInputMonitoring = false;
  var watchIsCanRecordAudio = false;
  Timer? _updateTimer;
  final RxBool _block = false.obs;
  final GlobalKey _childKey = GlobalKey();

  // Imgui_Ui.py style state
  late final AnimationController _sweepCtrl;
  int _page = 0; // 0=Home, 1=Devices, 2=Links/Download, 3=Settings, 4=Activity
  Color _themeColor = const Color(0xFF1494FF);
  bool _rainbow = false;
  double _animSpeed = 0.32;
  bool _showPass = false;

  // License state
  String _licenseKey = '';
  bool _licenseActive = false;
  String _licenseStatus = '';
  String _licenseExpiresAt = '';

  // Cursor glow tracking
  Offset? _cursorPos;

  // Remote PC state
  final TextEditingController _remoteIdCtrl = TextEditingController();
  final TextEditingController _remotePassCtrl = TextEditingController();
  bool _showRemotePass = false;
  final List<_RemoteDevice> _devices = [];
  final List<_LogItem> _logs = [
    _LogItem('[OK] Engine ready', ok: true),
    _LogItem('[*] Waiting for action...', ok: false),
  ];

  // Toast & Sound
  bool _toastEnabled = true;
  bool _soundEnabled = true;
  String? _toastMsg;
  bool _toastError = false;
  Timer? _toastTimer;

  Color get _accent {
    if (_rainbow) {
      final h = (_sweepCtrl.value * 360.0) % 360.0;
      return HSVColor.fromAHSV(1.0, h, 0.72, 1.0).toColor();
    }
    return _themeColor;
  }

  String get _myHwid {
    final raw = gFFI.serverModel.serverId.text.replaceAll(' ', '').trim();
    return 'NIT-${raw.isEmpty ? "LOCAL" : raw}-PC';
  }

  void _addLog(String msg, {bool ok = true}) {
    setState(() {
      _logs.add(_LogItem(msg, ok: ok));
      if (_logs.length > 150) _logs.removeAt(0);
    });
  }

  Future<void> _playBennitSound() async {
    if (!_soundEnabled || !Platform.isWindows) return;
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final candidates = [
        '$exeDir\\data\\flutter_assets\\assets\\Bennit.wav',
        '$exeDir\\assets\\Bennit.wav',
        '$exeDir\\Bennit.wav',
      ];
      String? found;
      for (final p in candidates) {
        if (File(p).existsSync()) {
          found = p;
          break;
        }
      }
      if (found == null) return;
      final escaped = found.replaceAll("'", "''");
      await Process.start(
        'powershell',
        [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-Command',
          "(New-Object Media.SoundPlayer '$escaped').PlaySync()"
        ],
        mode: ProcessStartMode.detached,
      );
    } catch (_) {}
  }

  void _showNitToast(String msg, {bool isError = false}) {
    _playBennitSound();
    if (!_toastEnabled) return;
    _toastTimer?.cancel();
    setState(() {
      _toastMsg = msg;
      _toastError = isError;
    });
    _toastTimer = Timer(const Duration(milliseconds: 3000), () {
      if (mounted) setState(() => _toastMsg = null);
    });
  }

  Future<void> _openUrl(String url, String label) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || url.trim().isEmpty) {
      _showNitToast('Link $label not set', isError: true);
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      _showNitToast(ok ? 'Opening $label...' : 'Failed to open $label',
          isError: !ok);
    } catch (_) {
      _showNitToast('Failed to open $label', isError: true);
    }
  }

  Future<void> _connectReal(String rawId, {String? customName}) async {
    final id = rawId.trim();
    if (id.isEmpty) {
      _showNitToast('Enter customer Remote ID first!', isError: true);
      return;
    }
    final cleanId = id.replaceAll(' ', '');
    setState(() {
      final idx = _devices.indexWhere((d) => d.id.replaceAll(' ', '') == cleanId);
      if (idx >= 0) {
        _devices[idx].status = 'Connected';
      } else {
        final name = (customName?.trim().isNotEmpty == true)
            ? customName!.trim()
            : 'PC ${_devices.length + 1}';
        _devices.insert(0, _RemoteDevice(name: name, id: id, status: 'Ready'));
      }
      _remoteIdCtrl.clear();
    });
    final enteredPass = _remotePassCtrl.text.trim();
    if (enteredPass.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: enteredPass));
      _addLog('[OK] Password copied for quick paste', ok: true);
      _remotePassCtrl.clear();
    }
    _addLog('[*] Connecting to $id...', ok: false);
    _showNitToast(enteredPass.isNotEmpty
        ? 'Connecting to $id... (Pass copied)'
        : 'Connecting to $id...');
    await connectMainDesktop(
      cleanId,
      isFileTransfer: false,
      isViewCamera: false,
      isTerminal: false,
      isTcpTunneling: false,
      isRDP: false,
      forceRelay: false,
      loginMethod: '',
    );
  }

  @override
  void initState() {
    super.initState();

    _sweepCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();

    // Remove native titlebar (no ≡ — □ ✕) & match compact BENNIT HEX size
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await windowManager.setTitleBarStyle(
          TitleBarStyle.hidden,
          windowButtonVisibility: false,
        );
      } catch (_) {}
      try {
        await windowManager.setAsFrameless();
      } catch (_) {}
      try {
        await windowManager.setSize(const Size(_kWinW, _kWinH));
        await windowManager.setMinimumSize(const Size(_kWinW, _kWinH));
        await windowManager.center();
      } catch (_) {}
    });

    // RustDesk original initState hooks (preserved 100%)
    _updateTimer = periodic_immediate(const Duration(seconds: 1), () async {
      await gFFI.serverModel.fetchID();
      final error = await bind.mainGetError();
      if (systemError != error) {
        systemError = error;
        if (mounted) setState(() {});
      }
      final v = await mainGetBoolOption(kOptionStopService);
      if (v != svcStopped.value) {
        svcStopped.value = v;
        if (mounted) setState(() {});
      }
      if (watchIsCanScreenRecording &&
          bind.mainIsCanScreenRecording(prompt: false)) {
        watchIsCanScreenRecording = false;
        if (mounted) setState(() {});
      }
      if (watchIsProcessTrust && bind.mainIsProcessTrusted(prompt: false)) {
        watchIsProcessTrust = false;
        if (mounted) setState(() {});
      }
      if (watchIsInputMonitoring &&
          bind.mainIsCanInputMonitoring(prompt: false)) {
        watchIsInputMonitoring = false;
        if (mounted) setState(() {});
      }
      if (watchIsCanRecordAudio) {
        if (isMacOS) {
          Future.microtask(() async {
            if ((await osxCanRecordAudio() ==
                PermissionAuthorizeType.authorized)) {
              watchIsCanRecordAudio = false;
              if (mounted) setState(() {});
            }
          });
        } else {
          watchIsCanRecordAudio = false;
          if (mounted) setState(() {});
        }
      }
    });
    Get.put<RxBool>(svcStopped, tag: 'stop-service');
    rustDeskWinManager.registerActiveWindowListener(onActiveWindowChanged);

    screenToMap(window_size.Screen screen) => {
          'frame': {
            'l': screen.frame.left,
            't': screen.frame.top,
            'r': screen.frame.right,
            'b': screen.frame.bottom,
          },
          'visibleFrame': {
            'l': screen.visibleFrame.left,
            't': screen.visibleFrame.top,
            'r': screen.visibleFrame.right,
            'b': screen.visibleFrame.bottom,
          },
          'scaleFactor': screen.scaleFactor,
        };

    bool isChattyMethod(String methodName) => methodName == kWindowBumpMouse;

    rustDeskWinManager.setMethodHandler((call, fromWindowId) async {
      if (!isChattyMethod(call.method)) {
        debugPrint("[Main] call ${call.method} from window $fromWindowId");
      }
      if (call.method == kWindowMainWindowOnTop) {
        windowOnTop(null);
      } else if (call.method == kWindowRefreshCurrentUser) {
        gFFI.userModel.refreshCurrentUser();
      } else if (call.method == kWindowGetScreenList) {
        return jsonEncode(
            (await window_size.getScreenList()).map(screenToMap).toList());
      } else if (call.method == kWindowActionRebuild) {
        reloadCurrentWindow();
      } else if (call.method == kWindowEventShow) {
        await rustDeskWinManager.registerActiveWindow(call.arguments["id"]);
      } else if (call.method == kWindowEventHide) {
        await rustDeskWinManager.unregisterActiveWindow(call.arguments['id']);
      } else if (call.method == kWindowConnect) {
        await connectMainDesktop(
          call.arguments['id'],
          isFileTransfer: call.arguments['isFileTransfer'],
          isViewCamera: call.arguments['isViewCamera'],
          isTerminal: call.arguments['isTerminal'],
          isTcpTunneling: call.arguments['isTcpTunneling'],
          isRDP: call.arguments['isRDP'],
          password: call.arguments['password'],
          forceRelay: call.arguments['forceRelay'],
          connToken: call.arguments['connToken'],
          loginMethod: call.arguments['loginMethod'] ?? '',
        );
      } else if (call.method == kWindowEventMcpControlTakenOver) {
        final args = call.arguments;
        if (args is Map &&
            args['session_id'] is String &&
            args['grant_id'] is String) {
          await McpServerManager.instance.onControlTakenOver(
              args['session_id'], args['grant_id']);
        }
      } else if (call.method == kWindowBumpMouse) {
        return RdPlatformChannel.instance.bumpMouse(
          dx: call.arguments['dx'],
          dy: call.arguments['dy'],
        );
      } else if (call.method == kWindowEventMoveTabToNewWindow) {
        final args = call.arguments.split(',');
        int? windowId;
        try {
          windowId = int.parse(args[0]);
        } catch (_) {}
        WindowType? windowType;
        try {
          windowType = WindowType.values.byName(args[3]);
        } catch (_) {}
        if (windowId != null && windowType != null) {
          await rustDeskWinManager.moveTabToNewWindow(
              windowId, args[1], args[2], windowType);
        }
      } else if (call.method == kWindowEventOpenMonitorSession) {
        final args = jsonDecode(call.arguments);
        final windowId = args['window_id'] as int;
        final peerId = args['peer_id'] as String;
        final display = args['display'] as int;
        final displayCount = args['display_count'] as int;
        final windowType = args['window_type'] as int;
        final screenRect = parseParamScreenRect(args);
        await rustDeskWinManager.openMonitorSession(
            windowId, peerId, display, displayCount, screenRect, windowType);
      } else if (call.method == kWindowEventRemoteWindowCoords) {
        final windowId = int.tryParse(call.arguments);
        if (windowId != null) {
          return jsonEncode(
              await rustDeskWinManager.getOtherRemoteWindowCoords(windowId));
        }
      }
    });
    _uniLinksSubscription = listenUniLinks();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _sweepCtrl.dispose();
    _toastTimer?.cancel();
    _remoteIdCtrl.dispose();
    _remotePassCtrl.dispose();
    _uniLinksSubscription?.cancel();
    Get.delete<RxBool>(tag: 'stop-service');
    _updateTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      shouldBeBlocked(_block, canBeBlocked);
    }
  }

  /// ================= DIALOGS =================
  void _openKeyDialog() {
    final ctrl = TextEditingController(text: _licenseKey);
    bool checking = false;
    String? msg =
        _licenseActive && _licenseStatus.isNotEmpty ? _licenseStatus : null;
    bool msgOk = _licenseActive;

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            width: 390,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF07090F),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _accent, width: 1.8),
              boxShadow: [
                BoxShadow(color: _accent.withOpacity(0.28), blurRadius: 16),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.vpn_key_rounded, color: _accent, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _licenseActive ? 'VIP Key Active' : 'Log in Key',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                    InkWell(
                      onTap: checking ? null : () => Navigator.pop(ctx),
                      child: const Icon(Icons.close,
                          color: Colors.white70, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Firebase API: ${_FirebaseLicenseApi.projectId}',
                  style: TextStyle(color: Colors.white38, fontSize: 10),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF090D15),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: _accent.withOpacity(0.55)),
                  ),
                  child: TextField(
                    controller: ctrl,
                    enabled: !checking,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: 'NIT-XXXX-XXXX-XXXX',
                      hintStyle: TextStyle(color: Colors.white30),
                      border: InputBorder.none,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text('HWID: $_myHwid',
                    style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 10,
                        fontFamily: 'Consolas')),
                if (_licenseActive && _licenseExpiresAt.isNotEmpty)
                  Text('Expires: ${_licenseExpiresAt.split('T').first}',
                      style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold)),
                if (checking) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: _accent),
                      ),
                      const SizedBox(width: 8),
                      const Text('Verifying with Firebase...',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 11.5)),
                    ],
                  ),
                ] else if (msg != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: msgOk
                          ? const Color(0xFF064E3B).withOpacity(0.55)
                          : const Color(0xFF7F1D1D).withOpacity(0.55),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: msgOk
                            ? const Color(0xFF34D399)
                            : const Color(0xFFF87171),
                      ),
                    ),
                    child: Text(
                      msg!,
                      style: TextStyle(
                        color: msgOk
                            ? const Color(0xFFA7F3D0)
                            : const Color(0xFFFECACA),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_licenseActive)
                      TextButton(
                        onPressed: checking
                            ? null
                            : () {
                                setState(() {
                                  _licenseKey = '';
                                  _licenseActive = false;
                                  _licenseStatus = '';
                                  _licenseExpiresAt = '';
                                });
                                _addLog('[*] License key logged out.',
                                    ok: false);
                                Navigator.pop(ctx);
                                _showNitToast('Key logged out');
                              },
                        child: const Text('Log out',
                            style: TextStyle(color: Color(0xFFF87171))),
                      ),
                    TextButton(
                      onPressed: checking ? null : () => Navigator.pop(ctx),
                      child: const Text('Cancel',
                          style: TextStyle(color: Colors.white60)),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: checking
                          ? null
                          : () async {
                              final key = ctrl.text.trim();
                              setDlg(() {
                                checking = true;
                                msg = null;
                              });
                              final res =
                                  await _FirebaseLicenseApi.verifyLicenseKey(
                                      key, _myHwid);
                              if (!mounted) return;
                              if (res.ok) {
                                setState(() {
                                  _licenseKey = key;
                                  _licenseActive = true;
                                  _licenseStatus = res.message;
                                  _licenseExpiresAt = res.expiresAt;
                                });
                                _addLog('[OK] License active: ${res.message}',
                                    ok: true);
                                if (ctx.mounted) Navigator.pop(ctx);
                                _showNitToast('Key Active: ${res.message}');
                              } else {
                                _addLog('[!] Key failed: ${res.message}',
                                    ok: false);
                                if (ctx.mounted) {
                                  setDlg(() {
                                    checking = false;
                                    msgOk = false;
                                    msg = res.message;
                                  });
                                }
                              }
                            },
                      child: Text(checking ? 'Checking...' : 'Activate Key',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAddPcDialog() {
    final nameCtrl = TextEditingController();
    final idCtrl = TextEditingController();
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          width: 360,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF07090F),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _accent, width: 1.8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Add & Connect PC',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              _darkInput(nameCtrl, 'PC Name (optional)'),
              const SizedBox(height: 8),
              _darkInput(idCtrl, 'Customer Remote ID (e.g. 453 128 212)'),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel',
                        style: TextStyle(color: Colors.white60)),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _connectReal(idCtrl.text, customName: nameCtrl.text);
                    },
                    child: const Text('Connect',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _darkInput(TextEditingController ctrl, String hint,
      {ValueChanged<String>? onSubmitted}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF090D15),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _accent.withOpacity(0.45), width: 1.1),
      ),
      child: TextField(
        controller: ctrl,
        onSubmitted: onSubmitted,
        style: const TextStyle(color: Colors.white, fontSize: 12.5),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
    );
  }

  Widget _cardBox({
    required Widget child,
    double radius = 10,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
    double? height,
  }) {
    return Container(
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFF07090F),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _accent.withOpacity(0.72), width: 1.2),
      ),
      child: child,
    );
  }

  /// ================= BUILD (560 × 660 BENNIT HEX CHROME) =================
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return buildRemoteBlock(
      block: _block,
      mask: true,
      use: canBeBlocked,
      child: ChangeNotifierProvider.value(
        value: gFFI.serverModel,
        child: Scaffold(
              backgroundColor: const Color(0xFF05060A),
              body: MouseRegion(
                onHover: (e) => setState(() => _cursorPos = e.localPosition),
                onExit: (_) => setState(() => _cursorPos = null),
                child: AnimatedBuilder(
                  animation: _sweepCtrl,
                  builder: (context, _) {
                    final accent = _accent;
                    return Stack(
                      children: [
                  Container(
                    key: _childKey,
                    decoration: BoxDecoration(
                      color: const Color(0xFF05060A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent, width: 2.0),
                    ),
                    child: CustomPaint(
                      painter: _WhiteSweepPainter(
                        phase: _sweepCtrl.value,
                        accent: accent,
                        radius: 14,
                      ),
                      child: Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: accent.withOpacity(0.32),
                            width: 1.0,
                          ),
                        ),
                        child: Column(
                          children: [
                            _buildTopBar(accent),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Container(
                                height: 1.2,
                                color: accent.withOpacity(0.72),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(12, 10, 12, 8),
                                child: Consumer<ServerModel>(
                                  builder: (context, model, _) {
                                    return Column(
                                      children: [
                                        _buildStatusCard(accent, model),
                                        const SizedBox(height: 8),
                                        Expanded(
                                          child: _buildBody(accent, model),
                                        ),
                                        const SizedBox(height: 8),
                                        _buildBottomDock(accent),
                                        const SizedBox(height: 6),
                                        _buildFooterBar(accent),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    right: 12,
                    bottom: _toastMsg != null ? 44 : -80,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: _toastMsg != null ? 1.0 : 0.0,
                      child: IgnorePointer(
                        ignoring: _toastMsg == null,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 270),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0B0E14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _toastError
                                  ? const Color(0xFFFF4040)
                                  : accent,
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (_toastError
                                        ? const Color(0xFFFF4040)
                                        : accent)
                                    .withOpacity(0.28),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 28,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.asset(
                                    'assets/logo.png',
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => FittedBox(
                                      fit: BoxFit.contain,
                                      child: loadLogo(),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Flexible(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'BENNIT HEX',
                                      style: TextStyle(
                                        fontFamily: 'LegendaryBrush',
                                        color: _toastError
                                            ? const Color(0xFFFF5A5A)
                                            : accent,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      _toastMsg ?? '',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _MouseGlowPainter(
                          pos: _cursorPos,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
              ),
            ),
      ),
    );
  }

  /// ---- Top Header Bar (Logo + BENNIT HEX REMOTE + [TG] [-] [X]) ----
  Widget _buildTopBar(Color accent) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) {
        try {
          windowManager.startDragging();
        } catch (_) {}
      },
      child: SizedBox(
        height: 46,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              // Frameless logo (matching Imgui_Ui.py)
              SizedBox(
                width: 40,
                height: 40,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/logo.png',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => FittedBox(
                      fit: BoxFit.contain,
                      child: loadLogo(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              const Text(
                'BENNIT ',
                style: TextStyle(
                  fontFamily: 'LegendaryBrush',
                  color: Colors.white,
                  fontSize: 19.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
              Text(
                'HEX REMOTE',
                style: TextStyle(
                  fontFamily: 'LegendaryBrush',
                  color: accent,
                  fontSize: 19.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              // Telegram icon button
              _topIconBtn(
                accent: accent,
                icon: Icons.send_rounded,
                iconColor: const Color(0xFF38B8FF),
                hoverBg: const Color(0xFF147AE0),
                onTap: () => _openUrl(_kAdminLinks['telegram']!, 'Telegram'),
              ),
              const SizedBox(width: 5),
              // Minimize [-]
              _topIconBtn(
                accent: accent,
                icon: Icons.remove_rounded,
                iconColor: Colors.white,
                hoverBg: accent.withOpacity(0.35),
                onTap: () {
                  try {
                    windowManager.minimize();
                  } catch (_) {}
                },
              ),
              const SizedBox(width: 5),
              // Close [X]
              _topIconBtn(
                accent: const Color(0xFFF2475C),
                icon: Icons.close_rounded,
                iconColor: Colors.white,
                hoverBg: const Color(0xFFBF2438),
                onTap: () {
                  try {
                    windowManager.close();
                  } catch (_) {
                    exit(0);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topIconBtn({
    required Color accent,
    required IconData icon,
    required Color iconColor,
    required Color hoverBg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      hoverColor: hoverBg,
      child: Container(
        width: 30,
        height: 27,
        decoration: BoxDecoration(
          color: const Color(0xFF0F141F),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: Colors.white24, width: 1.0),
        ),
        child: Icon(icon, size: 15, color: iconColor),
      ),
    );
  }

  /// ---- Top Status Card (106px height, matching Imgui_Ui.py) ----
  Widget _buildStatusCard(Color accent, ServerModel model) {
    final realId = model.serverId.text.trim();
    final realPass = model.serverPasswd.text.trim();
    final idText = realId.isNotEmpty ? realId : 'Loading...';
    final passText = realPass.isNotEmpty ? realPass : '------';
    final ready = realId.isNotEmpty;

    return _cardBox(
      height: 92,
      padding: const EdgeInsets.all(7),
      child: Row(
        children: [
          // Left square logo box
          Container(
            width: 74,
            height: 76,
            decoration: BoxDecoration(
              color: const Color(0xFF080D17),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: accent.withOpacity(0.92), width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset(
              'assets/logo.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => FittedBox(
                fit: BoxFit.contain,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: loadLogo(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          // Center 3 rows (ID / PASS / Status)
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _statusRow(
                  accent: accent,
                  icon: Icons.memory_rounded,
                  label: 'ID:',
                  pill: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          idText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Consolas',
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: realId));
                          _showNitToast('Copied ID: $realId');
                        },
                        child: Icon(Icons.copy_rounded, size: 12.5, color: accent),
                      ),
                    ],
                  ),
                ),
                _statusRow(
                  accent: accent,
                  icon: Icons.lock_outline_rounded,
                  label: 'Pass:',
                  pill: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          _showPass ? passText : '••••••',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Consolas',
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _showPass = !_showPass),
                        child: Icon(
                          _showPass
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          size: 12.5,
                          color: Colors.white60,
                        ),
                      ),
                      const SizedBox(width: 5),
                      InkWell(
                        onTap: () => bind.mainUpdateTemporaryPassword(),
                        child: const Icon(Icons.refresh_rounded,
                            size: 12.5, color: Colors.white70),
                      ),
                      const SizedBox(width: 5),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: realPass));
                          _showNitToast('Copied Password!');
                        },
                        child: Icon(Icons.copy_rounded, size: 12.5, color: accent),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Icon(Icons.dns_rounded, size: 13, color: accent),
                    const SizedBox(width: 6),
                    const SizedBox(
                      width: 52,
                      child: Text(
                        'Status:',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ready
                            ? const Color(0xFF3DE670)
                            : const Color(0xFFFAB83D),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      ready ? 'Ready' : 'Connecting',
                      style: TextStyle(
                        color: ready
                            ? const Color(0xFF3DE670)
                            : const Color(0xFFFAB83D),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Right badge box (VIP / Key quick button)
          InkWell(
            onTap: _openKeyDialog,
            borderRadius: BorderRadius.circular(9),
            child: Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: const Color(0xFF080D17),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: accent.withOpacity(0.85), width: 1.4),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withOpacity(0.18),
                      border: Border.all(color: accent, width: 1.4),
                    ),
                    child: Icon(
                      _licenseActive
                          ? Icons.verified_rounded
                          : Icons.vpn_key_rounded,
                      color: _licenseActive
                          ? const Color(0xFF3DE670)
                          : const Color(0xFFFACC15),
                      size: 20,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _licenseActive ? 'VIP ON' : 'LOGIN KEY',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusRow({
    required Color accent,
    required IconData icon,
    required String label,
    required Widget pill,
  }) {
    return Row(
      children: [
        Icon(icon, size: 13, color: accent),
        const SizedBox(width: 6),
        SizedBox(
          width: 52,
          child: Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ),
        Expanded(
          child: Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF05080D),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: accent.withOpacity(0.45), width: 1.0),
            ),
            child: pill,
          ),
        ),
      ],
    );
  }

  /// ---- Main Body Area (Switches via Bottom Docked Tab Bar) ----
  Widget _buildBody(Color accent, ServerModel model) {
    switch (_page) {
      case 1:
        return _buildDevicesTab(accent);
      case 2:
        return _buildDownloadsLinksTab(accent);
      case 3:
        return _buildSettingsTab(accent);
      case 4:
        return _buildActivityTab(accent);
      case 0:
      default:
        return _buildHomeTab(accent);
    }
  }

  /// ---- TAB 0: HOME (EXACT Imgui_Ui.py LAYOUT!) ----
  Widget _buildHomeTab(Color accent) {
    final visibleLogs = _logs.length > 5
        ? _logs.sublist(_logs.length - 5)
        : _logs;
    return Column(
      children: [
        // Logs card (exact Imgui_Ui.py style)
        Expanded(
          child: _cardBox(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 10, 6),
                  child: Row(
                    children: [
                      const Text(
                        'Logs',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 8),
                      for (int i = 0; i < 3; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Transform.rotate(
                            angle: 0.45,
                            child: Container(
                              width: 3,
                              height: 12,
                              color: accent,
                            ),
                          ),
                        ),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          setState(() => _logs.clear());
                          _showNitToast('Logs cleared');
                        },
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141C29),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: const Text(
                            'Clear',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: accent.withOpacity(0.45),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    child: visibleLogs.isEmpty
                        ? const Align(
                            alignment: Alignment.topLeft,
                            child: Text(
                              '> [OK] Engine ready',
                              style: TextStyle(
                                color: Color(0xFF3DE670),
                                fontSize: 11.5,
                                fontFamily: 'Consolas',
                              ),
                            ),
                          )
                        : ListView.builder(
                            itemCount: visibleLogs.length,
                            itemBuilder: (ctx, i) {
                              final item = visibleLogs[i];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '> ${item.msg}',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: item.ok
                                        ? const Color(0xFF3DE670)
                                        : accent,
                                    fontSize: 11.5,
                                    fontFamily: 'Consolas',
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        // 2-column clean Remote ID & Password cards (BENNIT HEX DLL style)
        Row(
          children: [
            Expanded(
              child: _cardBox(
                padding: const EdgeInsets.fromLTRB(10, 7, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.computer_rounded, size: 13, color: accent),
                        const SizedBox(width: 5),
                        const Text(
                          'Remote ID',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        InkWell(
                          onTap: () async {
                            final d = await Clipboard.getData('text/plain');
                            if (d?.text != null && d!.text!.trim().isNotEmpty) {
                              _remoteIdCtrl.text = d.text!.trim();
                              _showNitToast('ID pasted');
                            }
                          },
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF141C29),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                  color: accent.withOpacity(0.45), width: 0.9),
                            ),
                            child: const Text(
                              'Paste',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 9.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Container(
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xFF04060A),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: accent.withOpacity(0.48),
                          width: 1.0,
                        ),
                      ),
                      child: TextField(
                        controller: _remoteIdCtrl,
                        onSubmitted: (v) => _connectReal(v),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: const InputDecoration(
                          hintText: '453 128 212',
                          hintStyle:
                              TextStyle(color: Colors.white30, fontSize: 11.5),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 9, vertical: 7),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _cardBox(
                padding: const EdgeInsets.fromLTRB(10, 7, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lock_rounded, size: 13, color: accent),
                        const SizedBox(width: 5),
                        const Text(
                          'Password',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        InkWell(
                          onTap: () => setState(
                              () => _showRemotePass = !_showRemotePass),
                          child: Icon(
                            _showRemotePass
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            size: 14,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Container(
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xFF04060A),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: accent.withOpacity(0.48),
                          width: 1.0,
                        ),
                      ),
                      child: TextField(
                        controller: _remotePassCtrl,
                        obscureText: !_showRemotePass,
                        onSubmitted: (_) {
                          if (_remoteIdCtrl.text.trim().isNotEmpty) {
                            _connectReal(_remoteIdCtrl.text);
                          }
                        },
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Customer pass...',
                          hintStyle:
                              TextStyle(color: Colors.white30, fontSize: 11.5),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 9, vertical: 7),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Big Primary Action Button (exact >>> START OPTIMIZER / INJECT DLL <<< style)
        SizedBox(
          width: double.infinity,
          height: 38,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
              elevation: 0,
            ),
            onPressed: () {
              if (_remoteIdCtrl.text.trim().isNotEmpty) {
                _connectReal(_remoteIdCtrl.text);
              } else {
                _openAddPcDialog();
              }
            },
            child: const Text(
              '>>>   CONNECT REMOTE PC   <<<',
              style: TextStyle(
                fontFamily: 'LegendaryBrush',
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.9,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // 2-column compact action cards (matching Gaming Tweaks / Boost Priority)
        Row(
          children: [
            Expanded(
              child: _dashActionCard(
                accent: accent,
                icon: Icons.vpn_key_rounded,
                title: 'Log in Key',
                subtitle: _licenseActive ? _licenseStatus : 'Firebase API Key',
                onTap: _openKeyDialog,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _dashActionCard(
                accent: accent,
                icon: Icons.password_rounded,
                title: 'Set Password',
                subtitle: 'Permanent password',
                onTap: () => setPasswordDialog(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Full-width compact action card (matching Clean QML Cache)
        _dashActionCard(
          accent: accent,
          icon: Icons.tune_rounded,
          title: 'RustDesk Settings',
          subtitle: 'Network server, audio, display & security settings',
          onTap: DesktopTabPage.onAddSetting,
        ),
      ],
    );
  }

  Widget _dashActionCard({
    required Color accent,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: const Color(0xFF090B11),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent.withOpacity(0.62), width: 1.0),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withOpacity(0.20),
                border: Border.all(color: accent, width: 1.3),
              ),
              child: Icon(icon, size: 16, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: accent, size: 18),
          ],
        ),
      ),
    );
  }

  /// ---- TAB 1: DEVICES (EMPTY UNTIL CONNECT/ADD) ----
  Widget _buildDevicesTab(Color accent) {
    return _cardBox(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Connected Devices',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800)),
              const Spacer(),
              InkWell(
                onTap: _openAddPcDialog,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('+ Add PC',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _devices.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.devices_other_rounded,
                            size: 40, color: accent.withOpacity(0.5)),
                        const SizedBox(height: 6),
                        const Text('No Remote PC connected yet',
                            style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 3),
                        const Text('Click + Add PC or connect from Home',
                            style:
                                TextStyle(color: Colors.white38, fontSize: 11)),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: _devices.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final d = _devices[i];
                      return InkWell(
                        onDoubleTap: () => _connectReal(d.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A0F1A),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: accent.withOpacity(0.45), width: 1.0),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.computer_rounded,
                                  color: accent, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(d.name,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5)),
                                    Text(d.id,
                                        style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 11,
                                            fontFamily: 'Consolas')),
                                  ],
                                ),
                              ),
                              InkWell(
                                onTap: () => _connectReal(d.id),
                                child: Icon(Icons.bolt_rounded,
                                    color: accent, size: 20),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () =>
                                    setState(() => _devices.removeAt(i)),
                                child: const Icon(Icons.delete_outline,
                                    color: Color(0xFFF87171), size: 18),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// ---- TAB 2: DOWNLOADS & ADMIN SOCIAL LINKS ----
  Widget _buildDownloadsLinksTab(Color accent) {
    return _cardBox(
      padding: const EdgeInsets.all(12),
      child: ListView(
        children: [
          const Text('Download BENNIT HEX REMOTE v1.0',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          _dashActionCard(
            accent: accent,
            icon: Icons.window,
            title: 'Windows 64-bit (.exe)',
            subtitle: 'Windows 10 / 11 (Intel / AMD)',
            onTap: () =>
                _openUrl(_kDownloadLinks['windows']!, 'Windows 64-bit'),
          ),
          const SizedBox(height: 8),
          _dashActionCard(
            accent: accent,
            icon: Icons.android,
            title: 'Android App (.apk)',
            subtitle: 'Mobile remote control',
            onTap: () => _openUrl(_kDownloadLinks['android']!, 'Android App'),
          ),
          const SizedBox(height: 8),
          _dashActionCard(
            accent: accent,
            icon: Icons.folder_zip,
            title: 'Portable Zip',
            subtitle: 'Run without install',
            onTap: () => _openUrl(_kDownloadLinks['portable']!, 'Portable Zip'),
          ),
          const SizedBox(height: 14),
          const Text('Admin Contact',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _socialMini(accent, 'Telegram', Icons.send_rounded,
                    const Color(0xFF229ED9), _kAdminLinks['telegram']!),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _socialMini(accent, 'TikTok', Icons.music_note_rounded,
                    const Color(0xFF25F4EE), _kAdminLinks['tiktok']!),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _socialMini(accent, 'YouTube', Icons.play_arrow_rounded,
                    const Color(0xFFFF3333), _kAdminLinks['youtube']!),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _socialMini(accent, 'Facebook', Icons.facebook_rounded,
                    const Color(0xFF1877F2), _kAdminLinks['facebook']!),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _socialMini(
      Color accent, String label, IconData icon, Color ic, String url) {
    return InkWell(
      onTap: () => _openUrl(url, label),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFF0A0F1A),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: accent.withOpacity(0.55)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: ic, size: 17),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  /// ---- TAB 3: PERSONALIZE / SETTINGS (MATCHING Imgui_Ui.py) ----
  Widget _buildSettingsTab(Color accent) {
    return _cardBox(
      padding: const EdgeInsets.all(14),
      child: ListView(
        children: [
          const Text('Personalize',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Text('Panel Color',
              style: TextStyle(
                  color: accent, fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: _kPresets.map((p) {
              final sel = !_rainbow && _themeColor.value == p.color.value;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _themeColor = p.color;
                      _rainbow = false;
                    });
                    _showNitToast('Theme color: ${p.name}');
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 44,
                    height: 26,
                    decoration: BoxDecoration(
                      color: p.color,
                      borderRadius: BorderRadius.circular(6),
                      border: sel
                          ? Border.all(color: Colors.white, width: 2.2)
                          : null,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Animated Rainbow Accent',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            activeColor: accent,
            value: _rainbow,
            onChanged: (v) => setState(() => _rainbow = v),
          ),
          Row(
            children: [
              const Text('Sweep Speed:',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              Expanded(
                child: Slider(
                  min: 0.1,
                  max: 1.0,
                  activeColor: accent,
                  value: _animSpeed,
                  onChanged: (v) {
                    setState(() => _animSpeed = v);
                    final ms = (1100 / math.max(0.1, v)).round().clamp(900, 6000);
                    _sweepCtrl.duration = Duration(milliseconds: ms);
                    _sweepCtrl.repeat();
                  },
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Taskbar Popup Notifications',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600)),
            activeColor: accent,
            value: _toastEnabled,
            onChanged: (v) => setState(() => _toastEnabled = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sound Effect (Bennit.wav)',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600)),
            activeColor: accent,
            value: _soundEnabled,
            onChanged: (v) => setState(() => _soundEnabled = v),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(color: accent.withOpacity(0.7)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _showNitToast('Connected & Ready!'),
                  icon: Icon(Icons.notifications_active_rounded,
                      size: 14, color: accent),
                  label: const Text('Test Toast',
                      style: TextStyle(fontSize: 11)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF6B6B),
                    side: const BorderSide(color: Color(0xFFFF4040)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () =>
                      _showNitToast('Connection failed!', isError: true),
                  icon: const Icon(Icons.error_outline_rounded, size: 14),
                  label: const Text('Test Error',
                      style: TextStyle(fontSize: 11)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _dashActionCard(
            accent: accent,
            icon: Icons.password_rounded,
            title: 'Set Permanent Password',
            subtitle: 'Configure unattended password',
            onTap: () => setPasswordDialog(),
          ),
          const SizedBox(height: 8),
          _dashActionCard(
            accent: accent,
            icon: Icons.tune_rounded,
            title: 'RustDesk Full Settings',
            subtitle: 'ID server, relay, codec & permissions',
            onTap: DesktopTabPage.onAddSetting,
          ),
        ],
      ),
    );
  }

  /// ---- TAB 4: ACTIVITY LOGS ----
  Widget _buildActivityTab(Color accent) {
    return _cardBox(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              const Text('Activity',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800)),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _logs.clear()),
                child: Text('Clear', style: TextStyle(color: accent)),
              ),
            ],
          ),
          Expanded(
            child: _logs.isEmpty
                ? const Center(
                    child: Text('No activity yet.',
                        style: TextStyle(color: Colors.white38)))
                : ListView.builder(
                    itemCount: _logs.length,
                    itemBuilder: (ctx, i) {
                      final item = _logs[_logs.length - 1 - i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          item.msg,
                          style: TextStyle(
                            color: item.ok
                                ? const Color(0xFF3DE670)
                                : Colors.white70,
                            fontSize: 12,
                            fontFamily: 'Consolas',
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// ---- Full-Width Bottom Docked Tab Bar (5 icons, matching Imgui_Ui.py) ----
  Widget _buildBottomDock(Color accent) {
    final icons = [
      Icons.grid_view_rounded,
      Icons.people_alt_rounded,
      Icons.download_rounded,
      Icons.settings_rounded,
      Icons.format_list_bulleted_rounded,
    ];
    return _cardBox(
      height: 36,
      radius: 9,
      child: Row(
        children: List.generate(icons.length, (i) {
          final sel = _page == i;
          return Expanded(
            child: InkWell(
              onTap: () => setState(() => _page = i),
              borderRadius: BorderRadius.circular(7),
              child: Container(
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: sel ? accent.withOpacity(0.24) : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  border: sel
                      ? Border.all(color: accent, width: 1.4)
                      : null,
                ),
                child: Icon(
                  icons[i],
                  size: 20,
                  color: sel ? Colors.white : Colors.white54,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  /// ---- Footer Bar (BENNIT HEX REMOTE v1.0 | Made by BENNIT HEX) ----
  Widget _buildFooterBar(Color accent) {
    return _cardBox(
      height: 26,
      radius: 7,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(
                'assets/logo.png',
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => FittedBox(
                  fit: BoxFit.contain,
                  child: loadLogo(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          const Text(
            'BENNIT HEX REMOTE v1.0',
            style: TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
          const Spacer(),
          const Text(
            'Made by ',
            style: TextStyle(
              color: Colors.white60,
              fontSize: 10.5,
            ),
          ),
          Text(
            'BENNIT HEX',
            style: TextStyle(
              fontFamily: 'LegendaryBrush',
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

void setPasswordDialog({VoidCallback? notEmptyCallback}) async {
  final p0 = TextEditingController(text: "");
  final p1 = TextEditingController(text: "");
  var errMsg0 = "";
  var errMsg1 = "";
  final localPasswordSet =
      (await bind.mainGetCommon(key: "local-permanent-password-set")) == "true";
  final permanentPasswordSet =
      (await bind.mainGetCommon(key: "permanent-password-set")) == "true";
  final presetPassword = permanentPasswordSet && !localPasswordSet;
  var canSubmit = false;
  final RxString rxPass = "".obs;
  final rules = [
    DigitValidationRule(),
    UppercaseValidationRule(),
    LowercaseValidationRule(),
    MinCharactersValidationRule(8),
  ];
  final maxLength = bind.mainMaxEncryptLen();
  final statusTip = localPasswordSet
      ? translate('password-hidden-tip')
      : (presetPassword ? translate('preset-password-in-use-tip') : '');

  gFFI.dialogManager.show((setState, close, context) {
    updateCanSubmit() {
      canSubmit = p0.text.trim().isNotEmpty || p1.text.trim().isNotEmpty;
    }

    submit() async {
      if (!canSubmit) return;
      setState(() {
        errMsg0 = "";
        errMsg1 = "";
      });
      final pass = p0.text.trim();
      if (pass.isNotEmpty) {
        final Iterable violations = rules.where((r) => !r.validate(pass));
        if (violations.isNotEmpty) {
          setState(() {
            errMsg0 =
                '${translate('Prompt')}: ${violations.map((r) => r.name).join(', ')}';
          });
          return;
        }
      }
      if (p1.text.trim() != pass) {
        setState(() {
          errMsg1 =
              '${translate('Prompt')}: ${translate("The confirmation is not identical.")}';
        });
        return;
      }
      final ok = await bind.mainSetPermanentPasswordWithResult(password: pass);
      if (!ok) {
        setState(() {
          errMsg0 = '${translate('Prompt')}: ${translate("Failed")}';
        });
        return;
      }
      if (pass.isNotEmpty) {
        notEmptyCallback?.call();
      }
      close();
    }

    return CustomAlertDialog(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.key, color: MyTheme.accent),
          Text(translate("Set Password")).paddingOnly(left: 10),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 500),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              obscureText: true,
              decoration: InputDecoration(
                  labelText: translate('Password'),
                  errorText: errMsg0.isNotEmpty ? errMsg0 : null),
              controller: p0,
              autofocus: true,
              onChanged: (value) {
                rxPass.value = value.trim();
                setState(() {
                  errMsg0 = '';
                  updateCanSubmit();
                });
              },
              maxLength: maxLength,
            ).workaroundFreezeLinuxMint(),
            PasswordStrengthIndicator(password: rxPass),
            const SizedBox(height: 8),
            TextField(
              obscureText: true,
              decoration: InputDecoration(
                  labelText: translate('Confirmation'),
                  errorText: errMsg1.isNotEmpty ? errMsg1 : null),
              controller: p1,
              onChanged: (value) {
                setState(() {
                  errMsg1 = '';
                  updateCanSubmit();
                });
              },
              maxLength: maxLength,
            ).workaroundFreezeLinuxMint(),
            if (statusTip.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(statusTip, style: const TextStyle(fontSize: 13)),
              ),
          ],
        ),
      ),
      actions: [
        dialogButton("Cancel",
            icon: const Icon(Icons.close_rounded),
            onPressed: close,
            isOutline: true),
        if (localPasswordSet)
          dialogButton(
            "Remove",
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              final ok =
                  await bind.mainSetPermanentPasswordWithResult(password: "");
              if (!ok) {
                setState(() =>
                    errMsg0 = '${translate('Prompt')}: ${translate("Failed")}');
                return;
              }
              close();
            },
            buttonStyle: const ButtonStyle(
                backgroundColor: MaterialStatePropertyAll(Colors.red)),
          ),
        dialogButton("OK",
            icon: const Icon(Icons.done_rounded),
            onPressed: canSubmit ? submit : null),
      ],
      onSubmit: canSubmit ? submit : null,
      onCancel: close,
    );
  });
}
