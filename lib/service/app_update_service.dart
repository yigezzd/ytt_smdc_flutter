import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:flutter_deer/util/file_log_writer.dart';
import 'package:flutter_deer/util/toast_utils.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// iTunes Lookup 专用 Dio：苹果公开接口，不走业务签名与 YttSvr baseUrl
final Dio _itunesLookupDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
    validateStatus: (_) => true,
  ),
);

/// APP 版本信息（对齐 smdcapp VersionBean）
class AppVersionInfo {
  const AppVersionInfo({
    required this.vcode,
    required this.cname,
    required this.updateinfo,
    required this.downaddress,
    required this.updateaddress,
    required this.forceupdate,
    required this.isnewaccountver,
    required this.size,
  });

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) {
    return AppVersionInfo(
      vcode: int.tryParse('${json['vcode'] ?? ''}') ?? 0,
      cname: json['cname']?.toString() ?? '',
      updateinfo: json['updateinfo']?.toString() ?? '',
      downaddress: json['downaddress']?.toString() ?? '',
      updateaddress: json['updateaddress']?.toString() ?? '',
      forceupdate: int.tryParse('${json['forceupdate'] ?? '0'}') ?? 0,
      isnewaccountver: int.tryParse('${json['isnewaccountver'] ?? '0'}') ?? 0,
      size: json['size']?.toString() ?? '',
    );
  }

  /// 服务端版本号（与本机 versionCode 比较）
  final int vcode;

  /// 版本名（如 v2.1.42）
  final String cname;

  /// 更新说明
  final String updateinfo;

  /// 下载地址（Android 为 APK；iOS 为 App Store / 分发地址）
  final String downaddress;

  /// 手动下载地址（备用）
  final String updateaddress;

  /// 1 = 强制更新
  final int forceupdate;

  /// 1 = 登录页提示更新；其它值 = 不提示（仅设置内手动更新）
  final int isnewaccountver;

  /// 安装包大小（如 10.4M）
  final String size;

  /// 强制更新（登录页不可跳过）
  bool get forced => forceupdate == 1;

  /// 登录页是否提示更新（对齐 smdcapp LoginActivity：isnewaccountver == 1 才提示）
  bool get promptOnLogin => isnewaccountver == 1;

  /// 下载地址：优先 downaddress，为空时退回 updateaddress
  String get downloadUrl => downaddress.isNotEmpty ? downaddress : updateaddress;

  /// 弹窗展示的更新说明（smdcapp 使用 ";" 分隔条目）
  String get displayInfo {
    final String text = updateinfo.replaceAll(';', '\n').trim();
    return text.isNotEmpty ? text : '发现新版本，建议立即更新';
  }
}

/// APP 版本检查（对齐 smdcapp LoginHttpUtil.getVersion）
class AppUpdateService {
  AppUpdateService._();

  /// OEM 渠道号（对齐 smdcapp BuildConfig.OEM_UPDATE_CODE，标准 APP 为 10000）
  static const String appId = '10000';

  /// 客户端类型：Android 8 / iOS 7
  static String get clientType =>
      defaultTargetPlatform == TargetPlatform.iOS ? '7' : '8';

  /// 构建时通过 --dart-define=FULL_VERSION 注入的版本号（如 1.0.3，与展示一致）
  static const String _kFullVersion = String.fromEnvironment('FULL_VERSION');

  static String _localVcode = '';

