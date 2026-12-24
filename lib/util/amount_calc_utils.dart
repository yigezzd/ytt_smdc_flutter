import 'dart:math';

import 'package:flutter_deer/db/dao/table_type_dao.dart';
import 'package:flutter_deer/db/entity/table_type_entity.dart';
import 'package:flutter_deer/db/entity/vip_type_entity.dart';
import 'package:flutter_deer/util/params_sp_utils.dart';
import 'package:flutter_deer/util/store_mode_utils.dart';

/// 金额计算工具（对齐 smdcapp EraseAmountUtils + GetServiceAmountUtils + Arith）
///
/// 提供：
/// - 抹零计算（9种方式，对齐 SmallChangeFlag）
/// - 低消差计算（对齐 GetServiceAmountUtils.getMinSalemoney）
/// - 服务费计算（对齐 GetServiceAmountUtils 核心逻辑）
/// - 精确四则运算（对齐 Arith BigDecimal）
class AmountCalcUtils {
  AmountCalcUtils._();

  // ──────────── 精确四则运算（对齐 smdcapp Arith）─────────────────

  /// 加法（保留2位小数，四舍五入）
  static double add(double a, double b) {
    return _round2(a + b);
  }

  /// 减法（保留2位小数）
  static double sub(double a, double b) {
    return _round2(a - b);
  }

  /// 乘法（保留2位小数）
  static double mul(double a, double b) {
    return _round2(a * b);
  }

  /// 除法（保留2位小数）
  static double div(double a, double b) {
    if (b == 0) return 0;
    return _round2(a / b);
  }

  /// 保留2位小数（四舍五入）
  static double _round2(double v) {
    return (v * 100).roundToDouble() / 100;
  }

  // ──────────── 抹零计算（对齐 smdcapp EraseAmountUtils + SmallChangeFlag）─────────────────

  /// 抹零方式枚举（对齐 smdcapp SmallChangeFlag）：
  /// 1=四舍五入到角, 2=四舍五入到元, 3=四舍五入到十元,
  /// 4=去分, 5=去角, 6=抹零到五角, 7=四舍五入到五角, 8=进角, 9=进元
  ///
  /// [amount] 应收金额
  /// 返回抹零后的金额
  static double eraseAmount(double amount, {String? flag}) {
    final String smallChangeFlag = flag ?? ParamsSpUtils.getSmallChangeFlag();
    if (smallChangeFlag.isEmpty) return amount;

    switch (smallChangeFlag) {
      case '1': // 四舍五入到角
        return _roundToJiao(amount);
      case '2': // 四舍五入到元
        return amount.roundToDouble();
      case '3': // 四舍五入到十元
        return _roundToShiYuan(amount);
      case '4': // 去分
        return _truncateToJiao(amount);
      case '5': // 去角
        return amount.truncateToDouble();
      case '6': // 抹零到五角
        return _eraseToWuJiao(amount);
      case '7': // 四舍五入到五角
        return _roundToWuJiao(amount);
      case '8': // 进角（向上取整到角）
        return _ceilToJiao(amount);
      case '9': // 进元（向上取整到元）
        return amount.ceilToDouble();
      default:
        return amount;
    }
  }

  /// 四舍五入到角
  static double _roundToJiao(double v) {
    return (v * 10).roundToDouble() / 10;
  }

  /// 去分（截断到角）
  static double _truncateToJiao(double v) {
    return (v * 10).truncateToDouble() / 10;
  }

  /// 四舍五入到十元
  static double _roundToShiYuan(double v) {
    final double digits = v % 10;
    if (digits >= 5) {
      return ((v / 10).floor() + 1) * 10.0;
    }
    return (v / 10).floor() * 10.0;
  }

  /// 抹零到五角（去掉小于5角的分）
  static double _eraseToWuJiao(double v) {
    final int yuan = v.floor();
    final double jiao = (v - yuan) * 10;
    if (jiao >= 5) {
      return yuan + 0.5;
    }
    return yuan.toDouble();
  }

  /// 四舍五入到五角
  static double _roundToWuJiao(double v) {
    final int yuan = v.floor();
    final double jiao = (v - yuan) * 10;
    if (jiao >= 7.5) {
      return yuan + 1.0;
    } else if (jiao >= 2.5) {
      return yuan + 0.5;
    }
    return yuan.toDouble();
  }

