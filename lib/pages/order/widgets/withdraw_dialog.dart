import 'package:flutter/material.dart';
import 'package:flutter_deer/components/confirm_dialog.dart';
import 'package:flutter_deer/db/dao/reason_info_dao.dart';
import 'package:flutter_deer/util/params_sp_utils.dart';
import 'package:flutter_deer/util/toast_utils.dart';
import 'package:flutter_deer/util/user_helper.dart';

/// 品牌红
const Color _kBrandRed = Color(0xFFE63F31);

/// 撤单弹窗（对齐 smdcapp WithdrawDialog）
///
/// 撤单原因（typeid=12，多选）+ 自定义原因输入。
/// 后台要求撤单原因必填（mustTypes 含 12）时首项预选，
/// 未选/未填原因点确定会提示并阻止关闭。
/// 返回拼接后的原因 memo，null 表示取消。
class WithdrawDialog extends StatefulWidget {
  const WithdrawDialog({super.key, required this.tableName});

  final String tableName;

  static Future<String?> show(
    BuildContext context, {
    required String tableName,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => WithdrawDialog(tableName: tableName),
    );
  }

  @override
  State<WithdrawDialog> createState() => _WithdrawDialogState();
}

class _WithdrawDialogState extends State<WithdrawDialog> {
  final TextEditingController _memoCtrl = TextEditingController();
  List<String> _reasons = <String>[];
  final Set<String> _selected = <String>{};

  /// 后台是否要求撤单原因必填（对齐 smdcapp SpUtils.getRemarkMustTypes 含 12）
  bool get _reasonRequired => ParamsSpUtils.isRemarkMust('12');

  @override
  void initState() {
    super.initState();
    _loadReasons();
  }

  Future<void> _loadReasons() async {
    try {
      final List<Map<String, dynamic>> rows =
          await ReasonInfoDao.instance.queryByTypeid(
        '12',
        spid: UserHelper.getSpid(),
        sid: UserHelper.getSid(),
      );
      final List<String> list = rows
          .map((Map<String, dynamic> r) => r['value']?.toString() ?? '')
          .where((String s) => s.isNotEmpty)
          .toList();
      if (!mounted || list.isEmpty) {
        return;
      }
      setState(() {
        _reasons = list;
        // 对齐 smdcapp：原因必填时预选第一项
        if (_reasonRequired) {
          _selected.add(list.first);
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _memoCtrl.dispose();
    super.dispose();
  }

  void _confirm() {
    final String input = _memoCtrl.text.trim();
    // 对齐 smdcapp：勾选原因全角逗号拼接，再与手输内容半角逗号拼接
    final String selected =
        _reasons.where((String r) => _selected.contains(r)).join('，');
    final String memo = <String>[
      if (input.isNotEmpty) input,
      if (selected.isNotEmpty) selected,
    ].join(',');
    if (_reasonRequired && memo.isEmpty) {
      Toast.show('请选择或者填写撤单原因');
      return;
    }
    Navigator.of(context).pop(memo);
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color subColor =
        isDark ? const Color(0xFF9AA0A6) : const Color(0xFF86909C);
    final Color borderColor =
        isDark ? const Color(0xFF3A3C3D) : const Color(0xFFE5E6EB);

    return KeyboardAvoidingDialogBody(
      child: DialogCard(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // 标题
            Center(
              child: Text(
                '撤单',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF1D2129),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // 确认提示（对齐 smdcapp：请确认是否撤单 xx 桌台）
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  const TextSpan(text: '请确认是否撤单 '),
                  TextSpan(
                    text: widget.tableName,
                    style: const TextStyle(color: _kBrandRed),
                  ),
                  const TextSpan(text: ' 桌台'),
                ],
              ),
              style: TextStyle(
                fontSize: 14,
                color: isDark ? const Color(0xFFB0B0B0) : const Color(0xFF4E5969),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '撤单后无法恢复，请谨慎操作',
              style: TextStyle(fontSize: 13, color: subColor),
            ),
            const SizedBox(height: 16),
            // 撤单原因（必填时带 *）
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  if (_reasonRequired)
                    const TextSpan(
                      text: '*',
                      style: TextStyle(
                        color: _kBrandRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const TextSpan(text: '撤单原因：'),
                ],
              ),
              style: TextStyle(fontSize: 13, color: subColor),
            ),
            if (_reasons.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _reasons.map((String reason) {
                  final bool selected = _selected.contains(reason);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() {
                      if (selected) {
                        _selected.remove(reason);
                      } else {
                        _selected.add(reason);
                      }
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: selected
                            ? (isDark
                                ? const Color(0xFF3A2422)
                                : const Color(0xFFFEECEB))
                            : (isDark
                                ? const Color(0xFF2E2F30)
                                : const Color(0xFFF7F8FA)),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: selected
                              ? _kBrandRed
                              : (isDark
                                  ? const Color(0xFF4A4C4D)
                                  : borderColor),
                        ),
                      ),
                      child: Text(
                        reason,
                        style: TextStyle(
                          fontSize: 13,
                          color: selected
                              ? _kBrandRed
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF4E5969)),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 12),
            // 自定义撤单原因
            TextField(
              controller: _memoCtrl,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white : const Color(0xFF1D2129),
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: isDark ? const Color(0xFF3A3A3C) : const Color(0xFFF7F8FA),
                hintText: '请输入自定义撤单原因',
                hintStyle: TextStyle(fontSize: 14, color: subColor),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: borderColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _kBrandRed, width: 1.2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            // 按钮区域
            Row(
              children: <Widget>[
                Expanded(
                  child: DialogActionButton(
                    text: '取消',
                    primary: false,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DialogActionButton(
                    text: '确定',
                    onTap: _confirm,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
