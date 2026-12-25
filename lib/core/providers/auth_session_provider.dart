import 'package:flutter_riverpod/flutter_riverpod.dart';

/// An in-memory session that is cleared whenever the app process restarts.
final authSessionProvider = StateProvider<bool>((ref) => false);