  /// 向上取整到角
  static double _ceilToJiao(double v) {
    return (v * 10).ceilToDouble() / 10;
  }

  /// 计算抹零金额（应收 - 抹零后）
  static double getEraseAmt(double amount, {String? flag}) {
    final double erased = eraseAmount(amount, flag: flag);
    return sub(amount, erased);
  }

  // ──────────── 低消差计算（对齐 smdcapp GetServiceAmountUtils.getMinSalemoney）─────────────────

  /// 计算低消标准金额（对齐 smdcapp calcLowMoney）
  ///
  /// [lowtype] 低消方式：0=不收费, 1=餐桌低消, 2=人均低消
  /// [lowamt] 低消标准单价
  /// [personnum] 人数
  static double calcLowMoney({
    required int lowtype,
    required double lowamt,
    int personnum = 1,
  }) {
    switch (lowtype) {
      case 1: // 餐桌低消
        return lowamt;
      case 2: // 人均低消
        return mul(lowamt, personnum.toDouble());
      default:
        return 0.0;
    }
  }

  /// 计算低消差（对齐 smdcapp getMinSalemoneyTab）
  ///
  /// [lowtype] 低消方式：0=不收费, 1=餐桌低消, 2=人均低消
  /// [lowamt] 低消标准单价
  /// [personnum] 人数
  /// [totalmoney] 当前商品总金额（计入低消的商品）
  /// [servicemoney] 服务费金额
  /// [minsalesamtflag] 服务费是否计入低消：0=不包含, 1=包含
  /// 返回需要补齐的低消差金额（0表示已达低消）
  static double getMinSalemoneyDiff({
    required int lowtype,
    required double lowamt,
    int personnum = 1,
    required double totalmoney,
    double servicemoney = 0,
    int minsalesamtflag = 0,
  }) {
    // 低消标准金额
    final double minsalesamt = calcLowMoney(
      lowtype: lowtype,
      lowamt: lowamt,
      personnum: personnum,
    );
    if (minsalesamt == 0.0) return 0.0;

    // 服务费是否计入低消
    if (minsalesamtflag == 1) {
      final double temptotal = add(totalmoney, servicemoney);
      if (temptotal < minsalesamt) {
        return sub(minsalesamt, temptotal);
      }
      return 0.0;
    } else {
      if (totalmoney < minsalesamt) {
        return sub(minsalesamt, totalmoney);
      }
      return 0.0;
    }
  }

  // ──────────── 服务费计算（对齐 smdcapp GetServiceAmountUtils 核心逻辑）─────────────────

  /// 服务费计费配置（对齐 smdcapp TableType 服务费字段）
  ///
  /// [startamt] 起步金额
  /// [starthour] 起步时长（小时或分钟，取决于 starthourtype）
  /// [starthourtype] 起步类型：1=小时, 2=分钟
  /// [overhour] 超时单位（小时或分钟）
  /// [overhourtype] 超时类型：1=分钟, 2=小时
  /// [overamt] 超时单价
  /// [maxhour] 封顶时长（0=不封顶）
  /// [maxhourtype] 封顶类型：1=小时, 2=分钟
  /// [freemin] 免费分钟数
  /// [automaticflag] 自动开始标志：0=手动, 1=自动
  static double calcServiceFee({
    required double startamt,
    required double starthour,
    required int starthourtype,
    required double overhour,
    required int overhourtype,
    required double overamt,
    double maxhour = 0,
    int maxhourtype = 1,
    double freemin = 0,
    required DateTime beginTime,
    DateTime? endTime,
  }) {
    final DateTime end = endTime ?? DateTime.now();
    final Duration interval = end.difference(beginTime);
    final int totalMinutes = interval.inMinutes;

    // 免费时间内不收费
    if (freemin > 0 && totalMinutes <= freemin) return 0.0;
    // 未设置起步时长不收费
    if (starthour <= 0) return 0.0;

    double amt = startamt;

    if (starthourtype == 1) {
      // ── 小时起步 ──
      final int hours = interval.inHours;
      final int remainMinutes = totalMinutes % 60;

      if (hours <= starthour) {
        // 未超起步时长，直接返回起步价
        amt = startamt;
      } else {
        // 超过起步时长
        double overUnits = (hours - starthour).toDouble();

        // 封顶判断
        if (maxhour > 0 && maxhourtype == 1 && hours >= maxhour) {
          overUnits = maxhour - starthour;
        }

        // 计算超时费用
        final double overUnitAmt = overhourtype == 1
            ? overamt / (overhour * 60)  // 分钟单价
            : overamt / overhour;         // 小时单价
        final double overCount = overhourtype == 1
            ? (overUnits * 60 / overhour).floorToDouble()
            : (overUnits / overhour).floorToDouble();
        amt = add(amt, mul(overCount, overamt > 0 ? overamt : overUnitAmt * overhour));
      }
    } else {
      // ── 分钟起步 ──
      if (totalMinutes <= starthour) {
        amt = startamt;
      } else {
        double overMinutes = (totalMinutes - starthour).toDouble();

        // 封顶判断
        if (maxhour > 0 && maxhourtype == 2 && totalMinutes >= maxhour) {
          overMinutes = maxhour - starthour;
        }

        final double overCount = (overMinutes / overhour).floorToDouble();
        amt = add(amt, mul(overCount, overamt));
      }
    }

    return amt;
  }

