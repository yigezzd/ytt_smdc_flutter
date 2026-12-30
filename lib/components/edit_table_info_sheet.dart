import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_deer/components/dish_operation_dialogs.dart';
import 'package:flutter_deer/db/dao/table_type_dao.dart';
import 'package:flutter_deer/db/entity/table_type_entity.dart';
import 'package:flutter_deer/net/connection_manager.dart';
import 'package:flutter_deer/pages/order/order_repository.dart';
import 'package:flutter_deer/util/params_sp_utils.dart';
import 'package:flutter_deer/util/theme_utils.dart';
import 'package:flutter_deer/util/toast_utils.dart';

/// 品牌红
const Color _kBrandRed = Color(0xFFE13426);

/// 修改开台信息结果
class EditTableInfoResult {
  const EditTableInfoResult({
    required this.personnum,
    required this.remark,
  });

  final String personnum;
  final String remark;
}

/// 修改开台信息弹窗（对齐 smdcapp TableOpenBottomDialog 修改模式）
///
/// 支持修改人数、服务员、备注。确认后调用 updateMasterTmp 接口。
/// UI 风格与订单页内联修改开台信息弹窗（图一样式）统一。
class EditTableInfoSheet extends StatefulWidget {
  const EditTableInfoSheet({
    super.key,
    required this.saleid,
    required this.tableId,
    required this.tableCode,
    required this.tableName,
    required this.personnum,
    required this.remark,
    required this.serverId,
    required this.serverName,
    this.additionId = '',
    this.tableJson,
    this.marketingId,
    this.marketingName,
  });

  final String saleid;
  final String tableId;
  final String tableCode;
  final String tableName;
  final String personnum;
  final String remark;
  final String serverId;
  final String serverName;

  /// 开台附加费ID（对齐 smdcapp tmp.additionid，仅展示不可改）
  final String additionId;
  final Map<String, dynamic>? tableJson;
  final String? marketingId;
  final String? marketingName;

  /// 显示弹窗并执行修改，返回是否成功
  static Future<bool> show(BuildContext context, {
    required String saleid,
    required String tableId,
    required String tableCode,
    required String tableName,
    required String personnum,
    required String remark,
    required String serverId,
    required String serverName,
    String additionId = '',
    Map<String, dynamic>? tableJson,
    String? marketingId,
    String? marketingName,
  }) async {
    final bool? result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditTableInfoSheet(
        saleid: saleid,
        tableId: tableId,
        tableCode: tableCode,
        tableName: tableName,
        personnum: personnum,
        remark: remark,
        serverId: serverId,
        serverName: serverName,
        additionId: additionId,
        tableJson: tableJson,
        marketingId: marketingId,
        marketingName: marketingName,
      ),
    );
    return result ?? false;
  }

  @override
  State<EditTableInfoSheet> createState() => _EditTableInfoSheetState();
}

class _EditTableInfoSheetState extends State<EditTableInfoSheet> {
  late TextEditingController _personCtrl;
  late TextEditingController _remarkCtrl;
  late String _serverId;
  late String _serverName;
  late String _marketingId;
  late String _marketingName;
  bool _submitting = false;

  /// 开台附加费名称（来自本地桌台类型表，有配置时展示且不可改）
  String _additionName = '';

  /// 附加费是否已就绪（避免加载中先闪“无”）
  bool _additionReady = false;

  /// 附加费展示开关（对齐 smdcapp：OpenTableAmtFlag=1 时展示且只读）
  bool get _showAddition => ParamsSpUtils.getOpenTableAmtFlag() == '1';

  @override
  void initState() {
    super.initState();
    _personCtrl = TextEditingController(text: widget.personnum);
    _remarkCtrl = TextEditingController(text: widget.remark);
    _serverId = widget.serverId;
    _serverName =
        widget.serverName.isNotEmpty ? widget.serverName : '系统管理员';
    // 营业员：初始从桌台 tmp 回填；即便本机开关关闭，提交时仍按原值带回，不抹掉其它端选择的值
    final Map<String, dynamic> tmp =
        widget.tableJson?['tmp'] as Map<String, dynamic>? ??
            <String, dynamic>{};
    _marketingId =
        widget.marketingId ?? tmp['marketingid']?.toString() ?? '';
    _marketingName =
        widget.marketingName ?? tmp['marketingname']?.toString() ?? '';
    _loadAddition();
  }

