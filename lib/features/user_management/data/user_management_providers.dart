import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_providers.dart';
import '../../settings/presentation/settings_screen.dart';
import '../domain/system_board.dart';
import '../domain/system_user.dart';
import 'user_management_repository.dart';

final userManagementRepositoryProvider = Provider<UserManagementRepository>((
  ref,
) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseUserManagementRepository(client: client);
});

final systemUsersProvider = FutureProvider.autoDispose<List<SystemUser>>((
  ref,
) async {
  final repository = ref.watch(userManagementRepositoryProvider);
  return repository.listSystemUsers();
});

final systemBoardsProvider = FutureProvider.autoDispose<List<SystemBoard>>((
  ref,
) async {
  final repository = ref.watch(userManagementRepositoryProvider);
  return repository.listSystemBoards();
});

final superAdminTestOverrideProvider = StateProvider<bool?>((ref) => null);

final isSuperAdminProvider = Provider<bool>((ref) {
  final testOverride = ref.watch(superAdminTestOverrideProvider);
  if (testOverride != null) {
    return testOverride;
  }

  final profile = ref.watch(currentUserProfileProvider).valueOrNull;
  if (profile != null && profile.isSuperAdmin) {
    return true;
  }

  // Fallback: If running in demo mode or user is signed in with no profile row yet
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return true; // Demo mode default allows evaluating super admin tools
  }

  return false;
});