  // ──────────── 台桌服务费计算（对齐 smdcapp GetServiceAmountUtils.calcTableServiceMoneyV2）─────────

  /// 解析服务费配置（对齐 smdcapp：开台费标志位决定用附加费 id 还是桌台类型 id）
  static Future<TableTypeEntity?> resolveServiceConfig({
    required Map<String, dynamic>? tmp,
    required String tableTypeId,
  }) async {
    final bool openAmt = ParamsSpUtils.getOpenTableAmtFlag() != '0';
    final String additionId = tmp?['additionid']?.toString() ?? '';
    final String id = (openAmt && additionId.isNotEmpty) ? additionId : tableTypeId;
    if (id.isEmpty) return null;
    return TableTypeDao.instance.getByCreateid(id);
  }

  /// 明细是否带菜品「收服务费」开关字段（旧数据可能缺失，缺失时回退整单金额）
  static bool hasServiceFeeFlag(List<Map<String, dynamic>> detailList) {
    for (final Map<String, dynamic> b in detailList) {
      if (b.containsKey('servicefeeflag')) return true;
    }
    return false;
  }

  /// 套餐子行判定（对齐 PC SaleMasterTmpBusiness.IsCombDetail 并兼容 Flutter 明细字段）
  static bool isCombDetailRow(Map<String, dynamic> b) {
    if (_toInt(b['combflag']) == 1) return false;
    if ((b['combgroupid']?.toString() ?? '').isNotEmpty) return true;
    return (b['combproductid']?.toString() ?? '').isNotEmpty &&
        (b['combid']?.toString() ?? '').isNotEmpty;
  }

  /// 服务费基数：只统计开启收服务费的菜品（对齐 PC amtByServiceFeeFlag / retailamtByServiceFeeFlag）
  ///
  /// - servicefeeflag==1 才计入，关闭的菜品不参与，全部关闭时基数为 0（不回退整单金额）；
  /// - 按消费金额计费且 serviceamtflag==1 时取折前 oldrramt，否则取折后 rramt；
  /// - 跳过套餐子行与未纳入本次结算的已暂结明细；按微单位累加避免浮点累加误差。
  static double calcServiceBaseAmount({
    required List<Map<String, dynamic>> detailList,
    required int serviceamtflag,
    bool withFornowFlag = false,
  }) {
    int microSum = 0;
    for (final Map<String, dynamic> b in detailList) {
      if (!withFornowFlag &&
          (b['fornowid']?.toString() ?? '').isNotEmpty) {
        continue;
      }
      if (isCombDetailRow(b)) continue;
      if (_toInt(b['servicefeeflag']) != 1) continue;
      final double amt = serviceamtflag == 1
          ? _toDouble(b['oldrramt'] ?? b['sellamt'] ?? b['rramt'])
          : _toDouble(b['rramt']);
      microSum += (amt * 1000000).round();
    }
    return microSum / 1000000.0;
  }

