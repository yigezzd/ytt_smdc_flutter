import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_deer/components/auth_permission_dialog.dart';
import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:flutter_deer/res/constant.dart';
import 'package:flutter_deer/util/log_utils.dart';
import 'package:flutter_deer/util/permission_utils.dart';
import 'package:flutter_deer/util/toast_utils.dart';
import 'package:flutter_deer/util/user_helper.dart';
import 'package:sp_util/sp_util.dart';

/// 免密额度（角色折扣/赠送上限）校验（对齐 smdcapp DiscountLimitValidator
/// 与 PC 前台 PayRemoveZeroViewModel / PosDiscountViewModel）
///
/// 登录响应 role 中的 monthdiscountamt / prodiscount / orderdiscount /
/// orderoncediscount / progiveamt 为 0 表示不限制；超过额度需要经理授权
/// （AuthPermissionDialog）。
class AuthLimitUtils {
  AuthLimitUtils._();

  /// 单品打折单次上限（100=不打折）
  static double get singleDiscountLimit =>
      SpUtil.getDouble(Constant.proDiscount) ?? 0;

  /// 整单打折单次上限
  static double get orderDiscountLimit =>
      SpUtil.getDouble(Constant.orderDiscount) ?? 0;

  /// 菜品单次赠送金额上限
  static double get giftAmtLimit => SpUtil.getDouble(Constant.proGiveAmt) ?? 0;

  /// 订单单次减免金额上限
  static double get orderOnceDiscountLimit {
    // 注意：SpUtil.getDouble 的缺省 defValue 是 0.0，必须显式传 null 才能判断“键未写入”
    final double? saved =
        SpUtil.getDouble(Constant.orderOnceDiscount, defValue: null);
    if (saved != null) return saved;
    // 兼容升级后未重新登录的旧会话：老版本未保存该键，从登录响应缓存读取
    try {
      final String raw = SpUtil.getString(Constant.allLoginData) ?? '';
      if (raw.isNotEmpty) {
        final dynamic data = json.decode(raw);
        final dynamic role = data is Map ? data['role'] : null;
        if (role is Map) {
          return double.tryParse(role['orderoncediscount']?.toString() ?? '') ?? 0;
        }
      }
    } catch (_) {}
    return 0;
  }

  /// 每月折免总金额上限
  static double get monthDiscountAmtLimit =>
      SpUtil.getDouble(Constant.monthDiscountAmt) ?? 0;

  /// 超级管理员不参与折免额度管控（对齐 PC IsSuperSA）
  static bool isSuperAdmin() {
    final String roleid = UserHelper.getRoleid();
    final String code = UserHelper.getCode();
    return roleid == '1001' || code == '1001';
  }

  /// 单品折扣是否超出免密额度
  static bool exceedSingleDiscount(double discount) {
    final double limit = singleDiscountLimit;
    return limit > 0 && discount < limit;
  }

  /// 整单折扣是否超出免密额度
  static bool exceedOrderDiscount(double discount) {
    final double limit = orderDiscountLimit;
    return limit > 0 && discount < limit;
  }

  /// 赠送金额是否超出免密额度
  static bool exceedGiftAmt(double amt) {
    final double limit = giftAmtLimit;
    return limit > 0 && amt > limit;
  }

  /// 订单单次减免是否超出免密额度
  static bool exceedOrderOnceDiscount(double amt) {
    final double limit = orderOnceDiscountLimit;
    return limit > 0 && amt > limit;
  }

  /// 单品折扣授权；返回 true 表示可执行
  static Future<bool> ensureSingleDiscount(
    BuildContext context, {
    required String dishName,
    required double discount,
  }) async {
    if (!exceedSingleDiscount(discount)) return true;
    if (!PermissionUtils.checkPermission(PermissionUtils.appDishDiscount,
        showTip: false)) {
      PermissionUtils.check(PermissionUtils.appDishDiscount, '打折');
      return false;
    }
    return AuthPermissionDialog.show(
      context,
      title: '单品打折：$dishName',
      codeid: PermissionUtils.appDishDiscount,
    );
  }

