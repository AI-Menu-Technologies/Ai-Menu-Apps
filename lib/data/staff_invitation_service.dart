import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/staff_invitation.dart';
import 'staff_service.dart';
import 'staff_permissions.dart';

class StaffInvitationService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final StaffService _staffService = StaffService();

  CollectionReference<Map<String, dynamic>> get _invitations =>
      _firestore.collection('staff_invitations');

  Future<String> _requireOwnerVenue() async {
    final member = await _staffService.getCurrentStaff();
    if (!member.isOwner) {
      throw StateError('Действие доступно только владельцу.');
    }
    final venue = await _firestore
        .collection('venues')
        .doc(member.venueId)
        .get(const GetOptions(source: Source.server));
    if (!venue.exists ||
        venue.data()?['ownerUid'] != member.uid ||
        venue.data()?['status'] != 'active') {
      throw StateError('Не удалось подтвердить права владельца.');
    }
    return member.venueId;
  }

  String _normalizeEmail(String email) {
    final value = email.trim().toLowerCase();
    if (value.length > 254 ||
        !RegExp(r"^[^@\s]+@[^@\s]+\.[^@\s]+$").hasMatch(value)) {
      throw ArgumentError("Введите корректный Email.");
    }
    return value;
  }

  Future<String> createInvitation({
    required String email,
    required String role,
  }) async {
    final venueId = await _requireOwnerVenue();
    final user = _auth.currentUser;
    if (user == null) throw StateError('Необходимо авторизоваться.');
    final cleanEmail = _normalizeEmail(email);
    final cleanRole = StaffPermissions.normalize(role);
    if (!StaffPermissions.assignableRoles.contains(cleanRole)) {
      throw ArgumentError('Недопустимая должность.');
    }
    final reference = _invitations.doc();
    await reference.set({
      'venueId': venueId,
      'email': cleanEmail,
      'role': cleanRole,
      'createdBy': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(
        DateTime.now().add(const Duration(hours: 23)),
      ),
      'status': 'pending',
    });
    return reference.id;
  }

  Stream<List<StaffInvitation>> watchInvitations() async* {
    final venueId = await _requireOwnerVenue();
    yield* _invitations.where('venueId', isEqualTo: venueId).snapshots().map((
      snapshot,
    ) {
      final items = snapshot.docs.map(StaffInvitation.fromFirestore).toList();
      items.sort(
        (a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)),
      );
      return items;
    });
  }

  Future<void> cancelInvitation(String id) async {
    final venueId = await _requireOwnerVenue();
    final reference = _invitations.doc(id.trim());
    await _firestore.runTransaction((transaction) async {
      final document = await transaction.get(reference);
      final invitation = StaffInvitation.fromFirestore(document);
      if (invitation.venueId != venueId || !invitation.isPending) {
        throw StateError('Невозможно отменить приглашение.');
      }
      transaction.update(reference, {
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> registerAccount({
    required String email,
    required String password,
  }) async {
    if (_auth.currentUser != null) {
      throw StateError('Сначала выйдите из текущего аккаунта.');
    }
    final cleanEmail = _normalizeEmail(email);
    if (password.length < 8) {
      throw ArgumentError('Пароль должен содержать минимум 8 символов.');
    }
    final result = await _auth.createUserWithEmailAndPassword(
      email: cleanEmail,
      password: password,
    );
    final user = result.user;
    if (user == null) throw StateError('Не удалось создать аккаунт.');
    await user.sendEmailVerification();
  }

  Future<void> signInForRegistration({
    required String email,
    required String password,
  }) async {
    if (_auth.currentUser != null) {
      throw StateError('Сначала выйдите из текущего аккаунта.');
    }
    await _auth.signInWithEmailAndPassword(
      email: _normalizeEmail(email),
      password: password,
    );
  }

  Future<void> resendVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Необходимо авторизоваться.');
    await user.reload();
    final current = _auth.currentUser;
    if (current == null || current.uid != user.uid) {
      throw StateError('Сессия авторизации изменилась.');
    }
    if (!current.emailVerified) {
      await current.sendEmailVerification();
    }
  }

  Future<bool> refreshEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    await user.reload();
    final current = _auth.currentUser;
    if (current == null || current.uid != user.uid || !current.emailVerified) {
      return false;
    }
    final token = await current.getIdTokenResult(true);
    return token.claims?['email_verified'] == true;
  }

  Future<StaffInvitation> getInvitation(String code) async {
    final id = code.trim();
    if (!RegExp(r"^[A-Za-z0-9]{20}$").hasMatch(id)) {
      throw ArgumentError("Некорректный код приглашения.");
    }
    if (!await refreshEmailVerification()) {
      throw StateError("Подтвердите электронную почту.");
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError("Необходимо авторизоваться.");
    final document = await _invitations
        .doc(id)
        .get(const GetOptions(source: Source.server));
    final invitation = StaffInvitation.fromFirestore(document);
    if (!invitation.isValid ||
        !invitation.isUsable ||
        invitation.email != user.email) {
      throw StateError("Приглашение недействительно или просрочено.");
    }
    return invitation;
  }

  Future<void> acceptInvitation({
    required String code,
    required String expectedVenueId,
    required String firstName,
    required String lastName,
    required String phone,
  }) async {
    final cleanFirstName = firstName.trim();
    final cleanLastName = lastName.trim();
    final cleanPhone = phone.trim();
    if (cleanFirstName.isEmpty ||
        cleanFirstName.length > 80 ||
        cleanLastName.length > 80 ||
        cleanPhone.length > 32) {
      throw ArgumentError('Проверьте данные сотрудника.');
    }
    final invitation = await getInvitation(code);
    if (expectedVenueId.isEmpty || invitation.venueId != expectedVenueId) {
      throw StateError('Приглашение относится к другому заведению.');
    }
    final user = _auth.currentUser;
    if (user == null || user.email != invitation.email) {
      throw StateError('Не удалось подтвердить аккаунт.');
    }
    final staffRef = _firestore.collection('staff_users').doc(user.uid);
    final existing = await staffRef.get(
      const GetOptions(source: Source.server),
    );
    if (existing.exists) {
      throw StateError('Аккаунт сотрудника уже существует.');
    }
    final venue = await _firestore
        .collection('venues')
        .doc(invitation.venueId)
        .get(const GetOptions(source: Source.server));
    final venueData = venue.data();
    if (venueData == null || venueData['status'] != 'active') {
      throw StateError('Заведение недоступно.');
    }
    final venueName = venueData['name'];
    if (venueName is! String || venueName.isEmpty || venueName.length > 200) {
      throw StateError('Некорректные данные заведения.');
    }
    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('Сессия авторизации изменилась.');
    }
    final batch = _firestore.batch();
    batch.set(staffRef, {
      'uid': user.uid,
      'email': invitation.email,
      'role': invitation.role,
      'venueId': invitation.venueId,
      'venueName': venueName,
      'active': true,
      'invitationId': invitation.id,
      'firstName': cleanFirstName,
      'lastName': cleanLastName,
      'name': [cleanFirstName, cleanLastName].join(' ').trim(),
      'phone': cleanPhone,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(_invitations.doc(invitation.id), {
      'status': 'accepted',
      'acceptedBy': user.uid,
      'acceptedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }
}
