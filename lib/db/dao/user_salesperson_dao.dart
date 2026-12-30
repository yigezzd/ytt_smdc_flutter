import 'package:flutter/foundation.dart';

import '../../net/table_download_manager.dart';
import '../../util/user_helper.dart';
import '../entity/db_table_name.dart';
import '../entity/user_salesperson_entity.dart';
import 'base_dao.dart';

/// 营业员 DAO（对齐 smdcapp UserSalespersonDao.kt）
class UserSalespersonDao extends BaseDao<UserSalespersonEntity> {
  UserSalespersonDao._();
  static final UserSalespersonDao instance = UserSalespersonDao._();

  @override
  String get table => DbTableName.tUserSalesperson;

  @override
  UserSalespersonEntity fromMap(Map<String, dynamic> m) =>
      UserSalespersonEntity.fromMap(m);

  Future<List<Map<String, dynamic>>> _rows() async {
    if (kIsWeb) {
      return TableDownloadManager.readTableData(table);
    }
    return db.queryList('SELECT * FROM $table');
  }

  static int _asInt(dynamic v) =>
      v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  /// 本店可选的营业员：status=1 未删除、stopflag=1 启用，按 spid+sid 过滤并按 code 升序
  /// （对齐 smdcapp getEnableList(spid, sid)：WHERE spid=? AND sid=? AND status=1 AND stopflag=1 ORDER BY code ASC）
  Future<List<UserSalespersonEntity>> getEnableList({String cond = ''}) async {
    String spid = UserHelper.getSpidStr();
    if (spid.isEmpty || spid == '0') spid = UserHelper.getSpid().toString();
    String sid = UserHelper.getSidStr();
    if (sid.isEmpty || sid == '0') sid = UserHelper.getSid().toString();

    final List<Map<String, dynamic>> rows = await _rows();
    final String keyword = cond.trim().toLowerCase();
    final List<UserSalespersonEntity> list = <UserSalespersonEntity>[];
    for (final Map<String, dynamic> m in rows) {
      if (_asInt(m['status']) != 1 || _asInt(m['stopflag']) != 1) continue;
      if (spid.isNotEmpty &&
          spid != '0' &&
          (m['spid']?.toString() ?? '') != spid) {
        continue;
      }
      if (sid.isNotEmpty &&
          sid != '0' &&
          (m['sid']?.toString() ?? '') != sid) {
        continue;
      }
      final UserSalespersonEntity item = fromMap(m);
      if (keyword.isNotEmpty &&
          !item.name.toLowerCase().contains(keyword) &&
          !item.code.toLowerCase().contains(keyword)) {
        continue;
      }
      if (item.userid.isNotEmpty && item.name.isNotEmpty) {
        list.add(item);
      }
    }
    list.sort((UserSalespersonEntity a, UserSalespersonEntity b) =>
        a.code.compareTo(b.code));
    return list;
  }
}
