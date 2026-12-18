import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/staff_service.dart';
import '../../data/staff_invitation_service.dart';
import '../../models/staff_member.dart';
import '../../models/staff_invitation.dart';

class StaffManagementScreen extends StatefulWidget {
  const StaffManagementScreen({super.key});

  @override
  State<StaffManagementScreen> createState() => _StaffManagementScreenState();
}

class _StaffManagementScreenState extends State<StaffManagementScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _cardColor = Color(0xFF1A1A1A);
  final StaffService _staffService = StaffService();
  final StaffInvitationService _invitationService = StaffInvitationService();
  StaffMember? _currentStaff;
  Stream<List<StaffMember>>? _staffStream;
  Stream<List<StaffInvitation>>? _invitationStream;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isOwner => _currentStaff?.isOwner == true;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _error = null;
      _currentStaff = null;
      _staffStream = null;
      _invitationStream = null;
    });
    try {
      final member = await _staffService.getCurrentStaff();
      if (!member.isOwner && !member.isAdmin) {
        throw StateError('Нет доступа к управлению сотрудниками.');
      }
      if (!mounted) return;
      setState(() {
        _currentStaff = member;
        _staffStream = _staffService.watchStaff();
        _invitationStream = member.isOwner
            ? _invitationService.watchInvitations()
            : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось загрузить сотрудников. Проверьте права доступа и подключение.';
        _loading = false;
      });
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _runAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    if (_busy || !_isOwner) return;
    setState(() => _busy = true);
    try {
      await action();
      _notify(successMessage);
    } catch (error) {
      _notify(
        'Не удалось выполнить действие. Проверьте права доступа и подключение.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    _notify('Код приглашения скопирован.');
  }

  Future<void> _createInvitation() async {
    if (_busy || !_isOwner) return;
    String email = '';
    String role = 'waiter';
    final confirmed = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          backgroundColor: _cardColor,
          title: const Text(
            'Пригласить сотрудника',
            style: TextStyle(color: _gold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                keyboardType: TextInputType.emailAddress,
                onChanged: (value) => email = value,
                decoration: const InputDecoration(
                  labelText: 'Электронная почта',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButton<String>(
                value: role,
                isExpanded: true,
                dropdownColor: _cardColor,
                items: const [
                  DropdownMenuItem(value: 'waiter', child: Text('Официант')),
                  DropdownMenuItem(
                    value: 'admin',
                    child: Text('Администратор'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) updateDialog(() => role = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Создать', style: TextStyle(color: _gold)),
            ),
          ],
        ),
      ),
    );

    if (!mounted || confirmed != true) return;
    if (email.trim().isEmpty) {
      _notify('Введите электронную почту.');
      return;
    }
    await _runAction(() async {
      final code = await _invitationService.createInvitation(
        email: email,
        role: role,
      );
      if (!mounted) return;
      await showDialog<void>(
        useRootNavigator: false,
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: _cardColor,
          title: const Text(
            'Приглашение создано',
            style: TextStyle(color: _gold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Передайте этот код сотруднику. Код действует 23 часа.',
              ),
              const SizedBox(height: 16),
              SelectableText(
                code,
                style: const TextStyle(
                  color: _gold,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => _copyCode(code),
              child: const Text('Копировать'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Готово'),
            ),
          ],
        ),
      );
    }, 'Приглашение успешно создано.');
  }

  Future<void> _cancelInvitation(StaffInvitation invitation) async {
    if (_busy || !_isOwner) return;
    final confirmed = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _cardColor,
        title: const Text('Отменить приглашение?'),
        content: Text(invitation.email),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Назад'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Отменить приглашение',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _runAction(
      () => _invitationService.cancelInvitation(invitation.id),
      'Приглашение отменено.',
    );
  }

  Widget _buildInvitationCard(StaffInvitation invitation) {
    return Card(
      key: ValueKey(invitation.id),
      color: _cardColor,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              invitation.email,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(invitation.roleName, style: const TextStyle(color: _gold)),
            const SizedBox(height: 6),
            Text(
              invitation.statusName,
              style: TextStyle(
                color: invitation.isAccepted
                    ? Colors.greenAccent
                    : invitation.isUsable
                    ? _gold
                    : Colors.grey,
              ),
            ),
            if (invitation.isUsable)
              TextButton.icon(
                onPressed: _busy ? null : () => _copyCode(invitation.id),
                icon: const Icon(Icons.copy, color: _gold),
                label: const Text(
                  'Копировать код',
                  style: TextStyle(color: _gold),
                ),
              ),
            if (invitation.isPending)
              TextButton.icon(
                onPressed: _busy ? null : () => _cancelInvitation(invitation),
                icon: const Icon(
                  Icons.cancel_outlined,
                  color: Colors.redAccent,
                ),
                label: const Text(
                  'Отменить',
                  style: TextStyle(color: Colors.redAccent),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool _canManage(StaffMember member) {
    return _isOwner &&
        member.uid != _currentStaff?.uid &&
        member.venueId == _currentStaff?.venueId &&
        (member.isAdmin || member.isWaiter);
  }

  Future<void> _changeRole(StaffMember member) async {
    if (_busy || !_canManage(member)) return;
    String role = member.role;
    final confirmed = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          backgroundColor: _cardColor,
          title: const Text(
            'Изменить должность',
            style: TextStyle(color: _gold),
          ),
          content: DropdownButton<String>(
            value: role,
            isExpanded: true,
            dropdownColor: _cardColor,
            items: const [
              DropdownMenuItem(value: 'waiter', child: Text('Официант')),
              DropdownMenuItem(value: 'admin', child: Text('Администратор')),
            ],
            onChanged: (value) {
              if (value != null) updateDialog(() => role = value);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Сохранить', style: TextStyle(color: _gold)),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true || role == member.role) return;
    await _runAction(
      () => _staffService.changeRole(uid: member.uid, role: role),
      'Должность изменена.',
    );
  }

  Future<void> _toggleActive(StaffMember member) async {
    if (_busy || !_canManage(member)) return;
    final activate = !member.active;
    final confirmed = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _cardColor,
        title: Text(
          activate ? 'Разблокировать сотрудника?' : 'Заблокировать сотрудника?',
        ),
        content: Text(member.displayName),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              activate ? 'Разблокировать' : 'Заблокировать',
              style: TextStyle(
                color: activate ? Colors.greenAccent : Colors.redAccent,
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _runAction(
      () => _staffService.setActive(uid: member.uid, active: activate),
      activate ? 'Сотрудник разблокирован.' : 'Сотрудник заблокирован.',
    );
  }

  Future<void> _editProfile(StaffMember member) async {
    if (_busy || !_canManage(member)) return;
    String firstName = member.firstName;
    String lastName = member.lastName;
    String phone = member.phone;
    final confirmed = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _cardColor,
        scrollable: true,
        title: const Text(
          'Редактировать сотрудника',
          style: TextStyle(color: _gold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: firstName,
              maxLength: 80,
              onChanged: (value) => firstName = value,
              decoration: const InputDecoration(labelText: 'Имя'),
            ),
            TextFormField(
              initialValue: lastName,
              maxLength: 80,
              onChanged: (value) => lastName = value,
              decoration: const InputDecoration(labelText: 'Фамилия'),
            ),
            TextFormField(
              initialValue: phone,
              maxLength: 32,
              keyboardType: TextInputType.phone,
              onChanged: (value) => phone = value,
              decoration: const InputDecoration(labelText: 'Телефон'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Сохранить', style: TextStyle(color: _gold)),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (firstName.trim().isEmpty) {
      _notify('Введите имя сотрудника.');
      return;
    }
    await _runAction(
      () => _staffService.updateStaffProfile(
        uid: member.uid,
        firstName: firstName,
        lastName: lastName,
        phone: phone,
      ),
      'Данные сотрудника обновлены.',
    );
  }

  Widget _buildStaffCard(StaffMember member) {
    return Card(
      key: ValueKey(member.uid),
      color: _cardColor,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: _gold.withValues(alpha: 0.15),
                  child: Icon(
                    member.isOwner
                        ? Icons.workspace_premium
                        : Icons.person_outline,
                    color: _gold,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.displayName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        member.roleName,
                        style: const TextStyle(color: _gold),
                      ),
                    ],
                  ),
                ),
                Icon(
                  member.active ? Icons.check_circle : Icons.block,
                  color: member.active ? Colors.greenAccent : Colors.redAccent,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(member.email, style: const TextStyle(color: Colors.white70)),
            if (member.phone.isNotEmpty)
              Text(member.phone, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            Text(
              member.statusName,
              style: TextStyle(
                color: member.active ? Colors.greenAccent : Colors.redAccent,
              ),
            ),
            if (_canManage(member)) ...[
              const Divider(color: Colors.white12),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : () => _editProfile(member),
                    icon: const Icon(Icons.edit_outlined, color: _gold),
                    label: const Text(
                      'Изменить',
                      style: TextStyle(color: _gold),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _changeRole(member),
                    icon: const Icon(
                      Icons.manage_accounts_outlined,
                      color: _gold,
                    ),
                    label: const Text(
                      'Должность',
                      style: TextStyle(color: _gold),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _toggleActive(member),
                    icon: Icon(
                      member.active ? Icons.lock_outline : Icons.lock_open,
                      color: member.active
                          ? Colors.redAccent
                          : Colors.greenAccent,
                    ),
                    label: Text(
                      member.active ? 'Заблокировать' : 'Разблокировать',
                      style: TextStyle(
                        color: member.active
                            ? Colors.redAccent
                            : Colors.greenAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStaffList() {
    return StreamBuilder<List<StaffMember>>(
      stream: _staffStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'Не удалось загрузить сотрудников.',
            style: TextStyle(color: Colors.redAccent),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: _gold));
        }
        final members = snapshot.data!;
        if (members.isEmpty) {
          return const Text(
            'Сотрудники пока отсутствуют.',
            style: TextStyle(color: Colors.white70),
          );
        }
        return Column(children: members.map(_buildStaffCard).toList());
      },
    );
  }

  Widget _buildInvitationList() {
    return StreamBuilder<List<StaffInvitation>>(
      stream: _invitationStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'Не удалось загрузить приглашения.',
            style: TextStyle(color: Colors.redAccent),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: _gold));
        }
        final invitations = snapshot.data!;
        if (invitations.isEmpty) {
          return const Text(
            'Приглашений пока нет.',
            style: TextStyle(color: Colors.white70),
          );
        }
        return Column(children: invitations.map(_buildInvitationCard).toList());
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _gold));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: Colors.redAccent,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _initialize,
                child: const Text('Повторить', style: TextStyle(color: _gold)),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: _gold,
      backgroundColor: _cardColor,
      onRefresh: () async {
        if (!_busy) await _initialize();
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 4,
              child: _busy ? const LinearProgressIndicator(color: _gold) : null,
            ),
            const Text(
              'Команда заведения',
              style: TextStyle(
                color: _gold,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _currentStaff?.venueName ?? '',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            if (_isOwner) ...[
              ElevatedButton.icon(
                onPressed: _busy ? null : _createInvitation,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Пригласить сотрудника'),
              ),
              const SizedBox(height: 24),
            ],
            const Text(
              'Сотрудники',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            _buildStaffList(),
            if (_isOwner) ...[
              const SizedBox(height: 24),
              const Text(
                'Приглашения',
                style: TextStyle(
                  color: _gold,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              _buildInvitationList(),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
