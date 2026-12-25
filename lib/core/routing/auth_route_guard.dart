const _publicLocations = {'/', '/login', '/setup'};

/// Keeps every application route behind the in-memory admin session.
String? authRouteRedirect({
  required String location,
  required bool isAuthenticated,
}) {
  final isPublicLocation = _publicLocations.contains(location);
  if (!isAuthenticated && !isPublicLocation) return '/login';
  if (isAuthenticated && isPublicLocation) return '/dashboard';
  return null;
}

/// Sends users back to login if they revisit setup after initial setup.
String? completedSetupRouteRedirect({
  required String location,
  required bool isSetupComplete,
}) {
  if (location == '/setup' && isSetupComplete) return '/login';
  return null;
}
