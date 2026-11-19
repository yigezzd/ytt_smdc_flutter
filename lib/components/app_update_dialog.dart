import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_deer/components/confirm_dialog.dart';
import 'package:flutter_deer/service/app_update_service.dart';
import 'package:flutter_deer/util/other_utils.dart';
import 'package:flutter_deer/util/toast_utils.dart';
import 'package:flutter_deer/util/version_utils.dart';
import 'package:path_provider/path_provider.dart';

/// 品牌红
const Color _kUpdateRed = Color(0xFFE63F31);

/// APP 更新弹窗（对齐 smdcapp UpdateAppDialog）
///
/// - 普通更新：可点"暂不更新"或返回键关闭
/// - 强制更新（forceupdate == 1）：无取消按钮，遮罩与返回键均不可关闭
/// - Android 下载 APK 后调起系统安装；iOS 打开接口返回的 App Store / 分发地址
class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({super.key, required this.info});

  final AppVersionInfo info;

  /// 弹出更新弹窗，强制更新时不可点击遮罩关闭
  static Future<void> show(BuildContext context, AppVersionInfo info) {
    return showDialog<void>(
      context: context,
      barrierDismissible: !info.forced,
      builder: (_) => AppUpdateDialog(info: info),
    );
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  final CancelToken _cancelToken = CancelToken();
  bool _downloading = false;
  double _progress = 0;

  @override
  void dispose() {
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    super.dispose();
  }

  Future<void> _onUpdate() async {
    final String url = widget.info.downloadUrl;
    if (url.isEmpty) {
      Toast.show('未获取到更新地址');
      return;
    }
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) {
      await Utils.launchWebURL(url);
      return;
    }
    setState(() {
      _downloading = true;
      _progress = 0;
    });
    try {
      final Directory? externalDir = await getExternalStorageDirectory();
      final String basePath = externalDir?.path ??
          (await getApplicationDocumentsDirectory()).path;
      final Directory dir = Directory('$basePath/download');
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      final String path = '${dir.path}/yttSmdcUpdate.apk';
      await Dio().download(
        url,
        path,
        cancelToken: _cancelToken,
        onReceiveProgress: (int count, int total) {
          if (!mounted) {
            return;
          }
          setState(() {
            _progress = total > 0 ? count / total : 0;
          });
        },
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      VersionUtils.install(path);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return;
      }
      _resetDownload();
    } catch (_) {
      _resetDownload();
    }
  }

  void _resetDownload() {
    if (!mounted) {
      return;
    }
    setState(() {
      _downloading = false;
      _progress = 0;
    });
    Toast.show('下载失败，请稍后重试');
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color titleColor = isDark ? Colors.white : const Color(0xFF1D2129);
    final Color contentColor =
        isDark ? const Color(0xFFB0B0B0) : const Color(0xFF4E5969);
    final Color redText = isDark ? const Color(0xFFFF8A80) : _kUpdateRed;

    return PopScope(
      canPop: !widget.info.forced,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop && widget.info.forced) {
          Toast.show('请先更新版本');
        }
      },
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        builder: (_, double t, Widget? child) {
          return Opacity(
            opacity: t,
            child: Transform.scale(scale: 0.92 + 0.08 * t, child: child),
          );
        },
        child: Center(
          child: DialogCard(
            width: 320,
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // 图标徽章
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[Color(0xFFF3654F), _kUpdateRed],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: _kUpdateRed.withOpacity(0.32),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.system_update_alt_rounded,
                    size: 32,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '发现新版本',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 8),
                // 版本胶囊 + 包大小 + 强制标记
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (widget.info.cname.isNotEmpty)
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color:
                                _kUpdateRed.withOpacity(isDark ? 0.18 : 0.08),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            widget.info.cname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: redText,
                            ),
                          ),
                        ),
                      ),
                    if (widget.info.size.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(
                        widget.info.size,
                        style: TextStyle(fontSize: 12, color: contentColor),
                      ),
                    ],
                    if (widget.info.forced) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _kUpdateRed,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          '强制更新',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '更新内容',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: contentColor,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF3A3A3C)
                        : const Color(0xFFF7F8FA),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      widget.info.displayInfo,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.65,
                        color: contentColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (_downloading) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: _progress > 0 ? _progress : null,
                      minHeight: 6,
                      backgroundColor:
                          isDark ? const Color(0xFF4A4A4C) : const Color(0xFFE5E6EB),
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(_kUpdateRed),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '正在下载 ${(_progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(fontSize: 12, color: contentColor),
                  ),
                ] else if (widget.info.forced)
                  SizedBox(
                    width: double.infinity,
                    child: DialogActionButton(
                      text: '立即更新',
                      height: 44,
                      onTap: _onUpdate,
                    ),
                  )
                else
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DialogActionButton(
                          text: '暂不更新',
                          primary: false,
                          height: 44,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DialogActionButton(
                          text: '立即更新',
                          height: 44,
                          onTap: _onUpdate,
                        ),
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
}
