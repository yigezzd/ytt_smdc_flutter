import 'dart:convert';

import 'package:flutter_deer/db/dao/user_salesperson_dao.dart';
import 'package:flutter_deer/db/entity/user_salesperson_entity.dart';
import 'package:flutter_deer/net/connection_manager.dart';
import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:flutter_deer/net/table_download_manager.dart';
import 'package:flutter_deer/res/constant.dart';
import 'package:flutter_deer/util/store_mode_utils.dart';
import 'package:flutter_deer/util/user_helper.dart';
import 'package:sp_util/sp_util.dart';

/// 菜品分类模型（对齐 smdcapp DishesTypeBean.DataBean.children）
class DishCategory {
  DishCategory({
    required this.typeid,
    required this.name,
    this.isort = 0,
    this.stopflag = 0,
    this.createtime = '',
    List<DishCategory>? children,
  }) : children = children ?? <DishCategory>[];

  factory DishCategory.fromJson(Map<String, dynamic> json) {
    final dynamic rawChildren = json['children'];
    return DishCategory(
      typeid: json['typeid']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isort: _toInt(json['isort']),
      stopflag: _toInt(json['stopflag']),
      createtime: json['createtime']?.toString() ?? '',
      children: rawChildren is List
          ? rawChildren
              .whereType<Map<dynamic, dynamic>>()
              .map((Map<dynamic, dynamic> e) => DishCategory.fromJson(e.cast<String, dynamic>()))
              .toList()
          : null,
    );
  }

  final String typeid;
  final String name;
  final int isort;
  final int stopflag;
  final String createtime;

  /// 二级分类（对齐 smdcapp ProductType.children）
  final List<DishCategory> children;
}

/// 出品档口模型（对齐 smdcapp KitchenBean.ListBean 核心字段）
class KitchenItem {
  const KitchenItem({required this.dishid, required this.name});

  /// 厨打方案ID（-1=不打印）
  final String dishid;
  final String name;
}

/// 商品模型（对齐 smdcapp ProductBean 核心字段）
class DishProduct {
  DishProduct({
    required this.productid,
    required this.name,
    required this.sellprice,
    this.typeid = '',
    this.typename = '',
    this.unit = '份',
    this.imageurl = '',
    this.barcode = '',
    this.code = '',
    this.helpcode = '',
    this.cookflag = 0,
    this.specflag = 0,
    this.combflag = 0,
    this.curflag = 0,
    this.weighflag = 0,
    this.sellclearflag = 0,
    this.recommendflag = 0,
    this.stockqty = 0,
    this.stopflag = 0,
    this.status = 1,
    this.isort = 0,
    this.typeproisort = 0,
    this.mprice1 = 0,
    this.mprice2 = 0,
    this.mprice3 = 0,
    this.dscflag = 1,
    this.maxsellqty = 0,
    this.printflag = 1,
    this.pointflag = 0,
    this.minsaleflag = 1,
    this.presentflag = 0,
    this.chooseqtyflag = 0,
    this.stockflag = 0,
    this.inprice = 0,
    this.startsellqty = 0,
    this.addsellqty = 0,
    this.servicefeeflag = 0,
    this.moreeatflag = 0,
    this.combtype = 0,
    this.mobileshowflag = 1,
    this.datetype = 0,
    this.begindate = '',
    this.enddate = '',
    this.labelflag = 0,
  });

  factory DishProduct.fromJson(Map<String, dynamic> json) {
    return DishProduct(
      productid: json['productid']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      sellprice: _toDouble(json['sellprice']),
      typeid: json['typeid']?.toString() ?? '',
      typename: json['typename']?.toString() ?? '',
      unit: json['unit']?.toString() ?? '份',
      imageurl: json['imageurl']?.toString() ?? '',
      barcode: json['barcode']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      helpcode: json['helpcode']?.toString() ?? '',
      cookflag: _toInt(json['cookflag']),
      specflag: _toInt(json['specflag']),
      combflag: _toInt(json['combflag']),
      curflag: _toInt(json['curflag']),
      weighflag: _toInt(json['weighflag']),
      sellclearflag: _toInt(json['sellclearflag']),
      recommendflag: _toInt(json['recommendflag']),
      stockqty: _toDouble(json['stockqty']),
      stopflag: _toInt(json['stopflag']),
      status: json['status'] == null ? 1 : _toInt(json['status']),
      isort: _toInt(json['isort']),
      typeproisort: _toInt(json['typeproisort']),
      mprice1: _toDouble(json['mprice1']),
      mprice2: _toDouble(json['mprice2']),
      mprice3: _toDouble(json['mprice3']),
      dscflag: _toInt(json['dscflag']) == 0 ? 0 : 1,
      maxsellqty: _toDouble(json['maxsellqty']),
      printflag: _toInt(json['printflag']) == 0 ? 0 : 1,
      pointflag: _toInt(json['pointflag']),
      minsaleflag: _toInt(json['minsaleflag']) == 0 ? 0 : 1,
      presentflag: _toInt(json['presentflag']),
      chooseqtyflag: _toInt(json['chooseqtyflag']),
      stockflag: _toInt(json['stockflag']),
      inprice: _toDouble(json['inprice']),
      startsellqty: _toDouble(json['startsellqty']),
      addsellqty: _toDouble(json['addsellqty']),
      servicefeeflag: _toInt(json['servicefeeflag']),
      moreeatflag: _toInt(json['moreeatflag']),
      combtype: _toInt(json['combtype']),
      mobileshowflag: _toInt(json['mobileshowflag']) == 0 ? 0 : 1,
      datetype: _toInt(json['datetype']),
      begindate: json['begindate']?.toString() ?? '',
      enddate: json['enddate']?.toString() ?? '',
      labelflag: _toInt(json['labelflag']),
    );
  }

  final String productid;
  final String name;
  final double sellprice;
  final String typeid;
  final String typename;
  final String unit;
  final String imageurl;
  final String barcode;

  /// 商品档案 code（对齐 smdcapp DetailListBean.productno = 商品档案 code）
  final String code;

  final String helpcode;

  /// 多做法标识 1是 0否
  final int cookflag;

  /// 多规格标识 1是 0否
  final int specflag;

  /// 套餐标识 1是 0否
  final int combflag;

  /// 时价菜标识 1是 0否（对齐 smdcapp curflag）
  final int curflag;

  /// 称重菜标识 1是 0否（对齐 smdcapp weighflag）
  final int weighflag;

  /// 沽清标识 1已沽清 0未沽清
  final int sellclearflag;

  /// 推荐菜标识
  final int recommendflag;

  /// 沽清库存数量
  final double stockqty;

  /// 停用标识（对齐 smdcapp ProductBean.stopflag）：1=停用
  final int stopflag;

  /// 启用状态（对齐 smdcapp ProductBean.status）：0=停用
  final int status;

  /// 是否已停用/下架，实时校验用
  bool get isDisabled => stopflag == 1 || status == 0;

  /// 当前是否在售卖时段内（R69/R70：不在时段内仍展示，点菜时提示）
  bool saleTimeValid = true;

  /// 不可售原因（空=可售）
  String saleTimeText = '';

  final int isort;
  final int typeproisort;

  /// 会员价1（对齐 smdcapp mprice1，prefetype=2时使用）
  final double mprice1;

  /// 会员价2（对齐 smdcapp mprice2，prefetype=3时使用）
  final double mprice2;

  /// 会员价3（对齐 smdcapp mprice3，prefetype=4时使用）
  final double mprice3;

  /// 是否可打折 1=可打折 0=不可打折（对齐 smdcapp dscflag）
  final int dscflag;

  /// 每单限量点几份（对齐 smdcapp maxsellqty，0表示不限）
  final double maxsellqty;

  /// 厨打标记（对齐 smdcapp printflag）：1=需要厨打 0=不厨打
  final int printflag;

  /// 打印标签/杯贴标记（对齐 smdcapp labelflag）：1=打杯贴 0=不打
  final int labelflag;

  /// 积分标识（对齐 smdcapp pointflag）：1=计积分 0=不计
  final int pointflag;

  /// 计入低消标志（对齐 smdcapp minsaleflag）：1=计入 0=不计入
  final int minsaleflag;

  /// 可赠送标志（对齐 smdcapp presentflag）：1=可赠送
  final int presentflag;

  /// 点菜时选择数量（对齐 smdcapp chooseqtyflag）：1=下单前需输入数量
  final int chooseqtyflag;

  /// 库存管理标志（对齐 smdcapp stockflag）：1=管库存
  final int stockflag;

  /// 成本价（对齐 smdcapp inprice）
  final double inprice;

  /// 起售数量（对齐 smdcapp startsellqty）
  final double startsellqty;

  /// 增售卖数量（对齐 smdcapp addsellqty）
  final double addsellqty;

  /// 服务费标志（对齐 smdcapp servicefeeflag）：1=计服务费
  final int servicefeeflag;

  /// 一菜多吃标志（对齐 smdcapp moreeatflag）：1=支持
  final int moreeatflag;

  /// 套餐类型（对齐 smdcapp combtype）
  final int combtype;

  /// 移动端显示标志（对齐 smdcapp mobileshowflag）：1=显示
  final int mobileshowflag;

  /// 售卖日期类型（对齐 smdcapp datetype）：0=不限 1=指定日期
  final int datetype;

  /// 售卖开始日期（对齐 smdcapp begindate）
  final String begindate;

  /// 售卖结束日期（对齐 smdcapp enddate）
  final String enddate;

  /// 有效起售数量（对齐 smdcapp：startsellqty==0 按 1 处理）
  double get startQty => startsellqty <= 0 ? 1 : startsellqty;

  /// 有效增售数量（对齐 smdcapp：addsellqty<=0 按 1 处理）
  double get addQty => addsellqty <= 0 ? 1 : addsellqty;

  /// 是否显示“X份起售”按钮（起售数量大于1时显示）
  bool get showStartSell => startQty > 1;

  /// 是否有规格或做法（需要弹窗选择）
  bool get hasSpec => specflag == 1 || cookflag == 1;

  /// 是否时价菜（对齐 smdcapp curflag == 1）
  bool get isTimePrice => curflag == 1;

  /// 是否称重菜（对齐 smdcapp weighflag == 1）
  bool get isWeigh => weighflag == 1;

  /// 是否已售罄（对齐 smdcapp：sellclearflag==1 且 stockqty<=0）
  bool get isSoldOut => sellclearflag == 1 && stockqty <= 0;
}

/// 商品规格模型（对齐 smdcapp ProductSpec）
class DishSpec {
  DishSpec({
    required this.specid,
    required this.specname,
    required this.sellprice,
    this.mprice1 = 0,
    this.rrprice = 0,
    this.specpriceflag = 0,
    this.defsizeflag = 0,
    this.stockqty = 0,
    this.sellclearflag = 0,
    this.isCheck = false,
  });

  factory DishSpec.fromJson(Map<String, dynamic> json) {
    return DishSpec(
      specid: json['specid']?.toString() ?? '',
      specname: json['specname']?.toString() ?? '',
      sellprice: _toDouble(json['sellprice']),
      mprice1: _toDouble(json['mprice1']),
      rrprice: _toDouble(json['rrprice']),
      specpriceflag: _toInt(json['specpriceflag']),
      defsizeflag: _toInt(json['defsizeflag']),
      stockqty: _toDouble(json['stockqty']),
      sellclearflag: _toInt(json['sellclearflag']),
    );
  }

