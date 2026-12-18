import 'package:cloud_firestore/cloud_firestore.dart';

class StaffInvitation {
  final String id;
  final String venueId;
  final String email;
  final String role;
  final String createdBy;
  final String status;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final DateTime? cancelledAt;
  final String? acceptedBy;

  const StaffInvitation({
    required this.id,
    required this.venueId,
    required this.email,
    required this.role,
    required this.createdBy,
    required this.status,
    this.createdAt,
    this.expiresAt,
    this.acceptedAt,
    this.cancelledAt,
    this.acceptedBy,
  });

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isCancelled => status == 'cancelled';
  bool get isExpired =>
      expiresAt == null || !expiresAt!.isAfter(DateTime.now());
  bool get isUsable => isPending && !isExpired;
  bool get isValidRole => role == 'admin' || role == 'waiter';
  bool get isValid =>
      id.isNotEmpty &&
      venueId.isNotEmpty &&
      email.isNotEmpty &&
      createdBy.isNotEmpty &&
      isValidRole;

  String get roleName {
    if (role == 'admin') return 'Администратор';
    if (role == 'waiter') return 'Официант';
    return 'Неизвестная роль';
  }

  String get statusName {
    if (isAccepted) return 'Принято';
    if (isCancelled) return 'Отменено';
    if (isPending && isExpired) return 'Просрочено';
    if (isPending) return 'Ожидает активации';
    return 'Неизвестный статус';
  }

  static DateTime? _readDate(dynamic value) {
    return value is Timestamp ? value.toDate() : null;
  }

  static String _readString(dynamic value) {
    return value is String ? value : '';
  }

  factory StaffInvitation.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    if (data == null) {
      throw StateError('Приглашение не найдено.');
    }
    return StaffInvitation(
      id: document.id,
      venueId: _readString(data['venueId']),
      email: _readString(data['email']),
      role: _readString(data['role']),
      createdBy: _readString(data['createdBy']),
      status: _readString(data['status']),
      createdAt: _readDate(data['createdAt']),
      expiresAt: _readDate(data['expiresAt']),
      acceptedAt: _readDate(data['acceptedAt']),
      cancelledAt: _readDate(data['cancelledAt']),
      acceptedBy: data['acceptedBy'] is String
          ? data['acceptedBy'] as String
          : null,
    );
  }
}
