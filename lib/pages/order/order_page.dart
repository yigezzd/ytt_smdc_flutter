import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_deer/components/confirm_dialog.dart';
import 'package:flutter_deer/components/cut_model_sheet.dart';
import 'package:flutter_deer/components/dish_operation_dialogs.dart';
import 'package:flutter_deer/components/dishes_more_sheet.dart';
import 'package:flutter_deer/components/spec_cook_sheet.dart';
import 'package:flutter_deer/components/temporary_dish_sheet.dart';
import 'package:flutter_deer/components/verify_dishes_sheet.dart';
import 'package:flutter_deer/db/dao/table_type_dao.dart';
import 'package:flutter_deer/db/entity/table_type_entity.dart';
import 'package:flutter_deer/net/connection_manager.dart';
import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:flutter_deer/net/table_event_bus.dart';
import 'package:flutter_deer/pages/order/must_check_utils.dart';
import 'package:flutter_deer/pages/order/nth_discount_manager.dart';
import 'package:flutter_deer/pages/order/order_models.dart';
import 'package:flutter_deer/pages/order/order_repository.dart';
import 'package:flutter_deer/pages/order/promotion_manager.dart';
import 'package:flutter_deer/pages/order/stock_check.dart';
import 'package:flutter_deer/pages/order/widgets/cart_panel_sheet.dart';
import 'package:flutter_deer/pages/order/widgets/must_select_sheet.dart';
import 'package:flutter_deer/pages/order/widgets/set_meal_sheet.dart';
import 'package:flutter_deer/pages/order/widgets/time_price_sheet.dart';
import 'package:flutter_deer/routers/fluro_navigator.dart';
import 'package:flutter_deer/routers/routers.dart';
import 'package:flutter_deer/setting/setting_router.dart';
import 'package:flutter_deer/util/device_utils.dart';
import 'package:flutter_deer/util/member_price_utils.dart';
import 'package:flutter_deer/util/params_sp_utils.dart';
import 'package:flutter_deer/util/permission_utils.dart';
import 'package:flutter_deer/util/store_mode_utils.dart';
import 'package:flutter_deer/util/table_concurrency_guard.dart';
import 'package:flutter_deer/util/theme_utils.dart';
import 'package:flutter_deer/util/toast_utils.dart';
import 'package:flutter_deer/util/user_helper.dart';
import 'package:flutter_deer/widgets/barcode_scanner_page.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sp_util/sp_util.dart';

/// 品牌红
const Color _kBrandRed = Color(0xFFE63F31);

/// 商品图片 OSS 前缀（对齐 smdcapp NetHelpUtils.imgAddress）
const String _kImgAddress = 'http://byyoupic.oss-cn-shenzhen.aliyuncs.com/';

/// 商品卡片高度（估算，用于滚动联动计算）
const double _kProductHeight = 100.0;

/// 分类 header 高度
const double _kHeaderHeight = 40.0;

/// 二级分类标题高度
const double _kSubHeaderHeight = 30.0;

/// 顶部二级分类栏高度
const double _kSubCategoryBarHeight = 42.0;

/// 推荐菜虚拟分类 ID（对齐 smdcapp ProductHelper.getDisType，非后台分类数据）
const String _kRecommendTypeId = '000000';

/// 底部购物车栏内容高度（不含 SafeArea，供列表底部预留）
const double _kCartBarHeight = 58.0;

/// 二级分类分组（typeId 为一级分类 typeid 时表示“全部”）
class _SubCategoryGroup {
  const _SubCategoryGroup({
    required this.typeId,
    required this.name,
    required this.count,
    required this.startIndex,
    required this.headerOffset,
  });

  final String typeId;
  final String name;
  final int count;

  /// 在所属一级分类商品列表中的起始下标
  final int startIndex;

  /// 分组标题（“全部”为一级分类标题）在列表中的偏移量
  final double headerOffset;
}

/// 商品实时快照（加购前校验停用/改价，2 秒内复用同一分类结果）
class _RealtimeProductSnapshot {
  _RealtimeProductSnapshot(this.at, this.products);

  final DateTime at;
  final Map<String, DishProduct> products;
}

/// 点菜页（对齐 smdcapp 正餐点餐界面）
///
/// 功能：
/// 1. 顶部展示桌台信息（桌台号 + 人数）
/// 2. 左侧分类侧边栏 + 右侧商品列表
/// 3. 一次性加载全部商品，滚动商品列表联动左侧分类高亮
/// 4. 点击左侧分类，右侧滚动到对应分类区域
class OrderPage extends StatefulWidget {
  const OrderPage({
    super.key,
    this.tableId = '',
    this.tableName = 'A01',
    this.tableCode = '',
    this.persons = 5,
    this.serverId = '',
    this.serverName = '',
    this.remark = '',
    this.saleid = '',
    this.tableJson,
    this.fastMode = false,
    this.lockAcquired = false,
  });

  final String tableId;
  final String tableName;
  final String tableCode;
  final int persons;
  final String serverId;
  final String serverName;
  final String remark;
  final String saleid;

  /// 完整桌台对象 JSON（用于 PC 模式修改开台信息接口，对齐 smdcapp objectClone 逻辑）
  final Map<String, dynamic>? tableJson;

  /// 是否快餐模式（对齐 smdcapp DishesHomeAct2 快餐点餐：无桌台、标题“快餐点餐”、显示模式切换图标）
  final bool fastMode;

  /// 进入本页前是否刚由本机完成锁台（待下单桌台“开始点菜”流程）
  ///
  /// 为 true 时不再重复查锁，避免刚写入的锁状态尚未同步导致误判为他人锁；
  /// 退出时由本页负责解锁。
  final bool lockAcquired;

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> with TickerProviderStateMixin {
  /// 分类列表
  List<DishCategory> _categories = <DishCategory>[];

  /// 按分类分组后的商品 Map（key=typeid）
  Map<String, List<DishProduct>> _groupedProducts = <String, List<DishProduct>>{};

  /// 当前高亮的分类下标（ValueNotifier 分离重建，滚动联动时仅重建侧边栏）
  final ValueNotifier<int> _activeCategoryIndex = ValueNotifier<int>(0);

  /// 可变的开台信息（修改开台信息后更新，对齐 smdcapp DishesHomeAct2.showChangeTablePop 回调更新逻辑）
  late int _persons;
  late String _serverId;
  late String _serverName;
  late String _remark;

  /// 是否正在加载
  bool _loading = true;

  /// 加载错误信息
  String? _errorMsg;

  /// 购物车
  final List<CartItem> _cartItems = <CartItem>[];

  /// 桌台绑定会员（用于会员价计算，R11/R26/R49）
  VipMember? _member;

  /// 商品数量缓存 Map（productid → 数量），O(1) 查询代替 O(n) 遍历
  final Map<String, double> _productCountMap = <String, double>{};

  /// 商品所属分类反查 Map（productid → typeid），用于分类角标统计
  final Map<String, String> _productTypeIdMap = <String, String>{};

  /// 商品所属二级分类 Map（productid → 二级 typeid，无二级时等于一级 typeid）
  final Map<String, String> _productSubTypeIdMap = <String, String>{};

  /// 一级分类 → 可见二级分类（对齐 smdcapp ProductType.children）
  final Map<String, List<DishCategory>> _subCategories = <String, List<DishCategory>>{};

  /// 一级分类 → 二级分组（首项为“全部”），用于顶部标签与滚动定位
  final Map<String, List<_SubCategoryGroup>> _subGroups = <String, List<_SubCategoryGroup>>{};

  /// 顶部二级分类栏当前选中的 typeid（等于一级 typeid 表示“全部”）
  final ValueNotifier<String?> _activeSubTypeId = ValueNotifier<String?>(null);

  /// 分类购物车数量 Map（typeid → 数量），用于左侧分类角标
  final Map<String, double> _categoryCountMap = <String, double>{};

  late AnimationController _cartBadgeController;

  /// 右侧列表 ScrollController
  final ScrollController _listScrollController = ScrollController();

  /// 左侧分类 ScrollController
  final ScrollController _categoryScrollController = ScrollController();

  /// 是否正在程序化滚动（防止联动死循环）
  bool _isProgrammaticScroll = false;

  /// 每个分类区块的起始偏移量（用于滚动联动计算）
  final List<double> _sectionOffsets = <double>[];

  /// 滚动节流：上次处理时间戳
  int _lastScrollProcessTime = 0;

  /// 商品回调缓存（避免每次 build 重建闭包）
  final Map<String, VoidCallback> _addCallbacks = <String, VoidCallback>{};
  final Map<String, VoidCallback> _removeCallbacks = <String, VoidCallback>{};

  /// 搜索控制器
  final TextEditingController _searchController = TextEditingController();

  /// 搜索关键词
  String _searchKeyword = '';

  /// 沽清剩余基数（对齐 smdcapp GuQingBean：leftqty = warnqty - saleqty，productid → 剩余）
  final Map<String, double> _guQingLeftMap = <String, double>{};

  /// 已下单有效数量（productid → 份数，对齐 smdcapp OrderModel.checkMaxqty 的
  /// placedOrderBean 统计口径：同商品且非套餐子行、排除退菜，数量扣除退菜数 subqty）
  final Map<String, double> _placedQtyMap = <String, double>{};
  final List<Map<String, dynamic>> _placedRawRows = <Map<String, dynamic>>[];

  /// 必点菜规则缓存（对齐 smdcapp mustBean，修改人数后 checkMust 复用）
  List<Map<String, dynamic>> _mustGroups = <Map<String, dynamic>>[];

  /// 商品实时快照（R4/R6：按分类缓存最新商品状态与价格，2 秒内复用）
  final Map<String, _RealtimeProductSnapshot> _realtimeSnapshots =
      <String, _RealtimeProductSnapshot>{};

  /// 沽清实时快照时间（R5）
  DateTime? _warnSnapshotAt;

  /// 分类商品快照刷新中的任务（同分类并发复用，避免连点加号重复拉全量菜品）
  final Map<String, Future<void>> _productRefreshTasks = <String, Future<void>>{};

  /// 锁台事件订阅（R2）
  StreamSubscription<Map<String, dynamic>>? _lockSubscription;

  /// 本机是否持有该桌台的锁（仅持有方退出时解锁，避免误放他人锁）
  bool _lockAcquired = false;

  /// 页面是否已销毁（锁台请求跨过退出时机时兜底释放）
  bool _disposed = false;

  /// 去下单库存校验中（防重复点击弹出多个弹窗）
  bool _checkingStock = false;

  String get _currentSaleid {
    final String tmpSaleid = widget.tableJson?['tmp']?['saleid']?.toString() ?? '';
    return tmpSaleid.isNotEmpty ? tmpSaleid : widget.saleid;
  }

  @override
  void initState() {
    super.initState();
    _persons = widget.persons;
    _serverId = widget.serverId;
    _serverName = widget.serverName;
    _remark = widget.remark;
    _cartBadgeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _listScrollController.addListener(_onListScroll);
    // R30：无点菜权限不允许进入点菜页
    if (!PermissionUtils.check(PermissionUtils.appDishes, '点菜')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }
    _autoLockTable();
    _lockSubscription = TableConcurrencyGuard.listenLockEvent(
      context: context,
      saleid: _currentSaleid,
      tableName: widget.tableName,
      onExit: _onLockedByOtherExit,
    );
    _loadData();
  }

  @override
  void dispose() {
    _disposed = true;
    _lockSubscription?.cancel();
    _releaseTableLock();
    _listScrollController.removeListener(_onListScroll);
    _listScrollController.dispose();
    _categoryScrollController.dispose();
    _cartBadgeController.dispose();
    _activeCategoryIndex.dispose();
    _activeSubTypeId.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// 进入点菜页自动锁台（对齐 smdcapp DishesHomeAct2：tmp.lockflag==0 时 postTableLock(1)）
  ///
  /// 锁台前先查最新锁状态：已被其他设备/员工锁定时提示并返回桌台，不能直接覆盖；
  /// 查询失败同样阻断，避免后进入方静默进入。
  Future<void> _autoLockTable() async {
    if (widget.fastMode || widget.tableId.isEmpty) return;
    if (!TableConcurrencyGuard.lockEnabled) return;
    final dynamic tmp = widget.tableJson?['tmp'];
    final String areaid = widget.tableJson?['areaid']?.toString() ?? '';

    if (widget.lockAcquired) {
      // 上一页刚按本机身份锁台，直接视为已持有，退出时释放
      _lockAcquired = true;
      if (tmp is Map) tmp['lockflag'] = 1;
      return;
    }

    TableLockState state;
    try {
      state = await TableConcurrencyGuard.fetchLockState(
        widget.tableId,
        areaid: areaid,
      );
    } catch (_) {
      if (!mounted) return;
      await ConfirmDialog.show(
        context,
        content: '获取桌台状态失败，请返回桌台重试',
        singleButton: true,
      );
      if (mounted) {
        Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
      }
      return;
    }
    if (!mounted) return;

    if (state.locked) {
      if (TableConcurrencyGuard.isLockedBySelf(state)) {
        // 锁由本机其他页面持有（如订单详情加菜），本页不重复加锁，也不在退出时解锁
        if (tmp is Map) tmp['lockflag'] = 1;
        return;
      }
      await ConfirmDialog.show(
        context,
        content: '${TableConcurrencyGuard.lockConflictMessage(state)}，请刷新桌台后重试',
        singleButton: true,
      );
      if (mounted) {
        Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
      }
      TableEventBus.fireTableChanged();
      return;
    }

    final bool ok = await TableConcurrencyGuard.postTableLock(
      tableId: widget.tableId,
      lock: true,
      tableJson: widget.tableJson,
      tableName: widget.tableName,
      autoflag: 1,
    );
    if (!ok) return;
    _lockAcquired = true;
    if (_disposed) {
      // 请求返回前页面已退出，立即释放，避免残留锁
      _releaseTableLock();
      return;
    }
    if (!mounted) return;
    if (tmp is Map) tmp['lockflag'] = 1;
    TableEventBus.fireTableChanged();
  }

  /// 退出点菜页自动解锁（对齐 smdcapp finishView：postTableLock(0)）
  void _releaseTableLock() {
    if (!_lockAcquired) return;
    if (widget.fastMode || widget.tableId.isEmpty) return;
    if (!TableConcurrencyGuard.lockEnabled) return;
    _lockAcquired = false;
    TableConcurrencyGuard.postTableLock(
      tableId: widget.tableId,
      lock: false,
      tableJson: widget.tableJson,
      tableName: widget.tableName,
      autoflag: 1,
    );
  }

  void _onLockedByOtherExit() {
    // 已被其他设备接管/解锁，不能再按本机身份解锁，否则会误放对方的锁
    _lockAcquired = false;
    if (!mounted) return;
    Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
    TableEventBus.fireTableChanged();
  }

  // ==================== 数据加载 ====================

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });

    try {
      // 基础促销（分类折扣/菜品折扣/特价菜）来自本地促销表，需与菜品同步加载
      await PromotionManager.instance.init();
      // 并行加载分类、商品和沽清数据（对齐 smdcapp：菜品接口固定走云服务，不走主设备）
      final results = await Future.wait(<Future<dynamic>>[
        OrderRepository.fetchCategories(),
        OrderRepository.fetchAllProducts(),
        OrderRepository.fetchWarnList(),
        // 做法沽清（对齐 smdcapp getDataProductWarnList：商品沽清与做法沽清同时拉取）
        OrderRepository.refreshCookWarnCodes(),
      ]);

      final List<DishCategory> categories = results[0] as List<DishCategory>;
      final List<DishProduct> products = results[1] as List<DishProduct>;
      final List<Map<String, dynamic>> warnList = results[2] as List<Map<String, dynamic>>;

      // 解析沽清数据（对齐 smdcapp DishesModel.getProductWarnList：leftqty = warnqty - saleqty）
      _guQingLeftMap.clear();
      for (final Map<String, dynamic> w in warnList) {
        final String pid = w['productid']?.toString() ?? '';
        if (pid.isEmpty) continue;
        final double warnqty = double.tryParse(w['warnqty']?.toString() ?? '0') ?? 0;
        final double saleqty = double.tryParse(w['saleqty']?.toString() ?? '0') ?? 0;
        _guQingLeftMap[pid] = warnqty - saleqty;
      }

      // 二级分类向上归并到一级（对齐 smdcapp：点菜页左栏只展示一级分类，
      // 挂在二级分类下的菜品需归并到其父分类，否则整批菜品不显示）
      final Map<String, String> categoryParentMap = await OrderRepository.fetchCategoryParentMap();

      // 可见二级分类树：用于顶部二级分类栏、列表分组与滚动定位
      final Map<String, String> childParentMap = <String, String>{};
      final Map<String, int> childOrderMap = <String, int>{};
      _subCategories.clear();
      for (final DishCategory parent in categories) {
        if (parent.children.isEmpty) continue;
        _subCategories[parent.typeid] = parent.children;
        for (int i = 0; i < parent.children.length; i++) {
          final DishCategory child = parent.children[i];
          childParentMap[child.typeid] = parent.typeid;
          childOrderMap[child.typeid] = i + 1;
        }
      }

      // 按一级 typeid 分组，同时记录每个商品所属二级分类
      _productTypeIdMap.clear();
      _productSubTypeIdMap.clear();
      final Map<String, List<DishProduct>> grouped = <String, List<DishProduct>>{};
      for (final DishProduct p in products) {
        final String? childParent = childParentMap[p.typeid];
        final String typeId = childParent ?? categoryParentMap[p.typeid] ?? p.typeid;
        grouped.putIfAbsent(typeId, () => <DishProduct>[]).add(p);
        _productTypeIdMap[p.productid] = typeId;
        _productSubTypeIdMap[p.productid] = childParent != null ? p.typeid : typeId;
      }

      // 一级分类内按 二级分类顺序 → typeproisort → isort 排序
      // （对齐 smdcapp ProductScrollViewModel.buildDisplayList）
      for (final MapEntry<String, List<DishProduct>> entry in grouped.entries) {
        final bool hasChildren = (_subCategories[entry.key]?.isNotEmpty ?? false);
        entry.value.sort((DishProduct a, DishProduct b) {
          if (hasChildren) {
            final int ai = childOrderMap[_productSubTypeIdMap[a.productid]] ?? 0;
            final int bi = childOrderMap[_productSubTypeIdMap[b.productid]] ?? 0;
            if (ai != bi) return ai.compareTo(bi);
          }
          final int bySort = a.typeproisort.compareTo(b.typeproisort);
          return bySort != 0 ? bySort : a.isort.compareTo(b.isort);
        });
      }

      // 推荐菜虚拟分类（对齐 smdcapp ProductHelper.getDisType / ProductScrollViewModel：
      // 存在 recommendflag=1 的商品时，在分类列表头部插入 typeid='000000' 的“推荐菜”分类；
      // 推荐商品仍保留在原分类分组中，实现“推荐菜 + 原分类”双份展示）
      final List<DishProduct> recommendProducts =
          products.where((DishProduct p) => p.recommendflag == 1).toList();
      if (recommendProducts.isNotEmpty) {
        grouped[_kRecommendTypeId] = recommendProducts;
      }

      // R5：保留后台全部分类（含暂无菜品的分类，仅展示分类标题不展示占位区），
      // 避免分类被过滤后看起来"菜不见了"
      final List<DishCategory> validCategories = <DishCategory>[
        if (recommendProducts.isNotEmpty) DishCategory(typeid: _kRecommendTypeId, name: '推荐菜'),
        ...categories,
      ];

      if (!mounted) return;
      setState(() {
        _categories = validCategories;
        _groupedProducts = grouped;
        _loading = false;
      });
      _activeCategoryIndex.value = 0;

      // 计算各分类区块偏移量
      _calculateSectionOffsets();
      _activeSubTypeId.value = _defaultSubTypeId(0);

      // 必点菜自动加购 → 恢复已保存菜品（对齐 smdcapp DishesHomeAct2：initData(initMust) → delay(100) → initGetSaveData）
      _initCartFromServer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMsg = '加载菜品失败，请下拉刷新重试';
      });
    }
  }

  /// 计算每个分类区块及二级分组的起始偏移
  void _calculateSectionOffsets() {
    _sectionOffsets.clear();
    _subGroups.clear();
    double offset = 0;
    for (final DishCategory cat in _categories) {
      _sectionOffsets.add(offset);
      final List<DishProduct> products = _groupedProducts[cat.typeid] ?? <DishProduct>[];
      final List<DishCategory>? children = _subCategories[cat.typeid];
      if (children == null || children.isEmpty) {
        // 分类 header + 商品卡片
        offset += _kHeaderHeight + products.length * _kProductHeight;
        continue;
      }

      final Map<String, int> counts = <String, int>{};
      for (final DishProduct p in products) {
        final String subId = _productSubTypeIdMap[p.productid] ?? cat.typeid;
        counts[subId] = (counts[subId] ?? 0) + 1;
      }

      final List<_SubCategoryGroup> groups = <_SubCategoryGroup>[];
      final int directCount = counts[cat.typeid] ?? 0;
      // “全部”分组：定位到一级分类标题位置
      groups.add(_SubCategoryGroup(
        typeId: cat.typeid,
        name: '全部',
        count: directCount,
        startIndex: 0,
        headerOffset: offset,
      ));
      int startIndex = directCount;
      double groupOffset = offset + _kHeaderHeight + directCount * _kProductHeight;
      for (final DishCategory child in children) {
        final int count = counts[child.typeid] ?? 0;
        groups.add(_SubCategoryGroup(
          typeId: child.typeid,
          name: child.name,
          count: count,
          startIndex: startIndex,
          headerOffset: groupOffset,
        ));
        if (count > 0) {
          groupOffset += _kSubHeaderHeight + count * _kProductHeight;
        }
        startIndex += count;
      }
      _subGroups[cat.typeid] = groups;
      offset = groupOffset;
    }
  }

  // ==================== 购物车初始化（必点菜自动加购 + 已保存菜品回显） ====================

  /// 初始化购物车服务端数据（对齐 smdcapp DishesHomeAct2 顺序：
  /// cartModel.initData 内 initMust 先加必点菜，随后 initGetSaveData 恢复已保存菜品）
  Future<void> _initCartFromServer() async {
    await _loadPlacedQty();
    await _initMustDishes();
    await _restoreSavedCart();
    _applyPromotionsToCart();
    await _loadMemberAndApply();
    _applyNthDiscount();
  }

  /// 加载桌台会员并按会员价重算购物车（R11/R26/R49）
  Future<void> _loadMemberAndApply() async {
    final Map<String, dynamic>? tmp = widget.tableJson?['tmp'] as Map<String, dynamic>?;
    final String vipid = tmp?['vipid']?.toString() ?? '';
    if (vipid.isEmpty) return;
    try {
      _member = await OrderRepository.fetchVipByVipid(vipid);
      if (mounted) {
        MemberPriceUtils.applyToItems(_cartItems, _member);
        setState(() {});
      }
    } catch (_) {}
  }

  /// 重算第N份促销（对齐 smdcapp：每次购物车变更后 applyNthDiscount）
  void _applyNthDiscount() {
    NthDiscountManager.instance.apply(_cartItems);
  }

  /// 为购物车条目套用基础促销（对齐 smdcapp PriceEngine.isPromotion 分支）
  void _applyPromotionsToCart() {
    if (PromotionManager.instance.isEmpty) return;
    for (final CartItem item in _cartItems) {
      final String typeid = _productTypeIdMap[item.product.id] ?? '';
      if (typeid.isNotEmpty && item.typeid.isEmpty) {
        item.typeid = typeid;
      }
      PromotionManager.instance.applyToCartItem(item);
    }
  }

  /// 必点菜自动加入购物车（对齐 smdcapp CartGoodsModel.initMust → addMust →
  /// ProductMustValidator + MustHelper.getFixedMandatoryItems）
  ///
  /// 仅固定必点菜（mustrule==0）静默自动加购，可选必点菜（mustrule==1）
  /// 在下单时校验提示（对齐 smdcapp isCheckOptional 时机）。
  /// 数量规则：正餐模式（storemodel==2）且每人必点（musttype==0）→ 数量=人数，
  /// 否则 1；扣除购物车已有数量后补足差额（对齐 smdcapp gapQty 逻辑）。
  Future<void> _initMustDishes() async {
    try {
      final Map<String, dynamic>? tmp = widget.tableJson?['tmp'] as Map<String, dynamic>?;
      // 对齐 smdcapp initMust：isMust = mustfreeflag != "1" || dcMode == 0
      final String mustfreeflag = tmp?['mustfreeflag']?.toString() ?? '0';
      final int dcMode =
          StoreModeUtils.getCurrentStoreModel() == StoreModeUtils.storeModelNormal ? 1 : 0;
      if (!(mustfreeflag != '1' || dcMode == 0)) return;
      // 对齐 smdcapp CartGoodsModel.addMust：仅待下单桌台（tablestatus==1）校验必点菜，
      // 已有下单记录的桌台（后续加菜）不再重复计算
      if (tmp != null && tmp['tablestatus'] != null && _mustToInt(tmp['tablestatus']) != 1) {
        return;
      }

      final String areaid = widget.tableJson?['areaid']?.toString() ?? '';
      // 数据源：本地 tabledown 必点菜表（对齐 smdcapp CartGoodsModel.getMustData →
      // ProductHelper.getMustProduct，快餐模式 areaid 为空时查全部，对齐 queryAreaZCALL）。
      // 不走云 yxMust：云接口不按 areaid 过滤，区域限定方案会在其他区域越权生效
      final List<Map<String, dynamic>> mustGroups =
          await OrderRepository.fetchMustDishesFromLocal(areaid: areaid);
      if (mustGroups.isEmpty || !mounted) return;
      _mustGroups = mustGroups;

      // 人数：优先取 tmp.personnum（对齐 smdcapp order.personnum）
      final int tmpPerson = _mustToInt(tmp?['personnum']);
      final int personNum = tmpPerson > 0 ? tmpPerson : _persons;

      final List<CartItem> addItems = <CartItem>[];
      for (final Map<String, dynamic> group in mustGroups) {
        // 仅固定必点菜自动加购（对齐 smdcapp mustrule == 0）
        if (_mustToInt(group['mustrule']) != 0) continue;
        final dynamic rawList = group['mustproductlist'];
        if (rawList is! List || rawList.isEmpty) continue;
        // 对齐 smdcapp MustHelper.getFixedMandatoryItems：
        // 仅正餐模式且每人必点（musttype==0）→ mustqty×人数，快餐模式固定按配置数量
        final bool perPerson =
            StoreModeUtils.getCurrentStoreModel() == StoreModeUtils.storeModelNormal &&
                _mustToInt(group['musttype']) == 0;
        for (final dynamic raw in rawList) {
          if (raw is! Map<String, dynamic>) continue;
          final String pid = raw['productid']?.toString() ?? '';
          if (pid.isEmpty) continue;
          final double baseQty =
              _mustToDouble(raw['mustqty']) < 1 ? 1.0 : _mustToDouble(raw['mustqty']);
          final double requiredQty =
              perPerson ? baseQty * (personNum < 1 ? 1 : personNum) : baseQty;
          // 扣除购物车已有数量 + 已下单有效数量（对齐 smdcapp ProductMustValidator
          // 统计 allDishesList 口径：已下单 id!=0 + 待下单 id==0，退菜不计入）
          final String ruleSpecid = raw['specid']?.toString() ?? '';
          final double inCartQty = _cartItems
                  .where((CartItem c) =>
                      c.product.id == pid &&
                      (ruleSpecid.isEmpty || c.specid == ruleSpecid) &&
                      !c.isRefunded)
                  .fold(0.0, (double s, CartItem c) => s + c.qtyValue) +
              MustCheckUtils.placedEffectiveQty(_placedRawRows, pid, ruleSpecid);
          final double gapQty = requiredQty - inCartQty;
          if (gapQty <= 0) continue;
          addItems.add(_mustProductToCartItem(raw, gapQty));
        }
      }
      if (addItems.isEmpty || !mounted) return;
      setState(() {
        _cartItems.addAll(addItems);
        _rebuildCountMap();
      });
      _cartBadgeController.forward(from: 0);
    } catch (_) {
      // 必点菜初始化失败不影响主流程（对齐 smdcapp 静默处理）
    }
  }

  /// 必点菜条目转购物车条目（对齐 smdcapp ShoppingCartUtil.mustToProduct + toDetalListBean）
  ///
  /// [mustType] 0=固定必点（getFixedMandatoryItems）、1=可选必点（MustPopup2 选中项）。
  CartItem _mustProductToCartItem(Map<String, dynamic> raw, double qty, {int mustType = 0}) {
    final String pid = raw['productid']?.toString() ?? '';
    final DishProduct? dish = _findDishProduct(pid);
    final bool isComb = _mustToInt(raw['combflag']) == 1 || (dish != null && dish.combflag == 1);
    final Product product = dish != null
        ? Product(
            id: dish.productid,
            name: dish.name,
            price: dish.sellprice,
            desc: dish.typename.isNotEmpty ? dish.typename : (isComb ? '套餐' : '产品简介'),
            emoji: isComb ? '🍱' : '🍜',
            gradient: isComb
                ? const <Color>[Color(0xFFE8EAF6), Color(0xFFC5CAE9)]
                : const <Color>[Color(0xFFFFF1F0), Color(0xFFFFE7E3)],
            soldOut: dish.isSoldOut,
            mprice1: dish.mprice1,
            mprice2: dish.mprice2,
            mprice3: dish.mprice3,
            dscflag: dish.dscflag,
            presentflag: dish.presentflag,
            chooseqtyflag: dish.chooseqtyflag,
            minsaleflag: dish.minsaleflag,
            moreeatflag: dish.moreeatflag,
            printflag: dish.printflag,
            labelflag: dish.labelflag,
            barcode: dish.barcode,
            code: dish.code,
            inprice: dish.inprice,
            servicefeeflag: dish.servicefeeflag,
            sellclearflag: dish.sellclearflag,
            stockqty: dish.stockqty,
            curflag: dish.curflag,
            specflag: dish.specflag,
            cookflag: dish.cookflag,
          )
        : Product(
            id: pid,
            name: raw['name']?.toString() ?? raw['productname']?.toString() ?? '',
            price: _mustToDouble(raw['sellprice']),
            desc: isComb ? '套餐' : '产品简介',
            emoji: isComb ? '🍱' : '🍜',
            gradient: isComb
                ? const <Color>[Color(0xFFE8EAF6), Color(0xFFC5CAE9)]
                : const <Color>[Color(0xFFFFF1F0), Color(0xFFFFE7E3)],
          );
    // 必点菜行 mustflag=1；mustType 由调用方指定（0=固定必点 / 1=可选必点）
    final CartItem item = CartItem(product: product, quantity: qty.toInt() < 1 ? 1 : qty.toInt());
    item.mustflag = 1;
    item.typeid = dish?.typeid ?? raw['typeid']?.toString() ?? '';
    item.typename = dish?.typename ?? raw['typename']?.toString() ?? '';
    item.unit = dish?.unit ?? raw['unit']?.toString() ?? '';
    // 必点菜多规格：配置行带 specid/specname（对齐 smdcapp “必点菜有多规格的，返回没有详情”分支）
    item.specid = raw['specid']?.toString() ?? '';
    item.specName = (raw['specname']?.toString() ?? '').isNotEmpty
        ? raw['specname'].toString()
        : (raw['spec']?.toString() ?? '');
    item.mustType = mustType;
    return item;
  }

  /// 在已加载商品中查找商品（用于恢复/必点菜时复用商品目录的价格与展示信息）
  DishProduct? _findDishProduct(String productid) {
    if (productid.isEmpty) return null;
    for (final List<DishProduct> list in _groupedProducts.values) {
      for (final DishProduct p in list) {
        if (p.productid == productid) return p;
      }
    }
    return null;
  }

  /// 加载已下单明细有效数量（对齐 smdcapp OrderModel.checkMaxqty 的 placedOrderBean 口径）
  ///
  /// 每单限点按整单计算：已下单有效数量（排除套餐子行/退菜，扣除退菜数）
  /// + 待下单购物车数量 + 本次增量，加菜场景同样受限。
  Future<void> _loadPlacedQty() async {
    final List<Map<String, dynamic>> rows = await OrderRepository.fetchPlacedDetails(
      tableJson: widget.tableJson,
      saleid: _currentSaleid,
    );
    if (!mounted) return;
    // 主设备模式：id==0 为未落单行（由 GetSaveProductList 恢复到购物车），不计入已下单；
    // 云端可能不回传 id（恒为 0），不能按 id 过滤
    final bool useMaster = ConnectionManager.pcAlive;
    final Map<String, double> placed = <String, double>{};
    final List<Map<String, dynamic>> effectiveRows = <Map<String, dynamic>>[];
    for (final Map<String, dynamic> row in rows) {
      final String pid = row['productid']?.toString() ?? '';
      if (pid.isEmpty) continue;
      if (useMaster && _mustToInt(row['id']) == 0) continue;
      // 套餐明细子行数量已计入主行，不单独统计
      if ((row['combproductid']?.toString() ?? '').isNotEmpty) continue;
      // 退菜行不计（对齐 smdcapp presentflag != 2）
      if (_mustToInt(row['presentflag']) == 2) continue;
      final double qty = _mustToDouble(row['qty']) - _mustToDouble(row['subqty']);
      placed[pid] = (placed[pid] ?? 0) + qty;
      effectiveRows.add(row);
    }
    setState(() {
      _placedQtyMap
        ..clear()
        ..addAll(placed);
      _placedRawRows
        ..clear()
        ..addAll(effectiveRows);
    });
  }

  /// 本单已下单有效数量（productid → 份数）
  double _placedQtyOf(String productid) => _placedQtyMap[productid] ?? 0;

  /// 待下单购物车同商品数量（称重菜按重量计，对齐下单上传 qty 口径；退菜行不计）
  double _cartQtyOf(String productid, {CartItem? exclude}) {
    return _cartItems
        .where((CartItem c) =>
            c.product.id == productid && !c.isRefunded && !identical(c, exclude))
        .fold(0.0, (double sum, CartItem c) => sum + (c.isWeigh ? c.weighNum : c.qtyValue));
  }

  /// 本单限点校验（对齐 smdcapp OrderModel.checkMaxqty：
  /// 已下单有效数量 + 购物车数量 + 本次增量 ≤ maxsellqty，超限提示并拦截）
  ///
  /// [cartQtyOverride] 手动改数量场景传「除当前行外的购物车数量」。
  bool _checkMaxSellQty(
    DishProduct? dish,
    String productid,
    double addQty, {
    double? cartQtyOverride,
    String unitFallback = '份',
  }) {
    final double maxQty = dish?.maxsellqty ?? 0;
    if (maxQty <= 0) return true;
    final double total =
        _placedQtyOf(productid) + (cartQtyOverride ?? _cartQtyOf(productid)) + addQty;
    if (total > maxQty) {
      Toast.show('本单限点${_fmtQty(maxQty)}${dish?.unit ?? unitFallback}');
      return false;
    }
    return true;
  }

  /// 修改桌台人数后同步必点菜数量（对齐 smdcapp OrderDetailActivity.showChangeTablePop → checkMust）
  ///
  /// 人数增加 → 按新人数补足固定必点菜差额（ChangeMustValidator + mergeMustItems）；
  /// 人数减少 → 削减多余固定必点菜（MustHelper.delMust2）。
  Future<void> _checkMust(int oldPersonnum, int newPersonnum) async {
    if (oldPersonnum == newPersonnum) return;
    // 对齐 smdcapp：购物车无必点菜时不处理
    if (!_cartItems.any((CartItem c) => c.mustflag == 1)) return;
    Toast.show('桌台人数已调整,请检查必点菜数量是否变更');
    try {
      List<Map<String, dynamic>> groups = _mustGroups;
      if (groups.isEmpty) {
        final String areaid = widget.tableJson?['areaid']?.toString() ?? '';
        groups = await OrderRepository.fetchMustDishesFromLocal(areaid: areaid);
        if (groups.isEmpty || !mounted) return;
        _mustGroups = groups;
      }
      setState(() {
        for (final Map<String, dynamic> group in groups) {
          // 仅固定必点菜（对齐 smdcapp mustrule == 0）
          if (_mustToInt(group['mustrule']) != 0) continue;
          final dynamic rawList = group['mustproductlist'];
          if (rawList is! List || rawList.isEmpty) continue;
          // 规则要求数量（对齐 smdcapp：每人必点 → mustqty×人数，每单必点 → mustqty）
          final bool perPerson = _mustToInt(group['musttype']) == 0;
          for (final dynamic raw in rawList) {
            if (raw is! Map<String, dynamic>) continue;
            final String pid = raw['productid']?.toString() ?? '';
            if (pid.isEmpty) continue;
            final double baseQty =
                _mustToDouble(raw['mustqty']) < 1 ? 1.0 : _mustToDouble(raw['mustqty']);
            final double requiredQty =
                perPerson ? baseQty * (newPersonnum < 1 ? 1 : newPersonnum) : baseQty;
            // 必点菜当前有效数量（统计口径对齐 smdcapp：mustflag==1，退菜不计）
            final double currentQty = _cartItems
                .where((CartItem c) => c.product.id == pid && c.mustflag == 1 && !c.isRefunded)
                .fold(0.0, (double s, CartItem c) => s + c.qtyValue);
            if (newPersonnum > oldPersonnum) {
              // 人数增加：补足差额（对齐 smdcapp mergeMustItems 优先合并到已有必点行）
              final double gapQty = requiredQty - currentQty;
              if (gapQty <= 0) continue;
              final int idx = _cartItems.indexWhere((CartItem c) =>
                  c.product.id == pid && c.mustflag == 1 && !c.isRefunded && !c.isGift);
              if (idx >= 0) {
                _cartItems[idx].quantity += gapQty.toInt();
              } else {
                _cartItems.add(_mustProductToCartItem(raw, gapQty));
              }
            } else {
              // 人数减少：削减多余（对齐 smdcapp delMust2 优先减普通商品再减套餐）
              double excessQty = currentQty - requiredQty;
              if (excessQty <= 0) continue;
              final List<CartItem> matched = _cartItems
                  .where((CartItem c) =>
                      c.product.id == pid && c.mustflag == 1 && !c.isRefunded && !c.isGift)
                  .toList()
                ..sort(
                    (CartItem a, CartItem b) => (a.isCombo ? 1 : 0).compareTo(b.isCombo ? 1 : 0));
              for (final CartItem c in matched) {
                if (excessQty <= 0) break;
                if (c.quantity <= excessQty) {
                  excessQty -= c.quantity;
                  _cartItems.remove(c);
                } else {
                  c.quantity -= excessQty.toInt();
                  excessQty = 0;
                }
              }
            }
          }
        }
        _applyNthDiscount();
        _rebuildCountMap();
      });
      _cartBadgeController.forward(from: 0);
    } catch (_) {
      // 必点菜同步失败不影响主流程（对齐 smdcapp 静默处理）
    }
  }

  /// 必点菜加量超额提示（文案对齐 smdcapp MustUtil.mustHint / MustHelper.check）
  ///
  /// 按加量后的有效数量与该商品所属固定必点方案的需求数量比较，
  /// 超出时返回“订单必点菜数量超额，是否继续？\n方案名称：xxx”，未超出返回 null。
  String? _mustOverQtyHint(CartItem item, double addQty) {
    if (_mustGroups.isEmpty) return null;
    final int personNum = _currentPersonNum();
    final String pid = item.product.id;
    final String itemSpecid = item.specid;
    for (final Map<String, dynamic> group in _mustGroups) {
      // 对齐 smdcapp：仅固定必点菜（mustrule==0）存在超额概念，可选必点只校验缺少
      if (_mustToInt(group['mustrule']) != 0) continue;
      final dynamic rawList = group['mustproductlist'];
      if (rawList is! List || rawList.isEmpty) continue;
      final bool perPerson = _mustToInt(group['musttype']) == 0;
      for (final dynamic raw in rawList) {
        if (raw is! Map<String, dynamic>) continue;
        if ((raw['productid']?.toString() ?? '') != pid) continue;
        // 对齐 smdcapp MustHelper.matchProductAndSpec：方案未指定规格时只匹配商品
        final String ruleSpecid = raw['specid']?.toString() ?? '';
        if (ruleSpecid.isNotEmpty && ruleSpecid != itemSpecid) continue;
        final double baseQty =
            _mustToDouble(raw['mustqty']) < 1 ? 1.0 : _mustToDouble(raw['mustqty']);
        final double requiredQty = perPerson ? baseQty * (personNum < 1 ? 1 : personNum) : baseQty;
        // 统计口径对齐 smdcapp MustHelper.check：同商品全部有效明细，退菜不计
        final double currentQty = _cartItems
            .where((CartItem c) =>
                c.product.id == pid &&
                (ruleSpecid.isEmpty || c.specid == ruleSpecid) &&
                !c.isRefunded)
            .fold(0.0, (double sum, CartItem c) => sum + c.qtyValue);
        if (currentQty + addQty > requiredQty) {
          return '订单必点菜数量超额，是否继续？\n方案名称：${group['name']?.toString() ?? ''}';
        }
      }
    }
    return null;
  }

  /// 恢复桌台已保存的未落单菜品（对齐 smdcapp DishesHomeAct2.initGetSaveData）
  ///
  /// 仅主设备模式：POST /api/Table/GetSaveProductList
  /// （tablemaster = getMasterBeanPC 结构 MasterBean JSON，unionFlag = "0"），
  /// 将返回的 Data.detailList 逐条转换加入购物车。
  Future<void> _restoreSavedCart() async {
    try {
      if (!ConnectionManager.pcAlive || widget.tableJson == null) return;
      final String masterJson = _buildRestoreMasterJson();
      final List<Map<String, dynamic>> details =
          await OrderRepository.fetchSaveProductList(masterJson: masterJson);
      if (details.isEmpty || !mounted) return;
      setState(() {
        for (final Map<String, dynamic> d in details) {
          // 必点菜行不恢复（进入页面时由 _initMustDishes 重新计算，
          // 对齐 saveProduct 过滤 mustflag==1，避免与自动加购行合并后数量翻倍）
          if (_mustToInt(d['mustflag']) == 1) {
            continue;
          }
          // 套餐明细行归组到主行，不单独加入购物车
          // （对齐 smdcapp ShoppingCartUtil.test3 按 combid/combproductid 归组）
          final String combid = d['combid']?.toString() ?? '';
          if (_mustToInt(d['combflag']) == 0 && combid.isNotEmpty) {
            continue;
          }
          final List<Map<String, dynamic>> combChildren = <Map<String, dynamic>>[];
          if (_mustToInt(d['combflag']) == 1) {
            final String onlyid = d['onlyid']?.toString() ?? '';
            final String pid = d['productid']?.toString() ?? '';
            for (final Map<String, dynamic> c in details) {
              if (_mustToInt(c['combflag']) == 0 &&
                  (c['combid']?.toString() ?? '') == onlyid &&
                  (c['combproductid']?.toString() ?? '') == pid) {
                combChildren.add(c);
              }
            }
          }
          final CartItem item = _savedDetailToCartItem(d, combChildren);
          final int index = _cartItems.indexWhere((CartItem c) => c.uniqueKey == item.uniqueKey);
          if (index >= 0) {
            final double totalQty = _cartItems[index].qtyValue + item.qtyValue;
            _cartItems[index].quantity = totalQty.floor();
            _cartItems[index].extraQty = totalQty - totalQty.floor();
          } else {
            _cartItems.add(item);
          }
        }
        _rebuildCountMap();
      });
      _cartBadgeController.forward(from: 0);
    } catch (_) {
      // 恢复失败静默处理，不影响主流程（对齐 smdcapp onFailure 仅记日志）
    }
  }

  /// 构建查询已保存菜品的 MasterBean JSON（对齐 smdcapp getMasterBeanPC 核心字段）
  ///
  /// smdcapp：masterBean = getMasterBeanPC(tableInfo, downPrice(空), 0, 0, 0, tmp.remark)，
  /// 金额均为 0，localbillno 缺省 "temp"。
  String _buildRestoreMasterJson() {
    final Map<String, dynamic>? tmp = widget.tableJson?['tmp'] as Map<String, dynamic>?;
    final String now = _mustNowStr();
    final Map<String, dynamic> master = <String, dynamic>{
      'tableid': widget.tableId.isNotEmpty ? widget.tableId : (tmp?['tableid']?.toString() ?? '-1'),
      'tablename': widget.tableName,
      'remark': tmp?['remark']?.toString() ?? '',
      'amt': 0,
      'retailamt': 0,
      'dscamt': 0,
      'serviceamt': 0,
      'lowamt': 0,
      'addamt': 0,
      'status': 1,
      'androidoperflag': 1,
      'version': 180,
      'updatetime': now,
    };
    if (tmp != null) {
      // 按 smdcapp TableDetailBean 白名单过滤 tmp（对齐本项目修改开台信息做法，避免 .NET 空引用）
      final Map<String, dynamic> filteredTmp = <String, dynamic>{};
      tmp.forEach((String key, dynamic value) {
        if (_kTmpFields.contains(key)) {
          filteredTmp[key] = value;
        }
      });
      // 对齐 smdcapp getMasterBeanPC：localbillno 缺省 "temp"，金额/时间同步进 tmp
      final String localBillno = filteredTmp['localbillno']?.toString() ?? '';
      final String billnoUse = localBillno.isNotEmpty ? localBillno : 'temp';
      filteredTmp['localbillno'] = billnoUse;
      filteredTmp['billno'] = billnoUse;
      filteredTmp['amt'] = 0;
      filteredTmp['retailamt'] = 0;
      filteredTmp['dscamt'] = 0;
      filteredTmp['serviceamt'] = 0;
      filteredTmp['lowamt'] = 0;
      filteredTmp['addamt'] = 0;
      filteredTmp['lastbilltype'] = 9;
      filteredTmp['updatetime'] = now;
      master['tmp'] = filteredTmp;

      if (tmp['saleid'] != null) {
        master['saleid'] = tmp['saleid'].toString();
      }
      if (tmp['id'] != null) {
        master['id'] = tmp['id'];
      }
      if (tmp['billdate'] != null) {
        master['billdate'] = tmp['billdate'].toString();
      }
      master['localbillno'] = billnoUse;
      master['billno'] = billnoUse;
      if (tmp['serverid'] != null) {
        master['serverid'] = tmp['serverid'].toString();
      }
      if (tmp['servername'] != null) {
        master['servername'] = tmp['servername'].toString();
      }
      master['marketingid'] = tmp['marketingid']?.toString() ?? '';
      master['marketingname'] = tmp['marketingname']?.toString() ?? '';
      if (tmp['tabletypeid'] != null) {
        master['tabletypeid'] = tmp['tabletypeid'].toString();
      }
      if (tmp['tablestatus'] != null) {
        master['tablestatus'] = tmp['tablestatus'].toString();
      }
    } else {
      master['billdate'] = now;
    }
    return jsonEncode(master);
  }

  /// 已保存明细转购物车条目（对齐 smdcapp mustToProduct + sperRemark 拼接 + addCart）
  ///
  /// [combChildren] 套餐主行对应的明细行（对齐 smdcapp DetailListBean.itemList）
  CartItem _savedDetailToCartItem(Map<String, dynamic> d, List<Map<String, dynamic>> combChildren) {
    final double qty = _mustToDouble(d['qty']);
    final double sellprice = _mustToDouble(d['sellprice']);
    final double rrprice = _mustToDouble(d['rrprice']);
    final int weighflag = _mustToInt(d['weighflag']);
    final double weighnum = _mustToDouble(d['weighnum']);
    final bool isComb = _mustToInt(d['combflag']) == 1;

    // 优先用当前商品目录信息（对齐 smdcapp 按商品档案重建），回退保存快照
    final DishProduct? dish = _findDishProduct(d['productid']?.toString() ?? '');
    final Product product = dish != null
        ? _toProduct(dish)
        : Product(
            id: d['productid']?.toString() ?? '',
            name: d['productname']?.toString() ?? '',
            price: sellprice,
            printflag: _mustToInt(d['printflag']),
            labelflag: _mustToInt(d['labelflag']),
            barcode: d['productcode']?.toString() ?? '',
            code: d['productno']?.toString() ?? '',
            inprice: _mustToDouble(d['costprice']),
            servicefeeflag: _mustToInt(d['servicefeeflag']),
            sellclearflag: _mustToInt(d['sellclearflag']),
            stockqty: _mustToDouble(d['stockqty']),
            curflag: _mustToInt(d['curflag']),
            specflag: _mustToInt(d['specflag']),
            cookflag: _mustToInt(d['cookflag']),
            moreeatflag: _mustToInt(d['moreeatflag']),
            dscflag: _mustToInt(d['dscflag']) == 0 ? 0 : 1,
            minsaleflag: _mustToInt(d['minsaleflag']),
            chooseqtyflag: _mustToInt(d['chooseqtyflag']),
          );

    // 对齐 smdcapp：specname + cooktext 用“、”拼接作为规格做法描述
    final String specname = d['spec']?.toString() ?? d['specname']?.toString() ?? '';
    final String cooktext = d['cooktext']?.toString() ?? '';
    String specText =
        specname.isEmpty ? cooktext : (cooktext.isEmpty ? specname : '$specname、$cooktext');

    // 套餐：从子行重建选中明细（对齐 smdcapp test3 归组）；
    // specText 重建为 sku 串仅作购物车合并键（对齐 smdcapp getSetMealSku），
    // 展示层套餐不显示该串而是逐行展开明细
    final List<ComboSelectedItem> combItems = <ComboSelectedItem>[];
    if (isComb && combChildren.isNotEmpty) {
      final double mainQty = qty > 0 ? qty : 1;
      for (final Map<String, dynamic> c in combChildren) {
        final double cqty = _mustToDouble(c['qty']);
        final double caddamt = _mustToDouble(c['combaddamt']);
        combItems.add(ComboSelectedItem(
          productid: c['productid']?.toString() ?? '',
          productname: c['productname']?.toString() ?? '',
          qty: cqty / mainQty,
          combaddamt: caddamt / mainQty,
          groupid: c['combgroupid']?.toString() ?? '',
          combsetproductid: c['combsetproductid']?.toString() ?? '',
          specid: c['specid']?.toString() ?? '',
          specname: c['specname']?.toString() ?? c['spec']?.toString() ?? '',
          sellprice: _mustToDouble(c['sellprice']),
          unit: c['unit']?.toString() ?? '',
          typeid: c['typeid']?.toString() ?? '',
          typename: c['typename']?.toString() ?? '',
          productcode: c['productcode']?.toString() ?? '',
          curflag: _mustToInt(c['curflag']),
          cookText: c['cooktext']?.toString() ?? '',
          cookExtra: _mustToDouble(c['cookaddamt']) / mainQty,
          printflag: _mustToInt(c['printflag']),
          labelflag: _mustToInt(c['labelflag']),
        )..cooks = parseSelectedCooks(c['cooklist'] ?? c['cookList']));
      }
      specText =
          combItems.map((ComboSelectedItem c) => '${c.productname}x${_fmtQty(c.qty)}').join(',');
    }

    // 服务端 cookaddamt 含打包费（对齐 smdcapp：打包绑定为整份加价做法计入 cookaddamt），
    // 打包费另行按 bagamt 还原，此处剔除避免合计重复计入；
    // 历史数据 cookaddamt 未含打包费时按原值使用
    final double bagPrice = _mustToDouble(d['bagamt']);
    final double rawCookAdd = _mustToDouble(d['cookaddamt']);
    final double cookAdd = rawCookAdd >= bagPrice ? rawCookAdd - bagPrice : rawCookAdd;
    final CartItem item = CartItem(
      product: product,
      quantity: weighflag == 1 ? 1 : (qty > 0 ? qty.toInt() : 1),
      specText: specText,
      extraPrice: isComb ? (_mustToDouble(d['combaddamt']) / (qty > 0 ? qty : 1)) : cookAdd,
      weighNum: weighflag == 1 ? (weighnum > 0 ? weighnum : qty) : 0,
      combItems: combItems,
    );
    item.remark = d['remark']?.toString() ?? '';
    item.isGift = _mustToInt(d['presentflag']) == 1;
    // 敏感操作类型/原因回显（上传时写 opertype/operremark，避免再次保存时丢失报表标识）
    item.opertype = _mustToInt(d['opertype']);
    if (item.isGift) {
      item.giftRemark = d['operremark']?.toString() ?? '';
    } else {
      item.discountRemark = d['operremark']?.toString() ?? '';
    }
    // 必点菜标识还原（对齐 smdcapp DetailListBean mustflag/mustType）
    item.mustflag = _mustToInt(d['mustflag']);
    item.mustType = _mustToInt(d['mustType'] ?? d['musttype']);
    item.isSuspended = _mustToInt(d['hangflag']) == 1;
    item.bagPrice = bagPrice;
    item.isBag = _mustToInt(d['bagstatus']) == 1 || item.bagPrice > 0;
    // 报表需要的分类/单位字段（R2）：优先取保存快照，回退商品目录
    item.typeid =
        (d['typeid']?.toString() ?? '').isNotEmpty ? d['typeid'].toString() : (dish?.typeid ?? '');
    item.typename = (d['typename']?.toString() ?? '').isNotEmpty
        ? d['typename'].toString()
        : (dish?.typename ?? '');
    item.unit =
        (d['unit']?.toString() ?? '').isNotEmpty ? d['unit'].toString() : (dish?.unit ?? '');
    // 规格与规格ID按保存快照还原（保存接口字段可能是 spec/specname 任一）
    item.specName = (d['specname']?.toString() ?? '').isNotEmpty
        ? d['specname'].toString()
        : (d['spec']?.toString() ?? '');
    item.specid = d['specid']?.toString() ?? '';
    // 做法描述还原（再次下单上传 cooktext，销售明细表做法名称依赖）
    item.cookText = d['cooktext']?.toString() ?? '';
    // 恢复做法明细（下单/再次保存时转 cooklist 上传，杯贴打印用）
    item.cooks = parseSelectedCooks(d['cooklist'] ?? d['cookList']);
    final double discount = _mustToDouble(d['discount']);
    if (discount > 0 && discount < 100) {
      item.discount = discount;
    }
    // 第N份促销行（specpriceflag=7）不按保存价还原为改价行，
    // 还原为普通行后由 _applyNthDiscount 统一重算拆行（对齐 smdcapp mergeBack 重算口径）
    final int savedSpf = _mustToInt(d['specpriceflag']);
    if (savedSpf != 7 &&
        !item.isDiscounted &&
        rrprice > 0 &&
        (rrprice - item.unitPrice).abs() > 0.005) {
      item.customPrice = rrprice;
    }
    return item;
  }

  int _mustToInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  double _mustToDouble(dynamic v) {
    if (v == null) return 0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  /// 当前时间 yyyy-MM-dd HH:mm:ss（对齐 smdcapp DateUtils.getTimeStamp）
  String _mustNowStr() {
    final DateTime dt = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  // ==================== 滚动联动 ====================

  /// 右侧列表滚动监听 → 联动左侧分类高亮（带 16ms 节流）
  void _onListScroll() {
    if (_isProgrammaticScroll) return;
    if (_sectionOffsets.isEmpty) return;

    // 节流：约每帧最多处理一次，避免高频计算
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastScrollProcessTime < 16) return;
    _lastScrollProcessTime = now;

    final double scrollPos = _listScrollController.offset + 10; // 10px 容差
    int newIndex = 0;
    for (int i = _sectionOffsets.length - 1; i >= 0; i--) {
      if (scrollPos >= _sectionOffsets[i]) {
        newIndex = i;
        break;
      }
    }

    // 仅更新 ValueNotifier，不触发整页 setState
    if (newIndex != _activeCategoryIndex.value) {
      _activeCategoryIndex.value = newIndex;
      _scrollCategoryToVisible(newIndex);
    }
    _syncActiveSubCategory(newIndex, scrollPos);
  }

  /// 滚动时同步顶部二级分类高亮（对齐 ytt-smdc menu.vue handleScroll）
  void _syncActiveSubCategory(int parentIndex, double scrollPos) {
    if (parentIndex < 0 || parentIndex >= _categories.length) return;
    final List<_SubCategoryGroup>? groups = _subGroups[_categories[parentIndex].typeid];
    if (groups == null || groups.isEmpty) {
      if (_activeSubTypeId.value != null) _activeSubTypeId.value = null;
      return;
    }

    _SubCategoryGroup? matched;
    for (final _SubCategoryGroup group in groups) {
      if (group.headerOffset > scrollPos + 1) break;
      if (group.count > 0) matched = group;
    }
    // 无直挂商品时“全部”为空分组，以第一个有商品的二级分类为准
    matched ??= groups.firstWhere(
      (_SubCategoryGroup g) => g.count > 0,
      orElse: () => groups.first,
    );
    if (_activeSubTypeId.value != matched.typeId) {
      _activeSubTypeId.value = matched.typeId;
    }
  }

  /// 指定一级分类默认选中的二级分类（“全部”，无二级时为 null）
  String? _defaultSubTypeId(int index) {
    if (index < 0 || index >= _categories.length) return null;
    final List<_SubCategoryGroup>? groups = _subGroups[_categories[index].typeid];
    return (groups == null || groups.isEmpty) ? null : groups.first.typeId;
  }

  /// 确保左侧分类项可见
  void _scrollCategoryToVisible(int index) {
    if (!_categoryScrollController.hasClients) return;
    final double itemHeight = 56.0;
    final double viewportHeight = _categoryScrollController.position.viewportDimension;
    final double targetOffset = index * itemHeight;
    final double currentOffset = _categoryScrollController.offset;

    if (targetOffset < currentOffset) {
      _categoryScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    } else if (targetOffset + itemHeight > currentOffset + viewportHeight) {
      _categoryScrollController.animateTo(
        targetOffset + itemHeight - viewportHeight,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  /// 点击左侧分类 → 右侧滚动到对应区块
  void _onCategoryTap(int index) {
    if (index == _activeCategoryIndex.value) return;
    _activeCategoryIndex.value = index;
    _activeSubTypeId.value = _defaultSubTypeId(index);

    if (index < _sectionOffsets.length && _listScrollController.hasClients) {
      _isProgrammaticScroll = true;
      _listScrollController
          .animateTo(
        _sectionOffsets[index],
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      )
          .then((_) {
        _isProgrammaticScroll = false;
      });
    }
  }

  /// 点击二级分类 → 定位到对应分组标题（对齐 ytt-smdc handleSecondClick / smdcapp scrollToCategory）
  void _onSubCategoryTap(DishCategory parent, _SubCategoryGroup group) {
    _activeSubTypeId.value = group.typeId;
    final int parentIndex = _categories.indexWhere((DishCategory c) => c.typeid == parent.typeid);
    if (parentIndex < 0 || parentIndex >= _sectionOffsets.length) return;

    double target = _sectionOffsets[parentIndex];
    final List<_SubCategoryGroup>? groups = _subGroups[parent.typeid];
    if (groups != null && group.typeId != parent.typeid) {
      _SubCategoryGroup resolved = group;
      if (resolved.count <= 0) {
        // 空分组顺延到下一个有商品的二级分类，找不到则回退到前一个有商品的分组
        final int groupIndex = groups.indexOf(group);
        resolved = groups.skip(groupIndex).firstWhere(
              (_SubCategoryGroup g) => g.count > 0,
              orElse: () => groups
                  .take(groupIndex)
                  .lastWhere((_SubCategoryGroup g) => g.count > 0, orElse: () => groups.first),
            );
      }
      target = resolved.headerOffset;
    }

    if (!_listScrollController.hasClients) return;
    _isProgrammaticScroll = true;
    _listScrollController
        .animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    )
        .then((_) {
      _isProgrammaticScroll = false;
    });
  }

  // ==================== 购物车逻辑 ====================

  double get _totalCount =>
      _cartItems.fold<double>(0, (double sum, CartItem item) => sum + item.priceQty);

  double get _totalPrice =>
      _cartItems.fold(0, (double sum, CartItem item) => sum + item.totalPrice);

  /// 某商品在购物车中的数量（O(1) 查询）
  double _productCount(DishProduct product) {
    return _productCountMap[product.productid] ?? 0;
  }

  /// 重建商品数量缓存 Map + 分类数量 Map
  void _rebuildCountMap() {
    _productCountMap.clear();
    _categoryCountMap.clear();
    for (final CartItem item in _cartItems) {
      _productCountMap[item.product.id] =
          (_productCountMap[item.product.id] ?? 0) + item.priceQty;
      final String? typeid = _productTypeIdMap[item.product.id];
      if (typeid != null) {
        _categoryCountMap[typeid] = (_categoryCountMap[typeid] ?? 0) + item.priceQty;
      }
    }
  }

  /// 获取商品加购回调（缓存闭包，避免列表 rebuild 时重建）
  VoidCallback _getAddCallback(DishProduct product) {
    return _addCallbacks.putIfAbsent(product.productid, () => () => _addToCart(product));
  }

  /// 获取商品减购回调（缓存闭包）
  VoidCallback _getRemoveCallback(DishProduct product) {
    return _removeCallbacks.putIfAbsent(product.productid, () => () => _removeFromCart(product));
  }

  /// 校验商品是否在可售时段（R69/R70：不在时段内展示但点选时提示）
  bool _ensureSaleTime(DishProduct dish) {
    if (dish.saleTimeValid) return true;
    Toast.show('该商品${dish.saleTimeText.isEmpty ? '当前不可售' : dish.saleTimeText}');
    return false;
  }

  /// 加购（无规格商品）
  /// 对齐 smdcapp CartGoodsModel: setting_check_down_goods 开启时，重复点菜弹确认
  Future<void> _addToCart(DishProduct dish,
      {double? quantity, String specText = '', double extraPrice = 0}) async {
    if (!_ensureSaleTime(dish)) return;
    // R4/R5/R6：停用/改价先用已缓存的实时快照同步校验，网络刷新放到入车之后后台执行；
    // 若在加号点击处等待菜品+沽清接口，现场每次加购会卡 1~2 秒（smdcapp 为本地即时加车）
    final _RealtimeProductSnapshot? cachedSnapshot = _realtimeSnapshots[dish.typeid];
    final DishProduct? cachedLatest = cachedSnapshot?.products[dish.productid];
    if (cachedSnapshot != null && (cachedLatest == null || cachedLatest.isDisabled)) {
      Toast.show('菜品【${dish.name}】已停用，无法点餐');
      return;
    }
    final bool simpleDish =
        dish.specflag == 0 && dish.combflag == 0 && dish.weighflag == 0 && dish.curflag == 0;
    final double? latestPrice = simpleDish ? cachedLatest?.sellprice : null;
    // 本单已点数量（限点校验 + 起售/增售判断共用）
    final double currentQty = _cartItems
        .where((CartItem item) => item.product.id == dish.productid)
        .fold(0.0, (double sum, CartItem item) => sum + item.qtyValue);
    // 起售/增售数量（对齐 smdcapp SelectProductFragment：首次加起售数量，之后加增售数量）
    double step = quantity ?? (currentQty <= 0 ? dish.startQty : dish.addQty);
    // R67：菜品开启“点菜时选择数量”时先弹窗录入数量
    if (dish.chooseqtyflag == 1 && quantity == null) {
      final String? input = await InputDialog.show(
        context,
        title: dish.name,
        hintText: '请输入数量',
        initialValue: _fmtQty(step),
        maxLines: 1,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,3}')),
        ],
        suffixText: dish.unit,
        autoSelectAll: true,
        submitOnEnter: true,
      );
      if (input == null || !mounted) return;
      final double? qty = double.tryParse(input);
      if (qty == null || qty <= 0) {
        Toast.show('请输入正确数量');
        return;
      }
      step = qty;
    }
    // R5：沽清剩余数量实时校验（按商品维度；多规格商品在规格弹窗内校验）
    if (simpleDish) {
      final double? left = _guQingLeftMap[dish.productid];
      if (left != null && currentQty + step > left) {
        Toast.show('库存不足，剩余${_fmtQty(left)}');
        return;
      }
    }
    // 限点校验（对齐 smdcapp OrderModel.checkMaxqty：已下单 + 购物车 + 本次增量）
    if (!_checkMaxSellQty(dish, dish.productid, step)) return;
    // 对齐 smdcapp CartGoodsModel.checkProductType:
    // 开启"下单确认"开关时，商品已在购物车中则弹确认
    final bool checkDown = SpUtil.getBool('setting_check_down_goods') ?? false;
    if (checkDown) {
      final bool alreadyInCart = _cartItems.any(
        (CartItem item) => item.product.id == dish.productid,
      );
      if (alreadyInCart) {
        final bool confirmed = await ConfirmDialog.show(
          context,
          content: '当前商品：【${dish.name}】 已点过，是否继续？',
        );
        if (!confirmed || !mounted) return;
      }
    }
    final Product product = _toProduct(dish);
    final String key = '${product.id}_$specText';
    bool repriced = false;
    if (latestPrice != null && (latestPrice - product.price).abs() > 0.005) {
      product.price = latestPrice;
      repriced = true;
    }
    setState(() {
      // 必点菜行数量独立管理（对齐 smdcapp 必点行 mustflag=1 不参与普通加购合并）；
      // 第N份促销拆分行不参与合并，否则会把促销数量并入普通行
      final int index = _cartItems.indexWhere(
          (CartItem item) => item.uniqueKey == key && item.mustflag != 1 && !item.isNthPromo);
      if (index >= 0) {
        _setCartItemQty(_cartItems[index], _cartItems[index].qtyValue + step);
        if (repriced) _applyLatestPrice(_cartItems[index], latestPrice!);
      } else {
        final CartItem item = CartItem(
          product: product,
          specText: specText,
          extraPrice: extraPrice,
        );
        _setCartItemQty(item, step);
        item.typeid = dish.typeid;
        item.typename = dish.typename;
        item.unit = dish.unit;
        PromotionManager.instance.applyToCartItem(item);
        MemberPriceUtils.applyToItem(item, _member);
        _cartItems.add(item);
      }
      _applyNthDiscount();
      _rebuildCountMap();
    });
    if (repriced) {
      Toast.show('菜品【${dish.name}】价格已更新为 ¥${latestPrice!.toStringAsFixed(2)}');
    }
    _cartBadgeController.forward(from: 0);
    // 后台刷新分类快照并回纠：停用则回退本次加购数量，改价则更新购物车行价
    unawaited(_refreshSnapshotAndReconcile(dish, key, step, simpleDish));
  }

  /// 加购后的后台校验：刷新实时快照后回纠刚入车的菜品
  ///
  /// 刷新失败或无快照时保持已加购状态（不误删用户点的菜）。
  Future<void> _refreshSnapshotAndReconcile(
      DishProduct dish, String key, double step, bool simpleDish) async {
    await _refreshRealtimeSnapshot(dish.typeid);
    if (!mounted) return;
    final _RealtimeProductSnapshot? snapshot = _realtimeSnapshots[dish.typeid];
    if (snapshot == null) return;
    final DishProduct? latest = snapshot.products[dish.productid];
    bool disabled = false;
    double? newPrice;
    setState(() {
      final int index = _cartItems.indexWhere(
          (CartItem item) => item.uniqueKey == key && item.mustflag != 1 && !item.isNthPromo);
      if (index < 0) return;
      final CartItem item = _cartItems[index];
      if (latest != null && latest.isDisabled) {
        disabled = true;
        final double next = double.parse((item.qtyValue - step).toStringAsFixed(3));
        if (next <= 0) {
          _cartItems.removeAt(index);
        } else {
          _setCartItemQty(item, next);
        }
      } else if (simpleDish &&
          latest != null &&
          (latest.sellprice - item.product.price).abs() > 0.005) {
        _applyLatestPrice(item, latest.sellprice);
        newPrice = latest.sellprice;
      }
      _applyNthDiscount();
      _rebuildCountMap();
    });
    if (disabled) {
      Toast.show('菜品【${dish.name}】已停用，无法点餐');
    } else if (newPrice != null) {
      Toast.show('菜品【${dish.name}】价格已更新为 ¥${_fmtPrice(newPrice!)}');
    }
  }

  /// Web 改价后同步购物车行价格，并清掉基于旧价命中的促销后重新匹配
  void _applyLatestPrice(CartItem item, double price) {
    item.product.price = price;
    item.jcmbillid = '';
    item.specpriceflag = 0;
    item.promoPrice = 0;
    PromotionManager.instance.applyToCartItem(item);
  }

  /// 刷新分类商品与沽清实时快照（2 秒节流；接口失败时保留旧快照/不拦截）
  ///
  /// [force] 为 true 时跳过商品快照节流（规格弹窗打开等低频场景需取最新价）。
  Future<void> _refreshRealtimeSnapshot(String typeid, {bool force = false}) async {
    final DateTime now = DateTime.now();
    final _RealtimeProductSnapshot? cached = _realtimeSnapshots[typeid];
    final bool productFresh = !force &&
        cached != null &&
        now.difference(cached.at) < const Duration(seconds: 2);
    if (!productFresh) {
      // 同分类已有刷新在途时复用，避免连点加号并发重复拉全量菜品
      final Future<void>? running = _productRefreshTasks[typeid];
      if (running != null) {
        await running;
      } else {
        final Future<void> task = _fetchRealtimeProducts(typeid);
        _productRefreshTasks[typeid] = task;
        try {
          await task;
        } finally {
          _productRefreshTasks.remove(typeid);
        }
      }
    }
    final bool warnFresh =
        _warnSnapshotAt != null && now.difference(_warnSnapshotAt!) < const Duration(seconds: 2);
    if (warnFresh) return;
    _warnSnapshotAt = now;
    try {
      final List<Map<String, dynamic>> warns = await OrderRepository.fetchWarnList();
      _guQingLeftMap.clear();
      for (final Map<String, dynamic> w in warns) {
        final String pid = w['productid']?.toString() ?? '';
        if (pid.isEmpty) continue;
        final String specid = w['specid']?.toString() ?? '';
        // 规格级沽清交给规格弹窗校验，这里只缓存商品级剩余
        if (specid.isNotEmpty) continue;
        final double warnqty = double.tryParse(w['warnqty']?.toString() ?? '0') ?? 0;
        final double saleqty = double.tryParse(w['saleqty']?.toString() ?? '0') ?? 0;
        _guQingLeftMap[pid] = warnqty - saleqty;
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  /// 拉取分类商品实时快照（停用/改价校验数据源，供加购前后台刷新）
  Future<void> _fetchRealtimeProducts(String typeid) async {
    try {
      final List<DishProduct> products =
          await OrderRepository.fetchProductsForValidation(typeid: typeid);
      if (products.isNotEmpty) {
        _realtimeSnapshots[typeid] = _RealtimeProductSnapshot(
          DateTime.now(),
          <String, DishProduct>{
            for (final DishProduct p in products) p.productid: p,
          },
        );
      }
    } catch (_) {}
  }

  /// 规格商品加购（对齐 smdcapp addCart 逻辑）
  void _addSpecToCart(DishProduct dish, SpecCookSubmit data) {
    final double quantity = data.quantity;
    final String specText = data.specText;
    final double wholeExtra = data.wholeExtra;
    // 限点校验（对齐 smdcapp OrderModel.checkMaxqty：已下单 + 购物车 + 本次增量）
    if (!_checkMaxSellQty(dish, dish.productid, quantity)) return;
    final Product product = Product(
      id: dish.productid,
      name: dish.name,
      price: data.unitPrice,
      desc: dish.typename.isNotEmpty ? dish.typename : '产品简介',
      emoji: '🍜',
      gradient: const <Color>[Color(0xFFFFF1F0), Color(0xFFFFE7E3)],
      soldOut: dish.isSoldOut,
      mprice1: data.mprice1 > 0 ? data.mprice1 : dish.mprice1,
      mprice2: dish.mprice2,
      mprice3: dish.mprice3,
      dscflag: dish.dscflag,
      presentflag: dish.presentflag,
      chooseqtyflag: dish.chooseqtyflag,
      minsaleflag: dish.minsaleflag,
      moreeatflag: dish.moreeatflag,
      printflag: dish.printflag,
      labelflag: dish.labelflag,
      barcode: dish.barcode,
      code: dish.code,
      inprice: dish.inprice,
      servicefeeflag: dish.servicefeeflag,
      sellclearflag: dish.sellclearflag,
      stockqty: dish.stockqty,
      curflag: dish.curflag,
      specflag: dish.specflag,
      cookflag: dish.cookflag,
    );
    setState(() {
      final String key = '${product.id}_$specText';
      // 必点菜行数量独立管理（对齐 smdcapp 必点行 mustflag=1 不参与普通加购合并）；
      // 第N份促销拆分行不参与合并
      final int index = _cartItems.indexWhere(
          (CartItem item) => item.uniqueKey == key && item.mustflag != 1 && !item.isNthPromo);
      if (index >= 0) {
        _setCartItemQty(_cartItems[index], _cartItems[index].qtyValue + quantity);
      } else {
        final CartItem item = CartItem(
          product: product,
          specText: specText,
          extraPrice: wholeExtra,
        );
        _setCartItemQty(item, quantity);
        item.unitCookExtra = data.unitExtra;
        item.typeid = dish.typeid;
        item.typename = dish.typename;
        item.unit = dish.unit;
        // 规格与做法分列存储，下单时按 smdcapp 字段分别上传
        item.specName = data.specName;
        item.specid = data.specid;
        item.cookText = data.cookText;
        item.cooks = List<SelectedCook>.from(data.cooks);
        PromotionManager.instance.applyToCartItem(item);
        MemberPriceUtils.applyToItem(item, _member);
        _cartItems.add(item);
      }
      _applyNthDiscount();
      _rebuildCountMap();
    });
    _cartBadgeController.forward(from: 0);
  }

  /// 打开规格做法弹窗（对齐 smdcapp: 先调 getProductCookSpec 接口获取规格数据）
  Future<void> _openSpecSheet(DishProduct dish) async {
    if (!_ensureSaleTime(dish)) return;
    try {
      // 显示加载中
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ),
      );
      // R4/R5：打开规格弹窗前实时校验停用/改价，避免 Web 改价后仍按原价下单
      await _refreshRealtimeSnapshot(dish.typeid, force: true);
      if (!mounted) return;
      final _RealtimeProductSnapshot? snapshot = _realtimeSnapshots[dish.typeid];
      final DishProduct? latest = snapshot?.products[dish.productid];
      if (snapshot != null && (latest == null || latest.isDisabled)) {
        Navigator.of(context).pop(); // 关闭 loading
        Toast.show('菜品【${dish.name}】已停用，无法点餐');
        return;
      }
      // 商品主价以实时快照为准；规格/做法价由 getProductCookSpec 实时返回
      final DishProduct effectiveDish = latest ?? dish;
      final DishSpecData specData =
          await OrderRepository.fetchProductCookSpec(effectiveDish.productid);
      if (!mounted) return;
      Navigator.of(context).pop(); // 关闭 loading

      if (specData.specdata.isEmpty && specData.cookdata.isEmpty) {
        // 无规格做法数据，直接加购
        _addToCart(effectiveDish);
        return;
      }

      if ((effectiveDish.sellprice - dish.sellprice).abs() > 0.005) {
        Toast.show(
            '菜品【${dish.name}】价格已更新为 ¥${_fmtPrice(effectiveDish.sellprice)}');
      }

      await SpecCookSheet.show(
        context,
        product: effectiveDish,
        specData: specData,
        onAddToCart: (SpecCookSubmit data) {
          _addSpecToCart(effectiveDish, data);
        },
        onBuyNow: (SpecCookSubmit data) {
          _addSpecToCart(effectiveDish, data);
          _goConfirm();
        },
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // 关闭 loading
      Toast.show('获取规格信息失败');
    }
  }

  /// 打开套餐弹窗（对齐 smdcapp: 先调 getProductComb 接口获取套餐详情）
  Future<void> _openSetMealSheet(DishProduct dish) async {
    if (!_ensureSaleTime(dish)) return;
    try {
      // 显示加载中
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ),
      );
      final ComboMealData? comboData = await OrderRepository.fetchProductComb(dish.productid);
      if (!mounted) return;
      Navigator.of(context).pop(); // 关闭 loading

      if (comboData == null || comboData.prolist.isEmpty) {
        Toast.show('暂无套餐数据');
        return;
      }

      await SetMealSheet.show(
        context,
        product: dish,
        comboData: comboData,
        onAddToCart: (SetMealResult result) {
          _addComboToCart(dish, result);
        },
        onBuyNow: (SetMealResult result) {
          _addComboToCart(dish, result);
          _goConfirm();
        },
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // 关闭 loading
      Toast.show('获取套餐信息失败');
    }
  }

  /// 打开时价菜/称重菜弹窗（对齐 smdcapp showTimePricePop 链式逻辑）
  ///
  /// 业务逻辑对齐 smdcapp SelectProductFragment.tv_size.onClick：
  /// - curflag==1（时价菜）优先：先输价格；若同时 weighflag==1 再链式输重量
  /// - 仅 weighflag==1（称重菜）：输重量
  Future<void> _openTimePriceOrWeighSheet(DishProduct dish) async {
    if (!_ensureSaleTime(dish)) return;
    if (dish.isTimePrice) {
      // 时价菜：先输价格（对齐 smdcapp showTimePricePop(name+"-价格", 0, it)）
      final double? price = await TimePriceSheet.show(
        context,
        title: '${dish.name}-价格',
        type: 0,
        initValue: dish.sellprice,
      );
      if (price == null || !mounted) return;
      if (dish.isWeigh) {
        // 同时是称重菜：链式输重量（对齐 smdcapp type==0 回调中 weighflag==1 分支）
        final double? weight = await TimePriceSheet.show(
          context,
          title: '${dish.name}-重量',
          type: 1,
        );
        if (weight == null || !mounted) return;
        _addTimePriceWeighToCart(dish, price, weight);
      } else {
        _addTimePriceToCart(dish, price);
      }
    } else if (dish.isWeigh) {
      // 纯称重菜：输重量（对齐 smdcapp showTimePricePop(name+"-重量", 1, it)）
      final double? weight = await TimePriceSheet.show(
        context,
        title: '${dish.name}-重量',
        type: 1,
      );
      if (weight == null || !mounted) return;
      _addWeighToCart(dish, weight);
    }
  }

  /// 时价菜加购（对齐 smdcapp：cPrice=price、isChangePrice=true、selectNum=1）
  void _addTimePriceToCart(DishProduct dish, double price) {
    // 限点校验（对齐 smdcapp OrderModel.checkMaxqty）
    if (!_checkMaxSellQty(dish, dish.productid, 1)) return;
    final Product product = _toProduct(dish);
    setState(() {
      _cartItems.add(CartItem(
        product: product,
        quantity: 1,
      )..customPrice = price);
      _rebuildCountMap();
    });
    _cartBadgeController.forward(from: 0);
  }

  /// 称重菜加购（对齐 smdcapp：每次称重复制商品独立加购，weighNum=selectNum=重量）
  void _addWeighToCart(DishProduct dish, double weight) {
    // 限点校验（对齐 smdcapp OrderModel.checkMaxqty，称重菜按重量计）
    if (!_checkMaxSellQty(dish, dish.productid, weight)) return;
    final Product product = _toProduct(dish);
    setState(() {
      _cartItems.add(CartItem(
        product: product,
        quantity: 1,
        weighNum: weight,
      ));
      _rebuildCountMap();
    });
    _cartBadgeController.forward(from: 0);
  }

  /// 时价+称重菜加购（对齐 smdcapp：cPrice=price 且 weighNum=重量，总价=价格×重量）
  void _addTimePriceWeighToCart(DishProduct dish, double price, double weight) {
    // 限点校验（对齐 smdcapp OrderModel.checkMaxqty，称重菜按重量计）
    if (!_checkMaxSellQty(dish, dish.productid, weight)) return;
    final Product product = _toProduct(dish);
    setState(() {
      _cartItems.add(CartItem(
        product: product,
        quantity: 1,
        weighNum: weight,
      )..customPrice = price);
      _rebuildCountMap();
    });
    _cartBadgeController.forward(from: 0);
  }

  /// 套餐商品加购（对齐 smdcapp 套餐加入购物车逻辑）
  void _addComboToCart(DishProduct dish, SetMealResult result) {
    // 限点校验（对齐 smdcapp OrderModel.checkMaxqty：已下单 + 购物车 + 本次增量）
    if (!_checkMaxSellQty(dish, dish.productid, result.quantity.toDouble())) return;
    final Product product = Product(
      id: dish.productid,
      name: dish.name,
      price: result.unitPrice,
      desc: dish.typename.isNotEmpty ? dish.typename : '套餐',
      emoji: '🍱',
      gradient: const <Color>[Color(0xFFE8EAF6), Color(0xFFC5CAE9)],
      soldOut: dish.isSoldOut,
      mprice1: dish.mprice1,
      mprice2: dish.mprice2,
      mprice3: dish.mprice3,
      dscflag: dish.dscflag,
      presentflag: dish.presentflag,
      chooseqtyflag: dish.chooseqtyflag,
      minsaleflag: dish.minsaleflag,
      moreeatflag: dish.moreeatflag,
      printflag: dish.printflag,
      labelflag: dish.labelflag,
      barcode: dish.barcode,
      code: dish.code,
      inprice: dish.inprice,
      servicefeeflag: dish.servicefeeflag,
      sellclearflag: dish.sellclearflag,
      stockqty: dish.stockqty,
      curflag: dish.curflag,
      specflag: dish.specflag,
      cookflag: dish.cookflag,
    );
    setState(() {
      final String key = '${product.id}_${result.specText}';
      // 必点菜行数量独立管理（对齐 smdcapp 必点行 mustflag=1 不参与普通加购合并）；
      // 第N份促销拆分行不参与合并
      final int index = _cartItems.indexWhere(
          (CartItem item) => item.uniqueKey == key && item.mustflag != 1 && !item.isNthPromo);
      if (index >= 0) {
        _cartItems[index].quantity += result.quantity;
      } else {
        _cartItems.add(CartItem(
          product: product,
          quantity: result.quantity,
          specText: result.specText,
          extraPrice: result.combAddAmt,
          combItems: result.selectedItems,
        )
          ..typeid = dish.typeid
          ..typename = dish.typename
          ..unit = dish.unit);
      }
      _applyNthDiscount();
      _rebuildCountMap();
    });
    _cartBadgeController.forward(from: 0);
  }

  /// 展开购物车面板
  void _openCartPanel() {
    if (_cartItems.isEmpty) {
      Toast.show('购物车还是空的，先选几个菜吧');
      return;
    }
    CartPanelSheet.show(
      context,
      cartItems: _cartItems,
      onAdd: (CartItem item) async {
        final DishProduct? dish = _findDishProduct(item.product.id);
        final double step = dish?.addQty ?? 1;
        // 对齐 smdcapp checkQtyValid：第N份促销拆分行不能直接加数量
        if (item.isNthPromo) {
          Toast.show('促销商品不能操作');
          return;
        }
        // 限点校验（对齐 smdcapp ShoppingCartPopup img_add → OrderModel.checkMaxqty）
        if (!_checkMaxSellQty(dish, item.product.id, step, unitFallback: item.unit)) return;
        // R73：购物车加数量实时校验沽清
        final double? left = _guQingLeftMap[item.product.id];
        if (left != null && item.qtyValue + step > left) {
          Toast.show('库存不足，剩余${_fmtQty(left)}');
          return;
        }
        // 必点菜加量：超出方案要求数量时二次确认（文案对齐 smdcapp MustUtil.mustHint）
        if (item.mustflag == 1) {
          final String? hint = _mustOverQtyHint(item, step);
          if (hint != null) {
            final bool ok = await ConfirmDialog.show(context, content: hint);
            if (!ok || !mounted) return;
          }
        }
        setState(() {
          _setCartItemQty(item, item.qtyValue + step);
          _applyNthDiscount();
          _rebuildCountMap();
        });
      },
      onRemove: (CartItem item) {
        // 必点菜数量受规则约束，不允许减少
        if (item.mustflag == 1) {
          Toast.show('必点菜不能减少数量');
          return;
        }
        final DishProduct? dish = _findDishProduct(item.product.id);
        final double start = dish?.startQty ?? 1;
        final double add = dish?.addQty ?? 1;
        final double next = double.parse((item.qtyValue - add).toStringAsFixed(3));
        setState(() {
          if (item.qtyValue <= start || next < start) {
            _cartItems.remove(item);
          } else {
            _setCartItemQty(item, next);
          }
          _applyNthDiscount();
          _rebuildCountMap();
        });
      },
      onClear: () {
        setState(() {
          // R56：清空待下单行（含必点菜），对齐 smdcapp clearCartHint 删除 id==0 的行；
          // 清空后本次点菜不再自动补回必点菜
          _cartItems.removeWhere((CartItem c) => c.orderedAmt == null);
          _applyNthDiscount();
          _rebuildCountMap();
        });
        Navigator.of(context).pop();
      },
      onItemChanged: (CartItem item) {
        setState(() {
          _applyNthDiscount();
          _rebuildCountMap();
        });
      },
      onDelete: (CartItem item) {
        // 对齐 smdcapp handleRemoveProduct：固定必点菜不能删除
        if (item.mustflag == 1 && item.mustType == 0) {
          Toast.show('必点菜不能删除');
          return;
        }
        setState(() {
          _cartItems.remove(item);
          _applyNthDiscount();
          _rebuildCountMap();
        });
        if (_cartItems.isEmpty) {
          Navigator.of(context).pop();
        }
      },
      onEditQty: _editCartQty,
    );
  }

  /// 编辑购物车数量（R4：支持小数，称重菜编辑重量）
  Future<void> _editCartQty(CartItem item) async {
    // 对齐 smdcapp checkInputQtyValid：第N份促销拆分行不能单独改数量
    if (item.isNthPromo) {
      Toast.show('第N份促销商品不能操作');
      return;
    }
    final String? result = await InputDialog.show(
      context,
      title: item.displayName,
      hintText: item.isWeigh ? '请输入重量' : '请输入数量',
      initialValue: item.isWeigh ? _fmtQty(item.weighNum) : _fmtQty(item.qtyValue),
      maxLines: 1,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,3}')),
      ],
      suffixText: item.unit,
      autoSelectAll: true,
      submitOnEnter: true,
    );
    if (result == null || !mounted) return;
    final double? value = double.tryParse(result);
    if (value == null || value <= 0) return;
    // R73：手动修改数量同样校验沽清剩余
    final double? left = _guQingLeftMap[item.product.id];
    final double nextQty = item.isWeigh ? value : value;
    if (left != null && nextQty > left) {
      Toast.show('库存不足，剩余${_fmtQty(left)}');
      return;
    }
    // 限点校验（对齐 smdcapp CartActionHandler 手动改数量：
    // 已下单 + 除当前行外购物车 + 新数量 ≤ maxsellqty）
    final DishProduct? dish = _findDishProduct(item.product.id);
    if (!_checkMaxSellQty(
      dish,
      item.product.id,
      nextQty,
      cartQtyOverride: _cartQtyOf(item.product.id, exclude: item),
      unitFallback: item.unit,
    )) {
      return;
    }
    // 必点菜调大数量：超出方案要求数量时二次确认（文案对齐 smdcapp MustUtil.mustHint）
    if (item.mustflag == 1 && nextQty > item.qtyValue) {
      final String? hint = _mustOverQtyHint(item, nextQty - item.qtyValue);
      if (hint != null) {
        final bool ok = await ConfirmDialog.show(context, content: hint);
        if (!ok || !mounted) return;
      }
    }
    setState(() {
      if (item.isWeigh) {
        item.weighNum = value;
      } else {
        item.quantity = value.floor();
        item.extraQty = value - item.quantity;
      }
      _applyNthDiscount();
      _rebuildCountMap();
    });
  }

  /// 减少（对齐 smdcapp checkQtyValid：必点菜不能操作）
  void _removeFromCart(DishProduct dish) {
    setState(() {
      // 优先减非必点、非促销的普通行，避免普通减购触碰必点菜/第N份促销行
      int index = _cartItems.indexWhere((CartItem item) =>
          item.product.id == dish.productid && item.mustflag != 1 && !item.isNthPromo);
      if (index < 0) {
        // 只剩促销行时允许减促销行（下一轮重算会合并还原）
        index = _cartItems
            .indexWhere((CartItem item) => item.product.id == dish.productid && item.mustflag != 1);
      }
      if (index < 0) {
        final int mustIndex =
            _cartItems.indexWhere((CartItem item) => item.product.id == dish.productid);
        if (mustIndex >= 0) {
          Toast.show('必点菜不能操作');
        }
        return;
      }
      // 起售/增售数量（对齐 smdcapp SelectProductFragment：减后低于起售数量则直接删除）
      final double start = dish.startQty;
      final double add = dish.addQty;
      final double rowQty = _cartItems[index].qtyValue;
      final double next = double.parse((rowQty - add).toStringAsFixed(3));
      if (rowQty <= start || next < start) {
        _cartItems.removeAt(index);
      } else {
        _setCartItemQty(_cartItems[index], next);
      }
      _applyNthDiscount();
      _rebuildCountMap();
    });
  }

  /// 将 DishProduct 转为购物车使用的 Product 模型
  Product _toProduct(DishProduct dish) {
    return Product(
      id: dish.productid,
      name: dish.name,
      price: dish.sellprice,
      desc: dish.typename.isNotEmpty ? dish.typename : '产品简介',
      emoji: '🍜',
      gradient: const <Color>[Color(0xFFFFF1F0), Color(0xFFFFE7E3)],
      soldOut: dish.isSoldOut,
      mprice1: dish.mprice1,
      mprice2: dish.mprice2,
      mprice3: dish.mprice3,
      dscflag: dish.dscflag,
      presentflag: dish.presentflag,
      chooseqtyflag: dish.chooseqtyflag,
      minsaleflag: dish.minsaleflag,
      moreeatflag: dish.moreeatflag,
      printflag: dish.printflag,
      labelflag: dish.labelflag,
      barcode: dish.barcode,
      code: dish.code,
      inprice: dish.inprice,
      servicefeeflag: dish.servicefeeflag,
      sellclearflag: dish.sellclearflag,
      stockqty: dish.stockqty,
      curflag: dish.curflag,
      specflag: dish.specflag,
      cookflag: dish.cookflag,
    );
  }

  /// 跳转订单确认页
  Future<void> _goConfirm() async {
    if (_cartItems.isEmpty) {
      Toast.show('购物车还是空的，先选几个菜吧');
      return;
    }
    // 可选必点菜校验（对齐 smdcapp goDownActivity → CartGoodsModel.addMust(true) →
    // ProductMustValidator(isCheckOptional=true)：不满足时弹可选必点菜弹窗）
    final bool mustOk = await _ensureOptionalMustSelected();
    if (!mustOk || !mounted) return;
    // 固定/可选必点菜下单校验（对齐 smdcapp DishesHomeAct2.toCheckActivity →
    // MustHelper.check(mustBean, personNum, detailList, 1)：checkflag==1 时不足/超额弹窗，取消则拦截）
    final bool mustCheckOk = await _checkMustBeforeOrder();
    if (!mustCheckOk || !mounted) return;
    // 去下单库存校验（对齐 smdcapp DishesHomeAct2.toCheckActivity →
    // OrderProcessor.postDown(checkStock=true)：校验发生在跳转确认页之前）
    if (_checkingStock) return;
    _checkingStock = true;
    final bool stockOk;
    try {
      stockOk = await checkStockBeforeOrder(
        context,
        _cartItems,
        onChanged: () {
          if (!mounted) return;
          setState(_rebuildCountMap);
          _cartBadgeController.forward(from: 0);
        },
      );
    } finally {
      _checkingStock = false;
    }
    if (!stockOk || !mounted) return;
    NavigatorUtils.push(
      context,
      Routes.orderConfirmPage,
      arguments: <String, dynamic>{
        'tableName': widget.tableName,
        'persons': widget.persons,
        // 对齐 smdcapp AwaitOrderFragment.data()：待下单列表 = 购物车全量（含必点菜）
        'cartItems': _cartItems,
        'tableId': widget.tableId,
        'tableCode': widget.tableCode,
        'saleid': widget.saleid,
        'serverId': widget.serverId,
        'serverName': widget.serverName,
        'remark': widget.remark,
        'tableJson': widget.tableJson,
        'fastMode': widget.fastMode,
      },
    );
  }

  /// 可选必点菜校验与选择（对齐 smdcapp MustHelper.checkOptionalMandatory +
  /// ProductMustValidator → MustPopup2）
  ///
  /// 已满足返回 true 直接下单；未满足时弹出可选必点菜弹窗：
  /// - 用户选好点"加入购物车"→ 选中项加入购物车（mustflag=1、mustType=1、
  ///   数量 = 选项数×每份必点数量，对齐 processMustProduct），返回 true 继续下单
  /// - 关闭弹窗取消 → 提示"可选必点菜未选择"，返回 false 拦截本次下单
  Future<bool> _ensureOptionalMustSelected() async {
    final List<Map<String, dynamic>> optionalGroups = _mustGroups
        .where((Map<String, dynamic> g) =>
            _mustToInt(g['mustrule']) == 1 &&
            g['mustproductlist'] is List &&
            (g['mustproductlist'] as List).isNotEmpty)
        .toList();
    if (optionalGroups.isEmpty) return true;
    if (_isOptionalMustSatisfied(optionalGroups)) return true;

    // 回显购物车已有的可选必点菜（对齐 MustPopup2：可选必点行 qty>0 按 productid 匹配）
    final Map<String, double> preselected = <String, double>{};
    for (final CartItem item in _cartItems) {
      if (item.mustflag == 1 && item.mustType == 1 && !item.isRefunded && item.quantity > 0) {
        preselected[item.product.id] = (preselected[item.product.id] ?? 0) + item.quantity;
      }
    }

    final List<MustSelectResult>? selected = await MustSelectSheet.show(
      context,
      groups: optionalGroups,
      personNum: _currentPersonNum(),
      preselected: preselected,
    );
    if (selected == null) {
      // 取消选择 → 拦截本次下单（对齐 smdcapp Interrupted"可选必点菜未选择"）
      Toast.show('可选必点菜未选择');
      return false;
    }
    if (selected.isEmpty || !mounted) return true;
    setState(() {
      for (final MustSelectResult result in selected) {
        _cartItems.add(_mustProductToCartItem(result.raw, result.qty, mustType: 1));
      }
      _applyNthDiscount();
      _rebuildCountMap();
    });
    _cartBadgeController.forward(from: 0);
    return true;
  }

  /// 当前桌台人数（优先 tmp.personnum，回退开台人数）
  int _currentPersonNum() {
    final Map<String, dynamic>? tmp = widget.tableJson?['tmp'] as Map<String, dynamic>?;
    final int tmpPerson = _mustToInt(tmp?['personnum']);
    return tmpPerson > 0 ? tmpPerson : _persons;
  }

  /// smdcapp MustHelper.check 下单校验：checkflag==1 的方案组数量不足/超额时弹确认框，
  /// 点「取消」拦截本次去下单，点「继续」放行。
  Future<bool> _checkMustBeforeOrder() async {
    List<Map<String, dynamic>> groups = _mustGroups;
    if (groups.isEmpty) {
      final String areaid = widget.tableJson?['areaid']?.toString() ?? '';
      groups = await OrderRepository.fetchMustDishesFromLocal(areaid: areaid);
      if (!mounted) return false;
      if (groups.isNotEmpty) _mustGroups = groups;
    }
    if (groups.isEmpty) return true;
    final String msg = MustCheckUtils.checkMustMessage(
      groups: groups,
      personNum: _currentPersonNum(),
      rows: MustCheckUtils.buildCheckRows(
        placedRows: _placedRawRows,
        pendingItems: _cartItems,
        masterMode: ConnectionManager.pcAlive,
      ),
    ) ?? '';
    if (msg.isEmpty) return true;
    return ConfirmDialog.show(
      context,
      content: msg,
      cancelText: '取消',
      confirmText: '继续',
      barrierDismissible: false,
    );
  }

  /// 可选必点菜是否已满足（对齐 smdcapp MustHelper.checkOptionalMandatory）
  ///
  /// 每组按「已点数量 / 每份必点数量」累加选项数，总选项数需 ≥ 要求项数
  /// （musttype==0 每人必点取人数，否则取 1）。
  bool _isOptionalMustSatisfied(List<Map<String, dynamic>> optionalGroups) {
    final int personNum = _currentPersonNum();
    for (final Map<String, dynamic> group in optionalGroups) {
      final dynamic rawList = group['mustproductlist'];
      if (rawList is! List || rawList.isEmpty) continue;
      final double required =
          _mustToInt(group['musttype']) == 0 ? (personNum < 1 ? 1 : personNum).toDouble() : 1.0;
      double totalSelections = 0;
      for (final dynamic raw in rawList) {
        if (raw is! Map<String, dynamic>) continue;
        final String pid = raw['productid']?.toString() ?? '';
        if (pid.isEmpty) continue;
        final double baseQty = _mustToDouble(raw['mustqty']);
        final double per = baseQty > 0 ? baseQty : 1.0;
        final double inCartQty = _cartItems
            .where((CartItem c) => c.product.id == pid && !c.isRefunded)
            .fold(0.0, (double s, CartItem c) => s + c.qtyValue);
        totalSelections += inCartQty / per;
      }
      if (totalSelections < required) return false;
    }
    return true;
  }

  // ==================== 搜索与扫码 ====================

  /// 搜索过滤（按名称/条码/助记码匹配）
  void _onSearchChanged(String value) {
    setState(() {
      _searchKeyword = value.trim();
    });
    // 搜索态隐藏二级分类栏；列表回到顶部，同步重置一级/二级分类高亮
    _activeCategoryIndex.value = 0;
    _scrollCategoryToVisible(0);
    _activeSubTypeId.value = _searchKeyword.isEmpty ? _defaultSubTypeId(0) : null;
    // 搜索时重置滚动位置
    if (_searchKeyword.isNotEmpty && _listScrollController.hasClients) {
      _isProgrammaticScroll = true;
      _listScrollController.jumpTo(0);
      _isProgrammaticScroll = false;
    }
  }

  /// 判断商品是否匹配搜索关键词
  bool _matchSearch(DishProduct product) {
    if (_searchKeyword.isEmpty) return true;
    final String kw = _searchKeyword.toLowerCase();
    return product.name.toLowerCase().contains(kw) ||
        product.barcode.toLowerCase().contains(kw) ||
        product.helpcode.toLowerCase().contains(kw);
  }

  /// 调用摄像头扫描条码（对齐 ylx-boos-flutter scan_price 流程）
  /// 对齐 smdcapp SearchActivity: setting_product_is_scans 开启时，扫码加购后自动继续扫码
  Future<void> _scanBarcode() async {
    if (Device.isMobile) {
      NavigatorUtils.unfocus();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      final Object? code = await Navigator.push(
        context,
        MaterialPageRoute<Object>(builder: (_) => const BarcodeScannerPage()),
      );
      if (code == null || !mounted) return;
      _searchController.text = code.toString();
      _onSearchChanged(code.toString());
      // 对齐 smdcapp: if (SpUtils.isProductScans()) { delay(700); goScan() }
      final bool continuousScan = SpUtil.getBool('setting_product_is_scans') ?? false;
      if (continuousScan) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (mounted) _scanBarcode();
      }
    } else {
      Toast.show('当前平台暂不支持扫码');
    }
  }

  // ==================== UI构建 ====================

  /// 顶部导航栏（对齐 smdcapp DishesHomeAct2：快餐模式标题“快餐点餐”+模式切换图标，正餐模式显示返回按钮）
  ///
  /// 快餐模式布局对齐 smdcapp 截图：标题(左) + 搜索框(中) + 切换图标(右) 同行
  Widget _buildAppBar(bool isDark) {
    if (widget.fastMode) {
      return _buildFastModeAppBar(isDark);
    }
    return ColoredBox(
      color: isDark ? const Color(0xFF242526) : Colors.white,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 46,
          child: Stack(
            children: <Widget>[
              Positioned(
                left: 4,
                top: 0,
                bottom: 0,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  icon: Icon(
                    Icons.arrow_back_ios_new,
                    size: 18,
                    color: isDark ? Colors.white : const Color(0xFF1D2129),
                  ),
                  onPressed: () => NavigatorUtils.goBack(context),
                ),
              ),
              Center(
                child: Text(
                  '点菜',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1D2129),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 快餐模式顶栏（对齐 smdcapp DishesHomeAct2：左侧设置入口 + 标题“快餐点餐” + 右侧模式切换图标）
  Widget _buildFastModeAppBar(bool isDark) {
    return ColoredBox(
      color: isDark ? const Color(0xFF242526) : Colors.white,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 46,
          child: Stack(
            children: <Widget>[
              // 左侧: 设置入口（对齐 smdcapp ivSetting → PersonalCenterActivity）
              Positioned(
                left: 8,
                top: 0,
                bottom: 0,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                  iconSize: 22,
                  color: isDark ? Colors.white : const Color(0xFF4E5969),
                  icon: const Icon(Icons.menu),
                  onPressed: () => NavigatorUtils.push(context, SettingRouter.personalCenterPage),
                ),
              ),
              // 中间: 标题（对齐 smdcapp titleTextView “快餐点餐”）
              Center(
                child: Text(
                  '快餐点餐',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1D2129),
                  ),
                ),
              ),
              // 右侧: 模式切换图标（对齐 smdcapp imgSx：仅后台为快餐的商户不可见，
              // 后台正餐但当前切到快餐时才显示切换入口）
              if (!StoreModeUtils.isBusinessFastMode())
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: 0,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                    icon: Image.asset(
                      'assets/images/data_change.png',
                      width: 20,
                      height: 20,
                    ),
                    onPressed: _showModeSwitchSheet,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 模式切换弹窗（对齐 smdcapp DishesHomeAct2.showModel → CutModelPopup）
  ///
  /// 正餐模式：返回桌台页（对齐 smdcapp TableInfoActivity.startActivity + finish）
  /// 快餐模式：提示已是快餐模式（对齐 smdcapp "当前已经是快餐模式"）
  void _showModeSwitchSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CutModelSheet(
        onSelected: (int mode) {
          if (mode == StoreModeUtils.storeModelNormal) {
            // 切换正餐模式：清除购物车 + 返回桌台页（对齐 smdcapp cartModel.setNullData + finish）
            StoreModeUtils.putCurrentStoreModel(StoreModeUtils.storeModelNormal);
            Toast.show('切换正餐模式成功');
            Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
          } else if (mode == StoreModeUtils.storeModelFast) {
            Toast.show('当前已经是快餐模式');
          }
        },
      ),
    );
  }

  // ==================== 更多操作（对齐 smdcapp DishesHomeAct2.showMore） ====================

  /// 更多操作弹窗（对齐 smdcapp showMore → DishesMorePopup：录临时菜 / 团券核销）
  Future<void> _showMoreSheet() async {
    final String? name = await DishesMoreSheet.show(context);
    if (name == null || !mounted) return;
    if (name == DishesMoreSheet.nameAddTempProduct) {
      await _showTempDishSheet();
    } else if (name == DishesMoreSheet.nameVerificationTuanCoupon) {
      await _onVerifyCoupon();
    }
  }

  /// 录临时菜（对齐 smdcapp tempDishes → TemporaryDishesPop2 确认后 addCart）
  Future<void> _showTempDishSheet() async {
    final TemporaryDishResult? r = await TemporaryDishSheet.show(context);
    if (r == null || !mounted) return;
    setState(() {
      final CartItem item = CartItem(
        product: Product(
          // 临时菜固定商品ID（对齐 smdcapp OrderModel.getTempProductID）
          id: '00000000000000000000',
          name: r.name,
          // 做法数量加价(ptype=2)并入单价，整份加价走 extraPrice（与规格商品口径一致）
          price: r.price + r.cookUnitExtra,
          desc: r.typename.isNotEmpty ? r.typename : '临时菜',
          dscflag: r.tpdscflag,
          // R10：临时菜选择出品档口后需要厨打/杯贴，否则下单不出出品单/出品分单
          printflag: (r.tpdishid != '-1' || r.tpdishidzd != '-1') ? 1 : 0,
          labelflag: (r.tpdishid != '-1' || r.tpdishidzd != '-1') ? 1 : 0,
        ),
        quantity: r.qty,
        specText: r.cookText,
        extraPrice: r.cookExtra,
      )
        ..tpdishflag = 1
        ..tpdscflag = r.tpdscflag
        ..tpdishid = r.tpdishid
        ..tpdishidzd = r.tpdishidzd
        ..unit = r.unit
        ..typeid = r.typeid
        ..typename = r.typename
        // R11：单独保存做法文本，下单时上传 cooktext（此前只写 specText 导致做法丢失）
        ..cookText = r.cookText
        ..remark = r.remark;
      _cartItems.add(item);
      _rebuildCountMap();
    });
    _cartBadgeController.forward(from: 0);
    if (r.goOrder) _goConfirm();
  }

  /// 团券核销（对齐 smdcapp showMore NAME_VERIFICATION_TUAN_COUPUN 分支校验）
  Future<void> _onVerifyCoupon() async {
    // 购物车有未落单商品拦截（对齐 smdcapp getPendingList().isNotEmpty）
    if (_cartItems.any((CartItem c) => !c.isRefunded)) {
      Toast.show('当前购物车有未落单商品，请先下单');
      return;
    }
    // 正餐模式桌台信息校验（对齐 smdcapp：提示后仍继续弹窗）
    if (StoreModeUtils.getCurrentStoreModel() == StoreModeUtils.storeModelNormal &&
        widget.tableJson == null) {
      Toast.show('桌台信息为空，请刷新数据后再试');
    }
    final VerifyDishesResult? result = await VerifyDishesSheet.show(context);
    if (result == null || !mounted) return;
    await _handleVerifyResult(result);
  }

  /// 团券核销选择完成（对齐 smdcapp DishesHomeAct2.onVerifyDishesEvent）
  ///
  /// 流程：数量乘券张数 → 生成 querytoken → 调 /douyin/prepare 核销 →
  /// 成功后选中商品加购物车（douyinflag=1 + querytoken 绑定）。
  Future<void> _handleVerifyResult(VerifyDishesResult result) async {
    final Map<String, dynamic> bean = result.coupon;
    if (bean.isEmpty) {
      Toast.show('团券信息为空');
      return;
    }
    final String businesstype = bean['businesstype']?.toString() ?? '';
    if (businesstype.isEmpty) {
      Toast.show('团券类型不能为空');
      return;
    }
    if (result.selectedDetails.isEmpty) {
      Toast.show('团券商品不能为空');
      return;
    }

    // 真实券数量（对齐 smdcapp verifyBean.realcount：弹窗核销数量步进器结果）
    final double realcount = result.realcount > 0
        ? result.realcount
        : (double.tryParse(bean['realcount']?.toString() ?? '') ??
            (double.tryParse(bean['count']?.toString() ?? '') ?? 1));
    // 核销凭证只取前 realcount 张（对齐 smdcapp certificates.take(realcount) + 逗号拼接；
    // 原实现 List.toString 会带上 [ ] 与空格，服务端无法识别）
    final List<String> certs = <String>[];
    final dynamic rawCerts = bean['certificates'];
    if (rawCerts is List) {
      for (final dynamic c in rawCerts) {
        final String v = c?.toString() ?? '';
        if (v.isNotEmpty) certs.add(v);
      }
    }
    final int certCount = realcount >= 1 ? realcount.floor() : 1;
    final String certificatesText = certs.isNotEmpty
        ? certs.take(certCount).join(',')
        : (bean['certificates']?.toString() ?? '');
    final String querytoken = _genDouyinOnlyId();

    final Map<String, dynamic>? tmp = widget.tableJson?['tmp'] as Map<String, dynamic>?;
    final String saleid = tmp?['saleid']?.toString() ?? widget.saleid;
    final String billno = tmp?['localbillno']?.toString() ?? '';

    // loading（对齐 smdcapp showLoding）
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: SizedBox(
          width: 36,
          height: 36,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
      ),
    );
    try {
      // 核销（对齐 smdcapp OrderRepository.prepareVerify → /douyin/prepare）
      final Map<String, dynamic> resp = await requestForm(
        HttpApi.douyinPrepare,
        <String, dynamic>{
          'verify_token': bean['verify_token']?.toString() ?? '',
          'order_id': bean['order_id']?.toString() ?? '',
          'certificates': certificatesText,
          'saleid': saleid,
          'billno': billno,
          'cashid': UserHelper.getUserid(),
          'cashname': UserHelper.getName(),
          'marketcode': bean['code']?.toString() ?? '',
          'marketname': bean['name']?.toString() ?? '',
          'dytype': bean['dytype']?.toString() ?? '1',
          'productprice': (double.tryParse(bean['dealprice']?.toString() ?? '') ?? 0).toString(),
          'businesstype': businesstype,
        },
        showError: false,
      );
      if (!mounted) return;
      Navigator.of(context).pop(); // 关闭 loading
      // 对齐 smdcapp prepareVerify：data 为空 → “核销失败：券核销id为空”
      final dynamic data = resp['data'] ?? resp['Data'];
      if (data is! List || data.isEmpty) {
        Toast.show('核销失败：券核销id为空');
        return;
      }

      // 核销成功：选中商品加购物车（对齐 smdcapp onVerifyDishesEvent 加购分支）
      setState(() {
        for (final Map<String, dynamic> d in result.selectedDetails) {
          final double qty = (double.tryParse(d['qty']?.toString() ?? '') ?? 1) * realcount;
          final bool isComb = d['combflag']?.toString() == '1';
          final List<ComboSelectedItem> combItems = <ComboSelectedItem>[];
          if (isComb) {
            // 套餐明细默认选中 defflag==1 项（对齐 smdcapp VerifyDishesPopup3 默认选中逻辑）
            final dynamic grouplist = d['grouplist'];
            if (grouplist is List) {
              for (final dynamic g in grouplist) {
                if (g is! Map<String, dynamic>) continue;
                if (g['defflag']?.toString() != '1') continue;
                combItems.add(ComboSelectedItem(
                  productid: g['productid']?.toString() ?? '',
                  productname: g['productname']?.toString() ?? '',
                  qty: double.tryParse(g['qty']?.toString() ?? '') ?? 1,
                  groupid: g['groupid']?.toString() ?? '',
                  specid: g['specid']?.toString() ?? '',
                  specname: g['specname']?.toString() ?? '',
                  sellprice: double.tryParse(g['price']?.toString() ?? '') ?? 0,
                  unit: g['unit']?.toString() ?? '',
                  typeid: g['typeid']?.toString() ?? '',
                  typename: g['typename']?.toString() ?? '',
                  productcode: g['productcode']?.toString() ?? '',
                  curflag: _mustToInt(g['curflag']),
                ));
              }
            }
          }
          final String specName = d['specname']?.toString() ?? '';
          final String cookText = d['cookText']?.toString() ?? '';
          final List<SelectedCook> selectedCooks = parseSelectedCooks(d['cooklist']);
          final CartItem item = CartItem(
            product: Product(
              id: d['productid']?.toString() ?? '',
              name: d['productname']?.toString() ?? '',
              price: double.tryParse(d['price']?.toString() ?? '') ?? 0,
              dscflag: 1,
              barcode: d['productcode']?.toString() ?? '',
              code: d['productno']?.toString() ?? '',
              inprice: _mustToDouble(d['costprice']),
              servicefeeflag: _mustToInt(d['servicefeeflag']),
              sellclearflag: _mustToInt(d['sellclearflag']),
              stockqty: _mustToDouble(d['stockqty']),
              curflag: _mustToInt(d['curflag']),
              specflag: _mustToInt(d['specflag']),
              cookflag: _mustToInt(d['cookflag']),
              moreeatflag: _mustToInt(d['moreeatflag']),
              minsaleflag: _mustToInt(d['minsaleflag']),
            ),
            quantity: qty.toInt() < 1 ? 1 : qty.toInt(),
            specText: <String>[specName, cookText].where((String s) => s.isNotEmpty).join('、'),
            extraPrice: _mustToDouble(d['cookWholeExtra']),
            combItems: combItems,
          )
            ..douyinflag = 1
            ..querytoken = querytoken
            ..typeid = d['typeid']?.toString() ?? ''
            ..typename = d['typename']?.toString() ?? ''
            ..unit = d['unit']?.toString() ?? ''
            ..specName = specName
            ..specid = d['specid']?.toString() ?? ''
            ..cookText = cookText
            ..cooks = selectedCooks
            ..unitCookExtra = _mustToDouble(d['cookUnitExtra']);
          _cartItems.add(item);
        }
        _rebuildCountMap();
      });
      _cartBadgeController.forward(from: 0);
      Toast.show('券核销成功');
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // 关闭 loading
        // 对齐 smdcapp “${prepare},核销失败”（_ApiException.toString 即 retmsg）
        Toast.show('$e,核销失败');
      }
    }
  }

  /// 团券商品绑定唯一ID（对齐 smdcapp OrderModel.getDouyinonlyId：yyyyMMddHHmmss + 随机6位）
  String _genDouyinOnlyId() {
    final DateTime now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final String ts = '${now.year}${two(now.month)}${two(now.day)}'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    const String base = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final math.Random rnd = math.Random();
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i < 6; i++) {
      sb.write(base[rnd.nextInt(base.length)]);
    }
    return '$ts${sb.toString()}';
  }

  /// 桌台信息栏（桌台号 + 人数 + 搜索框 + 扫码按钮）
  ///
  /// 快餐模式无桌台信息（对齐 smdcapp 快餐模式不显示桌台行，仅显示搜索框）
  Widget _buildTableInfoBar(bool isDark) {
    if (widget.fastMode) {
      return Container(
        color: isDark ? const Color(0xFF242526) : Colors.white,
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
        child: _buildSearchField(isDark),
      );
    }
    return Container(
      color: isDark ? const Color(0xFF242526) : Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // 第一行：桌台信息
          Row(
            children: <Widget>[
              _InfoChip(
                iconAsset: 'assets/images/icon_table.png',
                label: widget.tableName,
                isDark: isDark,
              ),
              const SizedBox(width: 16),
              _InfoChip(
                iconAsset: 'assets/images/icon_people.png',
                label: '人数: $_persons',
                isDark: isDark,
              ),
              const SizedBox(width: 4),
              // 编辑图标（对齐 smdcapp DishesHomeAct2 ivEdit → showChangeTablePop）
              GestureDetector(
                onTap: _showEditTableInfoSheet,
                child: Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: isDark ? Colors.white70 : const Color(0xFF86909C),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _showMoreSheet,
                child: Text(
                  '更多>',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white70 : const Color(0xFF4E5969),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 第二行：搜索框
          _buildSearchField(isDark),
        ],
      ),
    );
  }

  /// 搜索框组件（Row 布局，扫码图标固定在最右侧不被挤动）
  Widget _buildSearchField(bool isDark) {
    // TextFieldTapRegion：整个搜索条视为输入区域内，点内部图标不触发收键盘
    return TextFieldTapRegion(
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF3A3C3D) : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: <Widget>[
            const SizedBox(width: 10),
            Icon(Icons.search,
                size: 18, color: isDark ? const Color(0xFF999999) : const Color(0xFF9CA3AF)),
            const SizedBox(width: 6),
            Flexible(
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                // 点搜索框以外的任意区域（空白、分类、菜品、底栏）收起键盘
                onTapOutside: (_) => NavigatorUtils.unfocus(),
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white : const Color(0xFF1D2129),
                ),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '请输入菜品名称或检索码',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: isDark ? const Color(0xFF666666) : const Color(0xFF9CA3AF),
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
            // 清除图标（仅有文本时显示，不会挤动扫描图标）
            if (_searchKeyword.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _searchController.clear();
                  _onSearchChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.cancel,
                      size: 16, color: isDark ? const Color(0xFF666666) : const Color(0xFFBDBDBD)),
                ),
              ),
            // 扫描图标（始终固定在最右侧）
            GestureDetector(
              onTap: _scanBarcode,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: SvgPicture.asset(
                  'assets/svg/scan.svg',
                  width: 20,
                  height: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 修改开台信息弹窗（对齐 smdcapp DishesHomeAct2.showChangeTablePop → TableOpenBottomV2Dialog 修改模式）
  Future<void> _showEditTableInfoSheet() async {
    // 附加费（对齐 smdcapp 修改模式：OpenTableAmtFlag=1 时只读展示 tmp.additionid 对应名称）
    String additionName = '';
    if (ParamsSpUtils.getOpenTableAmtFlag() == '1') {
      final String additionId = widget.tableJson?['tmp']?['additionid']?.toString() ?? '';
      if (additionId.isEmpty) {
        additionName = '无';
      } else {
        try {
          final TableTypeEntity? type = await TableTypeDao.instance.getByCreateid(additionId);
          additionName = type?.name ?? '无';
        } catch (_) {
          additionName = '无';
        }
      }
      if (!mounted) return;
    }
    final TextEditingController personCtrl = TextEditingController(text: '$_persons');
    final TextEditingController remarkCtrl = TextEditingController(text: _remark);
    final String serverId = _serverId;
    String serverName = _serverName.isNotEmpty ? _serverName : '系统管理员';
    String selectedServerId = serverId;
    String marketingId =
        widget.tableJson?['tmp']?['marketingid']?.toString() ?? '';
    String marketingName =
        widget.tableJson?['tmp']?['marketingname']?.toString() ?? '';
    bool submitting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetCtx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setSheetState) {
            final bool isDark = Theme.of(ctx).brightness == Brightness.dark;
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF232425) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 16,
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
                        onTap: () => Navigator.of(sheetCtx).pop(),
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
                          controller: personCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          textAlign: TextAlign.center,
                          onTap: () {
                            // 聚焦时自动选中全部文本
                            personCtrl.selection = TextSelection(
                              baseOffset: 0,
                              extentOffset: personCtrl.text.length,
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
                            ctx,
                            dishName: widget.tableName,
                            currentWaiter: serverName,
                          );
                          if (waiter != null) {
                            setSheetState(() {
                              serverName = waiter.name;
                              selectedServerId = waiter.userid;
                            });
                          }
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              serverName,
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
                    // 营业员（本机开关 setting_open_table_marketing 开启时展示）
                    Row(
                      children: <Widget>[
                        Text('营业员：',
                            style: TextStyle(
                                fontSize: 15,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF4E5969))),
                        const SizedBox(width: 8),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () async {
                            final Waiter? picked = await DishWaiterSheet.show(
                              ctx,
                              dishName: widget.tableName,
                              currentWaiter: marketingName,
                              titlePrefix: '选择营业员',
                              searchHint: '搜索营业员',
                              emptyText: '暂无营业员数据',
                              customLoader: (String cond) => OrderRepository
                                  .fetchMarketingWaiters(cond: cond),
                            );
                            if (picked != null) {
                              setSheetState(() {
                                marketingId = picked.userid;
                                marketingName = picked.name;
                              });
                            }
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                marketingName.isNotEmpty ? marketingName : '请选择',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: marketingName.isNotEmpty
                                      ? (isDark
                                          ? Colors.white
                                          : const Color(0xFF1D2129))
                                      : const Color(0xFFC9CDD4),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(Icons.chevron_right,
                                  size: 18,
                                  color: isDark
                                      ? Colors.white54
                                      : const Color(0xFF86909C)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  // 附加费（对齐 smdcapp 修改模式：OpenTableAmtFlag=1 时只读展示）
                  if (additionName.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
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
                              color: isDark ? const Color(0xFF2E2F30) : const Color(0xFFF7F8FA),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF4A4C4D)
                                      : const Color(0xFFE5E6EB)),
                            ),
                            child: Text(
                              additionName,
                              style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white54 : const Color(0xFF86909C)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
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
                            controller: remarkCtrl,
                            style: TextStyle(
                                fontSize: 14,
                                color: isDark ? Colors.white : const Color(0xFF1D2129)),
                            decoration: InputDecoration(
                              hintText: '请输入备注',
                              hintStyle: TextStyle(
                                  fontSize: 13,
                                  color: isDark ? const Color(0xFF666666) : const Color(0xFFC9CDD4)),
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                          onTap: () => Navigator.of(sheetCtx).pop(),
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
                                    color: isDark ? Colors.white70 : const Color(0xFF4E5969)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      // 确定
                      Expanded(
                        child: GestureDetector(
                          onTap: submitting
                              ? null
                              : () async {
                                  final int personNum = int.tryParse(personCtrl.text.trim()) ?? 0;
                                  if (personNum <= 0) {
                                    Toast.show('请输入正确的人数！');
                                    return;
                                  }
                                  setSheetState(() => submitting = true);
                                  final int oldPersonnum = _persons;
                                  final bool success = await _submitUpdateTableInfo(
                                    personNum: personNum,
                                    remark: remarkCtrl.text.trim(),
                                    serverId: selectedServerId,
                                    serverName: serverName,
                                    marketingId: marketingId,
                                    marketingName: marketingName,
                                  );
                                  if (!ctx.mounted) return;
                                  setSheetState(() => submitting = false);
                                  if (success) {
                                    Navigator.of(sheetCtx).pop();
                                    final Map<String, dynamic>? localTmp =
                                        widget.tableJson?['tmp']
                                            as Map<String, dynamic>?;
                                    localTmp?['marketingid'] = marketingId;
                                    localTmp?['marketingname'] = marketingName;
                                    localTmp?['serverid'] = selectedServerId;
                                    localTmp?['servername'] = serverName;
                                    localTmp?['personnum'] = personNum;
                                    localTmp?['remark'] = remarkCtrl.text.trim();
                                    // 更新页面状态（对齐 smdcapp 回调中更新 tvPeople）
                                    setState(() {
                                      _persons = personNum;
                                      _serverId = selectedServerId;
                                      _serverName = serverName;
                                      _remark = remarkCtrl.text.trim();
                                    });
                                    // 人数变更后同步必点菜数量（对齐 smdcapp checkMust）
                                    _checkMust(oldPersonnum, personNum);
                                  }
                                },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: <Color>[Color(0xFFF0503F), _kBrandRed],
                              ),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Center(
                              child: submitting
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
          },
        );
      },
    );
  }

  /// 构建完整的 tmp 默认结构（对齐接口文档 UpdateSaleMasterTmp 的 masterTmpDto.tmp 全字段）
  ///
  /// 服务端 .NET 模型字段缺失时为 null，访问会抛 NullReferenceException，
  /// 因此必须提供完整默认值，再用实际数据覆盖。
  static Map<String, dynamic> _defaultTmp() => <String, dynamic>{
        'm_resevrestatus': 0,
        'spid': 0,
        'sid': 0,
        'saleid': '',
        'billno': '',
        'billdate': '',
        'tableid': '',
        'tablecode': '',
        'tablename': '',
        'tableno': '',
        'arrearages': '',
        'tablestatus': 0,
        'tablestatusText': '',
        'vipid': '',
        'vipno': '',
        'vipname': '',
        'vipmobile': '',
        'retailamt': '',
        'dscamt': '',
        'amt': '',
        'addamt': '',
        'payment': '',
        'changeamt': '',
        'billtype': 0,
        'lastbilltype': 9,
        'mallbillid': '',
        'makedataflag': 0,
        'upflag': 0,
        'cashid': '',
        'cashname': '',
        'serverid': '',
        'servername': '',
        'marketingid': '',
        'marketingname': '',
        'machno': '',
        'takeouttype': 0,
        'localbillno': '',
        'returnbillno': '',
        'personnum': 0,
        'person': 0,
        'dataiflag': 0,
        'unitableid': '',
        'unitableno': '',
        'allunitablenames': '',
        'dataitableid': '',
        'serviceamt': '',
        'remark': '',
        'lockflag': 0,
        'tabletypeid': '',
        'openMinutes': '',
        'rate': '',
        'showamt': '',
        'showPayment': '',
        'showDueinamt': '',
        'dueinamt': '',
        'removeZero': '',
        'roundamt': '',
        'handRemoveZeroAmt': '',
        'lowamt': '',
        'opertype': 0,
        'paytime': '',
        'cxreduceamt': '',
        'takeoutpayamt': '',
        'deliverfee': '',
        'operremark': '',
        'operamt': '',
        'qty': '',
        'rowcount': '',
        'unitablename': '',
        'billflag': 0,
        'tablenobyinput': 0,
        'prodchgflag': 0,
        'realbillno': '',
        'ordernumber': '',
        'printremark': '',
        'takeout': 0,
        'takeoutsort': 0,
        'togoinfo': '',
        'togoflag': 0,
        'resevrestatus': 0,
        'resevremsg': '',
        'resevreVisibility': 0,
        'totalretailamt': '',
        'detailList': <dynamic>[],
        'hangflag': 0,
        'takecode': '',
        'customername': '',
        'tel': '',
        'address': '',
        'psprice': '',
        'bagamt': '',
        'takeoutfavour': '',
        'shopfavour': '',
        'mealtype': 0,
        'printkdflag': 0,
        'printcpdflag': 0,
        'oldtablename': '',
        'oldtablecode': '',
        'newtablename': '',
        'newtablecode': '',
        'newtableid': '',
        'prnretflag': 0,
        'prnpreflag': 0,
        'onlinecode': '',
        'hasdecamt': '',
        'ispaying': '',
        'reRalcPriceFlag': '',
        'printjzflag': 0,
        'confirmqty': '',
        'weightinfo': '',
        'containweight': 0,
        'opermachno': '',
        'delivertime': '',
        'servicebegintime': '',
        'serviceendtime': '',
        'fornowamt': '',
        'fornowlowamt': '',
        'fornowdscamt': '',
        'fornowserviceamt': '',
        'printtype': 0,
        'sendprintflag': 0,
        'depositAmt': '',
        'additionid': '',
        'servicediscount': '',
        'servicetimerange': '',
        'cdflag': 0,
        'cxmbillid': '',
        'retailamtByServiceFeeFlag': '',
        'amtByServiceFeeFlag': '',
        'paymachno': '',
        'uniflowno': 0,
        'uniflownoText': '',
        'orderid': '',
        'wxclientbillno': '',
        'billretflag': 0,
        'ordercreatetime': '',
        'intOpenMinutes': 0,
        'warnedcount': 0,
        'lastwarntime': '',
        'taxrate': '',
        'serviceamtByHand': '',
        'preprintflag': 0,
        'wxpaytype': 0,
        'wxterminalsn': '',
        'wxterminalkey': '',
        'id': 0,
        'status': 0,
        'createtime': '',
        'updatetime': '',
        'opertime': '',
        'createid': '',
        'createname': '',
        'operid': '',
        'opername': '',
      };

  /// 构建完整的 masterTmpDto 默认结构（对齐接口文档 UpdateSaleMasterTmp 全字段）
  static Map<String, dynamic> _defaultMasterTmpDto() => <String, dynamic>{
        'isSelected': '',
        'tmp': _defaultTmp(),
        'unionPayFlag': 0,
        'unionTableIds': '',
        'unionTableCodes': '',
        'unionTablNames': '',
        'billtype': 0,
        'unitableid': '',
        'newtableid': '',
        'dataiflag': 0,
        'unionSaleIds': '',
        'serviceamt': '',
        'lowamt': '',
        'person': 0,
        'printkdflag': 0,
        'payways': <dynamic>[],
        'paydetail': <dynamic>[],
        'saleid': '',
        'prnpreflag': 0,
        'autogenedflag': '',
        'androidoperflag': 0,
        'noprintdishflag': 0,
        'transInTableReCalcServiceAmtFlag': 0,
        'isTimeOut': 0,
        'timeOutMinutes': '',
        'surplusMinutes': '',
        'version': 0,
        'spid': 0,
        'sid': 0,
        'tableid': '',
        'code': '',
        'name': '',
        'areaid': '',
        'areaname': '',
        'tabletypeid': '',
        'tabletypename': '',
        'stopflag': 0,
        'isort': 0,
        'reservationflag': 0,
        'opentimeout': 0,
        'warnbefore': 0,
        'warncount': 0,
        'warninterval': 0,
        'id': 0,
        'status': 0,
        'createtime': '',
        'updatetime': '',
        'opertime': '',
        'createid': '',
        'createname': '',
        'operid': '',
        'opername': '',
      };

  /// 深度合并：[overrides] 中的实际数据覆盖 [defaults] 默认值，
  /// 嵌套 Map 递归合并；null 值不覆盖默认值，保证服务端所需的全部字段都存在且非空。
  static Map<String, dynamic> _deepMerge(
    Map<String, dynamic> defaults,
    Map<String, dynamic> overrides,
  ) {
    final Map<String, dynamic> result = Map<String, dynamic>.from(defaults);
    overrides.forEach((String key, dynamic value) {
      if (value == null) {
        return; // null 不覆盖默认值，避免服务端空引用
      }
      if (value is Map && result[key] is Map) {
        result[key] = _deepMerge(
          (result[key] as Map).cast<String, dynamic>(),
          value.cast<String, dynamic>(),
        );
      } else {
        result[key] = value;
      }
    });
    return result;
  }

  /// smdcapp TableDetailBean 定义的 tmp 字段白名单。
  ///
  /// 桌台列表接口返回的 tmp 含大量额外字段（isSelected/arrearages/tablestatusText/
  /// rate/taxrate/ispaying/Showamt 等），且部分类型为 boolean/number，
  /// 而服务端 C# 模型期望 string。smdcapp 重新序列化时只保留其 Java 模型定义的字段，
  /// 因此我们必须同样过滤，否则多余字段导致 .NET 空引用。
  static const Set<String> _kTmpFields = <String>{
    'vipname',
    'saleid',
    'vipid',
    'preprintflag',
    'detailList',
    'mustfreeflag',
    'cashid',
    'uniflowno',
    'cdflag',
    'servicetimerange',
    'servicediscount',
    'tabletypeid',
    'additionid',
    'servicebegintime',
    'serviceendtime',
    'operid',
    'opername',
    'opermachno',
    'tablestatus',
    'containweight',
    'amt',
    'retailamt',
    'roundamt',
    'serviceamt',
    'lowamt',
    'remark',
    'personnum',
    'spid',
    'serverid',
    'vipno',
    'localbillno',
    'sid',
    'vipmobile',
    'billtype',
    'lastbilltype',
    'dataiflag',
    'billdate',
    'servername',
    'tableid',
    'id',
    'tablecode',
    'billno',
    'unitableid',
    'unitableno',
    'unitablename',
    'machno',
    'tablename',
    'hangflag',
    'lockflag',
    'withdrawmemo',
    'dscamt',
    'addamt',
    'payment',
    'printkdflag',
    'printcpdflag',
    'sendprintflag',
    'confirmqty',
    'createtime',
    'updatetime',
    'appVersionName',
    'marketingid',
    'marketingname',
  };

  /// smdcapp TableInfoBean 定义的 masterTmpDto 外层字段白名单。
  static const Set<String> _kTableFields = <String>{
    'tabletypename',
    'createtime',
    'code',
    'areaname',
    'tabletypeid',
    'tablestatus',
    'operid',
    'spid',
    'sid',
    'createname',
    'stopflag',
    'areaid',
    'person',
    'flag',
    'dieshesType',
    'createid',
    'opername',
    'isalltype',
    'tmp',
    'name',
    'billtype',
    'tableid',
    'isort',
    'id',
    'updatetime',
    'unicount',
    'status',
    'lowtype',
    'serviceamt',
    'dataitableid',
    'trueflag',
    'reservationflag',
    'lowamt',
    'minsalesamtflag',
    'servicetype',
    'virtulflag',
    'excesstime',
    'exceedtype',
    'virtualflag',
    'newtableid',
  };

  /// 按 smdcapp 模型字段白名单过滤 masterTmpDto，丢弃桌台列表原始 JSON 中的多余字段。
  static Map<String, dynamic> _filterMasterTmpDto(Map<String, dynamic> tableBean) {
    final Map<String, dynamic> result = <String, dynamic>{};
    tableBean.forEach((String key, dynamic value) {
      if (!_kTableFields.contains(key)) {
        return; // 丢弃外层多余字段
      }
      if (key == 'tmp' && value is Map) {
        final Map<String, dynamic> filteredTmp = <String, dynamic>{};
        value.cast<String, dynamic>().forEach((String tk, dynamic tv) {
          if (_kTmpFields.contains(tk)) {
            filteredTmp[tk] = tv;
          }
        });
        result['tmp'] = filteredTmp;
      } else {
        result[key] = value;
      }
    });
    return result;
  }

  /// 提交修改开台信息接口（对齐 smdcapp TableDao.updateMasterTmp 双模式逻辑）
  Future<bool> _submitUpdateTableInfo({
    required int personNum,
    required String remark,
    required String serverId,
    required String serverName,
    required String marketingId,
    required String marketingName,
  }) async {
    try {
      final bool useMaster = ConnectionManager.pcAlive;

      if (useMaster) {
        // 主设备模式：对齐 smdcapp PCTableHttpUtil.updateMasterTmp
        // POST /api/table/UpdateSaleMasterTmp，参数 data 为 PCTableChangeVTO JSON
        // smdcapp 逻辑：克隆完整 TableInfoBean，仅修改 tmp 的 4 个字段
        //
        // 关键：桌台列表原始 JSON 含大量 smdcapp 模型没有的额外字段（且部分类型不符），
        // 直接发送会导致 .NET 服务端空引用。因此深度合并后用 smdcapp 字段白名单过滤，
        // 保证发送的字段集与 smdcapp 重新序列化的结果一致。
        final Map<String, dynamic> actual = widget.tableJson ??
            <String, dynamic>{
              'tableid': widget.tableId,
              'name': widget.tableName,
              'code': widget.tableCode,
            };
        final Map<String, dynamic> tableBean = _deepMerge(_defaultMasterTmpDto(), actual);

        // 更新 tmp 中的字段（对齐 smdcapp objectClone.tmp.serverid = ...)
        final Map<String, dynamic> tmp = tableBean['tmp'] is Map
            ? Map<String, dynamic>.from(tableBean['tmp'] as Map)
            : _defaultTmp();
        tmp['serverid'] = serverId;
        tmp['servername'] = serverName;
        tmp['marketingid'] = marketingId;
        tmp['marketingname'] = marketingName;
        tmp['remark'] = remark;
        tmp['personnum'] = personNum;
        tableBean['tmp'] = tmp;

        // 按 smdcapp 模型字段白名单过滤，丢弃桌台列表原始 JSON 的多余字段
        // （对齐 smdcapp：FastJSON 重新序列化只保留 Java 模型定义的字段）
        final Map<String, dynamic> filteredBean = _filterMasterTmpDto(tableBean);

        final Map<String, dynamic> vto = <String, dynamic>{
          'masterTmpDto': filteredBean,
        };
        await requestForm(
          HttpApi.pcUpdateMasterTmp,
          <String, dynamic>{'data': jsonEncode(vto)},
          masterDevice: true,
          showError: true,
        );
      } else {
        // 云服务模式：对齐 smdcapp /YttSvr/app/sale/updateMasterTmp
        // 注意：对齐 smdcapp TableOpenBottomDialog/TableOpenBottomV2Dialog updataTable，
        // 修改开台信息（非转台）时 tableid/tablecode/unitableid 必须传空串，
        // 传实际桌台值会被服务端按转台校验目标桌台空闲状态，报“转台桌台非空闲状态”
        await requestForm(
          HttpApi.updateMasterTmp,
          <String, dynamic>{
            'saleid': widget.saleid,
            'remark': remark,
            'personnum': '$personNum',
            'tableid': '',
            'tablecode': '',
            'unitableid': '',
            'serverid': serverId,
            'servername': serverName,
            'marketingid': marketingId,
            'marketingname': marketingName,
            'tablename': widget.tableName,
            'printtype': '-1',
          },
          masterDevice: false,
          showError: true,
        );
      }

      Toast.show('修改桌台成功！');
      return true;
    } catch (_) {
      // 错误已在 requestForm 中 Toast
      return false;
    }
  }

  /// 左侧分类侧边栏（ValueListenableBuilder 局部重建，滚动联动不触发整页 rebuild）
  Widget _buildCategorySidebar(bool isDark) {
    return Container(
      width: 88,
      color: isDark ? const Color(0xFF1F1F1F) : const Color(0xFFF7F8FA),
      child: ValueListenableBuilder<int>(
        valueListenable: _activeCategoryIndex,
        builder: (BuildContext context, int activeIndex, Widget? child) {
          return ListView.builder(
            controller: _categoryScrollController,
            // 底部预留购物车栏高度，否则最后几个分类会被购物车栏遮住、无法滚动到可见区域
            padding: EdgeInsets.only(
              top: 8,
              bottom: 8 + _kCartBarHeight + MediaQuery.of(context).padding.bottom + 12,
            ),
            itemCount: _categories.length,
            itemBuilder: (BuildContext context, int index) {
              final bool selected = activeIndex == index;
              final DishCategory category = _categories[index];

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _onCategoryTap(index),
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                    color: selected
                        ? (isDark ? const Color(0xFF242526) : Colors.white)
                        : Colors.transparent,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      // 左侧红色指示条
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 14),
                        width: 3.5,
                        decoration: BoxDecoration(
                          color: selected ? _kBrandRed : Colors.transparent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Center(
                        child: Text(
                          category.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: selected ? 14 : 13,
                            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                            color: selected
                                ? (isDark ? Colors.white : _kBrandRed)
                                : (isDark ? const Color(0xFFB8B8B8) : const Color(0xFF4E5969)),
                          ),
                        ),
                      ),
                      // 分类购物车数量角标
                      if ((_categoryCountMap[category.typeid] ?? 0) > 0)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                            decoration: BoxDecoration(
                              color: _kBrandRed,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Text(
                                '${_fmtQty(_categoryCountMap[category.typeid] ?? 0)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// 顶部二级分类栏（对齐 smdcapp 点菜页 rv_top / ytt-smdc 二级分类标签）
  ///
  /// 仅当前一级分类存在二级分类时展示；点击标签定位到对应商品分组。
  Widget _buildSubCategoryBar(bool isDark) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_activeCategoryIndex, _activeSubTypeId]),
      builder: (BuildContext context, Widget? child) {
        if (_searchKeyword.isNotEmpty) return const SizedBox.shrink();
        final int index = _activeCategoryIndex.value;
        if (index < 0 || index >= _categories.length) return const SizedBox.shrink();
        final DishCategory parent = _categories[index];
        final List<_SubCategoryGroup>? groups = _subGroups[parent.typeid];
        if (groups == null || groups.isEmpty) return const SizedBox.shrink();

        final String activeId = _activeSubTypeId.value ?? groups.first.typeId;
        return Container(
          height: _kSubCategoryBarHeight,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF242526) : Colors.white,
            border: Border(
              bottom: BorderSide(
                color: isDark ? const Color(0xFF2A2B2C) : const Color(0xFFF2F3F5),
                width: 0.5,
              ),
            ),
          ),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            itemCount: groups.length,
            separatorBuilder: (BuildContext context, int i) => const SizedBox(width: 8),
            itemBuilder: (BuildContext context, int i) {
              final _SubCategoryGroup group = groups[i];
              final bool selected = group.typeId == activeId;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _onSubCategoryTap(parent, group),
                child: Container(
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(minWidth: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: selected
                        ? _kBrandRed
                        : (isDark ? const Color(0xFF3A3C3D) : const Color(0xFFF5F5F5)),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                      color: selected
                          ? Colors.white
                          : (isDark ? const Color(0xFFB8B8B8) : const Color(0xFF4E5969)),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  /// 二级分类标题（独立成行，对齐 ytt-smdc .typename2“一级 > 二级”）
  Widget _buildSubCategoryHeader(String parentName, String name, bool isDark) {
    return Container(
      height: _kSubHeaderHeight,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: isDark ? const Color(0xFF1F1F1F) : const Color(0xFFF2F3F5),
      child: Text(
        '$parentName > $name',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isDark ? const Color(0xFFB8B8B8) : const Color(0xFF86909C),
        ),
      ),
    );
  }

  /// 商品列表 Sliver（懒加载 + RepaintBoundary 隔离重绘）
  Widget _buildProductSliver(List<DishProduct> products, bool isDark) {
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (BuildContext context, int index) {
          final DishProduct product = products[index];
          return RepaintBoundary(
            child: _DishProductCard(
              key: ValueKey<String>(product.productid),
              product: product,
              count: _productCount(product),
              isDark: isDark,
              showNum: SpUtil.getBool('ENABLE_PRODUCT_NUM', defValue: true) ?? true,
              // 沽清剩余基数（对齐 smdcapp GuQingBean.leftqty，来自 PC/云沽清接口）
              guQingLeft: _guQingLeftMap[product.productid],
              onAdd: _getAddCallback(product),
              onRemove: _getRemoveCallback(product),
              onSpec: () => _openSpecSheet(product),
              onComb: () => _openSetMealSheet(product),
              onTimePriceOrWeigh: () => _openTimePriceOrWeighSheet(product),
            ),
          );
        },
        childCount: products.length,
        addAutomaticKeepAlives: false,
      ),
    );
  }

  /// 右侧商品列表（一次性加载全部，按分类分组 + 分类 header）
  Widget _buildProductList(bool isDark) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    }

    if (_errorMsg != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline,
                size: 48, color: isDark ? const Color(0xFF666666) : const Color(0xFFC9CDD4)),
            const SizedBox(height: 12),
            Text(
              _errorMsg!,
              style: TextStyle(
                  fontSize: 13, color: isDark ? const Color(0xFF999999) : const Color(0xFF86909C)),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _loadData,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: _kBrandRed,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text('重新加载', style: TextStyle(fontSize: 13, color: Colors.white)),
              ),
            ),
          ],
        ),
      );
    }

    if (_categories.isEmpty) {
      return Center(
        child: Text(
          '暂无菜品数据',
          style: TextStyle(
              fontSize: 14, color: isDark ? const Color(0xFF999999) : const Color(0xFF86909C)),
        ),
      );
    }

    // 构建扁平化列表：[分类header, 商品, 商品, ..., 分类header, 商品, ...]
    final List<Widget> slivers = <Widget>[];
    bool hasAnyResult = false;
    for (int i = 0; i < _categories.length; i++) {
      final DishCategory cat = _categories[i];
      final List<DishProduct> allProducts = _groupedProducts[cat.typeid] ?? <DishProduct>[];
      // 搜索过滤
      final List<DishProduct> products =
          _searchKeyword.isEmpty ? allProducts : allProducts.where(_matchSearch).toList();

      // 搜索时隐藏无结果分类
      if (products.isEmpty && _searchKeyword.isNotEmpty) continue;

      // 分类 header
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            height: _kHeaderHeight,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 12),
            color: isDark ? const Color(0xFF1F1F1F) : const Color(0xFFF7F8FA),
            child: Text(
              cat.name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isDark ? const Color(0xFFB8B8B8) : const Color(0xFF86909C),
              ),
            ),
          ),
        ),
      );

      // 无菜品的分类只展示标题，不再展示"暂无菜品"占位区
      if (products.isEmpty) continue;

      hasAnyResult = true;

      // 有二级分类且非搜索态：按二级分组渲染标题 + 商品（对齐 ytt-smdc .typename2）
      final List<_SubCategoryGroup>? groups =
          _searchKeyword.isEmpty ? _subGroups[cat.typeid] : null;
      if (groups == null || groups.isEmpty) {
        slivers.add(_buildProductSliver(products, isDark));
        continue;
      }

      // 首项“全部”为直挂在一级分类下的商品，不重复渲染二级标题
      final int directCount = groups.first.count;
      if (directCount > 0) {
        slivers.add(_buildProductSliver(products.sublist(0, directCount), isDark));
      }
      for (final _SubCategoryGroup group in groups.skip(1)) {
        if (group.count <= 0) continue;
        slivers.add(SliverToBoxAdapter(
          child: _buildSubCategoryHeader(cat.name, group.name, isDark),
        ));
        slivers.add(_buildProductSliver(
          products.sublist(group.startIndex, group.startIndex + group.count),
          isDark,
        ));
      }
    }

    // 底部留白（给购物车栏让位）
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 80)));

    // 搜索无结果提示（仅搜索态展示）
    if (_searchKeyword.isNotEmpty && !hasAnyResult) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.search_off,
                size: 48, color: isDark ? const Color(0xFF666666) : const Color(0xFFC9CDD4)),
            const SizedBox(height: 12),
            Text(
              '未找到“$_searchKeyword”相关菜品',
              style: TextStyle(
                  fontSize: 13, color: isDark ? const Color(0xFF999999) : const Color(0xFF86909C)),
            ),
          ],
        ),
      );
    }

    return CustomScrollView(
      controller: _listScrollController,
      slivers: slivers,
      // 性能优化：关闭隐式动画，减少滚动时的额外开销
      physics: const AlwaysScrollableScrollPhysics(),
    );
  }

  /// 底部购物车栏
  Widget _buildCartBar(bool isDark) {
    final double count = _totalCount;
    final bool hasItems = count > 0;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF242526) : Colors.white,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF1D2129).withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: _kCartBarHeight,
            child: Row(
              children: <Widget>[
                const SizedBox(width: 12),
                // 购物车图标 + 角标（点击展开购物车）
                GestureDetector(
                  onTap: _openCartPanel,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: hasItems
                              ? const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[Color(0xFFF0503F), _kBrandRed],
                                )
                              : null,
                          color: hasItems ? null : const Color(0xFFC9CDD4),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.shopping_cart_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      if (hasItems)
                        Positioned(
                          top: -6,
                          right: -8,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.4, end: 1.0).animate(
                              CurvedAnimation(
                                parent: _cartBadgeController,
                                curve: Curves.elasticOut,
                              ),
                            ),
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                color: _kBrandRed,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              child: Center(
                                child: Text(
                                  '${_fmtQty(count)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // 价格区域
                Expanded(
                  child: hasItems
                      ? Text(
                          '¥${_totalPrice.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF1D2129),
                          ),
                        )
                      : Text(
                          '未选购商品',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? const Color(0xFF666666) : const Color(0xFF999999),
                          ),
                        ),
                ),
                // 去下单按钮
                GestureDetector(
                  onTap: _goConfirm,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      gradient: hasItems
                          ? const LinearGradient(
                              colors: <Color>[Color(0xFFF0503F), _kBrandRed],
                            )
                          : null,
                      color: hasItems ? null : const Color(0xFFC9CDD4),
                      borderRadius: BorderRadius.circular(21),
                    ),
                    child: const Center(
                      child: Text(
                        '去下单',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? ThemeUtils.light : ThemeUtils.dark,
      child: Scaffold(
        body: Stack(
          children: <Widget>[
            Column(
              children: <Widget>[
                _buildAppBar(isDark),
                _buildTableInfoBar(isDark),
                SizedBox(
                  height: 0.6,
                  child: ColoredBox(
                    color: isDark ? const Color(0xFF3A3C3D) : const Color(0xFFEDEDEF),
                  ),
                ),
                Expanded(
                  child: Row(
                    children: <Widget>[
                      _buildCategorySidebar(isDark),
                      Expanded(
                        child: ColoredBox(
                          color: isDark ? const Color(0xFF18191A) : Colors.white,
                          child: Column(
                            children: <Widget>[
                              _buildSubCategoryBar(isDark),
                              Expanded(child: _buildProductList(isDark)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // 底部购物车浮层
            _buildCartBar(isDark),
          ],
        ),
      ),
    );
  }
}

/// 信息小胶囊(桌台/人数)，图标对齐 smdcapp dishes_home_act.xml
class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.iconAsset,
    required this.label,
    required this.isDark,
  });

  final String iconAsset;
  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Image.asset(
            iconAsset,
            width: 18,
            height: 18,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : const Color(0xFF1D2129),
          ),
        ),
      ],
    );
  }
}

/// 商品卡片（对齐 smdcapp 点菜列表项）
class _DishProductCard extends StatelessWidget {
  const _DishProductCard({
    super.key,
    required this.product,
    required this.count,
    required this.isDark,
    required this.showNum,
    required this.onAdd,
    required this.onRemove,
    required this.onSpec,
    required this.onComb,
    required this.onTimePriceOrWeigh,
    this.guQingLeft,
  });

  final DishProduct product;
  final double count;
  final bool isDark;

  /// 是否显示数字角标（对齐 smdcapp ENABLE_PRODUCT_NUM）
  final bool showNum;

  /// 沽清剩余基数（对齐 smdcapp GuQingBean.leftqty = warnqty - saleqty），null=未沽清
  final double? guQingLeft;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final VoidCallback onSpec;
  final VoidCallback onComb;

  /// 时价菜/称重菜按钮回调（对齐 smdcapp showTimePricePop 链式弹窗）
  final VoidCallback onTimePriceOrWeigh;

  @override
  Widget build(BuildContext context) {
    // 沽清剩余基数：优先沽清接口 leftqty，其次商品自带 sellclearflag/stockqty
    final double? guQingBase = guQingLeft ?? (product.sellclearflag == 1 ? product.stockqty : null);
    // 动态剩余 = 基数 - 购物车已点（对齐 smdcapp CartGoodsModel.syncDisplayStock）
    final double leftQty = guQingBase == null ? 0 : math.max(0, guQingBase - count);
    // 对齐 smdcapp DishesHomeAct2 情况 A：多规格商品即使商品级沽清也不在卡片上拦截，
    // 仍显示"选规格"入口，售罄判定下放到规格弹窗内按规格粒度校验，
    // 否则一个规格无库存导致商品级库存耗尽时，其它有库存规格也无法再下单
    final bool soldOut =
        product.specflag == 1 ? false : (guQingBase == null ? product.isSoldOut : leftQty <= 0);
    // 商品级沽清已耗尽（多规格商品隐藏剩余角标，对齐 smdcapp rlStockNum.toGone）
    final bool stockExhausted = guQingBase != null && leftQty <= 0;

    return Container(
      height: _kProductHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF2A2B2C) : const Color(0xFFF2F3F5),
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          // 商品图（优先显示网络图片，无图时用渐变色块 + emoji 代替）
          // R64：点击支持全屏缩放查看
          GestureDetector(
            onTap: () => _previewProductImage(context),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                children: <Widget>[
                  if (product.imageurl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: product.imageurl.startsWith('http')
                          ? product.imageurl
                          : '$_kImgAddress${product.imageurl}',
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      memCacheWidth: 128,
                      placeholder: (_, __) => _buildPlaceholder(soldOut),
                      errorWidget: (_, __, dynamic error) => _buildPlaceholder(soldOut),
                    )
                  else
                    _buildPlaceholder(soldOut),
                  // 沽清剩余吸顶悬浮（对齐 smdcapp rl_stock_num：半透明黑底 + 白字居中）
                  if (guQingBase != null && !soldOut && !stockExhausted)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        color: const Color(0x55000000),
                        alignment: Alignment.center,
                        child: Text(
                          '剩余:${_fmtQty(leftQty)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          // 中间信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: soldOut
                              ? (isDark ? const Color(0xFF666666) : const Color(0xFFC9CDD4))
                              : (isDark ? Colors.white : const Color(0xFF1D2129)),
                        ),
                      ),
                    ),
                    if (!product.saleTimeValid) ...<Widget>[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Text(
                          '非售卖时段',
                          style: TextStyle(fontSize: 9, color: Color(0xFFFF7D00)),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                // 限点 + 会员价（对齐 smdcapp，放在价格上方）
                if (product.maxsellqty > 0 || product.mprice1 > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(
                      children: <Widget>[
                        if (product.maxsellqty > 0)
                          Text(
                            '(限点${_fmtQty(product.maxsellqty)}${product.unit})',
                            style: const TextStyle(fontSize: 11, color: _kBrandRed),
                          ),
                        if (product.maxsellqty > 0 && product.mprice1 > 0) const SizedBox(width: 6),
                        if (product.mprice1 > 0)
                          Text(
                            '(会员:¥${_fmtPrice(product.mprice1)})',
                            style: const TextStyle(fontSize: 11, color: _kBrandRed),
                          ),
                      ],
                    ),
                  ),
                // 价格 + 单位
                Row(
                  children: <Widget>[
                    Text(
                      '¥${_fmtPrice(product.sellprice)}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: soldOut ? const Color(0xFFC9CDD4) : _kBrandRed,
                      ),
                    ),
                    Text(
                      '/${product.unit}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? const Color(0xFF666666) : const Color(0xFF999999),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 右侧操作区（对齐 smdcapp 按钮优先级：售罄 > 选规格 > 选套餐 > 加减）
          if (soldOut)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFE5E6EB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('已售罄', style: TextStyle(fontSize: 11, color: Color(0xFF999999))),
            )
          else if (product.hasSpec)
            GestureDetector(
              onTap: onSpec,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: <Color>[Color(0xFFF0503F), _kBrandRed],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  '选规格',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ),
            )
          else if (product.combflag == 1)
            GestureDetector(
              onTap: onComb,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: <Color>[Color(0xFFF0503F), _kBrandRed],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  '选套餐',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ),
            )
          else if (product.isTimePrice || product.isWeigh)
            GestureDetector(
              onTap: onTimePriceOrWeigh,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: <Color>[Color(0xFFF0503F), _kBrandRed],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  // 对齐 smdcapp：curflag==1 显示“选择”，weighflag==1 显示“选重量”
                  product.isTimePrice ? '选择' : '选重量',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ),
            )
          else
            _buildQuantityControl(),
        ],
      ),
    );
  }

  /// 全屏查看商品图片并支持双指缩放（R64）
  void _previewProductImage(BuildContext context) {
    if (product.imageurl.isEmpty) return;
    final String url =
        product.imageurl.startsWith('http') ? product.imageurl : '$_kImgAddress${product.imageurl}';
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (BuildContext dialogCtx) => GestureDetector(
        onTap: () => Navigator.of(dialogCtx).pop(),
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 4,
                    child: Center(
                      child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 28),
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 占位图（无图片时的渐变色块 + emoji）
  Widget _buildPlaceholder(bool soldOut) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: soldOut
              ? const <Color>[Color(0xFFECEFF1), Color(0xFFCFD8DC)]
              : const <Color>[Color(0xFFFFF1F0), Color(0xFFFFE7E3)],
        ),
      ),
      child: Center(
        child: Opacity(
          opacity: soldOut ? 0.4 : 1,
          child: const Text('🍜', style: TextStyle(fontSize: 28)),
        ),
      ),
    );
  }

  /// 数量加减控件（精致小尺寸）
  /// 对齐 smdcapp: ENABLE_PRODUCT_NUM 控制是否显示数字角标
  Widget _buildQuantityControl() {
    if (count == 0) {
      // 起售数量大于1时显示“X份起售”按钮（字段判断对齐 smdcapp startsellqty）
      if (product.showStartSell) {
        return GestureDetector(
          onTap: onAdd,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFFF0503F), _kBrandRed],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${_fmtQty(product.startQty)}${product.unit}起售',
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
            ),
          ),
        );
      }
      return GestureDetector(
        onTap: onAdd,
        child: Container(
          width: 22,
          height: 22,
          decoration: const BoxDecoration(
            color: _kBrandRed,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.add, size: 13, color: Colors.white),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        GestureDetector(
          onTap: onRemove,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFC9CDD4), width: 1.2),
            ),
            child: const Icon(Icons.remove, size: 11, color: Color(0xFF86909C)),
          ),
        ),
        // 对齐 smdcapp: showNum 控制是否显示数字角标
        if (showNum)
          SizedBox(
            width: 30,
            child: Center(
              child: Text(
                '${_fmtQty(count)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF1D2129),
                ),
              ),
            ),
          ),
        GestureDetector(
          onTap: onAdd,
          child: Container(
            width: 22,
            height: 22,
            decoration: const BoxDecoration(
              color: _kBrandRed,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.add, size: 13, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// 格式化价格显示（对齐 smdcapp PriceUtil.formatSmart）
/// 整数不带小数点，非整数保留有效小数位
String _fmtPrice(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
}

/// 格式化数量显示（对齐 smdcapp PriceUtil.formatQty）
void _setCartItemQty(CartItem item, double qty) {
  final double normalized = double.parse(qty.toStringAsFixed(3));
  item.quantity = normalized.floor();
  item.extraQty = normalized - item.quantity;
}

String _fmtQty(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
}
