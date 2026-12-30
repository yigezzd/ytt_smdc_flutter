import 'package:flutter_deer/pages/order/order_models.dart';
import 'package:flutter_deer/util/store_mode_utils.dart';

class MustDedupAdjustment {
  const MustDedupAdjustment({required this.item, required this.reduceQty});

  final CartItem item;

  /// 需要扣减的数量，等于该行 qtyValue 时整行移除
  final double reduceQty;
}

class MustDedupPlan {
  const MustDedupPlan({
    required this.adjustments,
    required this.summaryText,
    required this.conflictKeys,
  });

  final List<MustDedupAdjustment> adjustments;
  final String summaryText;

  /// 冲突规则项 key（productid_specid），用户选「照常下单」后用于跳过重复的超额弹窗
  final Set<String> conflictKeys;

  bool get hasDuplicates => adjustments.isNotEmpty;
}

/// 必点菜下单校验与跨端重复对冲计算（对齐 smdcapp MustHelper）
class MustCheckUtils {
  MustCheckUtils._();

  static const String titleOver = '订单必点菜数量超额，是否继续？';
  static const String titleLack = '订单必点菜数量缺少，是否继续？';

  static int toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  static double toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  /// 对齐 smdcapp MustHelper.matchProductAndSpec：方案未指定规格时只匹配商品
  static bool matchProductAndSpec(
    String? dProductid,
    String? dSpecid,
    String? ruleProductid,
    String? ruleSpecid,
  ) {
    if (dProductid != ruleProductid) return false;
    return ruleSpecid == null || ruleSpecid.isEmpty || dSpecid == ruleSpecid;
  }

  /// 已下单有效数量：排除退菜行（presentflag==2），从原行扣除已退数量 subqty
  static double placedEffectiveQty(
    List<Map<String, dynamic>> placedRows,
    String pid,
    String ruleSpecid, {
    bool masterMode = false,
  }) {
    double sum = 0;
    for (final Map<String, dynamic> row in placedRows) {
      if (masterMode && toInt(row['id']) == 0) continue;
      if (toInt(row['presentflag']) == 2) continue;
      if (matchProductAndSpec(
          row['productid']?.toString(), row['specid']?.toString(), pid, ruleSpecid)) {
        sum += toDouble(row['qty']) - toDouble(row['subqty']);
      }
    }
    return sum;
  }

  /// 组装 MustHelper.check 的统计列表（已下单有效明细 + 待下单车明细）
  static List<Map<String, dynamic>> buildCheckRows({
    required List<Map<String, dynamic>> placedRows,
    required List<CartItem> pendingItems,
    bool masterMode = false,
  }) {
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    for (final Map<String, dynamic> row in placedRows) {
      // 主设备 GetTableDetailList 可能混有 id==0 的未落单行，不计入已下单
      if (masterMode && toInt(row['id']) == 0) continue;
      if ((row['combproductid']?.toString() ?? '').isNotEmpty) continue;
      final int presentflag = toInt(row['presentflag']);
      if (presentflag == 2) continue;
      rows.add(<String, dynamic>{
        'productid': row['productid']?.toString() ?? '',
        'specid': row['specid']?.toString() ?? '',
        'qty': toDouble(row['qty']) - toDouble(row['subqty']),
        'presentflag': presentflag,
      });
    }
    for (final CartItem item in pendingItems) {
      if (item.product.id.isEmpty) continue;
      rows.add(<String, dynamic>{
        'productid': item.product.id,
        'specid': item.specid,
        'qty': item.qtyValue,
        'presentflag': item.isRefunded ? 2 : 0,
      });
    }
    return rows;
  }