  /// 四舍六入五成双保留 2 位小数（对齐 C# decimal Math.Round(x, 2) 默认 ToEven 规则）
  static double round2ToEven(double value) {
    if (!value.isFinite) return value;
    final String s = value.abs().toStringAsFixed(8);
    final List<String> parts = s.split('.');
    final int whole =
        int.parse(parts[0]) * 100 + int.parse(parts[1].substring(0, 2));
    final int rest = int.parse(parts[1].substring(2));
    int result = whole;
    if (rest > 500000 || (rest == 500000 && whole.isOdd)) result++;
    final double r = result / 100.0;
    return value < 0 ? -r : r;
  }

  /// 四舍五入保留 2 位小数（对齐 BigDecimal.setScale(2, HALF_UP)，负数远离零进位）
  static double round2HalfUp(double value) {
    if (!value.isFinite) return value;
    final String s = value.abs().toStringAsFixed(8);
    final List<String> parts = s.split('.');
    int whole =
        int.parse(parts[0]) * 100 + int.parse(parts[1].substring(0, 2));
    final int rest = int.parse(parts[1].substring(2));
    if (rest >= 500000) whole++;
    final double r = whole / 100.0;
    return value < 0 ? -r : r;
  }

  /// 台桌基础服务费（未打任何折扣，对齐 PC SaleMasterTmpBusiness.CalcServiceAmt 的 switch 段）
  ///
  /// [tmp] 订单 tmp（提供 additionid / personnum / billdate / servicebegintime / serviceendtime）
  /// [tableTypeId] 桌台 tabletypeid（未开附加费或无 additionid 时使用）
  /// [saleMoney] 服务费基数：按消费金额时传 [calcServiceBaseAmount] 的结果
  /// [tableType] 已解析的服务费配置，传入可避免重复查库
  /// [withFornowFlag] 是否最终结算（对齐 PC：false 时已预结桌台固定/按人服务费为 0）
  ///
  /// servicetype：1=按消费金额百分比 2=指定金额 3=按小时 4=按人
  /// 5（起步递增）/6（时段区间）需附加费区间表，此处返回 0 由服务端结果兜底。
  static Future<double> calcTableServiceFee({
    required Map<String, dynamic>? tmp,
    required String tableTypeId,
    required double saleMoney,
    TableTypeEntity? tableType,
    bool withFornowFlag = false,
  }) async {
    // 仅正餐模式收取服务费（对齐 smdcapp: getCurrentStoremodel() != 2 直接返回 0）
    if (StoreModeUtils.getCurrentStoreModel() != StoreModeUtils.storeModelNormal) {
      return 0;
    }

    final TableTypeEntity? type = tableType ??
        await resolveServiceConfig(tmp: tmp, tableTypeId: tableTypeId);
    if (type == null || type.servicetype == 0) return 0;
    // 待清桌台不收服务费（对齐 PC tablestatus == ToBeCleared(4)）
    final int tablestatus = _toInt(tmp?['tablestatus']);
    if (tablestatus == 4) return 0;

    int tableCount = 1;
    if (_toInt(tmp?['unionPayFlag']) == 1) {
      final String unionIds = tmp?['unionTableIds']?.toString() ?? '';
      final int n = unionIds.isEmpty ? 0 : unionIds.split(',').length;
      if (n > 0) tableCount = n;
    }

    final double serviceamt = type.serviceamt;
    switch (type.servicetype) {
      case 1:
        if (serviceamt <= 0 || serviceamt > 100) return 0;
        // PC：Math.Round(amt * serviceamt / 100, 2)（decimal ToEven）
        return round2ToEven(saleMoney * serviceamt / 100);
      case 2:
        if (tablestatus == 3 && !withFornowFlag) return 0;
        return round2HalfUp(serviceamt * tableCount);
      case 3:
        final bool auto = type.automaticflag == 1;
        String begin = tmp?['servicebegintime']?.toString() ?? '';
        if (!auto && begin.isEmpty) return 0;
        if (begin.isEmpty) begin = tmp?['billdate']?.toString() ?? '';
        final String end = tmp?['serviceendtime']?.toString() ?? '';
        final DateTime? beginTime = _parseDateTime(begin);
        final DateTime endTime = _parseDateTime(end) ?? DateTime.now();
        if (beginTime == null) return 0;
        final int intervalMs = endTime.difference(beginTime).inMilliseconds;
        if (intervalMs <= 0) return 0;
        int hour = intervalMs ~/ (1000 * 60 * 60);
        final int minu = (intervalMs % (1000 * 60 * 60)) ~/ (1000 * 60);
        // 超过 excesstime 分钟算一小时
        if (minu >= type.excesstime) hour++;
        return round2HalfUp(hour * serviceamt * tableCount);
      case 4:
        if (tablestatus == 3 && !withFornowFlag) return 0;
        final double personNum = tmp?['personnum'] == null
            ? 1.0
            : _toDouble(tmp?['personnum']);
        return round2HalfUp(serviceamt * personNum);
      default:
        // 5/6 起步递增与时段区间配置依赖附加费区间表，本地不计算，沿用服务端结果
        return 0;
    }
  }