  final String specid;
  final String specname;
  final double sellprice;
  final double mprice1;

  /// 特价价格（specpriceflag!=0且!=4时为特价）
  final double rrprice;
  final int specpriceflag;

  /// 1=默认规格
  final int defsizeflag;
  final double stockqty;

  /// 是否开启沽清
  final int sellclearflag;

  /// 是否选中（UI状态）
  bool isCheck;

  /// 是否售罄
  bool get isSoldOut => sellclearflag == 1 && stockqty <= 0;

  /// 实际销售价（特价时取 rrprice）
  double get actualPrice =>
      (specpriceflag != 0 && specpriceflag != 4) ? rrprice : sellprice;
}

/// 做法模型（对齐 smdcapp ProductCook）
class DishCook {
  DishCook({
    required this.cookname,
    this.price = 0,
    this.ptype = 0,
    this.editqtyflag = 0,
    this.maximumflag = 0,
    this.maximum = 0,
    this.mandatoryflag = 0,
    this.mandatoryqty = 0,
    this.defrecommend = 0,
    this.code = '',
    this.cupstickercode = '',
    this.sellclearflag = 0,
    this.isCheck = false,
    this.selectCookNum = 0,
  });

  factory DishCook.fromJson(Map<String, dynamic> json) {
    return DishCook(
      cookname: json['cookname']?.toString() ?? '',
      price: _toDouble(json['price']),
      ptype: _toInt(json['ptype']),
      editqtyflag: _toInt(json['editqtyflag']),
      maximumflag: _toInt(json['maximumflag']),
      maximum: _toInt(json['maximum']),
      mandatoryflag: _toInt(json['mandatoryflag']),
      mandatoryqty: _toDouble(json['mandatoryqty']),
      defrecommend: _toInt(json['defrecommend']),
      code: (json['cookcode'] ?? json['code'])?.toString() ?? '',
      cupstickercode: json['cupstickercode']?.toString() ?? '',
      sellclearflag: _toInt(json['sellclearflag']),
    );
  }

  final String cookname;

  /// 做法加价
  final double price;

  /// 加价类型：0不加 1整份加 2数量加
  final int ptype;

  /// 1=可重复选择（显示加减号）
  final int editqtyflag;

  /// 是否开启最多可选
  final int maximumflag;
  final int maximum;

  /// 是否开启必选
  final int mandatoryflag;
  final double mandatoryqty;

  /// 1=默认推荐
  final int defrecommend;

  /// 做法编码（对齐 smdcapp ProductCook.cookcode，下单时上传 cooklist）
  final String code;

  /// 杯贴码（对齐 smdcapp ProductCook.cupstickercode，杯贴打印用）
  final String cupstickercode;

  /// 是否沽清/售罄（对齐 smdcapp ProductCook.sellclearflag：
  /// 由做法沽清列表按 cookcode 命中标记，非接口返回字段）
  int sellclearflag;

  /// 是否选中（UI状态）
  bool isCheck;

  /// 选中数量
  int selectCookNum;
}

/// 做法分组（对齐 smdcapp SpecProductBean.CookdataBean）
class DishCookGroup {
  DishCookGroup({
    required this.groupname,
    required this.cooklist,
  });

  factory DishCookGroup.fromJson(Map<String, dynamic> json) {
    final List<DishCook> cooks = <DishCook>[];
    final dynamic list = json['cooklist'];
    if (list is List) {
      for (final dynamic e in list) {
        if (e is Map) {
          cooks.add(DishCook.fromJson(e.cast<String, dynamic>()));
        }
      }
    }
    return DishCookGroup(
      groupname: json['groupname']?.toString() ?? '',
      cooklist: cooks,
    );
  }

  final String groupname;
  final List<DishCook> cooklist;

  /// 分组标题后缀（对齐 smdcapp 弹窗逻辑：可重复/必选N项/最多可选N项）
  String get titleSuffix {
    if (cooklist.isEmpty) return '';
    final DishCook first = cooklist[0];
    final List<String> parts = <String>[];
    if (first.editqtyflag == 1) parts.add('可重复');
    if (first.mandatoryflag == 1) {
      final String qty = first.mandatoryqty == first.mandatoryqty.roundToDouble()
          ? first.mandatoryqty.toInt().toString()
          : first.mandatoryqty.toString();
      parts.add('必选$qty项');
    }
    if (first.maximumflag == 1) parts.add('最多可选${first.maximum}项');
    return parts.isEmpty ? '' : '(${parts.join(',')})';
  }
}

/// 规格做法数据（对齐 smdcapp SpecProductBean）
class DishSpecData {
  DishSpecData({
    this.specdata = const <DishSpec>[],
    this.cookdata = const <DishCookGroup>[],
    this.publiccook = const <DishCookGroup>[],
  });

  factory DishSpecData.fromJson(Map<String, dynamic> json) {
    final List<DishSpec> specs = <DishSpec>[];
    final dynamic specList = json['specdata'];
    if (specList is List) {
      for (final dynamic e in specList) {
        if (e is Map) {
          specs.add(DishSpec.fromJson(e.cast<String, dynamic>()));
        }
      }
    }
    final List<DishCookGroup> cooks = <DishCookGroup>[];
    final dynamic cookList = json['cookdata'];
    if (cookList is List) {
      for (final dynamic e in cookList) {
        if (e is Map) {
          cooks.add(DishCookGroup.fromJson(e.cast<String, dynamic>()));
        }
      }
    }
    // 全局做法（对齐 smdcapp SpecProductBean.publicCook）
    final List<DishCookGroup> publicCooks = <DishCookGroup>[];
    final dynamic publicCookList = json['publiccook'] ?? json['publicCook'];
    if (publicCookList is List) {
      for (final dynamic e in publicCookList) {
        if (e is Map) {
          publicCooks.add(DishCookGroup.fromJson(e.cast<String, dynamic>()));
        }
      }
    }
    return DishSpecData(specdata: specs, cookdata: cooks, publiccook: publicCooks);
  }

  /// 规格列表（单选）
  final List<DishSpec> specdata;

  /// 私有做法分组列表（对齐 smdcapp cookdata）
  final List<DishCookGroup> cookdata;

  /// 全局做法分组列表（对齐 smdcapp publicCook）
  final List<DishCookGroup> publiccook;
}

/// 服务员模型（对齐 smdcapp WaiterBean）
class Waiter {
  Waiter({
    required this.userid,
    required this.name,
    this.code = '',
  });

  factory Waiter.fromJson(Map<String, dynamic> json) {
    return Waiter(
      userid: json['userid']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
    );
  }

  final String userid;
  final String name;
  final String code;
}

// ==================== 套餐模型（对齐 smdcapp SetMealBean / ProlistBean / ProductCombSet） ====================

/// 套餐明细商品（对齐 smdcapp ProductCombSet）
class ComboItem {
  ComboItem({
    required this.productid,
    required this.productname,
    this.price = 0,
    this.qty = 1,
    this.selectqty = 0,
    this.defflag = 0,
    this.repeatflag = 0,
    this.selecttype = 1,
    this.addprice = 0,
    this.cutprice = 0,
    this.unit = '',
    this.groupid = '',
    this.barcode = '',
    this.sellclearflag = 0,
    this.stockqty = 0,
    this.specname = '',
    this.specid = '',
    this.typeid = '',
    this.typename = '',
    this.productcode = '',
    this.combsetproductid = '',
    this.printflag = 0,
    this.labelflag = 0,
    this.curflag = 0,
    this.specflag = 0,
    this.cookflag = 0,
  });

  factory ComboItem.fromJson(Map<String, dynamic> json) {
    return ComboItem(
      productid: json['productid']?.toString() ?? '',
      productname: json['productname']?.toString() ?? '',
      price: _toDouble(json['price']),
      qty: _toDouble(json['qty']) == 0 ? 1 : _toDouble(json['qty']),
      selectqty: _toDouble(json['selectqty']),
      defflag: _toInt(json['defflag']),
      repeatflag: _toInt(json['repeatflag']),
      selecttype: _toInt(json['selecttype']) == 0 ? 1 : _toInt(json['selecttype']),
      addprice: _toDouble(json['addprice']),
      cutprice: _toDouble(json['cutprice']),
      unit: json['unit']?.toString() ?? '',
      groupid: json['groupid']?.toString() ?? '',
      barcode: json['barcode']?.toString() ?? '',
      sellclearflag: _toInt(json['sellclearflag']),
      stockqty: _toDouble(json['stockqty']),
      specname: json['specname']?.toString() ?? '',
      specid: json['specid']?.toString() ?? '',
      typeid: json['typeid']?.toString() ?? '',
      typename: json['typename']?.toString() ?? '',
      productcode: json['productcode']?.toString() ?? json['barcode']?.toString() ?? '',
      combsetproductid: json['combsetproductid']?.toString() ?? '',
      printflag: _toInt(json['printflag']),
      labelflag: _toInt(json['labelflag']),
      curflag: _toInt(json['curflag']),
      specflag: _toInt(json['specflag']),
      cookflag: _toInt(json['cookflag']),
    );
  }

  final String productid;
  final String productname;

  /// 商品单价
  final double price;

  /// 单次选择数量
  final double qty;

  /// 组内可选数量（N选M）
  final double selectqty;

  /// 是否默认选中 0否 1是
  final int defflag;

  /// 相同菜品可重复选择 0否 1是
  final int repeatflag;

  /// 选择类型 1=按数量 2=按项
  final int selecttype;

  /// 加价
  final double addprice;

  /// 减价
  final double cutprice;

  /// 单位（套餐接口缺失时按商品档案回填）
  String unit;
  final String groupid;
  final String barcode;

  /// 是否开启沽清
  final int sellclearflag;

  /// 沽清库存数量
  final double stockqty;

  /// 规格名称（套餐接口只回传 specid 时按规格表回填）
  String specname;

  /// 规格ID（对齐 smdcapp ProductCombSet.specid，非空时明细行上传 spec/specname）
  final String specid;

  /// 分类ID（对齐 smdcapp ProductCombSet.typeid，套餐接口缺失时按商品档案回填）
  String typeid;

  /// 分类名称（对齐 smdcapp ProductCombSet.typename，套餐接口缺失时按商品/分类档案回填）
  String typename;

  /// 商品编号（对齐 smdcapp ProductCombSet.barcode → productcode）
  String productcode;

  /// 时价菜标记（对齐 smdcapp ProductCombSet.curflag）
  int curflag;

  /// 多规格标记（对齐 smdcapp ProductCombSet.specflag）
  int specflag;

  /// 多做法标记（对齐 smdcapp ProductCombSet.cookflag）
  int cookflag;

  /// 套餐明细配置ID（对齐 smdcapp ProductCombSet.combsetproductid）
  final String combsetproductid;

  /// 厨打标记（对齐 smdcapp ProductCombSet.printflag）
  ///
  /// 套餐接口不返回该字段，需按商品档案（本地 t_bi_product）回填，
  /// 见 [OrderRepository._fillComboItemFlags]（对齐 smdcapp ProductHelper.getCombInfo）
  int printflag;

