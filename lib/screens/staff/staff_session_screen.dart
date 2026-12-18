import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/staff_session_controller.dart';
import '../admin/admin_home_screen.dart';
import 'staff_home_screen.dart';

class StaffSessionScreen extends StatefulWidget {
  const StaffSessionScreen({
    super.key,
    required this.uid,
    required this.venueId,
  });

  final String uid;
  final String venueId;

  @override
  State<StaffSessionScreen> createState() => _StaffSessionScreenState();
}

class _StaffSessionScreenState extends State<StaffSessionScreen> {
  late final StaffSessionController _controller;

  @override
  void initState() {
    super.initState();
    _controller = StaffSessionController(
      uid: widget.uid,
      venueId: widget.venueId,
    );
    _controller.start();
  }

  bool _leaving = false;

  Future<void> _returnToEntry() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    try {
      if (FirebaseAuth.instance.currentUser?.uid == widget.uid) {
        await FirebaseAuth.instance.signOut();
      }
      if (!mounted) return;
      Navigator.of(
        context,
        rootNavigator: true,
      ).pushNamedAndRemoveUntil('/', (route) => false);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось завершить сессию. Повторите попытку.'),
        ),
      );
    } finally {
      _leaving = false;
    }
  }

  Widget _statusScreen(String message, {bool loading = false}) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const CircularProgressIndicator(color: Color(0xFFD4AF37))
                else
                  const Icon(
                    Icons.lock_outline,
                    size: 56,
                    color: Color(0xFFD4AF37),
                  ),
                const SizedBox(height: 24),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 17),
                ),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: _returnToEntry,
                  child: const Text('На главный экран'),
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
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, child) {
        switch (_controller.status) {
          case StaffSessionStatus.checking:
            return _statusScreen('Проверяем права доступа...', loading: true);
          case StaffSessionStatus.unavailable:
            return _statusScreen(
              _controller.message ?? 'Проверка доступа недоступна.',
              loading: true,
            );
          case StaffSessionStatus.revoked:
            return _statusScreen(_controller.message ?? 'Доступ закрыт.');
          case StaffSessionStatus.authorized:
            final member = _controller.member;
            if (member == null) return _statusScreen('Профиль недоступен.');
            final Widget home;
            switch (member.role) {
              case 'owner':
              case 'admin':
                home = const AdminHomeScreen();
                break;
              case 'waiter':
                home = const StaffHomeScreen();
                break;
              default:
                return _statusScreen('Недопустимая роль сотрудника.');
            }
            return Navigator(
              key: ValueKey(member.role),
              onGenerateRoute: (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => home,
              ),
            );
        }
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
