import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/staff_member.dart';
import 'staff_session_guard.dart';

enum StaffSessionStatus { checking, authorized, unavailable, revoked }

class StaffSessionController extends ChangeNotifier {
  StaffSessionController({required this.uid, required this.venueId});

  final String uid;
  final String venueId;
  final StaffSessionGuard _guard = StaffSessionGuard();
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _profileSubscription;
  StaffSessionStatus _status = StaffSessionStatus.checking;
  StaffMember? _member;
  String? _message;
  Timer? _retryTimer;
  bool _started = false;
  bool _disposed = false;
  bool _revoked = false;

  StaffSessionStatus get status => _status;
  StaffMember? get member => _member;
  String? get message => _message;

  void _publish(
    StaffSessionStatus status, {
    StaffMember? member,
    String? message,
  }) {
    if (_disposed) return;
    _status = status;
    _member = member;
    _message = message;
    notifyListeners();
  }

  void start() {
    if (_started || _disposed) return;
    _started = true;
    if (_guard.currentUid != uid) {
      unawaited(_revoke('Сессия завершена.'));
      return;
    }
    _authSubscription = _guard.watchAuth().listen(
      (user) {
        if (user?.uid != uid) {
          unawaited(_revoke('Сессия завершена.'));
        }
      },
      onError: (Object error) {
        unawaited(_revoke('Не удалось подтвердить авторизацию.'));
      },
      onDone: () {
        unawaited(_revoke('Подписка авторизации завершена.'));
      },
    );
    _profileSubscription = _guard
        .watchProfile(uid)
        .listen(
          _handleProfile,
          onError: _handleError,
          onDone: _handleProfileDone,
        );
  }

  void _handleProfileDone() {
    if (_disposed || _revoked) return;
    _publish(
      StaffSessionStatus.unavailable,
      message: 'Соединение потеряно. Восстанавливаем доступ...',
    );
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _revoked || _retryTimer?.isActive == true) return;
    _retryTimer = Timer(const Duration(seconds: 5), () async {
      if (_disposed || _revoked) return;
      try {
        await _profileSubscription?.cancel();
        if (_disposed || _revoked) return;
        if (_guard.currentUid != uid) {
          await _revoke('Сессия завершена.');
          return;
        }
        _profileSubscription = _guard
            .watchProfile(uid)
            .listen(
              _handleProfile,
              onError: _handleError,
              onDone: _handleProfileDone,
            );
      } catch (_) {
        _scheduleReconnect();
      }
    });
  }

  void _handleProfile(DocumentSnapshot<Map<String, dynamic>> document) {
    if (_disposed || _revoked) return;
    if (document.metadata.isFromCache || document.metadata.hasPendingWrites) {
      _publish(
        StaffSessionStatus.unavailable,
        message: 'Ожидание подтверждения прав доступа.',
      );
      return;
    }
    try {
      final member = _guard.validateProfile(
        document,
        uid: uid,
        venueId: venueId,
      );
      _publish(StaffSessionStatus.authorized, member: member);
    } on StateError catch (error) {
      unawaited(_revoke(error.message.toString()));
    } catch (_) {
      unawaited(_revoke('Не удалось подтвердить профиль сотрудника.'));
    }
  }

  void _handleError(Object error) {
    if (_disposed || _revoked) return;
    if (error is FirebaseException && error.code == 'permission-denied') {
      unawaited(_revoke('Доступ к рабочему кабинету запрещён.'));
      return;
    }
    _publish(
      StaffSessionStatus.unavailable,
      message: 'Не удалось проверить права доступа.',
    );
    _scheduleReconnect();
  }

  Future<void> _revoke(String message) async {
    if (_disposed || _revoked) return;
    _revoked = true;
    _retryTimer?.cancel();
    _publish(StaffSessionStatus.revoked, message: message);
    try {
      await _guard.terminateSession(uid);
    } catch (_) {
      _publish(
        StaffSessionStatus.revoked,
        message: 'Доступ закрыт. Не удалось завершить авторизацию.',
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    unawaited(_authSubscription?.cancel());
    unawaited(_profileSubscription?.cancel());
    super.dispose();
  }
}
