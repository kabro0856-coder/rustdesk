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

/// ================= FIREBASE FIRESTORE LICENSE API (dart:io, zero extra deps) =================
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

  static Future<void> syncAccount({
    required String key,
    required String accountName,
    required String accountPhone,
    required String googleEmail,
  }) async {
    final k = key.trim();
    if (k.isEmpty) return;
    final url = _docUrl(k);
    final patchUrl = '$url'
        '?updateMask.fieldPaths=account_name'
        '&updateMask.fieldPaths=account_phone'
        '&updateMask.fieldPaths=google_email';
    final payload = jsonEncode({
      'fields': {
        'account_name': {'stringValue': accountName.trim()},
        'account_phone': {'stringValue': accountPhone.trim()},
        'google_email': {'stringValue': googleEmail.trim()},
      }
    });
    try {
      final resp = await _send('PATCH', patchUrl, jsonBody: payload);
      await resp.drain<void>();
    } catch (_) {}
  }
}

/// ================= THEMES & LED PRESETS =================
class _NitTheme {
  final String name;
  final Color swatch;
  final Color winA;
  final Color winB;
  final Color winC;
  final Color card;
  final Color cardAlt;
  final Color input;
  final Color border;
  final Color navBg;
  final Color navHover;
  final Color navActiveA;
  final Color accent;

  const _NitTheme({
    required this.name,
    required this.swatch,
    required this.winA,
    required this.winB,
    required this.winC,
    required this.card,
    required this.cardAlt,
    required this.input,
    required this.border,
    required this.navBg,
    required this.navHover,
    required this.navActiveA,
    required this.accent,
  });
}

class _NitLedPreset {
  final String name;
  final Color accent;
  final List<Color> colors;
  final bool isRainbow;

  const _NitLedPreset({
    required this.name,
    required this.accent,
    required this.colors,
    this.isRainbow = false,
  });
}

const List<_NitTheme> _kThemes = [
  _NitTheme(
    name: 'NIT Pink Obsidian',
    swatch: Color(0xFFFF3B9A),
    winA: Color(0xFF0C0810),
    winB: Color(0xFF150E1C),
    winC: Color(0xFF09060D),
    card: Color(0xFF130E19),
    cardAlt: Color(0xFF181220),
    input: Color(0xFF100C16),
    border: Color(0xFF3C243A),
    navBg: Color(0xFF1A1322),
    navHover: Color(0xFF281C33),
    navActiveA: Color(0xFFFF3B9A),
    accent: Color(0xFFFF4FA3),
  ),
  _NitTheme(
    name: 'Midnight Blue',
    swatch: Color(0xFF38BDF8),
    winA: Color(0xFF050B16),
    winB: Color(0xFF0A1428),
    winC: Color(0xFF040812),
    card: Color(0xFF0D172B),
    cardAlt: Color(0xFF121F38),
    input: Color(0xFF091224),
    border: Color(0xFF1E3A5F),
    navBg: Color(0xFF101D35),
    navHover: Color(0xFF192B4D),
    navActiveA: Color(0xFF0EA5E9),
    accent: Color(0xFF38BDF8),
  ),
  _NitTheme(
    name: 'Sunset Gold',
    swatch: Color(0xFFFACC15),
    winA: Color(0xFF120C06),
    winB: Color(0xFF1E1409),
    winC: Color(0xFF0C0804),
    card: Color(0xFF1A120A),
    cardAlt: Color(0xFF23180D),
    input: Color(0xFF140D07),
    border: Color(0xFF4A3317),
    navBg: Color(0xFF21170C),
    navHover: Color(0xFF312212),
    navActiveA: Color(0xFFF59E0B),
    accent: Color(0xFFFACC15),
  ),
  _NitTheme(
    name: 'Royal Purple',
    swatch: Color(0xFFC084FC),
    winA: Color(0xFF0B0714),
    winB: Color(0xFF150D26),
    winC: Color(0xFF08050E),
    card: Color(0xFF130D21),
    cardAlt: Color(0xFF1B122E),
    input: Color(0xFF0E091A),
    border: Color(0xFF3B245C),
    navBg: Color(0xFF19112A),
    navHover: Color(0xFF271A42),
    navActiveA: Color(0xFF9333EA),
    accent: Color(0xFFC084FC),
  ),
  _NitTheme(
    name: 'Emerald Cyber',
    swatch: Color(0xFF34D399),
    winA: Color(0xFF04100C),
    winB: Color(0xFF081D16),
    winC: Color(0xFF030B08),
    card: Color(0xFF0A1A14),
    cardAlt: Color(0xFF0F251D),
    input: Color(0xFF07130F),
    border: Color(0xFF1B4B39),
    navBg: Color(0xFF0D2119),
    navHover: Color(0xFF143226),
    navActiveA: Color(0xFF10B981),
    accent: Color(0xFF34D399),
  ),
  _NitTheme(
    name: 'Obsidian Dark',
    swatch: Color(0xFF94A3B8),
    winA: Color(0xFF09090B),
    winB: Color(0xFF121216),
    winC: Color(0xFF060608),
    card: Color(0xFF111114),
    cardAlt: Color(0xFF18181D),
    input: Color(0xFF0C0C0F),
    border: Color(0xFF2F2F38),
    navBg: Color(0xFF15151A),
    navHover: Color(0xFF222229),
    navActiveA: Color(0xFF475569),
    accent: Color(0xFFE2E8F0),
  ),
];

const List<_NitLedPreset> _kLedPresets = [
  _NitLedPreset(
    name: 'NIT Pink Shimmer',
    accent: Color(0xFFFF4FA3),
    colors: [
      Color(0xFF2E0D20),
      Color(0xFFFF3B9A),
      Color(0xFFFFFFFF),
      Color(0xFFFF66B8),
      Color(0xFF3A1028),
      Color(0xFFFF3B9A),
      Color(0xFF2E0D20),
    ],
  ),
  _NitLedPreset(
    name: 'Cyber Blue',
    accent: Color(0xFF38BDF8),
    colors: [
      Color(0xFF06253A),
      Color(0xFF0EA5E9),
      Color(0xFFFFFFFF),
      Color(0xFF38BDF8),
      Color(0xFF082F49),
      Color(0xFF0EA5E9),
      Color(0xFF06253A),
    ],
  ),
  _NitLedPreset(
    name: 'Gold Yellow',
    accent: Color(0xFFFACC15),
    colors: [
      Color(0xFF3B2804),
      Color(0xFFF59E0B),
      Color(0xFFFFFFFF),
      Color(0xFFFACC15),
      Color(0xFF452C05),
      Color(0xFFF59E0B),
      Color(0xFF3B2804),
    ],
  ),
  _NitLedPreset(
    name: 'Neon Purple',
    accent: Color(0xFFC084FC),
    colors: [
      Color(0xFF260A42),
      Color(0xFFA855F7),
      Color(0xFFFFFFFF),
      Color(0xFFC084FC),
      Color(0xFF2E0C4E),
      Color(0xFFA855F7),
      Color(0xFF260A42),
    ],
  ),
  _NitLedPreset(
    name: 'Emerald Glow',
    accent: Color(0xFF34D399),
    colors: [
      Color(0xFF042D1E),
      Color(0xFF10B981),
      Color(0xFFFFFFFF),
      Color(0xFF34D399),
      Color(0xFF053825),
      Color(0xFF10B981),
      Color(0xFF042D1E),
    ],
  ),
  _NitLedPreset(
    name: 'Rainbow RGB',
    accent: Color(0xFFFF66B8),
    isRainbow: true,
    colors: [
      Color(0xFFFF3B9A),
      Color(0xFFFACC15),
      Color(0xFF34D399),
      Color(0xFF38BDF8),
      Color(0xFFC084FC),
      Color(0xFFFF3B9A),
    ],
  ),
];