  /// 读取桌台类型名称（对齐 smdcapp TableOpenBottomV2Dialog 修改模式：
  /// additionid 为空时展示“无”，非空时按 id 匹配本地桌台类型）
  Future<void> _loadAddition() async {
    if (!_showAddition) return;
    if (widget.additionId.isEmpty) {
      _additionName = '无';
      _additionReady = true;
      return;
    }
    try {
      final TableTypeEntity? type =
          await TableTypeDao.instance.getByCreateid(widget.additionId);
      if (!mounted) return;
      setState(() {
        _additionName = type?.name ?? '无';
        _additionReady = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _additionName = '无';
        _additionReady = true;
      });
    }
  }

  @override
  void dispose() {
    _personCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF232425) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // 标题栏
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '修改开台信息',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1D2129),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Icon(Icons.close,
                    size: 22,
                    color: isDark ? Colors.white54 : const Color(0xFF86909C)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // 人数
          Row(
            children: <Widget>[
              Text('人数：',
                  style: TextStyle(
                      fontSize: 15,
                      color: isDark ? Colors.white70 : const Color(0xFF4E5969))),
              const SizedBox(width: 8),
              SizedBox(
                width: 100,
                height: 40,
                child: TextField(
                  controller: _personCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  textAlign: TextAlign.center,
                  onTap: () {
                    // 聚焦时自动选中全部文本
                    _personCtrl.selection = TextSelection(
                      baseOffset: 0,
                      extentOffset: _personCtrl.text.length,
                    );
                  },
                  style: TextStyle(
                      fontSize: 15,
                      color: isDark ? Colors.white : const Color(0xFF1D2129)),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(
                          color: isDark
                              ? const Color(0xFF4A4C4D)
                              : const Color(0xFFE5E6EB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(
                          color: isDark
                              ? const Color(0xFF4A4C4D)
                              : const Color(0xFFE5E6EB)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: _kBrandRed),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 服务员
          Row(
            children: <Widget>[
              Text('服务员：',
                  style: TextStyle(
                      fontSize: 15,
                      color: isDark ? Colors.white70 : const Color(0xFF4E5969))),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () async {
                  final Waiter? waiter = await DishWaiterSheet.show(
                    context,
                    dishName: widget.tableName,
                    currentWaiter: _serverName,
                  );
                  if (waiter != null && mounted) {
                    setState(() {
                      _serverName = waiter.name;
                      _serverId = waiter.userid;
                    });
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      _serverName,
                      style: TextStyle(
                          fontSize: 15,
                          color: isDark ? Colors.white : const Color(0xFF1D2129)),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right,
                        size: 18,
                        color: isDark ? Colors.white54 : const Color(0xFF86909C)),
                  ],
                ),
              ),
            ],
          ),
          if (ParamsSpUtils.isShowMarketing()) ...<Widget>[
            const SizedBox(height: 16),
            // 营业员（本机开关开启时展示，可修改；对齐 smdcapp TableOpenBottomV2Dialog 修改模式）
            Row(
              children: <Widget>[
                Text('营业员：',
                    style: TextStyle(
                        fontSize: 15,
                        color: isDark ? Colors.white70 : const Color(0xFF4E5969))),
                const SizedBox(width: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _onPickMarketing,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _marketingName.isNotEmpty ? _marketingName : '请选择',
                        style: TextStyle(
                          fontSize: 15,
                          color: _marketingName.isNotEmpty
                              ? (isDark ? Colors.white : const Color(0xFF1D2129))
                              : const Color(0xFFC9CDD4),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right,
                          size: 18,
                          color: isDark ? Colors.white54 : const Color(0xFF86909C)),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          // 附加费（对齐 smdcapp TableOpenBottomV2Dialog：OpenTableAmtFlag=1 时展示，只读）
          if (_showAddition && _additionReady) ...<Widget>[
            Row(
              children: <Widget>[
                Text('附加费：',
                    style: TextStyle(
                        fontSize: 15,
                        color: isDark ? Colors.white70 : const Color(0xFF4E5969))),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF2E2F30)
                          : const Color(0xFFF7F8FA),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: isDark
                              ? const Color(0xFF4A4C4D)
                              : const Color(0xFFE5E6EB)),
                    ),
                    child: Text(
                      _additionName,
                      style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white54 : const Color(0xFF86909C)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          // 备注
          Row(
            children: <Widget>[
              Text('备注：',
                  style: TextStyle(
                      fontSize: 15,
                      color: isDark ? Colors.white70 : const Color(0xFF4E5969))),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _remarkCtrl,
                    style: TextStyle(
                        fontSize: 14,
                        color: isDark ? Colors.white : const Color(0xFF1D2129)),
                    decoration: InputDecoration(
                      hintText: '请输入备注',
                      hintStyle: TextStyle(
                          fontSize: 13,
                          color: isDark
                              ? const Color(0xFF666666)
                              : const Color(0xFFC9CDD4)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(
                            color: isDark
                                ? const Color(0xFF4A4C4D)
                                : const Color(0xFFE5E6EB)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(
                            color: isDark
                                ? const Color(0xFF4A4C4D)
                                : const Color(0xFFE5E6EB)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(color: _kBrandRed),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // 按钮行：取消 + 确定
          Row(
            children: <Widget>[
              // 取消
              Expanded(
                child: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: isDark
                              ? const Color(0xFF4A4C4D)
                              : const Color(0xFFE5E6EB)),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Center(
                      child: Text(
                        '取消',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF4E5969)),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              // 确定
              Expanded(
                child: GestureDetector(
                  onTap: _submitting ? null : _submit,
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: <Color>[Color(0xFFF0503F), _kBrandRed],
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Center(
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              '确定',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _onPickMarketing() async {
    final Waiter? waiter = await DishWaiterSheet.show(
      context,
      dishName: widget.tableName,
      currentWaiter: _marketingName,
      titlePrefix: '选择营业员',
      searchHint: '搜索营业员',
      emptyText: '暂无营业员数据',
      customLoader: (String cond) =>
          OrderRepository.fetchMarketingWaiters(cond: cond),
    );
    if (waiter != null && mounted) {
      setState(() {
        _marketingId = waiter.userid;
        _marketingName = waiter.name;
      });
    }
  }

  /// 提交修改（对齐 smdcapp updateMasterTmp）
  Future<void> _submit() async {
    final int personNum = int.tryParse(_personCtrl.text.trim()) ?? 0;
    if (personNum <= 0) {
      Toast.show('请输入正确的人数！');
      return;
    }
    setState(() => _submitting = true);
    try {
      // 修改开台信息时保留桌台已有的会员绑定，避免把会员信息清空（R45）
      final Map<String, dynamic> tmp =
          widget.tableJson?['tmp'] as Map<String, dynamic>? ??
              <String, dynamic>{};
      await OrderRepository.updateMasterTmpVip(
        saleid: widget.saleid,
        tableid: widget.tableId,
        tablecode: widget.tableCode,
        remark: _remarkCtrl.text.trim(),
        personnum: '$personNum',
        serverid: _serverId,
        servername: _serverName,
        vipid: tmp['vipid']?.toString() ?? '',
        vipno: tmp['vipno']?.toString() ?? '',
        vipname: tmp['vipname']?.toString() ?? '',
        vipmobile: tmp['vipmobile']?.toString() ?? '',
        masterDevice: ConnectionManager.pcAlive,
        tableJson: widget.tableJson,
        marketingid: _marketingId,
        marketingname: _marketingName,
      );
      if (!mounted) return;
      Toast.show('修改成功');
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) Toast.show('修改失败');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
