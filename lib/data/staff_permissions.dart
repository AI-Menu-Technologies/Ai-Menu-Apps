class StaffPermissions {
  static const String owner = 'owner';
  static const String admin = 'admin';
  static const String waiter = 'waiter';

  static const List<String> assignableRoles = [admin, waiter];

  static String normalize(String role) {
    return role.trim().toLowerCase();
  }

  static bool isOwner(String role) {
    return normalize(role) == owner;
  }

  static bool isAdmin(String role) {
    return normalize(role) == admin;
  }

  static bool isWaiter(String role) {
    return normalize(role) == waiter;
  }

  static bool isSupportedRole(String role) {
    return isOwner(role) || isAdmin(role) || isWaiter(role);
  }

  static bool canViewOrders(String role) {
    return isSupportedRole(role);
  }

  static bool canManageOrders(String role) {
    return isSupportedRole(role);
  }

  static bool canUseChats(String role) {
    return isSupportedRole(role);
  }

  static bool canManageReservations(String role) {
    return isSupportedRole(role);
  }

  static bool canManageTables(String role) {
    return isOwner(role) || isAdmin(role);
  }

  static bool canViewStaff(String role) {
    return isOwner(role) || isAdmin(role);
  }

  static bool canCreateStaff(String role) {
    return isOwner(role);
  }

  static bool canEditStaff(String role) {
    return isOwner(role);
  }

  static bool canAssignRoles(String role) {
    return isOwner(role);
  }

  static bool canBlockStaff(String role) {
    return isOwner(role);
  }

  static bool canEditMenu(String role) {
    return isOwner(role) || isAdmin(role);
  }

  static bool canEditPrices(String role) {
    return isOwner(role);
  }

  static bool canViewRevenue(String role) {
    return isOwner(role) || isAdmin(role);
  }

  static bool canViewFinancialAnalytics(String role) {
    return isOwner(role);
  }

  static bool canManageVenueSettings(String role) {
    return isOwner(role);
  }

  static bool canManageStaffMember(String currentRole, String targetRole) {
    return isOwner(currentRole) &&
        assignableRoles.contains(normalize(targetRole));
  }

  static String roleName(String role) {
    switch (normalize(role)) {
      case owner:
        return 'Владелец';
      case admin:
        return 'Администратор';
      case waiter:
        return 'Официант';
      default:
        return 'Неизвестная роль';
    }
  }
}