/// ================= LED WIDGETS =================
class _LedFrame extends StatelessWidget {
  final Widget child;
  final double phase;
  final bool enabled;
  final List<Color> colors;
  final Color bgColor;
  final Color staticBorder;
  final double radius;
  final double borderWidth;
  final EdgeInsetsGeometry padding;

  const _LedFrame({
    required this.child,
    required this.phase,
    required this.enabled,
    required this.colors,
    required this.bgColor,
    required this.staticBorder,
    this.radius = 12,
    this.borderWidth = 2.0,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: enabled
            ? SweepGradient(
                transform: GradientRotation(phase * 2 * math.pi),
                colors: colors,
              )
            : null,
        border: enabled ? null : Border.all(color: staticBorder, width: 1.4),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: colors[1 % colors.length].withOpacity(0.24),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
      padding: EdgeInsets.all(enabled ? borderWidth : 0),
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(
            math.max(0, radius - (enabled ? borderWidth : 0)),
          ),
        ),
        padding: padding,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class _LedText extends StatelessWidget {
  final String text;
  final double phase;
  final bool enabled;
  final Color baseColor;
  final List<Color> colors;
  final bool isRainbow;
  final double fontSize;
  final FontWeight weight;
  final TextAlign align;

  const _LedText(
    this.text, {
    required this.phase,
    required this.enabled,
    required this.baseColor,
    required this.colors,
    this.isRainbow = false,
    this.fontSize = 13,
    this.weight = FontWeight.bold,
    this.align = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: fontSize,
      fontWeight: weight,
      color: enabled ? Colors.white : baseColor,
    );
    if (!enabled) {
      return Text(text, style: style, textAlign: align);
    }
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        final w = bounds.width <= 0 ? 120.0 : bounds.width;
        final shift = (phase * 2.0 - 0.5) * w;
        if (isRainbow) {
          return LinearGradient(
            colors: colors,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            tileMode: TileMode.mirror,
          ).createShader(Rect.fromLTWH(-shift, 0, w * 2, bounds.height));
        }
        return LinearGradient(
          colors: [baseColor, Colors.white, baseColor],
          stops: const [0.0, 0.5, 1.0],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(Rect.fromLTWH(shift - w * 0.4, 0, w * 0.8, bounds.height));
      },
      child: Text(text, style: style, textAlign: align),
    );
  }
}

class _LedButton extends StatefulWidget {
  final String text;
  final IconData? icon;
  final Color? iconColor;
  final double phase;
  final bool enabled;
  final List<Color> colors;
  final _NitTheme theme;
  final Color accent;
  final bool isRainbow;
  final String variant; // dark | hero | green | red
  final double height;
  final double radius;
  final VoidCallback? onTap;

  const _LedButton({
    required this.text,
    this.icon,
    this.iconColor,
    required this.phase,
    required this.enabled,
    required this.colors,
    required this.theme,
    required this.accent,
    this.isRainbow = false,
    this.variant = 'dark',
    this.height = 34,
    this.radius = 10,
    this.onTap,
  });

  @override
  State<_LedButton> createState() => _LedButtonState();
}

class _LedButtonState extends State<_LedButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final angle = widget.phase * 2 * math.pi;
    Gradient? bgGrad;
    Color? bgSolid;
    if (widget.variant == 'hero') {
      bgGrad = LinearGradient(colors: [widget.theme.navActiveA, widget.accent]);
    } else if (widget.variant == 'green') {
      bgGrad = LinearGradient(
        colors: [
          _hovered ? const Color(0xFF059669) : const Color(0xFF10B981),
          const Color(0xFF047857),
        ],
      );
    } else if (widget.variant == 'red') {
      bgSolid = _hovered ? const Color(0xFF4C1220) : const Color(0xFF2C121E);
    } else {
      bgSolid = _hovered ? widget.theme.navHover : widget.theme.cardAlt;
    }

    final solidText = widget.variant == 'hero' || widget.variant == 'green';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: widget.enabled
                ? SweepGradient(
                    transform: GradientRotation(angle),
                    colors: widget.colors,
                  )
                : null,
            border: widget.enabled
                ? null
                : Border.all(color: widget.theme.border, width: 1.4),
            boxShadow: widget.enabled
                ? [
                    BoxShadow(
                      color: widget.colors[1 % widget.colors.length]
                          .withOpacity(0.32),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          padding: EdgeInsets.all(widget.enabled ? 1.8 : 0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              gradient: bgGrad,
              color: bgSolid,
              borderRadius: BorderRadius.circular(
                math.max(0, widget.radius - (widget.enabled ? 1.8 : 0)),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon,
                      size: 15, color: widget.iconColor ?? Colors.white),
                  if (widget.text.isNotEmpty) const SizedBox(width: 5),
                ],
                if (widget.text.isNotEmpty)
                  solidText
                      ? Text(
                          widget.text,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                          ),
                        )
                      : _LedText(
                          widget.text,
                          phase: widget.phase,
                          enabled: widget.enabled,
                          baseColor: widget.accent,
                          colors: widget.colors,
                          isRainbow: widget.isRainbow,
                          fontSize: 11.5,
                          weight: FontWeight.bold,
                        ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LedLogo extends StatelessWidget {
  final double size;
  final double phase;
  final bool enabled;
  final List<Color> colors;
  final Color accent;

  const _LedLogo({
    required this.size,
    required this.phase,
    required this.enabled,
    required this.colors,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: enabled
            ? SweepGradient(
                transform: GradientRotation(phase * 2 * math.pi),
                colors: colors,
              )
            : null,
        border: enabled ? null : Border.all(color: accent, width: 2.2),
        boxShadow: enabled
            ? [BoxShadow(color: accent.withOpacity(0.45), blurRadius: 12)]
            : null,
      ),
      padding: const EdgeInsets.all(3.0),
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF0C0810),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          'assets/logo.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => FittedBox(
            fit: BoxFit.contain,
            child: Padding(
              padding: const EdgeInsets.all(4.0),
              child: loadLogo(),
            ),
          ),
        ),
      ),
    );
  }
}

class _NitBrandTitle extends StatelessWidget {
  final double phase;
  final bool enabled;
  final List<Color> colors;
  final Color accent;
  final bool isRainbow;
  final double size;

  const _NitBrandTitle({
    required this.phase,
    required this.enabled,
    required this.colors,
    required this.accent,
    this.isRainbow = false,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'NIT ',
          style: TextStyle(
            color: Colors.white,
            fontSize: size,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          'Remote ',
          style: TextStyle(
            color: const Color(0xFF38BDF8),
            fontSize: size,
            fontWeight: FontWeight.w900,
          ),
        ),
        _LedText(
          'V1 × Remote PC',
          phase: phase,
          enabled: enabled,
          baseColor: accent,
          colors: colors,
          isRainbow: isRainbow,
          fontSize: size * 0.68,
          weight: FontWeight.bold,
        ),
      ],
    );
  }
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
  final String time;
  final String msg;
  final bool ok;

  _LogItem(this.time, this.msg, {this.ok = true});
}

