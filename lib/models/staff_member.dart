import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/staff_permissions.dart';

class StaffMember {
  final String uid;
  final String email;
  final String name;
  final String firstName;
  final String lastName;
  final String phone;
  final String role;
  final String venueId;
  final String venueName;
  final bool active;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const StaffMember({
    required this.uid,
    required this.email,
    required this.name,
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.role,
    required this.venueId,
    required this.venueName,
    required this.active,
    this.createdAt,
    this.updatedAt,
  });

  String get displayName {
    final fullName = '$firstName $lastName'.trim();

    if (fullName.isNotEmpty) {
      return fullName;
    }

    if (name.trim().isNotEmpty) {
      return name.trim();
    }

    if (email.isNotEmpty) {
      return email;
    }

    return 'Без имени';
  }

  String get roleName => StaffPermissions.roleName(role);

  String get statusName => active ? 'Активен' : 'Заблокирован';

  bool get isOwner => StaffPermissions.isOwner(role);

  bool get isAdmin => StaffPermissions.isAdmin(role);

  bool get isWaiter => StaffPermissions.isWaiter(role);

  bool get hasValidProfile =>
      uid.isNotEmpty &&
      venueId.isNotEmpty &&
      StaffPermissions.isSupportedRole(role);

  bool get canAccessVenue => active && hasValidProfile;

  static String _readString(dynamic value) {
    return value is String ? value.trim() : '';
  }

  static DateTime? _readDate(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    if (value is String) {
      return DateTime.tryParse(value);
    }

    return null;
  }

  factory StaffMember.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    if (data == null) {
      throw StateError('Профиль сотрудника не найден.');
    }

    final storedUid = _readString(data['uid']);

    if (storedUid.isNotEmpty && storedUid != document.id) {
      throw StateError('Некорректный UID сотрудника.');
    }

    return StaffMember(
      uid: document.id,
      email: _readString(data['email']),
      name: _readString(data['name']),
      firstName: _readString(data['firstName']),
      lastName: _readString(data['lastName']),
      phone: _readString(data['phone']),
      role: StaffPermissions.normalize(_readString(data['role'])),
      venueId: _readString(data['venueId']),
      venueName: _readString(data['venueName']),
      active: data['active'] == true,
      createdAt: _readDate(data['createdAt']),
      updatedAt: _readDate(data['updatedAt']),
    );
  }
}
