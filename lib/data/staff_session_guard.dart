import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/staff_member.dart';

class StaffSessionGuard {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<User?> watchAuth() => _auth.authStateChanges();

  String? get currentUid => _auth.currentUser?.uid;

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchProfile(String uid) {
    return _firestore
        .collection('staff_users')
        .doc(uid)
        .snapshots(includeMetadataChanges: true);
  }

  StaffMember validateProfile(
    DocumentSnapshot<Map<String, dynamic>> document, {
    required String uid,
    required String venueId,
  }) {
    if (_auth.currentUser?.uid != uid || document.id != uid) {
      throw StateError('Сессия изменилась.');
    }
    if (document.metadata.isFromCache || document.metadata.hasPendingWrites) {
      throw StateError('Права доступа не подтверждены сервером.');
    }
    final member = StaffMember.fromFirestore(document);
    if (!member.active) {
      throw StateError('Ваш доступ заблокирован владельцем заведения.');
    }
    if (!member.hasValidProfile || member.venueId != venueId) {
      throw StateError('Недействительный профиль сотрудника.');
    }
    return member;
  }

  Future<void> terminateSession(String uid) async {
    if (_auth.currentUser?.uid == uid) {
      await _auth.signOut();
    }
  }
}