const Map<String, Map<String, String>> _kTexts = {
  'km': {
    'live': 'ផ្សាយផ្ទាល់',
    'welcome':
        'សូមស្វាគមន៍មកកាន់ NIT Remote V1 — ជំនួយការដំឡើងហ្គេម និង Remote PC រហ័ស សុវត្ថិភាព 24/7  ★',
    'licensed': 'ផ្ទាំងមានអាជ្ញាប័ណ្ណ',
    'mode_pill': 'Remote PC → Control',
    'nav_remote': 'បញ្ជា PC',
    'nav_saved': 'បញ្ជីភ្ញៀវ',
    'nav_settings': 'ការកំណត់',
    'nav_logs': 'កំណត់ហេតុ',
    'nav_about': 'អំពីកម្មវិធី',
    'nav_download': 'ទាញយក',
    'vip_active': 'សោ VIP សកម្ម',
    'vip_none': 'បញ្ចូលសោ',
    'login': 'ចូលគណនី',
    'scan': 'ស្កេន',
    'connect': 'ភ្ជាប់ឥឡូវ',
    'clear': 'ដកធីក',
    'search_ph': 'ស្វែងរកឈ្មោះ ឬ លេខ ID...',
    'id_ph': 'វាយលេខ Remote ID ភ្ញៀវទីនេះ...',
    'remote_title': 'បញ្ជាកុំព្យូទ័រ និង គ្រប់គ្រងភ្ញៀវ',
    'settings_title': 'ការកំណត់ ពណ៌ផ្ទាំង អក្សរ និង ភ្លើង LED',
    'logs_title': 'កំណត់ហេតុ',
    'chat_admin': 'ទាក់ទងមកអ្នកគ្រប់គ្រង (Admin)',
    'empty_title': 'មិនទាន់មាន Remote PC ភ្ជាប់ទេ',
    'empty_sub': 'វាយលេខ Remote ID ខាងលើ ឬចុច Add / Connect ដើម្បីភ្ជាប់',
    'apply_save': 'អនុវត្ត និង រក្សាទុក',
    'brand_sub': 'កំណែពិសេស - V1',
  },
  'en': {
    'live': 'LIVE',
    'welcome':
        'Welcome to NIT Remote V1 — Fast, Secure & Stable Remote PC Support for Online Game Shops  ★',
    'licensed': 'Licensed Panel',
    'mode_pill': 'Remote PC → Control',
    'nav_remote': 'Remote PC',
    'nav_saved': 'Devices',
    'nav_settings': 'Settings',
    'nav_logs': 'Logs',
    'nav_about': 'About',
    'nav_download': 'Download',
    'vip_active': 'VIP Active',
    'vip_none': 'Log in Key',
    'login': 'Log in',
    'scan': 'Scan',
    'connect': 'Connect',
    'clear': 'Clear',
    'search_ph': 'Search name or Remote ID...',
    'id_ph': 'Enter customer Remote ID...',
    'remote_title': 'All-in-One Remote PC & Support',
    'settings_title': 'Settings, Theme Colors & LED',
    'logs_title': 'Activity Log',
    'chat_admin': 'Chat with Admin',
    'empty_title': 'No Remote PC connected yet',
    'empty_sub': 'Enter a Remote ID above or click Add / Connect to start',
    'apply_save': 'Apply & Save',
    'brand_sub': 'Premium Tool - V1',
  },
};

/// ================= MAIN RUSTDESK DESKTOP HOME PAGE (NIT REMOTE FULL-LED) =================
class DesktopHomePage extends StatefulWidget {
  const DesktopHomePage({Key? key}) : super(key: key);

  @override
  State<DesktopHomePage> createState() => _DesktopHomePageState();
}