  /// 版本号：优先取构建注入的 FULL_VERSION（三段式，如 1.0.3），
  /// 调试运行时回退 version+buildNumber
  static Future<String> fullVersionName() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      if (_kFullVersion.isNotEmpty) {
        return _kFullVersion;
      }
      return info.buildNumber.isNotEmpty
          ? '${info.version}.${info.buildNumber}'
          : info.version;
    } catch (_) {
      return '';
    }
  }

  /// 对外展示的版本名（如 1.0.3）：iOS 为商店版本（构建时 --build-name 注入，
  /// 与 App Store 展示版本一致），Android 为 pubspec 的 versionName
  static Future<String> displayVersionName() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) {
        return info.version;
      }
    } catch (_) {}
    return fullVersionName();
  }

  /// 本机 vcode：展示版本名去掉小数点（如 1.0.3 → 103），
  /// 对齐 smdcapp 的 versionCode 语义（versionName 2.1.44 → versionCode 2144）。
  /// 注意取三位版本名而非 FULL_VERSION，后者含构建号（1.0.3.3 → 1033）与后台记录对不上
  static Future<String> localVersionCode() async {
    if (_localVcode.isNotEmpty) {
      return _localVcode;
    }
    final String name = await displayVersionName();
    _localVcode = name.replaceAll(RegExp(r'[^0-9]'), '');
    return _localVcode;
  }

  /// 检查新版本；[showError] 为 true 时网络/业务错误会 Toast 提示。
  ///
  /// iOS 走苹果 iTunes Lookup 公开接口（App Store 安装的包只能由商店完成
  /// 下载安装，无需业务服务端）；Android 仍走服务端版本接口（需要 APK 下载地址
  /// 与强制更新策略）。
  ///
  /// 服务端只返回比 vcode 新的记录，这里再按本机 versionCode 兜底比较一次。
  /// 返回 null 表示已是最新版本或检查失败。
  static Future<AppVersionInfo?> checkVersion({bool showError = false}) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return _checkVersionFromAppStore(showError: showError);
    }
    final String vcode = await localVersionCode();
    final Map<String, dynamic> result = await requestForm(
      HttpApi.appCheckVersion,
      <String, dynamic>{
        'vcode': vcode.isNotEmpty ? vcode : '0',
        'clienttype': clientType,
        'appid': appId,
        'isdebug': '0',
      },
      showError: showError,
    );
    final dynamic data = result['data'];
    if (data is! List || data.isEmpty) {
      return null;
    }
    final int localCode = int.tryParse(vcode) ?? 0;
    final String localVersion = await displayVersionName();
    // 后台可能同时挂着新旧口径的记录（如 1.0.0.2/1002 与 1.0.4/104），
    // 遍历全部记录，只认版本名比本机新的最高版本，避免旧记录被当成更新弹出
    AppVersionInfo? best;
    String bestVersion = '';
    for (final dynamic item in data) {
      if (item is! Map) {
        continue;
      }
      final AppVersionInfo info =
          AppVersionInfo.fromJson(Map<String, dynamic>.from(item));
      if (info.vcode > 0 && info.vcode <= localCode) {
        continue;
      }
      final String cnameVersion =
          info.cname.replaceFirst(RegExp(r'^[vV]'), '');
      if (cnameVersion.isEmpty ||
          localVersion.isEmpty ||
          _compareVersion(cnameVersion, localVersion) <= 0) {
        continue;
      }
      if (best == null || _compareVersion(cnameVersion, bestVersion) > 0) {
        best = info;
        bestVersion = cnameVersion;
      }
    }
    return best;
  }

  /// iOS：走苹果 iTunes Lookup 公开接口检查更新
  ///
  /// 商店营销版本（如 1.0.2）与本机 CFBundleShortVersionString 做语义比较，
  /// 而非 App 内展示的 FULL_VERSION（如 1.0.0.2）。该接口不提供强制更新等
  /// 策略，统一按“登录页提示、可跳过”处理。
  static Future<AppVersionInfo?> _checkVersionFromAppStore({
    bool showError = false,
  }) async {
    final PackageInfo info = await PackageInfo.fromPlatform();
    final String bundleId = info.packageName;
    if (bundleId.isEmpty) {
      return null;
    }
    final Stopwatch stopwatch = Stopwatch()..start();
    Response<dynamic> response;
    try {
      response = await _itunesLookupDio.get<dynamic>(
        'https://itunes.apple.com/lookup',
        queryParameters: <String, dynamic>{
          'bundleId': bundleId,
          'country': 'cn',
          // 时间戳绕过 iTunes 查询缓存，新版本上架后能尽快感知
          't': DateTime.now().millisecondsSinceEpoch,
        },
      );
    } catch (e) {
      FileLogWriter.instance.writeApiLog(
        method: 'GET',
        path: '/itunes/lookup',
        result: '异常: $e',
        success: false,
        elapsedMs: stopwatch.elapsedMilliseconds,
        params: bundleId,
      );
      if (showError) {
        Toast.show('检查更新失败，请稍后重试');
      }
      rethrow;
    }
    stopwatch.stop();
    dynamic data = response.data;
    // iTunes Lookup 返回 Content-Type: text/javascript，Dio 默认转换器只对 JSON MIME 自动解码，
    // 这里拿到的是原始字符串，需要手动 jsonDecode
    if (data is String) {
      try {
        data = jsonDecode(data);
      } catch (_) {
        data = null;
      }
    }
    final dynamic results = data is Map ? data['results'] : null;
    final dynamic first =
        results is List && results.isNotEmpty ? results.first : null;
    if (first is! Map) {
      FileLogWriter.instance.writeApiLog(
        method: 'GET',
        path: '/itunes/lookup',
        result: '结果为空 (bundleId=$bundleId status=${response.statusCode} '
            'type=${response.data.runtimeType})',
        success: false,
        elapsedMs: stopwatch.elapsedMilliseconds,
        params: bundleId,
      );
      return null;
    }
    final String storeVersion = first['version']?.toString() ?? '';
    final String trackViewUrl = first['trackViewUrl']?.toString() ?? '';
    final String releaseNotes = first['releaseNotes']?.toString() ?? '';
    final int compare = _compareVersion(storeVersion, info.version);
    FileLogWriter.instance.writeApiLog(
      method: 'GET',
      path: '/itunes/lookup',
      result: '商店=$storeVersion 本机=${info.version} '
          '${compare > 0 ? '有新版本' : '已是最新'}',
      success: true,
      elapsedMs: stopwatch.elapsedMilliseconds,
      params: bundleId,
    );
    if (compare <= 0 || trackViewUrl.isEmpty) {
      return null;
    }
    return AppVersionInfo(
      vcode: 0,
      cname: 'V$storeVersion',
      updateinfo: releaseNotes,
      downaddress: trackViewUrl,
      updateaddress: trackViewUrl,
      forceupdate: 0,
      isnewaccountver: 1,
      size: '',
    );
  }

  /// 语义化版本比较：a 大于 b 返回 1，相等返回 0，小于返回 -1
  static int _compareVersion(String a, String b) {
    final List<int> pa =
        a.split('.').map((String e) => int.tryParse(e.trim()) ?? 0).toList();
    final List<int> pb =
        b.split('.').map((String e) => int.tryParse(e.trim()) ?? 0).toList();
    final int length = pa.length > pb.length ? pa.length : pb.length;
    for (int i = 0; i < length; i++) {
      final int va = i < pa.length ? pa[i] : 0;
      final int vb = i < pb.length ? pb[i] : 0;
      if (va != vb) {
        return va > vb ? 1 : -1;
      }
    }
    return 0;
  }
}