  /// 打印标签/杯贴标记（对齐 smdcapp ProductCombSet.labelflag）
  ///
  /// 同上，来源为商品档案而非套餐接口（否则恒为 0，杯贴不打印）
  int labelflag;

  // ===== UI 状态 =====

  /// 是否选中
  bool isCheck = false;

  /// 选中的数量
  double selectSetMealNum = 0;

  /// 是否售罄
  bool get isSoldOut => sellclearflag == 1 && stockqty <= 0;
}

/// 套餐分组（对齐 smdcapp ProlistBean）
class ComboGroup {
  ComboGroup({
    required this.groupid,
    required this.groupname,
    required this.selectqty,
    required this.list,
    this.repeatflag = 0,
    this.selecttype = 1,
  });

  factory ComboGroup.fromJson(Map<String, dynamic> json) {
    final List<ComboItem> items = <ComboItem>[];
    final dynamic list = json['list'];
    if (list is List) {
      for (final dynamic e in list) {
        if (e is Map) {
          items.add(ComboItem.fromJson(e.cast<String, dynamic>()));
        }
      }
    }
    return ComboGroup(
      groupid: json['groupid']?.toString() ?? '',
      groupname: json['groupname']?.toString() ?? '',
      selectqty: _toDouble(json['selectqty']),
      repeatflag: _toInt(json['repeatflag']),
      selecttype: _toInt(json['selecttype']) == 0 ? 1 : _toInt(json['selecttype']),
      list: items,
    );
  }

  final String groupid;
  final String groupname;

  /// 组内可选数量（N选M）
  final double selectqty;

  /// 相同菜品可重复选择 0否 1是
  final int repeatflag;

  /// 选择类型 1=按数量 2=按项
  final int selecttype;

  /// 组内商品列表
  final List<ComboItem> list;

  /// 组内商品总数量
  double get totalQty => list.fold(0, (double sum, ComboItem i) => sum + i.qty);

  /// 分组标题提示文本（对齐 smdcapp SetMealPopup 逻辑）
  String get hintText {
    final String selectQtyStr = _formatQty(selectqty);
    if (selecttype == 1) {
      final String total = _formatQty(totalQty);
      return repeatflag == 1 ? '($total选$selectQtyStr，单品可重复)' : '($total选$selectQtyStr)';
    } else {
      return repeatflag == 1 ? '(${list.length}选$selectQtyStr项，单品可重复)' : '(${list.length}选$selectQtyStr项)';
    }
  }
}

/// 套餐详情数据（对齐 smdcapp SetMealBean）
class ComboMealData {
  ComboMealData({
    required this.productid,
    required this.name,
    required this.sellprice,
    this.mprice1 = 0,
    this.combtype = 0,
    this.imageurl = '',
    this.prolist = const <ComboGroup>[],
  });

  factory ComboMealData.fromJson(Map<String, dynamic> json) {
    final List<ComboGroup> groups = <ComboGroup>[];
    final dynamic prolist = json['prolist'];
    if (prolist is List) {
      for (final dynamic e in prolist) {
        if (e is Map) {
          groups.add(ComboGroup.fromJson(e.cast<String, dynamic>()));
        }
      }
    }
    return ComboMealData(
      productid: json['productid']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      sellprice: _toDouble(json['sellprice']),
      mprice1: _toDouble(json['mprice1']),
      combtype: _toInt(json['combtype']),
      imageurl: json['imageurl']?.toString() ?? '',
      prolist: groups,
    );
  }

  final String productid;
  final String name;

  /// 套餐销售价
  final double sellprice;

  /// 会员价
  final double mprice1;

  /// 套餐类型
  final int combtype;

  final String imageurl;

  /// 套餐分组列表
  final List<ComboGroup> prolist;
}

/// 会员模型（对齐 smdcapp MemberDetailsBean.ListBean 核心字段）
class VipMember {
  VipMember({
    required this.vipid,
    required this.vipname,
    required this.vipno,
    this.mobile = '',
    this.typename = '',
    this.typeid = '',
    this.prefetype = 0,
    this.discount = 100,
    this.nowmoney = 0,
    this.nowpoint = 0,
    this.capitalmoney = 0,
    this.givemoney = 0,
    this.favcount = '0',
    this.cardstatus = 1,
    this.validflag = 0,
    this.overflag = 0,
    this.overmoney = 0,
    this.arrearages = 0,
  });

  factory VipMember.fromJson(Map<String, dynamic> json) {
    return VipMember(
      vipid: json['vipid']?.toString() ?? '',
      vipname: json['vipname']?.toString() ?? '',
      vipno: json['vipno']?.toString() ?? '',
      mobile: json['mobile']?.toString() ?? '',
      typename: json['typename']?.toString() ?? '',
      typeid: json['typeid']?.toString() ?? '',
      prefetype: _toInt(json['prefetype']),
      discount: _toInt(json['discount']) == 0 ? 100 : _toInt(json['discount']),
      nowmoney: _toDouble(json['nowmoney']),
      nowpoint: _toDouble(json['nowpoint']),
      capitalmoney: _toDouble(json['capitalmoney']),
      givemoney: _toDouble(json['givemoney']),
      favcount: json['favcount']?.toString() ?? '0',
      cardstatus: _toInt(json['cardstatus']),
      validflag: _toInt(json['validflag']),
      overflag: _toInt(json['overflag']),
      overmoney: _toDouble(json['overmoney']),
      arrearages: _toDouble(json['arrearages']),
    );
  }

  final String vipid;
  final String vipname;
  final String vipno;
  final String mobile;
  final String typename;
  final String typeid;

  /// 会员优惠类型 0=无优惠 1=零售价折扣 2=会员价1 3=会员价2 4=会员价3
  final int prefetype;

  /// 会员折扣率（prefetype=1时使用，如 90 表示 9折）
  final int discount;

  /// 卡内余额
  final double nowmoney;

  /// 积分
  final double nowpoint;

  /// 本金余额（对齐 smdcapp capitalmoney）
  final double capitalmoney;

  /// 赠送余额（对齐 smdcapp givemoney）
  final double givemoney;

  /// 优惠券数量（对齐 smdcapp favcount）
  final String favcount;

  /// 卡状态 1=正常
  final int cardstatus;

  /// 是否过期 0=未过期 1=已过期
  final int validflag;

  /// 挂账标志（对齐 smdcapp MemberDetailsBean.overflag）：0=不支持挂账 1=支持
  final int overflag;

  /// 挂账额度（对齐 smdcapp MemberDetailsBean.overmoney）
  final double overmoney;

  /// 已欠款金额（对齐 smdcapp MemberDetailsBean.arrearages）
  final double arrearages;

  /// 可用挂账余额（对齐 smdcapp overmoney - arrearages）
  double get availableOverMoney => overmoney - arrearages;

  /// 显示描述（会员名 + 卡类型）
  String get displayText => '$vipname($typename)';
}

/// 格式化数量（整数不带小数点，对齐 smdcapp PriceUtil.formatQty）
String _formatQty(double qty) {
  return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();
}

/// 点餐数据仓库（对齐 smdcapp DishesApi + ProductModel）
class OrderRepository {
  OrderRepository._();

  // ==================== 本地缓存数据源（对齐 smdcapp 主设备模式读本地库） ====================

  /// 从本地缓存读取分类树（对齐 smdcapp ProductTypeDao.queryAllLevel1/queryAllLevel2ByTypeid）
  ///
  /// 一级过滤：level=1 && stopflag=0 && status=1 && mobileshowflag=1；
  /// 二级过滤：level=2 && stopflag=0 && status=1 && mobileshowflag=1，
  /// 按 isort 升序、createtime 降序挂到对应一级分类下。
  static Future<List<DishCategory>> _fetchCategoriesFromLocal() async {
    final List<Map<String, dynamic>> rows = await TableDownloadManager.readTableData('t_bi_type');
    if (rows.isEmpty) {
      return <DishCategory>[];
    }
    bool visible(Map<String, dynamic> r) =>
        _toInt(r['stopflag']) == 0 && _toInt(r['status']) == 1 && _toInt(r['mobileshowflag']) == 1;

    final List<DishCategory> result = rows
        .where((Map<String, dynamic> r) => _toInt(r['level']) == 1 && visible(r))
        .map((Map<String, dynamic> r) => DishCategory.fromJson(r))
        .toList()
      ..sort(_compareCategory);
    if (result.isEmpty) {
      return result;
    }

    // 二级分类按 parenttypeid 归到一级分类（对齐 smdcapp LIKE typeid || '%' 前缀匹配）
    final List<String> levelOneIds =
        result.map((DishCategory c) => c.typeid).where((String id) => id.isNotEmpty).toList();
    final Map<String, List<DishCategory>> childrenMap = <String, List<DishCategory>>{};
    for (final Map<String, dynamic> r in rows) {
      if (_toInt(r['level']) != 2 || !visible(r)) continue;
      final String id = r['typeid']?.toString() ?? '';
      if (id.isEmpty) continue;
      final String parent = _resolveParentTypeId(
        r['parenttypeid']?.toString() ?? '',
        levelOneIds,
      );
      if (parent.isEmpty) continue;
      childrenMap.putIfAbsent(parent, () => <DishCategory>[]).add(DishCategory.fromJson(r));
    }
    for (final DishCategory parent in result) {
      final List<DishCategory>? children = childrenMap[parent.typeid];
      if (children == null) continue;
      children.sort(_compareCategory);
      parent.children.addAll(children);
    }
    return result;
  }

  /// 分类排序（对齐 smdcapp ORDER BY isort ASC, createtime DESC）
  static int _compareCategory(DishCategory a, DishCategory b) {
    final int bySort = a.isort.compareTo(b.isort);
    return bySort != 0 ? bySort : b.createtime.compareTo(a.createtime);
  }

  /// 解析二级分类的父级一级分类（精确匹配优先，其次最长前缀匹配）
  static String _resolveParentTypeId(String parentTypeId, List<String> levelOneIds) {
    if (parentTypeId.isEmpty) return '';
    if (levelOneIds.contains(parentTypeId)) return parentTypeId;
    String matched = '';
    for (final String id in levelOneIds) {
      if (id.isNotEmpty && parentTypeId.startsWith(id) && id.length > matched.length) {
        matched = id;
      }
    }
    return matched;
  }

  /// 读取本地分类的二级→一级映射（对齐 smdcapp ProductType.parenttypeid）
  ///
  /// 商品可能挂在二级分类下（t_bi_type level==2），而点菜页左侧栏只展示一级分类，
  /// 若不向上归并，二级分类下的菜品不会出现在任何分类里（对齐 smdcapp formatType）。
  static Future<Map<String, String>> fetchCategoryParentMap() async {
    try {
      final List<Map<String, dynamic>> rows = await TableDownloadManager.readTableData('t_bi_type');
      if (rows.isEmpty) return <String, String>{};
      final List<String> levelOneIds = rows
          .where((Map<String, dynamic> r) => _toInt(r['level']) == 1)
          .map((Map<String, dynamic> r) => r['typeid']?.toString() ?? '')
          .where((String id) => id.isNotEmpty)
          .toList();
      final Map<String, String> map = <String, String>{};
      for (final Map<String, dynamic> r in rows) {
        final String id = r['typeid']?.toString() ?? '';
        if (id.isEmpty) continue;
        // 一级分类映射到自身
        if (levelOneIds.contains(id)) {
          map[id] = id;
          continue;
        }
        // 二级分类向上找一级父级（前缀匹配对齐 smdcapp；父级缺失时退化为自身，避免商品被丢弃）
        final String parent = _resolveParentTypeId(
          r['parenttypeid']?.toString() ?? '',
          levelOneIds,
        );
        map[id] = parent.isNotEmpty ? parent : id;
      }
      return map;
    } catch (_) {
      return <String, String>{};
    }
  }