  /// 会员附加费（服务费）折扣（对齐 smdcapp fjflag==1 与 PC fjfdiscount!=0、2 位 ToEven）
  static double applyVipFjDiscount(double serviceMoney, VipTypeEntity? vipType) {
    if (vipType == null ||
        vipType.fjflag != 1 ||
        vipType.fjfdiscount == 0 ||
        serviceMoney == 0) {
      return serviceMoney;
    }
    return round2ToEven(serviceMoney * vipType.fjfdiscount / 100);
  }

  /// 本地计算服务费（类型 1-4）并应用服务费折扣；
  /// 返回 null 表示服务费类型为 5/6 等本地不支持类型，由调用方沿用服务端金额兜底。
  ///
  /// 折扣优先级与 PC CalcServiceAmt 一致（互斥，不叠加）：
  /// 1. 手动服务费 tmp.serviceamtByHand（非空且 != -1）直接生效，不再打折；
  /// 2. tmp.servicediscount（非 0 且非 100）按整单服务费折扣率折算；
  /// 3. 会员类型 fjflag==1 且 fjfdiscount!=0 时按 fjfdiscount 折算。
  static Future<double?> calcLocalVipServiceFee({
    required Map<String, dynamic>? tmp,
    required String tableTypeId,
    required List<Map<String, dynamic>> detailList,
    VipTypeEntity? vipType,
    TableTypeEntity? tableType,
    double? servicediscount,
    bool withFornowFlag = false,
  }) async {
    final TableTypeEntity? svcType = tableType ??
        await resolveServiceConfig(tmp: tmp, tableTypeId: tableTypeId);
    final int svcTypeVal = svcType?.servicetype ?? 0;
    if (svcTypeVal < 1 || svcTypeVal > 4) return null;

    // 手动服务费优先（对齐 PC serviceamtByHand != -1 直接赋值；空串/0 默认缺省不算手动值）
    final dynamic handRaw = tmp?['serviceamtByHand'];
    if (handRaw != null && handRaw.toString().trim().isNotEmpty) {
      final double hand = _toDouble(handRaw);
      if (hand != -1) return round2HalfUp(hand);
    }

    final double saleMoney = calcServiceBaseAmount(
      detailList: detailList,
      serviceamtflag: svcType?.serviceamtflag ?? 1,
      withFornowFlag: withFornowFlag,
    );
    final double base = await calcTableServiceFee(
      tmp: tmp,
      tableTypeId: tableTypeId,
      saleMoney: saleMoney,
      tableType: svcType,
      withFornowFlag: withFornowFlag,
    );

    final double sd = servicediscount ?? _toDouble(tmp?['servicediscount']);
    if (sd != 0 && sd != 100) {
      return round2ToEven(base * sd / 100);
    }
    return applyVipFjDiscount(base, vipType);
  }

  static int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  static double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  static DateTime? _parseDateTime(String v) {
    if (v.isEmpty) return null;
    try {
      return DateTime.parse(v.replaceFirst(' ', 'T'));
    } catch (_) {
      return null;
    }
  }

  // ──────────── 折扣计算 ─────────────────────────────────────────

  /// 计算折扣后价格（对齐 smdcapp 折扣逻辑）
  ///
  /// [price] 原价
  /// [discount] 折扣率（如 85 表示 8.5折，即 85%）
  static double calcDiscountPrice(double price, double discount) {
    if (discount <= 0 || discount >= 100) return price;
    return mul(price, discount / 100);
  }

  /// 计算折扣金额
  static double calcDiscountAmt(double price, double discount) {
    return sub(price, calcDiscountPrice(price, discount));
  }

  /// 格式化金额显示（保留2位小数）
  static String formatAmount(double amount) {
    return amount.toStringAsFixed(2);
  }
}
