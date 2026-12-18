import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../data/staff_invitation_service.dart';
import '../../models/staff_invitation.dart';

class StaffRegistrationScreen extends StatefulWidget {
  final String venueId;
  final String venueName;

  const StaffRegistrationScreen({
    super.key,
    required this.venueId,
    required this.venueName,
  });

  @override
  State<StaffRegistrationScreen> createState() =>
      _StaffRegistrationScreenState();
}

class _StaffRegistrationScreenState extends State<StaffRegistrationScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _background = Color(0xFF0D0D0D);
  final StaffInvitationService _service = StaffInvitationService();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _codeController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _phoneController = TextEditingController();
  StaffInvitation? _invitation;
  int _step = 0;
  bool _busy = false;
  bool _exitPromptOpen = false;
  String? _registrationUid;
  bool _obscurePassword = true;
  bool _existingAccount = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _codeController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String _errorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'email-already-in-use':
          return 'Аккаунт уже существует. Выберите продолжение регистрации.';
        case 'invalid-email':
          return 'Некорректная электронная почта.';
        case 'weak-password':
          return 'Слишком простой пароль.';
        case 'wrong-password':
        case 'invalid-credential':
        case 'user-not-found':
          return 'Неверная почта или пароль.';
        case 'too-many-requests':
          return 'Слишком много попыток. Попробуйте позже.';
        case 'network-request-failed':
          return 'Проверьте подключение к интернету.';
        case 'user-disabled':
          return 'Аккаунт отключён.';
      }
    }
    if (error is StateError) return error.message;
    if (error is ArgumentError) return error.message.toString();
    return 'Не удалось выполнить действие. Попробуйте ещё раз.';
  }

  Future<void> _runAction(
    Future<void> Function() action, {
    bool requireSession = true,
  }) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (requireSession &&
          _step > 0 &&
          (_registrationUid == null ||
              FirebaseAuth.instance.currentUser?.uid != _registrationUid)) {
        throw StateError('Сессия регистрации завершена или изменилась.');
      }
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startRegistration() async {
    await _runAction(() async {
      final email = _emailController.text.trim().toLowerCase();
      final password = _passwordController.text;
      if (email.isEmpty || password.isEmpty) {
        throw ArgumentError('Введите электронную почту и пароль.');
      }
      if (FirebaseAuth.instance.currentUser != null) {
        throw StateError('Сначала выйдите из текущего аккаунта.');
      }
      if (!_existingAccount) {
        if (password.length < 8) {
          throw ArgumentError('Пароль должен содержать минимум 8 символов.');
        }
        if (password != password.trim()) {
          throw ArgumentError(
            'Пароль не должен начинаться или заканчиваться пробелом.',
          );
        }
        if (password != _confirmPasswordController.text) {
          throw ArgumentError('Пароли не совпадают.');
        }
      }
      try {
        if (_existingAccount) {
          await _service.signInForRegistration(
            email: email,
            password: password,
          );
        } else {
          await _service.registerAccount(email: email, password: password);
        }
      } catch (error) {
        if (mounted && FirebaseAuth.instance.currentUser?.email == email) {
          _registrationUid = FirebaseAuth.instance.currentUser?.uid;
          setState(() => _step = 1);
          _passwordController.clear();
          _confirmPasswordController.clear();
        }
        rethrow;
      }
      if (!mounted) return;
      _passwordController.clear();
      _confirmPasswordController.clear();
      _registrationUid = FirebaseAuth.instance.currentUser?.uid;
      setState(() => _step = 1);
    });
  }

  Future<void> _checkVerification() async {
    await _runAction(() async {
      final verified = await _service.refreshEmailVerification();
      if (!verified) {
        throw StateError(
          'Почта ещё не подтверждена. Перейдите по ссылке из письма.',
        );
      }
      if (!mounted) return;
      setState(() => _step = 2);
    });
  }

  Future<void> _resendVerification() async {
    await _runAction(() async {
      await _service.resendVerificationEmail();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Запрос на отправку письма выполнен. Проверьте почту.'),
        ),
      );
    });
  }

  Future<void> _checkInvitation() async {
    await _runAction(() async {
      final code = _codeController.text.trim();
      if (code.isEmpty) {
        throw ArgumentError('Введите код приглашения.');
      }
      final invitation = await _service.getInvitation(code);
      if (invitation.venueId != widget.venueId) {
        throw StateError('Приглашение относится к другому заведению.');
      }
      if (!mounted) return;
      setState(() {
        _invitation = invitation;
        _step = 3;
      });
    });
  }

  Future<void> _completeRegistration() async {
    await _runAction(() async {
      final invitation = _invitation;
      if (invitation == null) {
        throw StateError('Сначала проверьте приглашение.');
      }
      if (_firstNameController.text.trim().isEmpty) {
        throw ArgumentError('Введите ваше имя.');
      }
      await _service.acceptInvitation(
        code: invitation.id,
        expectedVenueId: widget.venueId,
        firstName: _firstNameController.text,
        lastName: _lastNameController.text,
        phone: _phoneController.text,
      );
      if (!mounted) return;
      setState(() => _step = 4);
    });
  }

  Future<void> _finishRegistration() async {
    await _runAction(() async {
      if (_registrationUid != null &&
          FirebaseAuth.instance.currentUser?.uid == _registrationUid) {
        await _service.signOut();
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    }, requireSession: false);
  }

  Widget _input({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool password = false,
    int? maxLength,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller,
        enabled: !_busy,
        keyboardType: keyboardType,
        maxLength: maxLength,
        obscureText: password && _obscurePassword,
        autocorrect: false,
        enableSuggestions: !password,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          prefixIcon: Icon(icon, color: _gold),
          filled: true,
          fillColor: const Color(0xFF1A1A1A),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _gold),
          ),
          suffixIcon: password
              ? IconButton(
                  onPressed: _busy
                      ? null
                      : () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                  icon: Icon(
                    _obscurePassword ? Icons.visibility_off : Icons.visibility,
                    color: _gold,
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback action) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: _busy ? null : action,
        style: ElevatedButton.styleFrom(
          backgroundColor: _gold,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildAccountStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.person_add_alt_1, color: _gold, size: 72),
        const SizedBox(height: 24),
        Text(
          _existingAccount
              ? 'Продолжение регистрации'
              : 'Регистрация сотрудника',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _gold,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Используйте электронную почту, указанную в приглашении владельца.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 28),
        _input(
          controller: _emailController,
          label: 'Электронная почта',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
        ),
        _input(
          controller: _passwordController,
          label: 'Пароль',
          icon: Icons.lock_outline,
          password: true,
        ),
        if (!_existingAccount)
          _input(
            controller: _confirmPasswordController,
            label: 'Повторите пароль',
            icon: Icons.lock_outline,
            password: true,
          ),
        _button(
          _existingAccount ? 'Продолжить' : 'Создать аккаунт',
          _startRegistration,
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _existingAccount = !_existingAccount;
                  _error = null;
                  _passwordController.clear();
                  _confirmPasswordController.clear();
                }),
          child: Text(
            _existingAccount
                ? 'Создать новый аккаунт'
                : 'Уже есть аккаунт? Продолжить регистрацию',
            style: const TextStyle(color: _gold),
          ),
        ),
      ],
    );
  }

  Widget _buildVerificationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.mark_email_unread_outlined, color: _gold, size: 80),
        const SizedBox(height: 24),
        const Text(
          'Подтвердите почту',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _gold,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Откройте письмо от сервиса авторизации и перейдите по ссылке подтверждения. Если письма нет, проверьте папку Спам или запросите его повторно.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 16),
        ),
        const SizedBox(height: 12),
        Text(
          FirebaseAuth.instance.currentUser?.email ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _gold, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 28),
        _button('Я подтвердил почту', _checkVerification),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _busy ? null : _resendVerification,
          child: const Text(
            'Отправить письмо повторно',
            style: TextStyle(color: _gold),
          ),
        ),
      ],
    );
  }

  Widget _buildInvitationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.verified_user_outlined, color: _gold, size: 80),
        const SizedBox(height: 24),
        const Text(
          'Код приглашения',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _gold,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Введите код, который вам предоставил владелец заведения.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 16),
        ),
        const SizedBox(height: 28),
        _input(
          controller: _codeController,
          label: 'Код приглашения',
          icon: Icons.vpn_key_outlined,
          maxLength: 20,
        ),
        _button('Проверить приглашение', _checkInvitation),
      ],
    );
  }

  Widget _buildProfileStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.badge_outlined, color: _gold, size: 80),
        const SizedBox(height: 24),
        const Text(
          'Личные данные',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _gold,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Ваша должность',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 8),
        Text(
          _invitation?.roleName ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _gold,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 28),
        _input(
          controller: _firstNameController,
          label: 'Имя',
          icon: Icons.person_outline,
          maxLength: 80,
        ),
        _input(
          controller: _lastNameController,
          label: 'Фамилия',
          icon: Icons.person_outline,
          maxLength: 80,
        ),
        _input(
          controller: _phoneController,
          label: 'Номер телефона',
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
          maxLength: 32,
        ),
        _button('Завершить регистрацию', _completeRegistration),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _invitation = null;
                  _error = null;
                  _step = 2;
                }),
          child: const Text(
            'Изменить код приглашения',
            style: TextStyle(color: _gold),
          ),
        ),
      ],
    );
  }

  Widget _buildSuccessStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.check_circle_outline,
          color: Colors.greenAccent,
          size: 100,
        ),
        const SizedBox(height: 24),
        const Text(
          'Регистрация завершена!',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _gold,
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Ваш аккаунт сотрудника успешно активирован.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 16),
        ),
        const SizedBox(height: 16),
        Text(
          _invitation?.roleName ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _gold,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 32),
        _button('Перейти ко входу', _finishRegistration),
      ],
    );
  }

  Widget _buildCurrentStep() {
    switch (_step) {
      case 0:
        return _buildAccountStep();
      case 1:
        return _buildVerificationStep();
      case 2:
        return _buildInvitationStep();
      case 3:
        return _buildProfileStep();
      case 4:
        return _buildSuccessStep();
      default:
        return _buildAccountStep();
    }
  }

  Future<void> _exitRegistration() async {
    if (_exitPromptOpen) return;
    if (_busy || !mounted) return;
    if (_step == 4) {
      await _finishRegistration();
      return;
    }
    if (_step == 0) {
      Navigator.of(context).pop();
      return;
    }
    _exitPromptOpen = true;
    bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          title: const Text('Выйти из регистрации?'),
          content: const Text(
            'Вы сможете продолжить регистрацию позже, используя свою почту и пароль.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Продолжить'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Выйти', style: TextStyle(color: _gold)),
            ),
          ],
        ),
      );
    } finally {
      _exitPromptOpen = false;
    }
    if (!mounted || confirmed != true) return;
    await _finishRegistration();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy) _exitRegistration();
      },
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background,
          foregroundColor: _gold,
          title: const Text('AI Menu Apps'),
          leading: IconButton(
            onPressed: _busy ? null : _exitRegistration,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              LinearProgressIndicator(
                value: (_step + 1) / 5,
                color: _gold,
                backgroundColor: Colors.white12,
              ),
              if (_busy) const LinearProgressIndicator(color: _gold),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      widget.venueName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildCurrentStep(),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.redAccent),
                        ),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