  /// 读取本地商品 productid → combflag 映射（对齐 smdcapp ProductHelper.getProductMin）
  ///
  /// 已下单明细接口（尤其主设备模式）可能不返回 combflag 等商品参数
  /// （smdcapp CartGoodsModel.initOrderInfo 注释："主设备模式没有这些参数"），
  /// smdcapp 按 productid 从本地商品库回填 combflag，否则套餐主行会被误判为
  /// 明细行导致订单确认页已下单套餐不显示（对齐 smdcapp svn r132898 修复）。
  static Future<Map<String, int>> fetchLocalCombFlags() async {
    try {
      final List<Map<String, dynamic>> rows =
          await TableDownloadManager.readTableData('t_bi_product');
      final Map<String, int> map = <String, int>{};
      for (final Map<String, dynamic> r in rows) {
        final String pid = r['productid']?.toString() ?? '';
        if (pid.isNotEmpty) {
          map[pid] = _toInt(r['combflag']);
        }
      }
      return map;
    } catch (_) {
      return <String, int>{};
    }
  }

  /// 从本地缓存读取商品定价相关字段（对齐 smdcapp CartGoodsModel.initOrderInfo 回填逻辑）
  ///
  /// 主设备模式明细接口不返回 combflag/dscflag/mprice1~3 等商品参数，
  /// 需按 productid 从本地商品库回填，供会员价/折扣计算使用；
  /// 促销校验（checkPromotion123）同样依赖本地商品分类 typeid。
  /// 返回 productid → {combflag, dscflag, mprice1, mprice2, mprice3, typeid, presentflag}。
  static Future<Map<String, Map<String, dynamic>>> fetchLocalProductPriceFields() async {
    try {
      final List<Map<String, dynamic>> rows =
          await TableDownloadManager.readTableData('t_bi_product');
      // 商品档案 typename 可能为空，回退分类表名称（对齐 smdcapp getCombInfo 查 typeDao）
      final Map<String, String> typeNames = <String, String>{};
      try {
        final List<Map<String, dynamic>> types =
            await TableDownloadManager.readTableData('t_bi_type');
        for (final Map<String, dynamic> t in types) {
          final String typeid = t['typeid']?.toString() ?? '';
          if (typeid.isNotEmpty) {
            typeNames[typeid] = t['name']?.toString() ?? '';
          }
        }
      } catch (_) {}
      final Map<String, Map<String, dynamic>> map = <String, Map<String, dynamic>>{};
      for (final Map<String, dynamic> r in rows) {
        final String pid = r['productid']?.toString() ?? '';
        if (pid.isNotEmpty) {
          final String typeid = r['typeid']?.toString() ?? '';
          final String typename = r['typename']?.toString() ?? '';
          map[pid] = <String, dynamic>{
            'combflag': _toInt(r['combflag']),
            'dscflag': _toInt(r['dscflag']),
            'mprice1': _toDouble(r['mprice1']),
            'mprice2': _toDouble(r['mprice2']),
            'mprice3': _toDouble(r['mprice3']),
            'typeid': typeid,
            'typename': typename.isNotEmpty ? typename : (typeNames[typeid] ?? ''),
            'unit': r['unit']?.toString() ?? '',
            'barcode': r['barcode']?.toString() ?? '',
            'code': r['code']?.toString() ?? '',
            'inprice': _toDouble(r['inprice']),
            'servicefeeflag': _toInt(r['servicefeeflag']),
            'sellclearflag': _toInt(r['sellclearflag']),
            'stockqty': _toDouble(r['stockqty']),
            'curflag': _toInt(r['curflag']),
            'specflag': _toInt(r['specflag']),
            'cookflag': _toInt(r['cookflag']),
            'moreeatflag': _toInt(r['moreeatflag']),
            'minsaleflag': _toInt(r['minsaleflag']),
            'printflag': _toInt(r['printflag']),
            'labelflag': _toInt(r['labelflag']),
            // 是否可赠送（商品档案 presentflag，对齐 smdcapp propresentflag）
            'presentflag': _toInt(r['presentflag']),
          };
        }
      }
      return map;
    } catch (_) {
      return <String, Map<String, dynamic>>{};
    }
  }

  /// 从本地缓存读取商品列表（对齐 smdcapp ProductHelper.getProduct + SaleTimeValidator）
  ///
  /// 过滤条件：stopflag=0 && status=1 && mobileshowflag=1 && 在售卖时间窗口内，按 typeproisort 升序。
  static Future<List<DishProduct>> _fetchProductsFromLocal() async {
    final List<Map<String, dynamic>> rows =
        await TableDownloadManager.readTableData('t_bi_product');
    if (rows.isEmpty) {
      return <DishProduct>[];
    }
    final List<DishProduct> result = <DishProduct>[];
    for (final Map<String, dynamic> r in rows) {
      if (_toInt(r['stopflag']) != 0 ||
          _toInt(r['status']) != 1 ||
          _toInt(r['mobileshowflag']) != 1) {
        continue;
      }
      // R69/R70：非售卖时段商品仍展示（smdcapp 会直接过滤，QA 要求展示并提示），
      // 由点菜页在点选时给出不可售原因
      final DishProduct p = DishProduct.fromJson(r);
      final String? err = _productSaleTimeError(r);
      p.saleTimeValid = err == null;
      p.saleTimeText = err ?? '';
      result.add(p);
    }
    result.sort((DishProduct a, DishProduct b) =>
        a.typeproisort.compareTo(b.typeproisort));
    return result;
  }

  /// 校验商品是否在售卖时间窗口内（对齐 smdcapp SaleTimeValidator.checkSaleTime）
  ///
  /// 基于商品自身字段，无联表：
  /// 1. 基础：stopflag==1 || status==0 → 不可售
  /// 2. 周期 cycletype：2=每周（saleweek 按位标识，1=周一..7=周日），3=每月（salemonth 逗号分隔日期）
  /// 3. 日期 datetype==2：当天在 begindate~enddate 之内
  /// 4. 时段 timetype==2：当前 HH:mm 命中 saletime “10:00-16:30|17:30-18:29” 任一段
  /// 返回 null 表示可售，否则返回不可售原因
  static String? _productSaleTimeError(Map<String, dynamic> p) {
    if (_toInt(p['stopflag']) == 1 || _toInt(p['status']) == 0) {
      return '商品已停售';
    }
    final DateTime now = DateTime.now();

    final int cycletype = _toInt(p['cycletype']);
    if (cycletype == 2) {
      final String saleweek = p['saleweek']?.toString() ?? '';
      if (saleweek.isNotEmpty) {
        final int idx = now.weekday - 1;
        if (idx >= saleweek.length || saleweek[idx] != '1') {
          return '今天不可售';
        }
      }
    } else if (cycletype == 3) {
      final String salemonth = p['salemonth']?.toString() ?? '';
      if (salemonth.isNotEmpty) {
        final bool match = salemonth
            .split(',')
            .any((String d) => int.tryParse(d.trim()) == now.day);
        if (!match) {
          return '今天不可售';
        }
      }
    }

    if (_toInt(p['datetype']) == 2) {
      final String begin = _datePart(p['begindate']);
      final String end = _datePart(p['enddate']);
      final String currentDay = _formatDay(now);
      if (begin.isNotEmpty &&
          end.isNotEmpty &&
          (currentDay.compareTo(begin) < 0 || currentDay.compareTo(end) > 0)) {
        return '不在可售日期内';
      }
    }

    if (_toInt(p['timetype']) == 2) {
      final String saletime = p['saletime']?.toString() ?? '';
      if (saletime.isNotEmpty) {
        final int currentMinutes = now.hour * 60 + now.minute;
        final bool inRange = saletime.split('|').any((String slot) {
          if (slot.trim().isEmpty || slot.contains('undefined')) return false;
          final List<String> range = slot.split('-');
          if (range.length != 2) return false;
          final int? start = _parseHHmm(range[0]);
          final int? end = _parseHHmm(range[1]);
          if (start == null || end == null) return false;
          return currentMinutes >= start && currentMinutes <= end;
        });
        if (!inRange) {
          return '不在可售时段（$saletime）';
        }
      }
    }
    return null;
  }

  /// 兼容旧调用：是否在售卖时段内
  static bool _isProductSaleTimeValid(Map<String, dynamic> p) =>
      _productSaleTimeError(p) == null;

  /// 取日期字符串的日期部分（yyyy-MM-dd），兼容空值与带时间部分的值
  static String _datePart(dynamic v) {
    final String s = v?.toString() ?? '';
    if (s.isEmpty || s == 'null') {
      return '';
    }
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  /// 格式化日期为 yyyy-MM-dd
  static String _formatDay(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  /// 解析 "HH:mm"/"HH:mm:ss" 为分钟数，失败返回 null
  static int? _parseHHmm(String s) {
    final List<String> parts = s.trim().split(':');
    if (parts.length < 2) {
      return null;
    }
    final int? h = int.tryParse(parts[0].trim());
    final int? m = int.tryParse(parts[1].trim());
    if (h == null || m == null) {
      return null;
    }
    return h * 60 + m;
  }

  /// 获取菜品分类列表（对齐 smdcapp /YttSvr/app/bi/type/getTypeListandCode）
  ///
  /// 对齐 smdcapp：分类无条件优先读本地 t_bi_type（ProductHelper.getDisType），
  /// 本地缓存为空（数据交换被取消/部分失败）时回退 getTypeList 实时接口。
  ///
  /// 返回一级分类列表（过滤停用的）
  static Future<List<DishCategory>> fetchCategories() async {
    // 优先读本地缓存（对齐 smdcapp 分类无条件读本地库）
    final List<DishCategory> local = await _fetchCategoriesFromLocal();
    if (local.isNotEmpty) {
      return local;
    }

    // 回退：getTypeList 实时接口
    final Map<String, dynamic> params = <String, dynamic>{};

    final Map<String, dynamic> resp = await requestForm(
      HttpApi.getTypeList,
      params,
      showError: false,
    );

    // 云服务响应: { retcode:0, data: { children: [...], alllist: [...] } }
    final dynamic data = resp['data'] ?? resp['Data'];
    if (data is Map) {
      final dynamic children = data['children'];
      if (children is List) {
        return children
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) =>
                DishCategory.fromJson(e.cast<String, dynamic>()))
            .where((DishCategory c) => c.stopflag == 0)
            .toList();
      }
    }
    return <DishCategory>[];
  }

