import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/staff_member.dart';
import 'staff_permissions.dart';

class StaffService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _staff =>
      _firestore.collection('staff_users');

  Future<StaffMember> getCurrentStaff() async {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Необходимо авторизоваться.');
    }

    final document = await _staff
        .doc(user.uid)
        .get(const GetOptions(source: Source.server));

    final member = StaffMember.fromFirestore(document);

    if (!member.canAccessVenue) {
      throw StateError('Доступ сотрудника ограничен.');
    }

    return member;
  }

  Future<StaffMember> _requireOwner() async {
    final member = await getCurrentStaff();

    if (!member.isOwner) {
      throw StateError('Действие доступно только владельцу.');
    }

    final venue = await _firestore
        .collection('venues')
        .doc(member.venueId)
        .get(const GetOptions(source: Source.server));

    if (!venue.exists || venue.data()?['ownerUid'] != member.uid) {
      throw StateError('Не удалось подтвердить права владельца.');
    }

    return member;
  }

  Stream<List<StaffMember>> watchStaff() async* {
    final current = await getCurrentStaff();

    if (!StaffPermissions.canViewStaff(current.role)) {
      throw StateError('Нет доступа к списку сотрудников.');
    }

    yield* _staff.where('venueId', isEqualTo: current.venueId).snapshots().map((
      snapshot,
    ) {
      final members = snapshot.docs.map(StaffMember.fromFirestore).toList();

      members.sort((a, b) {
        if (a.isOwner != b.isOwner) {
          return a.isOwner ? -1 : 1;
        }

        return a.displayName.toLowerCase().compareTo(
          b.displayName.toLowerCase(),
        );
      });

      return members;
    });
  }

  Future<void> _updateStaff(String uid, Map<String, dynamic> changes) async {
    final owner = await _requireOwner();

    if (uid.isEmpty || uid == owner.uid) {
      throw StateError('Нельзя изменить собственный аккаунт владельца.');
    }

    final reference = _staff.doc(uid);

    await _firestore.runTransaction((transaction) async {
      final document = await transaction.get(reference);
      final target = StaffMember.fromFirestore(document);

      if (target.venueId != owner.venueId) {
        throw StateError('Сотрудник принадлежит другому заведению.');
      }

      if (!StaffPermissions.canManageStaffMember(owner.role, target.role)) {
        throw StateError('Нельзя изменить данного сотрудника.');
      }

      transaction.update(reference, {
        ...changes,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> changeRole({required String uid, required String role}) async {
    final normalizedRole = StaffPermissions.normalize(role);

    if (!StaffPermissions.assignableRoles.contains(normalizedRole)) {
      throw ArgumentError('Недопустимая роль.');
    }

    await _updateStaff(uid, {'role': normalizedRole});
  }

  Future<void> setActive({required String uid, required bool active}) async {
    await _updateStaff(uid, {'active': active});
  }

  Future<void> blockStaff(String uid) async {
    await setActive(uid: uid, active: false);
  }

  Future<void> unblockStaff(String uid) async {
    await setActive(uid: uid, active: true);
  }

  Future<void> updateStaffProfile({
    required String uid,
    required String firstName,
    required String lastName,
    required String phone,
  }) async {
    final cleanFirstName = firstName.trim();
    final cleanLastName = lastName.trim();
    final cleanPhone = phone.trim();

    if (cleanFirstName.isEmpty) {
      throw ArgumentError('Введите имя сотрудника.');
    }

    if (cleanFirstName.length > 80 ||
        cleanLastName.length > 80 ||
        cleanPhone.length > 32) {
      throw ArgumentError('Превышена допустимая длина данных.');
    }

    await _updateStaff(uid, {
      'firstName': cleanFirstName,
      'lastName': cleanLastName,
      'name': '$cleanFirstName $cleanLastName'.trim(),
      'phone': cleanPhone,
    });
  }
}
