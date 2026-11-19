import 'package:flutter/foundation.dart';
import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:package_info_plus/package_info_plus.dart';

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

  static String _localVcode = '';

  /// 本机 versionCode（Android 为 versionCode，iOS 为 CFBundleVersion）
  static Future<String> localVersionCode() async {
    if (_localVcode.isNotEmpty) {
      return _localVcode;
    }
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      _localVcode = info.buildNumber;
    } catch (_) {}
    return _localVcode;
  }

  /// 检查新版本；[showError] 为 true 时网络/业务错误会 Toast 提示。
  ///
  /// 服务端只返回比 vcode 新的记录，这里再按本机 versionCode 兜底比较一次。
  /// 返回 null 表示已是最新版本或检查失败。
  static Future<AppVersionInfo?> checkVersion({bool showError = false}) async {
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
    final dynamic first = data.first;
    if (first is! Map) {
      return null;
    }
    final AppVersionInfo info =
        AppVersionInfo.fromJson(Map<String, dynamic>.from(first));
    final int localCode = int.tryParse(vcode) ?? 0;
    if (info.vcode > 0 && info.vcode <= localCode) {
      return null;
    }
    return info;
  }
}