  /// 获取全部商品列表（对齐 smdcapp SelectProductFragment.getData 双数据源）
  ///
  /// 数据源策略（对齐 smdcapp）：
  /// - 主设备模式（pcAlive）：优先读本地 t_bi_product 缓存（ProductHelper.getProduct），本地为空回退实时接口；
  /// - 云服务模式：走实时接口 getProductList（DishesApi，主设备无此端点）。
  ///
  /// 传 typeid='' 获取所有分类的商品，pagesize=9999 一次性加载全部。
  /// 每个商品自带 typeid 字段，前端按 typeid 分组实现分类滚动联动。
  static Future<List<DishProduct>> fetchAllProducts({
    String typeid = '',
    String areaid = '',
  }) async {
    // 对齐 smdcapp SelectProductFragment.getData：主设备模式（pcAlive）优先读本地 t_bi_product
    if (ConnectionManager.pcAlive) {
      final List<DishProduct> local = await _fetchProductsFromLocal();
      if (local.isNotEmpty) {
        return local;
      }
      // 本地缓存为空时回退实时接口
    }

    // 云服务模式 / 回退：getProductList 实时接口
    final Map<String, dynamic> params = <String, dynamic>{
      'typeid': typeid,
      'multicontent': '',
      'proandcomb': '1',
      'stopflag': '0',
      'page': '1',
      'pagesize': '9999',
      'scansearchflag': '1',
      'smdcflag': '1',
      'prosepcflag': '1',
      'recommendflag': '',
      'sellclearflag': '1',
      'mobileshowflag': '1',
      'field': 'typeproisort',
      'type': 'ASC',
      'areaid': areaid,
    };

    final Map<String, dynamic> resp = await requestForm(
      HttpApi.getProductList,
      params,
      showError: false,
    );

    // 云服务响应: { retcode:0, data: { list: [...], total, hasNextPage, ... } }
    final dynamic data = resp['data'] ?? resp['Data'];
    if (data is Map) {
      final dynamic list = data['list'];
      if (list is List) {
        return list
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) =>
                DishProduct.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
    }
    return <DishProduct>[];
  }

  /// 实时校验用：强制走云服务实时接口，包含已停用/隐藏商品。
  ///
  /// 点菜/下单前用于校验「Web 端刚停用或改价」的菜品：
  /// - stopflag 传空取全部（含停用），避免停用商品被过滤后无法识别；
  /// - 主设备模式也强制走实时接口，不能用本地 t_bi_product 旧缓存。
  static Future<List<DishProduct>> fetchProductsForValidation({
    String typeid = '',
    String areaid = '',
  }) async {
    final Map<String, dynamic> params = <String, dynamic>{
      'typeid': typeid,
      'multicontent': '',
      'proandcomb': '1',
      'stopflag': '',
      'page': '1',
      'pagesize': '9999',
      'scansearchflag': '1',
      'smdcflag': '1',
      'prosepcflag': '1',
      'recommendflag': '',
      'sellclearflag': '1',
      'mobileshowflag': '',
      'field': 'typeproisort',
      'type': 'ASC',
      'areaid': areaid,
    };

    final Map<String, dynamic> resp = await requestForm(
      HttpApi.getProductList,
      params,
      showError: false,
    );

    final dynamic data = resp['data'] ?? resp['Data'];
    if (data is Map) {
      final dynamic list = data['list'];
      if (list is List) {
        return list
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) =>
                DishProduct.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
    }
    return <DishProduct>[];
  }

  /// 实时库存校验（对齐 smdcapp /YttSvr/app/sale/checkOrderStock）
  ///
  /// [details] 为待下单明细（_buildDetailList 结果）。
  /// 返回库存不足的明细 errlist；接口失败返回 null（不阻断下单，对齐 smdcapp fail-open）。
  static Future<List<Map<String, dynamic>>?> checkOrderStock(
    List<Map<String, dynamic>> details,
  ) async {
    if (details.isEmpty) return <Map<String, dynamic>>[];
    try {
      final Map<String, dynamic> resp = await requestForm(
        HttpApi.checkOrderStock,
        <String, dynamic>{'saledetail': jsonEncode(details)},
        showError: false,
      );
      // 对齐 smdcapp RootResponse<CheckStockBean>：服务端 SaleController
      // 把 SaleService 返回的 ResultVo 作为 data 再包一层，
      // errlist 实际位于 data.data.errlist（兼容只包一层的情况）。
      dynamic data = resp['data'] ?? resp['Data'];
      if (data is Map && data['errlist'] is! List) {
        final dynamic inner = data['data'] ?? data['Data'];
        if (inner is Map) data = inner;
      }
      if (data is Map) {
        final dynamic errlist = data['errlist'];
        if (errlist is List) {
          return errlist.whereType<Map<dynamic, dynamic>>().map((Map<dynamic, dynamic> e) {
            return e.cast<String, dynamic>();
          }).toList();
        }
        return <Map<String, dynamic>>[];
      }
      return <Map<String, dynamic>>[];
    } catch (_) {
      return null;
    }
  }

  /// 获取商品规格和做法（对齐 smdcapp ProductModel.getProductCookSpec）
  ///
  /// 接口固定走云服务：POST /YttSvr/app/bi/product/getProductCookSpec
  static Future<DishSpecData> fetchProductCookSpec(String productid) async {
    final Map<String, dynamic> params = <String, dynamic>{
      'productid': productid,
      'cookflag': '1',
      'specflag': '1',
      'smdcflag': '1',
      'specstopflag': '0',
      'sellclearflag': '1',
      'cookstopflag': '0',
    };

    // 做法沽清列表与规格做法并行拉取（对齐 smdcapp SpecCookValidator：弹窗前先取做法沽清缓存）
    final Future<void> cookWarnFuture =
        _cookWarnCodes == null ? refreshCookWarnCodes() : Future<void>.value();

    final Map<String, dynamic> resp = await requestForm(
      HttpApi.getProductCookSpec,
      params,
      showError: false,
    );
    await cookWarnFuture;

    final dynamic data = resp['data'] ?? resp['Data'];
    if (data is Map) {
      final DishSpecData specData = DishSpecData.fromJson(data.cast<String, dynamic>());
      markCookWarn(specData);
      return specData;
    }
    return DishSpecData();
  }

  /// 获取套餐详情（对齐 smdcapp ProductModel.getProductComb）
  ///
  /// 接口固定走云服务：POST /YttSvr/app/bi/comb/getInfo
  /// 参数：productid + sellclearflag=1
  ///
  /// 解析后按商品档案回填明细 printflag/labelflag（对齐 smdcapp
  /// ProductHelper.getCombInfo/getCombInfo2：productDao.queryByProductIdComb →
  /// i.printflag = p.printflag; i.labelflag = p.labelflag），
  /// 套餐接口不返回这两个字段，不回填则恒为 0，套餐下单不出厨打/杯贴。
  static Future<ComboMealData?> fetchProductComb(String productid) async {
    final Map<String, dynamic> params = <String, dynamic>{
      'productid': productid,
      'sellclearflag': '1',
    };

    final Map<String, dynamic> resp = await requestForm(
      HttpApi.getProductComb,
      params,
      showError: false,
    );

    final dynamic data = resp['data'] ?? resp['Data'];
    if (data is Map) {
      final ComboMealData combo =
          ComboMealData.fromJson(data.cast<String, dynamic>());
      await _fillComboItemFlags(combo);
      return combo;
    }
    return null;
  }

  /// 回填套餐明细的厨打/杯贴标记（对齐 smdcapp ProductHelper.getCombInfo）
  ///
  /// 明细字段取自商品档案（本地 t_bi_product，登录/数据交换时同步），
  /// 商品档案缺失的明细保留接口原值（对齐 smdcapp 查不到商品时不覆盖）。
  static Future<void> _fillComboItemFlags(ComboMealData combo) async {
    final Set<String> productids = <String>{};
    for (final ComboGroup group in combo.prolist) {
      for (final ComboItem item in group.list) {
        if (item.productid.isNotEmpty) {
          productids.add(item.productid);
        }
      }
    }
    if (productids.isEmpty) {
      return;
    }

    final Map<String, Map<String, dynamic>> productMap =
        <String, Map<String, dynamic>>{};
    try {
      final List<Map<String, dynamic>> rows =
          await TableDownloadManager.readTableData('t_bi_product');
      for (final Map<String, dynamic> row in rows) {
        final String pid = row['productid']?.toString() ?? '';
        if (productids.contains(pid)) {
          productMap[pid] = row;
        }
      }
    } catch (_) {}
    if (productMap.isEmpty) {
      return;
    }

    // 分类名称回退（商品档案 typename 为空时取分类表名称，对齐 smdcapp getCombInfo）
    final Map<String, String> typeNames = <String, String>{};
    try {
      final List<Map<String, dynamic>> types =
          await TableDownloadManager.readTableData('t_bi_type');
      for (final Map<String, dynamic> t in types) {
        final String typeid = t['typeid']?.toString() ?? '';
        if (typeid.isNotEmpty) {
          typeNames[typeid] = t['name']?.toString() ?? '';
        }
      }
    } catch (_) {}
    // 规格名称回退（套餐接口只给 specid 时按规格表补名称）
    final Map<String, String> specNames = <String, String>{};
    try {
      final List<Map<String, dynamic>> specs =
          await TableDownloadManager.readTableData('t_bi_spec');
      for (final Map<String, dynamic> s in specs) {
        final String specid = s['specid']?.toString() ?? '';
        if (specid.isNotEmpty) {
          specNames[specid] = s['name']?.toString() ?? '';
        }
      }
    } catch (_) {}

    for (final ComboGroup group in combo.prolist) {
      for (final ComboItem item in group.list) {
        final Map<String, dynamic>? p = productMap[item.productid];
        if (p == null) {
          continue;
        }
        item.printflag = _toInt(p['printflag']);
        item.labelflag = _toInt(p['labelflag']);
        item.curflag = _toInt(p['curflag']);
        item.specflag = _toInt(p['specflag']);
        item.cookflag = _toInt(p['cookflag']);
        item.typeid = p['typeid']?.toString() ?? item.typeid;
        final String ptName = p['typename']?.toString() ?? '';
        item.typename = ptName.isNotEmpty
            ? ptName
            : (typeNames[item.typeid] ?? item.typename);
        final String unit = p['unit']?.toString() ?? '';
        if (unit.isNotEmpty) item.unit = unit;
        final String barcode = p['barcode']?.toString() ?? '';
        if (barcode.isNotEmpty) item.productcode = barcode;
        if (item.specname.isEmpty && item.specid.isNotEmpty) {
          item.specname = specNames[item.specid] ?? '';
        }
      }
    }
  }