  /// 整单折扣授权；返回 true 表示可执行
  static Future<bool> ensureOrderDiscount(
    BuildContext context, {
    required double discount,
  }) async {
    if (!exceedOrderDiscount(discount)) return true;
    if (!PermissionUtils.checkPermission(PermissionUtils.appTotalDiscount,
        showTip: false)) {
      PermissionUtils.check(PermissionUtils.appTotalDiscount, '整单折扣');
      return false;
    }
    return AuthPermissionDialog.show(
      context,
      title: '整单打折',
      codeid: PermissionUtils.appTotalDiscount,
    );
  }

  /// 赠送金额授权；返回 true 表示可执行
  static Future<bool> ensureGiftAmt(
    BuildContext context, {
    required String dishName,
    required double amt,
  }) async {
    if (!exceedGiftAmt(amt)) return true;
    if (!PermissionUtils.checkPermission(PermissionUtils.appGive,
        showTip: false)) {
      PermissionUtils.check(PermissionUtils.appGive, '赠送');
      return false;
    }
    return AuthPermissionDialog.show(
      context,
      title: '赠送：$dishName',
      codeid: PermissionUtils.appGive,
    );
  }

  /// 每月折免总金额校验（对齐 PC ClientSynBusiness.CheckUserDec）
  ///
  /// 服务端按当前操作员累计当月 06 减免金额，加上本次 [amt] 后超过角色
  /// monthdiscountamt 时返回“每月折免总金额达到上限”错误。
  /// 返回 false 表示超限（已 Toast 服务端提示），需要授权。
  static Future<bool> _passMonthQuota(double amt) async {
    if (monthDiscountAmtLimit <= 0) return true;
    final String userid = UserHelper.getUserid();
    if (userid.isEmpty) return true;
    // checkUserDec 服务端按 sys_user.sid 定位用户行：门店账号存于门店 sid，
    // 总部账号存于 spid 下，两种布局都尝试，任一命中超限即需授权
    final Set<String> sids = <String>{
      UserHelper.getSidStr(),
      UserHelper.getSpidStr(),
    }..removeWhere((String s) => s.isEmpty || s == '0' || s == 'null');
    for (final String sid in sids) {
      try {
        await requestForm(
          HttpApi.checkUserDec,
          <String, dynamic>{
            'serverid': userid,
            'amt': amt.toStringAsFixed(2),
          },
          showError: false,
          sidOverride: sid,
        );
      } catch (e) {
        final String msg = e.toString();
        if (msg.contains('每月折免总金额')) {
          Toast.show(msg);
          return false;
        }
        // 其他异常（老服务端无此接口/网络不可达）不阻断业务
        Log.e('AuthLimitUtils.checkUserDec(sid=$sid) error: $msg');
      }
    }
    return true;
  }

  /// 每月折免总金额超限授权；返回 true 表示可执行
  static Future<bool> ensureMonthQuota(
    BuildContext context, {
    required String title,
    required double amt,
  }) async {
    if (isSuperAdmin()) return true;
    if (monthDiscountAmtLimit <= 0) return true;
    if (await _passMonthQuota(amt)) return true;
    if (!context.mounted) return false;
    return AuthPermissionDialog.show(
      context,
      title: title,
      codeid: PermissionUtils.appTotalDiscount,
    );
  }

  /// 结账减免（06）额度校验（对齐 PC PayRemoveZeroViewModel）：
  /// 1. 超过订单单次减免上限 → 授权（授权通过后不再校验每月额度）；
  /// 2. 未授权时校验每月折免总金额，超限 → 授权。
  static Future<bool> ensureReduceAmt(
    BuildContext context, {
    required double amt,
  }) async {
    if (isSuperAdmin()) return true;
    bool authorized = false;
    if (exceedOrderOnceDiscount(amt)) {
      Toast.show('减免金额超过订单单次减免上限'
          '${_formatLimit(orderOnceDiscountLimit)}元，需授权');
      authorized = await AuthPermissionDialog.show(
        context,
        title: '订单单次减免',
        codeid: PermissionUtils.appTotalDiscount,
      );
      if (!authorized) return false;
    }
    if (!authorized) {
      if (!context.mounted) return false;
      return ensureMonthQuota(context, title: '每月折免总金额', amt: amt);
    }
    return true;
  }

  /// 额度数字展示：整数不带小数位，否则保留2位
  static String _formatLimit(double v) {
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  }
}