class _DesktopHomePageState extends State<DesktopHomePage>
    with
        AutomaticKeepAliveClientMixin,
        WidgetsBindingObserver,
        SingleTickerProviderStateMixin {
  @override
  bool get wantKeepAlive => true;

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

  // NIT Remote Full-LED state
  late final AnimationController _ledCtrl;
  int _pageIdx = 0;
  String _lang = 'km';
  int _themeIdx = 0;
  int _ledIdx = 0;
  bool _ledEnabled = true;
  double _ledSpeed = 4.0;
  bool _showMyPass = false;

  // License & account state
  String _licenseKey = '';
  bool _licenseActive = false;
  String _licenseStatus = '';
  String _licenseExpiresAt = '';
  String _accountName = '';
  String _accountPhone = '';
  String _googleEmail = '';

  // Inputs & lists
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _remoteIdCtrl = TextEditingController();
  final List<_RemoteDevice> _devices = [];
  final List<_LogItem> _logs = [];

  // Options (cosmetic quick toggles)
  bool _allowFile = true;
  bool _allowClipboard = true;
  bool _allowAudio = true;
  bool _autoCopyId = true;

  // Marquee & toast
  double _marqueePos = 0.0;
  Timer? _marqueeTimer;
  String? _toastMsg;
  Timer? _toastTimer;

  _NitTheme get _theme => _kThemes[_themeIdx];
  _NitLedPreset get _led => _kLedPresets[_ledIdx];
  Map<String, String> get _tr => _kTexts[_lang] ?? _kTexts['km']!;
  String get _myHwid {
    final raw = gFFI.serverModel.serverId.text.replaceAll(' ', '').trim();
    return 'NIT-${raw.isEmpty ? "LOCAL" : raw}-PC';
  }

  Duration _durationFromSpeed(double s) {
    final ms = (14000 / math.max(1.0, s)).round().clamp(900, 12000);
    return Duration(milliseconds: ms);
  }

  void _updateLedSpeed(double s) {
    setState(() => _ledSpeed = s);
    _ledCtrl.duration = _durationFromSpeed(s);
    if (_ledEnabled) _ledCtrl.repeat();
  }

  void _addLog(String msg, {bool ok = true}) {
    final n = DateTime.now();
    String p(int v) => v.toString().padLeft(2, '0');
    _logs.insert(
        0, _LogItem('${p(n.hour)}:${p(n.minute)}:${p(n.second)}', msg, ok: ok));
  }

  void _showNitToast(String msg) {
    _toastTimer?.cancel();
    setState(() => _toastMsg = msg);
    _toastTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _toastMsg = null);
    });
  }

  Future<void> _openExternalUrl(String url, String label) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || url.trim().isEmpty) {
      _showNitToast('⚠ Link $label មិនទាន់បានកំណត់!');
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      _showNitToast(ok ? '↗ កំពុងបើក $label...' : '⚠ មិនអាចបើក $label បានទេ!');
    } catch (_) {
      _showNitToast('⚠ មិនអាចបើក $label បានទេ!');
    }
  }

  /// Connects using the REAL RustDesk engine (connectMainDesktop)
  Future<void> _connectReal(String rawId, {String? customName}) async {
    final id = rawId.trim();
    if (id.isEmpty) {
      _showNitToast('⚠ សូមវាយលេខ Remote ID ជាមុនសិន!');
      return;
    }
    setState(() {
      final idx = _devices.indexWhere((d) => d.id == id);
      if (idx >= 0) {
        _devices[idx].status = 'Connecting';
        _addLog('Connecting to ${_devices[idx].name} ($id)...');
      } else {
        final name = (customName?.trim().isNotEmpty == true)
            ? customName!.trim()
            : 'Customer PC ${_devices.length + 1}';
        _devices.insert(0, _RemoteDevice(name: name, id: id, status: 'Running'));
        _addLog('Connecting to $name ($id)...');
      }
      _remoteIdCtrl.clear();
    });
    _showNitToast('⚡ កំពុងភ្ជាប់ទៅ ID: $id...');
    await connectMainDesktop(
      id.replaceAll(' ', ''),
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

    // NIT Remote animations
    _ledCtrl = AnimationController(
      vsync: this,
      duration: _durationFromSpeed(_ledSpeed),
    )..repeat();
    _marqueeTimer = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (!mounted) return;
      setState(() => _marqueePos = (_marqueePos + 0.0025) % 1.0);
    });
    _addLog('NIT Remote V1 × RustDesk Engine started.');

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

    bool isChattyMethod(String methodName) {
      switch (methodName) {
        case kWindowBumpMouse:
          return true;
      }
      return false;
    }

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
    _ledCtrl.dispose();
    _marqueeTimer?.cancel();
    _toastTimer?.cancel();
    _searchCtrl.dispose();
    _remoteIdCtrl.dispose();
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
    String? dialogMsg =
        _licenseActive && _licenseStatus.isNotEmpty ? '✅ $_licenseStatus' : null;
    bool dialogOk = _licenseActive;

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Dialog(
          backgroundColor: Colors.transparent,
          child: SizedBox(
            width: 440,
            child: _LedFrame(
              phase: _ledCtrl.value,
              enabled: _ledEnabled,
              colors: _led.colors,
              bgColor: _theme.card,
              staticBorder: _theme.border,
              radius: 14,
              borderWidth: 2.2,
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _LedLogo(
                        size: 42,
                        phase: _ledCtrl.value,
                        enabled: _ledEnabled,
                        colors: _led.colors,
                        accent: _led.accent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _LedText(
                              _licenseActive ? 'Key Logged In' : _tr['vip_none']!,
                              phase: _ledCtrl.value,
                              enabled: _ledEnabled,
                              baseColor: _led.accent,
                              colors: _led.colors,
                              isRainbow: _led.isRainbow,
                              fontSize: 15,
                            ),
                            const Text(
                              'API: Firebase (${_FirebaseLicenseApi.projectId})',
                              style:
                                  TextStyle(color: Colors.white54, fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: checking ? null : () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'បញ្ចូលលេខកូដសោរបស់អ្នក៖',
                    style: TextStyle(
                        color: _led.accent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  _LedFrame(
                    phase: _ledCtrl.value,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    bgColor: _theme.input,
                    staticBorder: _theme.border,
                    radius: 10,
                    borderWidth: 1.6,
                    child: TextField(
                      controller: ctrl,
                      enabled: !checking,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: 'NIT-XXXX-XXXX-XXXX',
                        hintStyle: TextStyle(color: Colors.white38),
                        border: InputBorder.none,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'HWID: $_myHwid',
                    style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10.5,
                        fontFamily: 'Consolas'),
                  ),
                  if (_licenseActive && _licenseExpiresAt.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Expires: ${_licenseExpiresAt.split('T').first}',
                      style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                  if (checking) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: _led.accent),
                        ),
                        const SizedBox(width: 8),
                        const Text('កំពុងផ្ទៀងផ្ទាត់ជាមួយ Firebase API...',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ] else if (dialogMsg != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: dialogOk
                            ? const Color(0xFF064E3B).withOpacity(0.55)
                            : const Color(0xFF7F1D1D).withOpacity(0.55),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: dialogOk
                              ? const Color(0xFF34D399)
                              : const Color(0xFFF87171),
                        ),
                      ),
                      child: Text(
                        dialogMsg!,
                        style: TextStyle(
                          color: dialogOk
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
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _LedButton(
                            text: 'Log out Key',
                            phase: _ledCtrl.value,
                            enabled: _ledEnabled,
                            colors: _led.colors,
                            theme: _theme,
                            accent: _led.accent,
                            isRainbow: _led.isRainbow,
                            variant: 'red',
                            onTap: checking
                                ? null
                                : () {
                                    setState(() {
                                      _licenseKey = '';
                                      _licenseActive = false;
                                      _licenseStatus = '';
                                      _licenseExpiresAt = '';
                                      _addLog('License key logged out.');
                                    });
                                    Navigator.pop(ctx);
                                    _showNitToast('បាន Log out Key!');
                                  },
                          ),
                        ),
                      _LedButton(
                        text: 'Cancel',
                        phase: _ledCtrl.value,
                        enabled: _ledEnabled,
                        colors: _led.colors,
                        theme: _theme,
                        accent: _led.accent,
                        isRainbow: _led.isRainbow,
                        onTap: checking ? null : () => Navigator.pop(ctx),
                      ),
                      const SizedBox(width: 8),
                      _LedButton(
                        text: checking ? 'Checking...' : 'Activate Key',
                        phase: _ledCtrl.value,
                        enabled: _ledEnabled,
                        colors: _led.colors,
                        theme: _theme,
                        accent: _led.accent,
                        isRainbow: _led.isRainbow,
                        variant: 'green',
                        onTap: checking
                            ? null
                            : () async {
                                final key = ctrl.text.trim();
                                setDlgState(() {
                                  checking = true;
                                  dialogMsg = null;
                                });
                                final res = await _FirebaseLicenseApi
                                    .verifyLicenseKey(key, _myHwid);
                                if (!mounted) return;
                                if (res.ok) {
                                  setState(() {
                                    _licenseKey = key;
                                    _licenseActive = true;
                                    _licenseStatus = res.message;
                                    _licenseExpiresAt = res.expiresAt;
                                    _addLog(
                                        'License verified: ${res.message} ($key)');
                                  });
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  _showNitToast(
                                      '✅ Key សកម្មហើយ! ${res.message}');
                                } else {
                                  setState(() => _addLog(
                                      'License failed: ${res.message}',
                                      ok: false));
                                  if (ctx.mounted) {
                                    setDlgState(() {
                                      checking = false;
                                      dialogOk = false;
                                      dialogMsg = '⚠ ${res.message}';
                                    });
                                  }
                                }
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openAccountDialog() {
    final nameCtrl = TextEditingController(text: _accountName);
    final phoneCtrl = TextEditingController(text: _accountPhone);
    final emailCtrl = TextEditingController(text: _googleEmail);
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: SizedBox(
          width: 420,
          child: _LedFrame(
            phase: _ledCtrl.value,
            enabled: _ledEnabled,
            colors: _led.colors,
            bgColor: _theme.card,
            staticBorder: _theme.border,
            radius: 14,
            borderWidth: 2.2,
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _LedLogo(
                      size: 42,
                      phase: _ledCtrl.value,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      accent: _led.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _LedText(
                        'បង្កើតគណនី / ចូលគណនី',
                        phase: _ledCtrl.value,
                        enabled: _ledEnabled,
                        baseColor: _led.accent,
                        colors: _led.colors,
                        isRainbow: _led.isRainbow,
                        fontSize: 15,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _ledInput('ឈ្មោះ:', nameCtrl, 'Full Name'),
                const SizedBox(height: 8),
                _ledInput('លេខទូរសព្ទ:', phoneCtrl, '012 345 678'),
                const SizedBox(height: 8),
                _ledInput('អ៊ីមែល Google:', emailCtrl, 'example@gmail.com'),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _LedButton(
                      text: 'Cancel',
                      phase: _ledCtrl.value,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      onTap: () => Navigator.pop(ctx),
                    ),
                    const SizedBox(width: 8),
                    _LedButton(
                      text: 'Create & Save',
                      phase: _ledCtrl.value,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      variant: 'hero',
                      onTap: () {
                        final name = nameCtrl.text.trim();
                        final phone = phoneCtrl.text.trim();
                        final email = emailCtrl.text.trim();
                        setState(() {
                          _accountName = name;
                          _accountPhone = phone;
                          _googleEmail = email;
                          _addLog(
                              'Account saved: ${name.isEmpty ? "User" : name}');
                        });
                        if (_licenseActive && _licenseKey.isNotEmpty) {
                          _FirebaseLicenseApi.syncAccount(
                            key: _licenseKey,
                            accountName: name,
                            accountPhone: phone,
                            googleEmail: email,
                          );
                        }
                        Navigator.pop(ctx);
                        _showNitToast('✅ បានរក្សាទុកគណនី!');
                      },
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

  void _openAddDialog() {
    final nameCtrl = TextEditingController();
    final idCtrl = TextEditingController();
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: SizedBox(
          width: 400,
          child: _LedFrame(
            phase: _ledCtrl.value,
            enabled: _ledEnabled,
            colors: _led.colors,
            bgColor: _theme.card,
            staticBorder: _theme.border,
            radius: 14,
            borderWidth: 2.2,
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _LedText(
                  'Add & Connect Remote PC',
                  phase: _ledCtrl.value,
                  enabled: _ledEnabled,
                  baseColor: _led.accent,
                  colors: _led.colors,
                  isRainbow: _led.isRainbow,
                  fontSize: 15,
                ),
                const SizedBox(height: 12),
                _ledInput('PC Name:', nameCtrl, 'ឧ. Customer PC'),
                const SizedBox(height: 8),
                _ledInput('Remote ID:', idCtrl, 'ឧ. 453 128 212'),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _LedButton(
                      text: 'Cancel',
                      phase: _ledCtrl.value,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      onTap: () => Navigator.pop(ctx),
                    ),
                    const SizedBox(width: 8),
                    _LedButton(
                      text: _tr['connect']!,
                      icon: Icons.bolt,
                      phase: _ledCtrl.value,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      variant: 'hero',
                      onTap: () {
                        Navigator.pop(ctx);
                        _connectReal(idCtrl.text, customName: nameCtrl.text);
                      },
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

  Widget _ledInput(String label, TextEditingController ctrl, String hint) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                color: _led.accent, fontWeight: FontWeight.bold, fontSize: 12)),
        const SizedBox(height: 4),
        _LedFrame(
          phase: _ledCtrl.value,
          enabled: _ledEnabled,
          colors: _led.colors,
          bgColor: _theme.input,
          staticBorder: _theme.border,
          radius: 10,
          borderWidth: 1.5,
          child: TextField(
            controller: ctrl,
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            ),
          ),
        ),
      ],
    );
  }

  /// ================= BUILD =================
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
          backgroundColor: _theme.winA,
          body: AnimatedBuilder(
            animation: _ledCtrl,
            builder: (context, _) {
              final p = _ledCtrl.value;
              return Stack(
                children: [
                  Container(
                    key: _childKey,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_theme.winA, _theme.winB, _theme.winC],
                        stops: const [0.0, 0.55, 1.0],
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(9, 9, 9, 6),
                    child: Row(
                      children: [
                        _buildSidebar(p),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            children: [
                              _buildTopHeader(p),
                              const SizedBox(height: 7),
                              _buildLiveBanner(p),
                              const SizedBox(height: 7),
                              _buildToolbar(p),
                              const SizedBox(height: 7),
                              Expanded(child: _buildMainCard(p)),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  const Spacer(),
                                  Text(
                                    _tr['licensed']!,
                                    style: TextStyle(
                                      color: _led.accent,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_toastMsg != null)
                    Positioned(
                      right: 20,
                      bottom: 34,
                      child: _LedFrame(
                        phase: p,
                        enabled: _ledEnabled,
                        colors: _led.colors,
                        bgColor: _theme.card,
                        staticBorder: _theme.border,
                        radius: 12,
                        borderWidth: 2.0,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 9),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _LedLogo(
                              size: 28,
                              phase: p,
                              enabled: _ledEnabled,
                              colors: _led.colors,
                              accent: _led.accent,
                            ),
                            const SizedBox(width: 8),
                            _LedText(
                              _toastMsg!,
                              phase: p,
                              enabled: _ledEnabled,
                              baseColor: _led.accent,
                              colors: _led.colors,
                              isRainbow: _led.isRainbow,
                              fontSize: 12,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(double p) {
    final navItems = [
      (Icons.double_arrow_rounded, _tr['nav_remote']!, const Color(0xFF38BDF8)),
      (Icons.people_alt_rounded, _tr['nav_saved']!, const Color(0xFF1877F2)),
      (Icons.settings_rounded, _tr['nav_settings']!, const Color(0xFFC084FC)),
      (Icons.receipt_long_rounded, _tr['nav_logs']!, const Color(0xFF34D399)),
      (Icons.info_rounded, _tr['nav_about']!, const Color(0xFF38BDF8)),
      (Icons.download_rounded, _tr['nav_download']!, const Color(0xFF38BDF8)),
    ];

    return SizedBox(
      width: 136,
      child: _LedFrame(
        phase: p,
        enabled: _ledEnabled,
        colors: _led.colors,
        bgColor: _theme.card,
        staticBorder: _theme.border,
        radius: 14,
        borderWidth: 2.0,
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        child: Column(
          children: [
            _LedLogo(
              size: 68,
              phase: p,
              enabled: _ledEnabled,
              colors: _led.colors,
              accent: _led.accent,
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: navItems.length,
                separatorBuilder: (_, __) => const SizedBox(height: 7),
                itemBuilder: (ctx, i) {
                  final active = _pageIdx == i;
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setState(() => _pageIdx = i),
                      child: Container(
                        height: 58,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(11),
                          gradient: _ledEnabled
                              ? SweepGradient(
                                  transform: GradientRotation(
                                      (p + i * 0.12) * 2 * math.pi),
                                  colors: _led.colors,
                                )
                              : null,
                          border: _ledEnabled
                              ? null
                              : Border.all(
                                  color: active ? _led.accent : _theme.border,
                                  width: 1.4,
                                ),
                        ),
                        padding:
                            EdgeInsets.all(_ledEnabled ? (active ? 2.2 : 1.6) : 0),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            gradient: active
                                ? LinearGradient(
                                    colors: [_theme.navActiveA, _led.accent])
                                : null,
                            color: active ? null : _theme.navBg,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(navItems[i].$1,
                                  size: 20,
                                  color: active ? Colors.white : navItems[i].$3),
                              const SizedBox(height: 2),
                              active
                                  ? Text(
                                      navItems[i].$2,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 10.5,
                                      ),
                                    )
                                  : _LedText(
                                      navItems[i].$2,
                                      phase: (p + i * 0.1) % 1.0,
                                      enabled: _ledEnabled,
                                      baseColor: _led.accent,
                                      colors: _led.colors,
                                      isRainbow: _led.isRainbow,
                                      fontSize: 10.5,
                                    ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            GestureDetector(
              onTap: _openAccountDialog,
              child: _LedFrame(
                phase: p,
                enabled: _ledEnabled,
                colors: _led.colors,
                bgColor: _theme.cardAlt,
                staticBorder: _theme.border,
                radius: 11,
                borderWidth: 1.6,
                padding:
                    const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                child: Column(
                  children: [
                    const Icon(Icons.workspace_premium,
                        color: Color(0xFF38BDF8), size: 24),
                    _LedText(
                      'NIT Remote',
                      phase: p,
                      enabled: _ledEnabled,
                      baseColor: _led.accent,
                      colors: _led.colors,
                      isRainbow: _led.isRainbow,
                      fontSize: 11.5,
                      align: TextAlign.center,
                    ),
                    _LedText(
                      _accountName.isNotEmpty ? _accountName : _tr['brand_sub']!,
                      phase: (p + 0.3) % 1.0,
                      enabled: _ledEnabled,
                      baseColor: _led.accent,
                      colors: _led.colors,
                      isRainbow: _led.isRainbow,
                      fontSize: 9.5,
                      align: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader(double p) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          _NitBrandTitle(
            phase: p,
            enabled: _ledEnabled,
            colors: _led.colors,
            accent: _led.accent,
            isRainbow: _led.isRainbow,
            size: 18,
          ),
          const Spacer(),
          _LedButton(
            text: _licenseActive
                ? (_licenseStatus.isNotEmpty
                    ? 'VIP • $_licenseStatus'
                    : _tr['vip_active']!)
                : _tr['vip_none']!,
            icon: Icons.vpn_key_rounded,
            iconColor: const Color(0xFFFACC15),
            phase: p,
            enabled: _ledEnabled,
            colors: _led.colors,
            theme: _theme,
            accent: _led.accent,
            isRainbow: _led.isRainbow,
            height: 32,
            onTap: _openKeyDialog,
          ),
          const SizedBox(width: 6),
          _LedButton(
            text: _accountName.isNotEmpty ? _accountName : _tr['login']!,
            icon: Icons.person_rounded,
            iconColor: const Color(0xFF38BDF8),
            phase: (p + 0.2) % 1.0,
            enabled: _ledEnabled,
            colors: _led.colors,
            theme: _theme,
            accent: _led.accent,
            isRainbow: _led.isRainbow,
            height: 32,
            onTap: _openAccountDialog,
          ),
          const SizedBox(width: 6),
          _LedButton(
            text: _lang == 'km' ? 'ខ្មែរ' : 'EN',
            icon: Icons.language,
            iconColor: const Color(0xFF34D399),
            phase: (p + 0.4) % 1.0,
            enabled: _ledEnabled,
            colors: _led.colors,
            theme: _theme,
            accent: _led.accent,
            isRainbow: _led.isRainbow,
            height: 32,
            onTap: () => setState(() => _lang = _lang == 'km' ? 'en' : 'km'),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveBanner(double p) {
    return SizedBox(
      height: 40,
      child: _LedFrame(
        phase: (p + 0.15) % 1.0,
        enabled: _ledEnabled,
        colors: _led.colors,
        bgColor: _theme.card,
        staticBorder: _theme.border,
        radius: 12,
        borderWidth: 1.7,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            _LedButton(
              text: '● ${_tr['live']!}',
              phase: p,
              enabled: _ledEnabled,
              colors: _led.colors,
              theme: _theme,
              accent: _led.accent,
              isRainbow: _led.isRainbow,
              height: 26,
              radius: 8,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (ctx, cons) {
                  final x = -cons.maxWidth + _marqueePos * (cons.maxWidth * 2.2);
                  return ClipRect(
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Transform.translate(
                          offset: Offset(x, 0),
                          child: _LedText(
                            _tr['welcome']!,
                            phase: p,
                            enabled: _ledEnabled,
                            baseColor: _led.accent,
                            colors: _led.colors,
                            isRainbow: _led.isRainbow,
                            fontSize: 12.5,
                            weight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            _LedButton(
              text: 'RustDesk Settings',
              icon: Icons.tune_rounded,
              phase: (p + 0.35) % 1.0,
              enabled: _ledEnabled,
              colors: _led.colors,
              theme: _theme,
              accent: _led.accent,
              isRainbow: _led.isRainbow,
              height: 26,
              radius: 8,
              onTap: DesktopTabPage.onAddSetting,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(double p) {
    return SizedBox(
      height: 44,
      child: _LedFrame(
        phase: (p + 0.25) % 1.0,
        enabled: _ledEnabled,
        colors: _led.colors,
        bgColor: _theme.card,
        staticBorder: _theme.border,
        radius: 12,
        borderWidth: 1.7,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Container(
                decoration: BoxDecoration(
                  color: _theme.input,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _theme.border),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  decoration: InputDecoration(
                    hintText: _tr['search_ph'],
                    hintStyle:
                        const TextStyle(color: Colors.white38, fontSize: 11.5),
                    border: InputBorder.none,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 3,
              child: Container(
                decoration: BoxDecoration(
                  color: _theme.input,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _theme.border),
                ),
                child: TextField(
                  controller: _remoteIdCtrl,
                  onSubmitted: (v) => _connectReal(v),
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  decoration: InputDecoration(
                    hintText: _tr['id_ph'],
                    hintStyle:
                        const TextStyle(color: Colors.white38, fontSize: 11.5),
                    border: InputBorder.none,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _LedButton(
              text: _tr['connect']!,
              icon: Icons.bolt,
              phase: (p + 0.2) % 1.0,
              enabled: _ledEnabled,
              colors: _led.colors,
              theme: _theme,
              accent: _led.accent,
              isRainbow: _led.isRainbow,
              variant: 'hero',
              height: 30,
              radius: 9,
              onTap: () {
                if (_remoteIdCtrl.text.trim().isNotEmpty) {
                  _connectReal(_remoteIdCtrl.text);
                } else {
                  _openAddDialog();
                }
              },
            ),
            const SizedBox(width: 6),
            _LedButton(
              text: _tr['clear']!,
              phase: (p + 0.4) % 1.0,
              enabled: _ledEnabled,
              colors: _led.colors,
              theme: _theme,
              accent: _led.accent,
              isRainbow: _led.isRainbow,
              height: 30,
              radius: 9,
              onTap: () => setState(() {
                _searchCtrl.clear();
                _remoteIdCtrl.clear();
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainCard(double p) {
    Widget body;
    switch (_pageIdx) {
      case 1:
      case 0:
        body = _buildRemotePcPage(p);
        break;
      case 2:
        body = _buildSettingsPage(p);
        break;
      case 3:
        body = _buildLogsPage(p);
        break;
      case 4:
        body = _buildAboutPage(p);
        break;
      case 5:
        body = _buildDownloadPage(p);
        break;
      default:
        body = _buildRemotePcPage(p);
    }

    return _LedFrame(
      phase: (p + 0.35) % 1.0,
      enabled: _ledEnabled,
      colors: _led.colors,
      bgColor: _theme.card,
      staticBorder: _theme.border,
      radius: 14,
      borderWidth: 2.0,
      padding: const EdgeInsets.all(11),
      child: body,
    );
  }

  Widget _sectionHeader(String title, double p, {Widget? trailing}) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 17,
          decoration: BoxDecoration(
            color: _led.accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _LedText(
            title,
            phase: p,
            enabled: _ledEnabled,
            baseColor: _led.accent,
            colors: _led.colors,
            isRainbow: _led.isRainbow,
            fontSize: 14.5,
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  /// ================= PAGE 0/1: REMOTE PC (LIVE RUSTDESK ID & PASS) =================
  Widget _buildRemotePcPage(double p) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final rows = _devices
        .where((d) =>
            q.isEmpty ||
            d.name.toLowerCase().contains(q) ||
            d.id.toLowerCase().contains(q))
        .toList();

    return Consumer<ServerModel>(
      builder: (context, model, _) {
        final realId = model.serverId.text.trim();
        final realPass = model.serverPasswd.text.trim();
        final displayId = realId.isNotEmpty ? realId : 'Loading...';
        final displayPass = realPass.isNotEmpty ? realPass : '------';

        return Column(
          children: [
            _sectionHeader(
              _tr['remote_title']!,
              p,
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF064E3B).withOpacity(0.55),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF34D399), width: 1),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 7, color: Color(0xFF34D399)),
                    SizedBox(width: 5),
                    Text(
                      'Ready',
                      style: TextStyle(
                        color: Color(0xFFA7F3D0),
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            // Compact LED Box for REAL RustDesk User ID & Password
            _LedFrame(
              phase: (p + 0.05) % 1.0,
              enabled: _ledEnabled,
              colors: _led.colors,
              bgColor: _theme.input,
              staticBorder: _theme.border,
              radius: 10,
              borderWidth: 1.6,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                children: [
                  Icon(Icons.computer_rounded, size: 14, color: _led.accent),
                  const SizedBox(width: 6),
                  const Text('ID:',
                      style: TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(width: 5),
                  SelectableText(
                    displayId,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Consolas',
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: realId));
                      _showNitToast('បាន Copy ID: $realId');
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(Icons.copy_rounded,
                          size: 13, color: _led.accent),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    color: _theme.border,
                  ),
                  Icon(Icons.lock_outline_rounded, size: 14, color: _led.accent),
                  const SizedBox(width: 6),
                  const Text('PASS:',
                      style: TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(width: 5),
                  SelectableText(
                    _showMyPass ? displayPass : '••••••',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Consolas',
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => setState(() => _showMyPass = !_showMyPass),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        _showMyPass
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 13,
                        color: Colors.white60,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => bind.mainUpdateTemporaryPassword(),
                    child: const Padding(
                      padding: EdgeInsets.all(3),
                      child: Icon(Icons.refresh_rounded,
                          size: 13, color: Colors.white70),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: realPass));
                      _showNitToast('បាន Copy Password!');
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(Icons.copy_rounded,
                          size: 13, color: _led.accent),
                    ),
                  ),
                  const Spacer(),
                  _LedButton(
                    text: 'Copy ID & Pass',
                    icon: Icons.content_copy_rounded,
                    phase: p,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    theme: _theme,
                    accent: _led.accent,
                    isRainbow: _led.isRainbow,
                    height: 26,
                    radius: 8,
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(text: 'ID: $realId | Pass: $realPass'),
                      );
                      _showNitToast('✅ បាន Copy ID & Pass!');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Feature checkboxes
            _LedFrame(
              phase: (p + 0.1) % 1.0,
              enabled: _ledEnabled,
              colors: _led.colors,
              bgColor: _theme.cardAlt,
              staticBorder: _theme.border,
              radius: 12,
              borderWidth: 1.6,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  _ledCheck('Allow File', _allowFile,
                      (v) => setState(() => _allowFile = v)),
                  _ledCheck('Clipboard', _allowClipboard,
                      (v) => setState(() => _allowClipboard = v)),
                  _ledCheck('Audio', _allowAudio,
                      (v) => setState(() => _allowAudio = v)),
                  _ledCheck('Auto-Copy ID', _autoCopyId,
                      (v) => setState(() => _autoCopyId = v)),
                  const Spacer(),
                  _LedButton(
                    text: 'Set Password',
                    icon: Icons.key_rounded,
                    phase: p,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    theme: _theme,
                    accent: _led.accent,
                    isRainbow: _led.isRainbow,
                    height: 26,
                    onTap: () => setPasswordDialog(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Device Table (empty until Connect/Add)
            Expanded(
              child: _LedFrame(
                phase: (p + 0.3) % 1.0,
                enabled: _ledEnabled,
                colors: _led.colors,
                bgColor: _theme.input,
                staticBorder: _theme.border,
                radius: 12,
                borderWidth: 1.6,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      color: _theme.navBg,
                      child: Row(
                        children: [
                          const SizedBox(
                              width: 40,
                              child: Text('Use',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                          const SizedBox(
                              width: 40,
                              child: Text('#',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                          Expanded(
                              flex: 3,
                              child: Text('PC Name',
                                  style: TextStyle(
                                      color: _led.accent,
                                      fontWeight: FontWeight.bold))),
                          Expanded(
                              flex: 2,
                              child: Text('Status',
                                  style: TextStyle(
                                      color: _led.accent,
                                      fontWeight: FontWeight.bold))),
                          Expanded(
                              flex: 2,
                              child: Text('NIT Remote ID',
                                  style: TextStyle(
                                      color: _led.accent,
                                      fontWeight: FontWeight.bold))),
                        ],
                      ),
                    ),
                    Expanded(
                      child: rows.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.devices_other_rounded,
                                      size: 42,
                                      color: _led.accent.withOpacity(0.5)),
                                  const SizedBox(height: 6),
                                  _LedText(
                                    _tr['empty_title']!,
                                    phase: p,
                                    enabled: _ledEnabled,
                                    baseColor: _led.accent,
                                    colors: _led.colors,
                                    isRainbow: _led.isRainbow,
                                    fontSize: 13.5,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(_tr['empty_sub']!,
                                      style: const TextStyle(
                                          color: Colors.white54, fontSize: 11.5)),
                                ],
                              ),
                            )
                          : ListView.separated(
                              itemCount: rows.length,
                              separatorBuilder: (_, __) =>
                                  Divider(height: 1, color: _theme.border),
                              itemBuilder: (ctx, i) {
                                final d = rows[i];
                                return InkWell(
                                  onDoubleTap: () => _connectReal(d.id),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 7),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 40,
                                          child: Checkbox(
                                            value: d.selected,
                                            activeColor: _led.accent,
                                            onChanged: (v) => setState(
                                                () => d.selected = v ?? false),
                                          ),
                                        ),
                                        SizedBox(
                                            width: 40, child: Text('${i + 1}')),
                                        Expanded(
                                            flex: 3,
                                            child: Text(d.name,
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold))),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            d.status,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF34D399),
                                            ),
                                          ),
                                        ),
                                        Expanded(flex: 2, child: Text(d.id)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Bottom action buttons
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _LedButton(
                    text: '▶  ${_tr['connect']!} Remote PC',
                    phase: p,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    theme: _theme,
                    accent: _led.accent,
                    isRainbow: _led.isRainbow,
                    variant: 'hero',
                    height: 38,
                    radius: 10,
                    onTap: () {
                      if (_remoteIdCtrl.text.trim().isNotEmpty) {
                        _connectReal(_remoteIdCtrl.text);
                      } else {
                        _openAddDialog();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _LedButton(
                    text: 'Delete',
                    icon: Icons.delete_forever,
                    phase: (p + 0.25) % 1.0,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    theme: _theme,
                    accent: _led.accent,
                    isRainbow: _led.isRainbow,
                    variant: 'red',
                    height: 38,
                    radius: 10,
                    onTap: () {
                      final n = _devices.where((d) => d.selected).length;
                      if (n == 0) {
                        _showNitToast('សូមធីកជ្រើស PC ដែលចង់លុប!');
                        return;
                      }
                      setState(() {
                        _devices.removeWhere((d) => d.selected);
                        _addLog('Removed $n PC(s).');
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _LedButton(
                    text: 'Add PC',
                    icon: Icons.add_circle_outline,
                    phase: (p + 0.5) % 1.0,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    theme: _theme,
                    accent: _led.accent,
                    isRainbow: _led.isRainbow,
                    variant: 'green',
                    height: 38,
                    radius: 10,
                    onTap: _openAddDialog,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _ledCheck(String label, bool val, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: val,
            activeColor: _led.accent,
            side: BorderSide(color: _led.accent, width: 1.4),
            onChanged: (v) => onChanged(v ?? false),
          ),
          Text(label,
              style: TextStyle(
                  color: _led.accent,
                  fontWeight: FontWeight.bold,
                  fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _buildSettingsPage(double p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          _tr['settings_title']!,
          p,
          trailing: _LedButton(
            text: 'RustDesk Settings',
            icon: Icons.open_in_new,
            phase: p,
            enabled: _ledEnabled,
            colors: _led.colors,
            theme: _theme,
            accent: _led.accent,
            isRainbow: _led.isRainbow,
            height: 28,
            onTap: DesktopTabPage.onAddSetting,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _LedFrame(
            phase: (p + 0.15) % 1.0,
            enabled: _ledEnabled,
            colors: _led.colors,
            bgColor: _theme.cardAlt,
            staticBorder: _theme.border,
            radius: 12,
            borderWidth: 1.7,
            padding: const EdgeInsets.all(14),
            child: ListView(
              children: [
                Row(
                  children: [
                    const SizedBox(
                        width: 150,
                        child: Text('Background Color:',
                            style: TextStyle(fontWeight: FontWeight.bold))),
                    Wrap(
                      spacing: 9,
                      children: List.generate(_kThemes.length, (i) {
                        final sel = _themeIdx == i;
                        return GestureDetector(
                          onTap: () => setState(() => _themeIdx = i),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: sel
                                  ? Border.all(color: Colors.white, width: 2.5)
                                  : null,
                            ),
                            padding: const EdgeInsets.all(3),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _kThemes[i].swatch,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const SizedBox(
                        width: 150,
                        child: Text('LED Light Color:',
                            style: TextStyle(fontWeight: FontWeight.bold))),
                    Wrap(
                      spacing: 9,
                      children: List.generate(_kLedPresets.length, (i) {
                        final sel = _ledIdx == i;
                        final lp = _kLedPresets[i];
                        return GestureDetector(
                          onTap: () => setState(() => _ledIdx = i),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: sel
                                  ? Border.all(color: Colors.white, width: 2.5)
                                  : null,
                            ),
                            padding: const EdgeInsets.all(3),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: lp.isRainbow
                                    ? SweepGradient(colors: lp.colors)
                                    : null,
                                color: lp.isRainbow ? null : lp.accent,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  title: Text('Enable Running LED Border & Text Light',
                      style: TextStyle(
                          color: _led.accent, fontWeight: FontWeight.bold)),
                  activeColor: _led.accent,
                  value: _ledEnabled,
                  onChanged: (v) {
                    setState(() => _ledEnabled = v);
                    if (v) {
                      _ledCtrl.repeat();
                    } else {
                      _ledCtrl.stop();
                    }
                  },
                ),
                Row(
                  children: [
                    const SizedBox(
                        width: 150,
                        child: Text('LED Speed:',
                            style: TextStyle(fontWeight: FontWeight.bold))),
                    Expanded(
                      child: Slider(
                        min: 1,
                        max: 12,
                        divisions: 11,
                        activeColor: _led.accent,
                        value: _ledSpeed,
                        onChanged: _updateLedSpeed,
                      ),
                    ),
                    Text('${_ledSpeed.round()}x',
                        style: TextStyle(
                            color: _led.accent, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: _LedButton(
            text: _tr['apply_save']!,
            icon: Icons.save_rounded,
            phase: p,
            enabled: _ledEnabled,
            colors: _led.colors,
            theme: _theme,
            accent: _led.accent,
            isRainbow: _led.isRainbow,
            variant: 'hero',
            height: 38,
            radius: 10,
            onTap: () {
              _addLog('Applied theme ${_theme.name} / LED ${_led.name}');
              _showNitToast('✅ បានអនុវត្ត និង រក្សាទុក!');
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLogsPage(double p) {
    return Column(
      children: [
        _sectionHeader(
          _tr['logs_title']!,
          p,
          trailing: _LedButton(
            text: _tr['clear']!,
            phase: p,
            enabled: _ledEnabled,
            colors: _led.colors,
            theme: _theme,
            accent: _led.accent,
            isRainbow: _led.isRainbow,
            height: 28,
            onTap: () => setState(() => _logs.clear()),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _LedFrame(
            phase: (p + 0.2) % 1.0,
            enabled: _ledEnabled,
            colors: _led.colors,
            bgColor: _theme.input,
            staticBorder: _theme.border,
            radius: 12,
            borderWidth: 1.7,
            padding: const EdgeInsets.all(12),
            child: _logs.isEmpty
                ? const Center(
                    child: Text('No logs yet.',
                        style: TextStyle(color: Colors.white54)))
                : ListView.separated(
                    itemCount: _logs.length,
                    separatorBuilder: (_, __) => Divider(
                        height: 8, color: _theme.border.withOpacity(0.5)),
                    itemBuilder: (ctx, i) => Text(
                      '[${_logs[i].time}]  ${_logs[i].msg}',
                      style: const TextStyle(
                          fontFamily: 'Consolas',
                          fontSize: 12,
                          color: Colors.white70),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildAboutPage(double p) {
    return Column(
      children: [
        Expanded(
          flex: 5,
          child: _LedFrame(
            phase: p,
            enabled: _ledEnabled,
            colors: _led.colors,
            bgColor: _theme.input,
            staticBorder: _theme.border,
            radius: 12,
            borderWidth: 2.0,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LedLogo(
                    size: 100,
                    phase: p,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    accent: _led.accent,
                  ),
                  const SizedBox(height: 10),
                  _NitBrandTitle(
                    phase: p,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    accent: _led.accent,
                    isRainbow: _led.isRainbow,
                    size: 24,
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'All-in-One Remote PC Support Tool for Online Game Shops',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        _LedFrame(
          phase: (p + 0.25) % 1.0,
          enabled: _ledEnabled,
          colors: _led.colors,
          bgColor: _theme.cardAlt,
          staticBorder: _theme.border,
          radius: 12,
          borderWidth: 1.7,
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              _LedText(
                _tr['chat_admin']!,
                phase: p,
                enabled: _ledEnabled,
                baseColor: _led.accent,
                colors: _led.colors,
                isRainbow: _led.isRainbow,
                fontSize: 13.5,
                align: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _LedButton(
                      text: 'Telegram',
                      icon: Icons.send_rounded,
                      iconColor: const Color(0xFF229ED9),
                      phase: p,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      height: 36,
                      onTap: () => _openExternalUrl(
                          _kAdminLinks['telegram']!, 'Telegram'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _LedButton(
                      text: 'TikTok',
                      icon: Icons.music_note_rounded,
                      iconColor: const Color(0xFF25F4EE),
                      phase: (p + 0.2) % 1.0,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      height: 36,
                      onTap: () =>
                          _openExternalUrl(_kAdminLinks['tiktok']!, 'TikTok'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _LedButton(
                      text: 'YouTube',
                      icon: Icons.play_arrow_rounded,
                      iconColor: const Color(0xFFFF0000),
                      phase: (p + 0.4) % 1.0,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      height: 36,
                      onTap: () =>
                          _openExternalUrl(_kAdminLinks['youtube']!, 'YouTube'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _LedButton(
                      text: 'Facebook',
                      icon: Icons.facebook_rounded,
                      iconColor: const Color(0xFF1877F2),
                      phase: (p + 0.6) % 1.0,
                      enabled: _ledEnabled,
                      colors: _led.colors,
                      theme: _theme,
                      accent: _led.accent,
                      isRainbow: _led.isRainbow,
                      height: 36,
                      onTap: () => _openExternalUrl(
                          _kAdminLinks['facebook']!, 'Facebook'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadPage(double p) {
    final items = [
      (
        'Windows 64-bit (.exe)',
        'សម្រាប់កុំព្យូទ័រ Windows 10 / 11 (Intel / AMD)',
        Icons.window,
        'windows'
      ),
      ('Android App (.apk)', 'សម្រាប់ទូរសព្ទ Android', Icons.android, 'android'),
      ('Portable Zip', 'បើកប្រើភ្លាមមិនបាច់ Install', Icons.folder_zip, 'portable'),
    ];
    return Column(
      children: [
        _sectionHeader('Download NIT Remote V1', p),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (ctx, i) => _LedFrame(
              phase: (p + i * 0.2) % 1.0,
              enabled: _ledEnabled,
              colors: _led.colors,
              bgColor: _theme.cardAlt,
              staticBorder: _theme.border,
              radius: 12,
              borderWidth: 1.7,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(items[i].$3, color: _led.accent, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(items[i].$1,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13.5)),
                        Text(items[i].$2,
                            style: const TextStyle(
                                color: Colors.white60, fontSize: 11.5)),
                      ],
                    ),
                  ),
                  _LedButton(
                    text: 'Download',
                    icon: Icons.download_rounded,
                    phase: p,
                    enabled: _ledEnabled,
                    colors: _led.colors,
                    theme: _theme,
                    accent: _led.accent,
                    isRainbow: _led.isRainbow,
                    variant: 'hero',
                    onTap: () => _openExternalUrl(
                        _kDownloadLinks[items[i].$4]!, items[i].$1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