  /// 获取服务员列表（对齐 smdcapp TableApi.getUserList /YttSvr/app/user/getList）
  ///
  /// 参数对齐 smdcapp TableOpenBottomV2Dialog：is_page=1、page、pagesize、
  /// **type='asc' + field='code'（排序参数，必传）**、stopflag='0'（只查未停用），
  /// 搜索关键字走 cond。type/field 传空串会导致服务端返回空列表（服务员列表空白）。
  static Future<List<Waiter>> fetchWaiters({
    int page = 1,
    int pagesize = 100,
    String cond = '',
  }) async {
    final Map<String, dynamic> params = <String, dynamic>{
      'is_page': '1',
      'page': '$page',
      'pagesize': '$pagesize',
      'type': 'asc',
      'field': 'code',
      'stopflag': '0',
      'cond': cond,
    };

    final Map<String, dynamic> resp = await requestForm(
      HttpApi.getUserList,
      params,
      showError: false,
    );

    // 云服务响应: { retcode:0, data: { list: [...] } }
    final dynamic data = resp['data'] ?? resp['Data'];
    if (data is Map) {
      final dynamic list = data['list'];
      if (list is List) {
        return list
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) =>
                Waiter.fromJson(e.cast<String, dynamic>()))
            .where((Waiter w) => w.name.isNotEmpty)
            .toList();
      }
    }
    return <Waiter>[];
  }

  /// 获取本店启用中的营业员列表（数据源为本地 tabledown 表 t_user_salesperson，
  /// 对齐 smdcapp TableOpenBottomV2Dialog.getMarketingTableInfo：映射 userid/code/name 复用 Waiter）
  static Future<List<Waiter>> fetchMarketingWaiters({String cond = ''}) async {
    final List<UserSalespersonEntity> list =
        await UserSalespersonDao.instance.getEnableList(cond: cond);
    return list
        .map((UserSalespersonEntity e) =>
            Waiter(userid: e.userid, name: e.name, code: e.code))
        .toList();
  }

  /// 获取全局做法（公共做法）列表
  ///
  /// 对齐 smdcapp ProductHelper.createCookGroupInfo(0, null) + ProductCookDao.queryCookAll：
  /// smdcapp 中 publicCook 是“本地临时变量”，并非 getProductCookSpec 接口返回，
  /// 而是从本地库 t_cook_group（做法组）+ t_cook_info（做法）组装（经 tabledown 同步）。
  /// Flutter 端无本地库，故直接调 tabledown 接口拉取两表后在内存中组装。
  static Future<List<DishCookGroup>> fetchPublicCooks() async {
    final List<Map<String, dynamic>> groups = await _tabledown('t_cook_group');
    final List<Map<String, dynamic>> infos = await _tabledown('t_cook_info');
    if (groups.isEmpty || infos.isEmpty) return <DishCookGroup>[];
    // 全局做法同受做法沽清约束（对齐 smdcapp setCookWarn 同时作用于 publicCook）
    if (_cookWarnCodes == null) await refreshCookWarnCodes();

    // 当前总部 id（全局做法为总部级：sid == spid，对齐 smdcapp queryCookAll(spid, spid)）
    String spid = '';
    try {
      final String storeStr = SpUtil.getString(Constant.store) ?? '';
      if (storeStr.isNotEmpty) {
        spid = (jsonDecode(storeStr) as Map<String, dynamic>)['spid']?.toString() ?? '';
      }
    } catch (_) {}

    // 有效做法组：status=1；优先取总部级（sid==spid），若无则兑底取全部（避免字段约定差异导致取空）
    List<Map<String, dynamic>> validGroups = groups
        .where((Map<String, dynamic> g) => _toInt(g['status']) == 1)
        .toList();
    if (spid.isNotEmpty) {
      final List<Map<String, dynamic>> hqGroups = validGroups
          .where((Map<String, dynamic> g) => (g['sid']?.toString() ?? '') == spid)
          .toList();
      if (hqGroups.isNotEmpty) validGroups = hqGroups;
    }
    // 组按 gisort 排序
    validGroups.sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
        _toInt(a['gisort']).compareTo(_toInt(b['gisort'])));

    // 有效做法：status=1 且未停用（stopflag=0）
    final List<Map<String, dynamic>> validInfos = infos
        .where((Map<String, dynamic> i) =>
            _toInt(i['status']) == 1 && _toInt(i['stopflag']) == 0)
        .toList();

    // 按组组装（对齐 smdcapp：按 groupid 分组，组内做法按 groupisort 排序）
    final List<DishCookGroup> result = <DishCookGroup>[];
    for (final Map<String, dynamic> g in validGroups) {
      final String groupid = g['groupid']?.toString() ?? '';
      final String groupSpid = g['spid']?.toString() ?? '';
      if (groupid.isEmpty) continue;
      final List<Map<String, dynamic>> matched = validInfos
          .where((Map<String, dynamic> i) =>
              (i['groupid']?.toString() ?? '') == groupid &&
              (groupSpid.isEmpty || (i['spid']?.toString() ?? '') == groupSpid))
          .toList()
        ..sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
            _toInt(a['groupisort']).compareTo(_toInt(b['groupisort'])));
      if (matched.isEmpty) continue;
      final int editqtyflag = _toInt(g['editqtyflag']);
      result.add(DishCookGroup(
        groupname: g['name']?.toString() ?? '',
        cooklist: matched
            .map((Map<String, dynamic> i) => DishCook(
                  cookname: i['name']?.toString() ?? '',
                  price: _toDouble(i['price']),
                  ptype: _toInt(i['ptype']),
                  editqtyflag: editqtyflag,
                  code: (i['code'] ?? i['cookcode'])?.toString() ?? '',
                  cupstickercode: i['cupstickercode']?.toString() ?? '',
                ))
            .toList(),
      ));
    }
    markCookWarnGroups(result);
    return result;
  }

  /// 获取出品档口列表（对齐 smdcapp DishesApi.getKitchenList(2)：opertype=2 出品打印配置）
  ///
  /// 返回档口列表（dishid + name），失败静默返回空列表（临时菜弹窗默认“不打印”兑底）
  static Future<List<KitchenItem>> fetchKitchenList() async {
    try {
      final Map<String, dynamic> resp = await requestForm(
        HttpApi.kitchenGetList,
        <String, dynamic>{
          'opertype': '2',
          'field': 'id',
          'type': 'asc',
          'page': '1',
          'pagesize': '200',
        },
        showError: false,
      );
      final dynamic data = resp['data'] ?? resp['Data'];
      if (data is Map<String, dynamic>) {
        final dynamic list = data['list'];
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map((Map<String, dynamic> e) => KitchenItem(
                    dishid: e['dishid']?.toString() ?? '',
                    name: e['name']?.toString() ?? '',
                  ))
              .toList();
        }
      }
      return <KitchenItem>[];
    } catch (_) {
      return <KitchenItem>[];
    }
  }

  /// 生成菜品条码（对齐 smdcapp DishesApi.getBarcode：value=分类ID，type=1）
  static Future<String> fetchBarcode(String typeid) async {
    final Map<String, dynamic> resp = await requestForm(
      HttpApi.productGetBarcode,
      <String, dynamic>{'value': typeid, 'type': '1'},
      showError: false,
    );
    return resp['data']?.toString() ?? '';
  }

  /// 保存临时菜菜品资料（对齐 smdcapp DishesApi.addProduct）
  static Future<Map<String, dynamic>> addTempProduct(
      Map<String, dynamic> params) {
    return requestForm(HttpApi.productAdd, params, showError: false);
  }

  /// 下单（对齐 smdcapp OrderModel.postTableInfo）
  ///
  /// 主设备模式：对齐 smdcapp DishesHttpUtilPC.postTableInfo
  ///   参数 tablemaster = PCMasterBean JSON（含 tableMaster + detailList）
  /// 云服务模式：对齐 smdcapp DishesHttpUtil.postTableInfo
  ///   参数 master/detail/printmaster/printtype/printalltype
  ///
  /// [master] 主单JSON字符串（云服务模式使用）
  /// [detail] 明细JSON数组字符串（云服务模式使用）
  /// [printType] 打印类型（-1不打印，3出品单，15客单等，逗号分隔）
  /// [printAllType] 1=需要打印 -1=不需要
  /// [masterDevice] 是否走主设备
  /// [pcMasterJson] 主设备模式下的 PCMasterBean 完整JSON（含 tableMaster + detailList）
  static Future<Map<String, dynamic>> placeOrder({
    required String master,
    required String detail,
    String printType = '-1',
    int printAllType = -1,
    bool masterDevice = false,
    String? pcMasterJson,
  }) async {
    final String url =
        masterDevice ? HttpApi.pcUpSaleMasterTmp : HttpApi.upSaleMasterTmp;

    final Map<String, dynamic> params;
    if (masterDevice) {
      // 对齐 smdcapp: App.pcAlive → map["tablemaster"] = Gson().toJson(pcMasterBean)
      params = <String, dynamic>{
        'tablemaster': pcMasterJson ?? master,
      };
    } else {
      // 对齐 smdcapp 云服务: map["master"], map["printmaster"], map["detail"],
      //   map["printtype"], map["printalltype"]
      String printmaster = '';
      try {
        final Map<String, dynamic> m =
            jsonDecode(master) as Map<String, dynamic>;
        final Map<String, dynamic> pm = <String, dynamic>{
          'lowamt': m['lowamt'] ?? 0,
          'serviceamt': m['serviceamt'] ?? 0,
          'amt': m['amt'] ?? 0,
          'dscamt': m['dscamt'] ?? 0,
          'roundamt': m['roundamt'] ?? 0,
          'payamt': m['amt'] ?? 0,
        };
        printmaster = jsonEncode(pm);
      } catch (_) {}
      params = <String, dynamic>{
        'master': master,
        'printmaster': printmaster,
        'detail': detail,
        'printtype': printType,
        'printalltype': '$printAllType',
      };
    }

    return requestForm(
      url,
      params,
      showError: true,
      masterDevice: masterDevice,
    );
  }

  /// 保存桌台未落单菜品（对齐 smdcapp OrderModel.saveProduct → /api/Table/SaveProduct）
  ///
  /// 仅主设备模式可用，将购物车商品保存到主设备临时数据中。
  /// [masterJson] 主单JSON字符串（含 detailList）
  static Future<Map<String, dynamic>> saveProduct({
    required String masterJson,
  }) async {
    return requestForm(
      HttpApi.pcSaveProduct,
      <String, dynamic>{'tablemaster': masterJson},
      showError: true,
      masterDevice: true,
    );
  }

  /// 查询会员列表（对齐 smdcapp SettleApi /YttSvr/app/vip/getList）
  ///
  /// [cond] 搜索条件（卡号/姓名/手机号）
  /// [vipid] 会员ID（对齐 smdcapp VipListRequest.vipid：独立查询参数，
  /// 不能塞进 cond，否则按 vipid 查询会返回空列表）
  /// 返回会员列表，失败时返回空列表
  static Future<List<VipMember>> fetchVipList(
    String cond, {
    String vipid = '',
  }) async {
    final Map<String, dynamic> params = <String, dynamic>{
      'cardstatus': '1',
      'cond': cond,
      'sids': '0',
      'spid': _currentSidSpid()[1],
      'sid': _currentSidSpid()[0],
      'page': '1',
      'pagesize': '20',
      if (vipid.isNotEmpty) 'vipid': vipid,
    };

    final Map<String, dynamic> resp = await requestForm(
      HttpApi.getVipList,
      params,
      showError: false,
    );

    final dynamic data = resp['data'] ?? resp['Data'];
    if (data is Map) {
      final dynamic list = data['list'];
      if (list is List) {
        return list
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) =>
                VipMember.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
    }
    return <VipMember>[];
  }

  /// 按 vipid 查询完整会员信息（含 prefetype/discount 等定价字段）
  ///
  /// 桌台 tmp 只存 vipid/vipname 基础信息，会员价计算前必须回查完整信息。
  static Future<VipMember?> fetchVipByVipid(String vipid) async {
    if (vipid.isEmpty) return null;
    final List<VipMember> list = await fetchVipList('', vipid: vipid);
    for (final VipMember m in list) {
      if (m.vipid == vipid) return m;
    }
    return list.isNotEmpty ? list.first : null;
  }

  /// 更新桌台会员信息（对齐 smdcapp OrderModel.updateMasterTmp）
  ///
  /// 录入会员后需同步更新桌台的 vip 信息到后端。
  /// 云服务：POST /YttSvr/app/sale/updateMasterTmp（表单参数）
  /// 主设备：POST /api/table/UpdateSaleMasterTmp（JSON body）
  static Future<Map<String, dynamic>> updateMasterTmpVip({
    required String saleid,
    required String tableid,
    required String tablecode,
    required String remark,
    required String personnum,
    required String serverid,
    required String servername,
    required String vipid,
    required String vipno,
    required String vipname,
    required String vipmobile,
    bool masterDevice = false,
    Map<String, dynamic>? tableJson,
    String? marketingid,
    String? marketingname,
  }) async {
    if (masterDevice) {
      // 主设备模式：对齐 smdcapp PCTableChangeVTO { masterTmpDto: tableInfo }
      final Map<String, dynamic> tmp = Map<String, dynamic>.from(
          tableJson?['tmp'] as Map<String, dynamic>? ?? <String, dynamic>{});
      // 对齐 smdcapp objectClone 逻辑：克隆 table 后同步更新 tmp 的
      // personnum/remark/serverid/servername 等字段（修改开台信息/服务员生效）
      final int? personNum = int.tryParse(personnum);
      if (personNum != null) {
        tmp['personnum'] = personNum;
      }
      tmp['remark'] = remark;
      tmp['serverid'] = serverid;
      tmp['servername'] = servername;
      // 营业员：改人数/绑会员/改服务员时同步回传，避免后台按"没传"把开台选的营业员清掉
      tmp['marketingid'] =
          marketingid ?? tmp['marketingid']?.toString() ?? '';
      tmp['marketingname'] =
          marketingname ?? tmp['marketingname']?.toString() ?? '';
      tmp['vipid'] = vipid;
      tmp['vipno'] = vipno;
      tmp['vipname'] = vipname;
      tmp['vipmobile'] = vipmobile;
      final Map<String, dynamic> masterDto =
          Map<String, dynamic>.from(tableJson ?? <String, dynamic>{});
      masterDto['tmp'] = tmp;
      final Map<String, dynamic> vto = <String, dynamic>{
        'masterTmpDto': masterDto,
      };
      return requestForm(
        HttpApi.pcUpdateMasterTmp,
        <String, dynamic>{'data': jsonEncode(vto)},
        showError: true,
        masterDevice: true,
      );
    } else {
      // 云服务模式：对齐 smdcapp TableApi.updateMasterTmp
      // 必须带 tablename/unitableid/printtype，否则服务端更新整单备注不生效（R43）
      final Map<String, dynamic> tmp =
          tableJson?['tmp'] as Map<String, dynamic>? ?? <String, dynamic>{};
      final Map<String, dynamic> params = <String, dynamic>{
        'saleid': saleid,
        'tableid': tableid,
        'tablecode': tablecode,
        'tablename': tableJson?['name']?.toString() ?? '',
        'unitableid': tmp['unitableid']?.toString() ?? '',
        'remark': remark,
        'personnum': personnum,
        'serverid': serverid,
        'servername': servername,
        'marketingid': marketingid ?? tmp['marketingid']?.toString() ?? '',
        'marketingname':
            marketingname ?? tmp['marketingname']?.toString() ?? '',
        'vipid': vipid,
        'vipno': vipno,
        'vipname': vipname,
        'vipmobile': vipmobile,
        'printtype': '-1',
        'ywtype': '2',
      };
      return requestForm(
        HttpApi.updateMasterTmp,
        params,
        showError: true,
      );
    }
  }

  /// tabledown 表下载（对齐 smdcapp TableApi.downloadTableData）
  /// 返回指定表的行列表；失败时返回空列表（不阻断主流程）。
  static Future<List<Map<String, dynamic>>> _tabledown(String tablename) async {
    try {
      final Map<String, dynamic> resp = await requestForm(
        HttpApi.tabledown,
        <String, dynamic>{
          'tablename': tablename,
          'page': '1',
          'pagesize': '5000',
        },
        showError: false,
      );
      final dynamic data = resp['data'] ?? resp['Data'];
      if (data is List) {
        return data
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) => e.cast<String, dynamic>())
            .toList();
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  /// 获取沽清列表（对齐 smdcapp DishesApi.findWarnList / getProductWarnListPC）
  ///
  /// 返回沽清商品列表，每项含 productid, productname, warnqty 等字段。
  static Future<List<Map<String, dynamic>>> fetchWarnList() async {
    try {
      final bool useMaster = ConnectionManager.pcAlive;
      final Map<String, dynamic> resp;
      if (useMaster) {
        // 主设备要求筛选条件放在 warnfind JSON 中，不能直接传分页字段。
        final Map<String, dynamic> warnfind = <String, dynamic>{
          'productid': '',
          'specid': '',
          'page': '1',
          'pagesize': '5000',
          'status': '1',
          'createtime': '',
          'updatetime': '',
          'opertime': '',
          'spid': int.tryParse(UserHelper.getSpidStr()) ?? 0,
          'sid': int.tryParse(UserHelper.getSidStr()) ?? 0,
        };
        resp = await requestForm(
          HttpApi.pcGetProductWarnList,
          <String, dynamic>{'warnfind': jsonEncode(warnfind)},
          masterDevice: true,
          showError: false,
        );
      } else {
        resp = await requestForm(
          HttpApi.findWarnList,
          <String, dynamic>{'page': '1', 'pagesize': '1000'},
          showError: false,
        );
      }
      final dynamic data = resp['data'] ?? resp['Data'];
      if (data is Map<String, dynamic>) {
        final dynamic list = data['list'];
        if (list is List) {
          return list.whereType<Map<String, dynamic>>().toList();
        }
      } else if (data is List) {
        return data.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  /// 下单后回写沽清数量（对齐 smdcapp OrderProcessor.updateQtywarnPro）
  ///
  /// [warnProducts] 本批新下单明细，每项 productid/productname/qty，规格商品带 specid。
  /// [guQingData] 下单前拉取的沽清列表，主设备模式据此合并 saleqty/leftqty 后整行回写。
  /// 失败不影响下单结果（对齐 smdcapp 异步静默处理）。
  static Future<void> updateQtyWarnAfterOrder({
    required List<Map<String, dynamic>> warnProducts,
    required List<Map<String, dynamic>> guQingData,
  }) async {
    if (warnProducts.isEmpty) {
      return;
    }
    try {
      if (ConnectionManager.pcAlive) {
        if (guQingData.isEmpty) {
          return;
        }
        final Map<String, Map<String, dynamic>> guQingMap = <String, Map<String, dynamic>>{
          for (final Map<String, dynamic> g in guQingData)
            '${g['productid']}_${g['specid'] ?? ''}': g,
        };
        final List<Map<String, dynamic>> updateList = <Map<String, dynamic>>[];
        for (final Map<String, dynamic> w in warnProducts) {
          final Map<String, dynamic>? g = guQingMap['${w['productid']}_${w['specid'] ?? ''}'];
          if (g == null) {
            continue;
          }
          final double qty = _toDouble(w['qty']);
          updateList.add(<String, dynamic>{
            'spid': int.tryParse(UserHelper.getSpidStr()) ?? 0,
            'sid': int.tryParse(UserHelper.getSidStr()) ?? 0,
            'warnqty': _toDouble(g['warnqty']),
            'productid': g['productid']?.toString() ?? '',
            'specid': g['specid']?.toString() ?? '',
            'onlyid': g['onlyid']?.toString() ?? '',
            'id': _toInt(g['id']),
            'status': 1,
            'saleqty': _toDouble(g['saleqty']) + qty,
            'leftqty': _toDouble(g['leftqty']) - qty,
          });
        }
        if (updateList.isEmpty) {
          return;
        }
        await requestForm(
          HttpApi.pcReplaceProductWarnList,
          <String, dynamic>{'productwarnlist': jsonEncode(updateList)},
          masterDevice: true,
          showError: false,
        );
      } else {
        await requestForm(
          HttpApi.updateQtyWarnPro,
          <String, dynamic>{'warnproducts': jsonEncode(warnProducts)},
          showError: false,
        );
      }
    } catch (_) {}
  }

  /// 做法沽清编码缓存（对齐 smdcapp CartGoodsModel.cookWarnList）
  static Set<String>? _cookWarnCodes;

  /// 获取做法沽清列表并缓存编码集合（对齐 smdcapp DishesModel.getCookWarnList）
  ///
  /// 云服务：POST /YttSvr/app/warn/findCookWarnList（is_page=2、page=1、pagesize=5000）
  /// 主设备：POST /api/cookwarn/GetCookWarnList（筛选条件放 warnfind JSON）
  /// 失败时保留旧缓存（对齐 smdcapp：接口异常不清空已有沽清数据）。
  static Future<void> refreshCookWarnCodes() async {
    try {
      final Map<String, dynamic> resp;
      if (ConnectionManager.pcAlive) {
        final Map<String, dynamic> warnfind = <String, dynamic>{
          'productid': '',
          'specid': '',
          'page': '1',
          'pagesize': '5000',
          'status': '1',
          'createtime': '',
          'updatetime': '',
          'opertime': '',
          'spid': int.tryParse(UserHelper.getSpidStr()) ?? 0,
          'sid': int.tryParse(UserHelper.getSidStr()) ?? 0,
        };
        resp = await requestForm(
          HttpApi.pcGetCookWarnList,
          <String, dynamic>{'warnfind': jsonEncode(warnfind)},
          masterDevice: true,
          showError: false,
        );
      } else {
        resp = await requestForm(
          HttpApi.findCookWarnList,
          <String, dynamic>{'is_page': '2', 'page': '1', 'pagesize': '5000'},
          showError: false,
        );
      }
      final dynamic data = resp['data'] ?? resp['Data'];
      final List<dynamic> list;
      if (data is Map<String, dynamic> && data['list'] is List) {
        list = data['list'] as List<dynamic>;
      } else if (data is List) {
        list = data;
      } else {
        list = <dynamic>[];
      }
      _cookWarnCodes = list
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> e) => e['cookcode']?.toString() ?? '')
          .where((String code) => code.isNotEmpty)
          .toSet();
    } catch (_) {
      // 失败保留旧缓存，下次弹窗打开时重试
    }
  }

  /// 应用做法沽清标记（对齐 smdcapp CartGoodsModel.setCookWarn）
  ///
  /// 私有做法与全局做法均按 cookcode 命中沽清列表记为售罄（sellclearflag=1）。
  static void markCookWarn(DishSpecData data) {
    markCookWarnGroups(data.cookdata);
    markCookWarnGroups(data.publiccook);
  }

  /// 按做法沽清编码集合标记做法分组（对齐 smdcapp setCookWarn 的 updateCookList）
  static void markCookWarnGroups(List<DishCookGroup> groups) {
    final Set<String>? codes = _cookWarnCodes;
    if (codes == null) return;
    for (final DishCookGroup g in groups) {
      for (final DishCook c in g.cooklist) {
        c.sellclearflag = codes.contains(c.code) ? 1 : 0;
      }
    }
  }

  /// 从本地缓存获取必点菜列表（对齐 smdcapp ProductHelper.getMustProduct +
  /// MustMasterDao.queryAreaZC/queryAreaZCALL）
  ///
  /// 数据源为 tabledown 本地表：t_must_master（主表）、t_must_tablearea（区域关联）、
  /// t_must_product（方案商品）、t_bi_product / t_bi_product_spec（商品明细）。
  /// [areaid] 为空表示快餐模式无区域，查询全部（对齐 queryAreaZCALL）。
  static Future<List<Map<String, dynamic>>> fetchMustDishesFromLocal({
    String areaid = '',
  }) async {
    try {
      final List<Map<String, dynamic>> masters =
          await TableDownloadManager.readTableData('t_must_master');
      if (masters.isEmpty) {
        return <Map<String, dynamic>>[];
      }
      final List<Map<String, dynamic>> areas =
          await TableDownloadManager.readTableData('t_must_tablearea');
      final List<Map<String, dynamic>> mustProducts =
          await TableDownloadManager.readTableData('t_must_product');
      final List<Map<String, dynamic>> products =
          await TableDownloadManager.readTableData('t_bi_product');
      final List<Map<String, dynamic>> productSpecs =
          await TableDownloadManager.readTableData('t_bi_product_spec');

      // 当前门店 sid/spid（对齐 smdcapp SpUtils.getSID/getSPID）
      final List<String> sidSpid = _currentSidSpid();
      final String sid = sidSpid[0];
      final String spid = sidSpid[1];
      final int storemodel = StoreModeUtils.getCurrentStoreModel();

      // 区域索引：billid → areaid 列表（对齐 t_must_tablearea 关联）
      final Map<String, List<String>> billAreaMap = <String, List<String>>{};
      for (final Map<String, dynamic> a in areas) {
        final String billid = a['billid']?.toString() ?? '';
        final String aid = a['areaid']?.toString() ?? '';
        if (billid.isEmpty) continue;
        billAreaMap.putIfAbsent(billid, () => <String>[]).add(aid);
      }

      // 商品索引：productid → 商品行（对齐 ProductDao.queryByProductId）
      final Map<String, Map<String, dynamic>> productMap =
          <String, Map<String, dynamic>>{};
      for (final Map<String, dynamic> p in products) {
        final String pid = p['productid']?.toString() ?? '';
        if (pid.isNotEmpty) {
          productMap[pid] = p;
        }
      }

      final DateTime now = DateTime.now();
      final String today = _formatDay(now);
      final int nowMinutes = now.hour * 60 + now.minute;

      final List<Map<String, dynamic>> result = <Map<String, dynamic>>[];
      for (final Map<String, dynamic> m in masters) {
        // 门店过滤（对齐 queryAreaZC a.spid = :spid AND a.sid = :sid）
        if ((m['sid']?.toString() ?? '') != sid ||
            (m['spid']?.toString() ?? '') != spid) {
          continue;
        }
        // 模式开关：正餐 appflag=1 / 快餐 appflag1=1（对齐 getMustProduct filter）；
        // 无区域（快餐 queryAreaZCALL）时 appflag=1 或 appflag1=1 均有效
        final bool appOk = areaid.isEmpty
            ? (_toInt(m['appflag']) == 1 || _toInt(m['appflag1']) == 1)
            : (storemodel == StoreModeUtils.storeModelFast
                ? _toInt(m['appflag1']) == 1
                : _toInt(m['appflag']) == 1);
        if (!appOk) continue;
        if (_toInt(m['stopflag']) != 0) continue;
        if (_toInt(m['status']) != 1) continue;
        // 日期有效性（对齐 MustMasterDao.queryAreaZC）：dateflag=0 长期有效，
        // dateflag=1 需落在 startdate~enddate 区间内（日期为空视为无边界）。
        // 注意不能整体跳过 dateflag=0：后台默认长期有效的方案 dateflag 即为 0。
        if (_toInt(m['dateflag']) == 1) {
          final String start = _datePart(m['startdate']);
          final String end = _datePart(m['enddate']);
          if (start.isNotEmpty && today.compareTo(start) < 0) continue;
          if (end.isNotEmpty && today.compareTo(end) > 0) continue;
        }
        // 区域匹配（对齐 queryAreaZC：b.areaid = :areaid or b.areaid IS NULL）
        if (areaid.isNotEmpty) {
          final List<String>? areaIds =
              billAreaMap[m['billid']?.toString() ?? ''];
          if (areaIds != null &&
              areaIds.isNotEmpty &&
              !areaIds.contains(areaid)) {
            continue;
          }
        }
        // 时段校验：timeperiod1/2/3 依次判定，任一命中即有效（对齐 getMustProduct）
        if (!_isMustTimePeriodValid(m, nowMinutes)) continue;

        // 查询方案商品（对齐 MustProductDao.queryByBillid）并组装商品明细
        final String billid = m['billid']?.toString() ?? '';
        final List<Map<String, dynamic>> infoList = <Map<String, dynamic>>[];
        for (final Map<String, dynamic> mp in mustProducts) {
          if ((mp['billid']?.toString() ?? '') != billid) continue;
          final String pid = mp['productid']?.toString() ?? '';
          final Map<String, dynamic>? p = productMap[pid];
          // 商品不存在则跳过（对齐 smdcapp queryByProductId?.let）
          if (p == null) continue;
          final String specid = mp['specid']?.toString() ?? '';
          double sellprice = _toDouble(p['sellprice']);
          // 指定规格时用规格价覆盖（对齐 productSpecDao.queryBySpecid → p.sellprice）
          if (specid.isNotEmpty) {
            for (final Map<String, dynamic> ps in productSpecs) {
              if ((ps['productid']?.toString() ?? '') == pid &&
                  (ps['specid']?.toString() ?? '') == specid) {
                sellprice = _toDouble(ps['sellprice']);
                break;
              }
            }
          }
          double mustQty = _toDouble(mp['mustqty']);
          if (mustQty <= 0) mustQty = _toDouble(mp['mustnum']);
          if (mustQty <= 0) mustQty = _toDouble(mp['qty']);
          infoList.add(<String, dynamic>{
            'productid': pid,
            'name': p['name']?.toString() ?? '',
            'sellprice': sellprice,
            'specid': specid,
            'specname': mp['specname']?.toString() ?? '',
            'combflag': _toInt(p['combflag']),
            // 必点菜配置数量（对齐 smdcapp MustProduct.mustqty → MustBean.mustproductlist.mustqty）
            'mustqty': mustQty > 0 ? mustQty : 1.0,
          });
        }
        result.add(<String, dynamic>{
          'mustrule': _toInt(m['mustrule']),
          'musttype': _toInt(m['musttype']),
          'name': m['name']?.toString() ?? '',
          'billid': billid,
          'checkflag': _toInt(m['checkflag']),
          'outcheckflag': _toInt(m['outcheckflag']),
          'mustproductlist': infoList,
        });
      }
      return result;
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  /// 必点菜时段校验（对齐 smdcapp getMustProduct timeperiod1/2/3 链式判定）
  ///
  /// 时段1在当前有效(stopflag=0)时判定；时段2/3 仅在前一时段未命中(stopflag=1)时判定，
  /// 即多个时段为"或"关系：命中任一时段即有效。
  static bool _isMustTimePeriodValid(Map<String, dynamic> m, int nowMinutes) {
    int stopflag = 0;
    final List<String> keys = <String>['timeperiod1', 'timeperiod2', 'timeperiod3'];
    for (int i = 0; i < keys.length; i++) {
      final String period = m[keys[i]]?.toString() ?? '';
      if (period.isEmpty) continue;
      final bool shouldEval = (i == 0 && stopflag == 0) || (i > 0 && stopflag == 1);
      if (!shouldEval) continue;
      final List<String> range = period.split('-');
      if (range.length != 2) continue;
      final int? start = _parseHHmm(range[0]);
      final int? end = _parseHHmm(range[1]);
      if (start == null || end == null) continue;
      // 对齐 TimeUtils.timeIsInRound：命中时段 stopflag=0，否则置 1 继续看下一时段
      stopflag = (nowMinutes >= start && nowMinutes <= end) ? 0 : 1;
    }
    return stopflag == 0;
  }

  /// 当前门店 sid/spid（对齐 smdcapp SpUtils.getSID/getSPID，取自登录保存的 store）
  static List<String> _currentSidSpid() =>
      <String>[UserHelper.getSidStr(), UserHelper.getSpidStr()];

  /// 获取桌台保存的未落单菜品（对齐 smdcapp DishesHttpUtilPC.getSaveProductList）
  ///
  /// 仅主设备模式：POST /api/Table/GetSaveProductList
  /// 参数：tablemaster = MasterBean JSON（getMasterBeanPC 结构，含 tmp），unionFlag = "0"
  /// 返回 Data.detailList（DetailListBean 数组），失败静默返回空列表
  static Future<List<Map<String, dynamic>>> fetchSaveProductList({
    required String masterJson,
  }) async {
    try {
      final Map<String, dynamic> resp = await requestForm(
        HttpApi.pcGetSaveProductList,
        <String, dynamic>{
          'tablemaster': masterJson,
          'unionFlag': '0',
        },
        showError: false,
        masterDevice: true,
      );
      final dynamic data = resp['Data'] ?? resp['data'];
      if (data is Map<String, dynamic>) {
        final dynamic list = data['detailList'];
        if (list is List) {
          return list.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  /// 获取桌台已下单明细（对齐 smdcapp OrderModel.getTableInfo → placedOrderBean.detailList）
  ///
  /// 主设备模式：POST /api/table/GetTableDetailList（tablemaster = {tmp} JSON）
  /// 云服务模式：POST /YttSvr/app/sale/getSaleTmpDetail（saleid，为空表示未下过单）
  /// 返回 detailList 原始行（已下单明细），失败静默返回空列表
  static Future<List<Map<String, dynamic>>> fetchPlacedDetails({
    Map<String, dynamic>? tableJson,
    String saleid = '',
  }) async {
    try {
      final Map<String, dynamic> tmp =
          tableJson?['tmp'] as Map<String, dynamic>? ?? <String, dynamic>{};
      Map<String, dynamic> resp;
      if (ConnectionManager.pcAlive) {
        resp = await requestForm(
          HttpApi.pcGetTableDetailList,
          <String, dynamic>{
            'tablemaster': jsonEncode(<String, dynamic>{'tmp': tmp}),
          },
          masterDevice: true,
          showError: false,
        );
      } else {
        final String strTmpSaleid = tmp['saleid']?.toString() ?? '';
        final String sid = strTmpSaleid.isNotEmpty ? strTmpSaleid : saleid;
        if (sid.isEmpty) return <Map<String, dynamic>>[];
        resp = await requestForm(
          HttpApi.getSaleTmpDetail,
          <String, dynamic>{'saleid': sid},
          showError: false,
        );
      }
      final dynamic data = resp['Data'] ?? resp['data'];
      if (data is Map<String, dynamic>) {
        final dynamic list = data['detailList'];
        if (list is List) {
          return list.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }
}

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}

double _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}