  /// 对齐 smdcapp MustHelper.check(actionType = 1)：仅校验 checkflag==1 的方案组，
  /// 命中首个数量不足/超额的规则即返回提示文案，全部通过返回 null。
  static String? checkMustMessage({
    required List<Map<String, dynamic>> groups,
    required int personNum,
    required List<Map<String, dynamic>> rows,
    Set<String> skipExcessKeys = const <String>{},
  }) {
    final double pNum = (personNum < 1 ? 1 : personNum).toDouble();
    for (final Map<String, dynamic> group in groups) {
      if (toInt(group['checkflag']) != 1) continue;
      final dynamic rawList = group['mustproductlist'];
      if (rawList is! List || rawList.isEmpty) continue;
      final String groupName = group['name']?.toString() ?? '';
      final int mustrule = toInt(group['mustrule']);
      if (mustrule == 0) {
        for (final dynamic raw in rawList) {
          if (raw is! Map<String, dynamic>) continue;
          final String pid = raw['productid']?.toString() ?? '';
          if (pid.isEmpty) continue;
          final String specid = raw['specid']?.toString() ?? '';
          final double baseQty = toDouble(raw['mustqty']) < 1 ? 1.0 : toDouble(raw['mustqty']);
          final double requiredQty = toInt(group['musttype']) == 0 ? baseQty * pNum : baseQty;
          double currentQty = 0;
          for (final Map<String, dynamic> d in rows) {
            if (toInt(d['presentflag']) == 2) continue;
            if (matchProductAndSpec(
                d['productid']?.toString(), d['specid']?.toString(), pid, specid)) {
              currentQty += toDouble(d['qty']);
            }
          }
          if (currentQty < requiredQty) {
            return '$titleLack\n方案名称：$groupName';
          }
          if (currentQty > requiredQty && !skipExcessKeys.contains('${pid}_$specid')) {
            return '$titleOver\n方案名称：$groupName';
          }
        }
      } else if (mustrule == 1) {
        final double requiredNum = toInt(group['musttype']) == 0 ? pNum : 1.0;
        double totalSelections = 0;
        for (final dynamic raw in rawList) {
          if (raw is! Map<String, dynamic>) continue;
          final String pid = raw['productid']?.toString() ?? '';
          if (pid.isEmpty) continue;
          final String specid = raw['specid']?.toString() ?? '';
          final double baseQty = toDouble(raw['mustqty']) < 1 ? 1.0 : toDouble(raw['mustqty']);
          double currentQty = 0;
          for (final Map<String, dynamic> d in rows) {
            if (toInt(d['presentflag']) == 2) continue;
            if (matchProductAndSpec(
                d['productid']?.toString(), d['specid']?.toString(), pid, specid)) {
              currentQty += toDouble(d['qty']);
            }
          }
          totalSelections += currentQty / baseQty;
        }
        if (totalSelections < requiredNum) {
          return '$titleLack\n方案名称：$groupName';
        }
      }
    }
    return null;
  }

  /// 计算「本地待下单固定必点菜」超出「需求扣除服务端已下单后剩余缺口」的部分。
  /// 纯计算不修改传入列表，只针对 mustflag==1 的非可选、非套餐待下单行。
  static MustDedupPlan buildMustDedupPlan({
    required List<CartItem> pendingItems,
    required List<Map<String, dynamic>> placedRows,
    required List<Map<String, dynamic>> groups,
    required int personNum,
    bool masterMode = false,
  }) {
    final List<MustDedupAdjustment> adjustments = <MustDedupAdjustment>[];
    final Set<CartItem> usedItems = <CartItem>{};
    final Set<String> conflictKeys = <String>{};
    final List<String> summaries = <String>[];
    final double pNum = (personNum < 1 ? 1 : personNum).toDouble();
    final bool normalMode =
        StoreModeUtils.getCurrentStoreModel() == StoreModeUtils.storeModelNormal;

    for (final Map<String, dynamic> group in groups) {
      if (toInt(group['mustrule']) != 0) continue;
      final dynamic rawList = group['mustproductlist'];
      if (rawList is! List || rawList.isEmpty) continue;
      final bool perPerson = normalMode && toInt(group['musttype']) == 0;
      for (final dynamic raw in rawList) {
        if (raw is! Map<String, dynamic>) continue;
        final String pid = raw['productid']?.toString() ?? '';
        if (pid.isEmpty) continue;
        final String ruleSpecid = raw['specid']?.toString() ?? '';
        final String key = '${pid}_$ruleSpecid';
        if (conflictKeys.contains(key)) continue;
        final double baseQty = toDouble(raw['mustqty']) < 1 ? 1.0 : toDouble(raw['mustqty']);
        final double requiredQty = perPerson ? baseQty * pNum : baseQty;

        final double placedQty =
            placedEffectiveQty(placedRows, pid, ruleSpecid, masterMode: masterMode);
        if (placedQty <= 0) continue;

        final List<CartItem> mustRows = pendingItems
            .where((CartItem c) =>
                c.mustflag == 1 &&
                c.mustType != 1 &&
                !c.isRefunded &&
                !c.isCombo &&
                !usedItems.contains(c) &&
                c.product.id == pid &&
                (ruleSpecid.isEmpty || c.specid == ruleSpecid))
            .toList();
        if (mustRows.isEmpty) continue;

        final double pendingMustQty = mustRows.fold(0.0, (double s, CartItem c) => s + c.qtyValue);
        final double remainingNeed = requiredQty > placedQty ? requiredQty - placedQty : 0.0;
        double excess = pendingMustQty - remainingNeed;
        if (excess <= 0.0001) continue;

        final double totalCut = excess;
        for (final CartItem c in mustRows) {
          if (excess <= 0.0001) break;
          final double cut = c.qtyValue <= excess ? c.qtyValue : excess;
          adjustments.add(MustDedupAdjustment(item: c, reduceQty: cut));
          usedItems.add(c);
          excess -= cut;
        }
        final String rawName = raw['name']?.toString() ?? '';
        final String name = rawName.isNotEmpty ? rawName : mustRows.first.product.name;
        summaries.add('$name×${_fmtQty(totalCut)}');
        conflictKeys.add(key);
      }
    }

    return MustDedupPlan(
      adjustments: adjustments,
      summaryText: summaries.join('、'),
      conflictKeys: conflictKeys,
    );
  }

  static String _fmtQty(double qty) {
    return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toStringAsFixed(2);
  }
}
