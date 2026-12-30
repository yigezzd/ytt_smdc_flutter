import 'entity_map_utils.dart';

/// 营业员表 t_user_salesperson（对齐 smdcapp UserSalesperson.kt）
class UserSalespersonEntity {
  int id;
  int spid;
  int sid;
  String userid;
  String code;
  String name;
  String mobile;
  int status;
  int stopflag;
  String createid;
  String createname;
  String createtime;
  String updateid;
  String updatename;
  String updatetime;
  String remark;

  UserSalespersonEntity({
    this.id = 0,
    this.spid = 0,
    this.sid = 0,
    this.userid = '',
    this.code = '',
    this.name = '',
    this.mobile = '',
    this.status = 1,
    this.stopflag = 1,
    this.createid = '',
    this.createname = '',
    this.createtime = '',
    this.updateid = '',
    this.updatename = '',
    this.updatetime = '',
    this.remark = '',
  });

  factory UserSalespersonEntity.fromMap(Map<String, dynamic> m) =>
      UserSalespersonEntity(
        id: readMapInt(m['id']),
        spid: readMapInt(m['spid']),
        sid: readMapInt(m['sid']),
        userid: m['userid']?.toString() ?? '',
        code: m['code']?.toString() ?? '',
        name: m['name']?.toString() ?? '',
        mobile: m['mobile']?.toString() ?? '',
        status: readMapInt(m['status'], 1),
        stopflag: readMapInt(m['stopflag'], 1),
        createid: m['createid']?.toString() ?? '',
        createname: m['createname']?.toString() ?? '',
        createtime: m['createtime']?.toString() ?? '',
        updateid: m['updateid']?.toString() ?? '',
        updatename: m['updatename']?.toString() ?? '',
        updatetime: m['updatetime']?.toString() ?? '',
        remark: m['remark']?.toString() ?? '',
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'spid': spid,
        'sid': sid,
        'userid': userid,
        'code': code,
        'name': name,
        'mobile': mobile,
        'status': status,
        'stopflag': stopflag,
        'createid': createid,
        'createname': createname,
        'createtime': createtime,
        'updateid': updateid,
        'updatename': updatename,
        'updatetime': updatetime,
        'remark': remark,
      };
}
