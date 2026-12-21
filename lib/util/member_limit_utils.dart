import 'dart:math' as math;

/// 会员储值卡每次消费限额（后台 t_vip_type.salelimittype），口径对齐 smdcapp MemberLimitUtils：
/// - 0 不限制：上限 = 支付前余额
/// - 1 按储值金额：上限 = min(salelimitamt, 支付前余额)
/// - 2 按储值比例：上限 = 支付前余额 × salelimitamt%
/// - 3 按订单比例：上限 = min(floor2(整单应收 × salelimitamt%), 支付前余额)
/// 以上都再减去本单已用会员卡（02）已付金额，下限 0。
/// 类型 1/2 配置值 <= 0 退化为不限制（只受余额限制）；类型 3 订单应收或比例 <= 0 时本次可用 0。
/// 返回 null 表示未启用/未知类型（如 -1），调用方沿用原余额逻辑。
class MemberLimitUtils {
  MemberLimitUtils._();

  /// 向下截断到分，避免浮点尾差与四舍五入多给一分
  static double floor2(double value) {
    if (!value.isFinite || value <= 0) return 0;
    final double cent = double.parse((value * 100).toStringAsFixed(4));
    return cent.floorToDouble() / 100;
  }

  /// 0/1/2/3 四档都启用上限计算
  static bool isCapEnabled(int limitType) => limitType >= 0 && limitType <= 3;

  /// 限额类型中文名，仅用于日志
  static String limitTypeName(int limitType) {
    switch (limitType) {
      case 0:
        return '0不限制';
      case 1:
        return '1按储值金额限制';
      case 2:
        return '2按储值比例限制';
      case 3:
        return '3按订单比例限制';
      default:
        return '$limitType未知';
    }
  }

  /// 计算本次会员卡最多还能支付多少钱
  ///
  /// [limitType] t_vip_type.salelimittype（0/1/2/3）
  /// [limitAmt] t_vip_type.salelimitamt：类型 1 是金额（元），类型 2/3 是比例（百分数）
  /// [orderPayable] 整单应收（抹零后），仅类型 3 参与计算
  /// [balanceBeforePaid] 会员卡支付前余额
  /// [paid] 本单已用该会员卡（payid=02）付掉的金额
  static double? calcMemberPayCap({
    required int limitType,
    required double limitAmt,
    required double orderPayable,
    required double balanceBeforePaid,
    required double paid,
  }) {
    if (!isCapEnabled(limitType)) return null;
    final double balance =
        balanceBeforePaid.isFinite ? math.max(balanceBeforePaid, 0) : 0;
    final double used = paid.isFinite ? math.max(paid, 0) : 0;

    double sub2(double origin, double minus) {
      final double v = ((origin - minus) * 100).roundToDouble() / 100;
      return v > 0 ? v : 0;
    }

    switch (limitType) {
      case 0:
        return sub2(balance, used);
      case 1:
        if (!limitAmt.isFinite || limitAmt <= 0) return sub2(balance, used);
        return sub2(math.min(limitAmt, balance), used);
      case 2:
        if (!limitAmt.isFinite || limitAmt <= 0) return sub2(balance, used);
        return sub2(floor2(balance * limitAmt / 100), used);
      case 3:
        if (!orderPayable.isFinite || orderPayable <= 0) return 0;
        if (!limitAmt.isFinite || limitAmt <= 0) return 0;
        final double ratioCap = floor2(orderPayable * limitAmt / 100);
        return sub2(math.min(ratioCap, balance), used);
      default:
        return null;
    }
  }
}
