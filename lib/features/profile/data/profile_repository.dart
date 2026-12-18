import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/data/auth_providers.dart';
import '../domain/user_profile.dart';

/// Reads and updates rows in `user_profiles` and the `avatars` bucket.
class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  static const _columns =
      'user_id, username, display_name, avatar_url, is_super_admin, system_role';
  static const _avatarBucket = 'avatars';
  static const _avatarTypes = {
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
  };

  Future<UserProfile?> fetch(String userId) async {
    final row =
        await _client
            .from('user_profiles')
            .select(_columns)
            .eq('user_id', userId)
            .maybeSingle();
    return row == null ? null : UserProfile.fromRow(row);
  }

  Future<void> updateNames({
    required String userId,
    required String displayName,
    required String username,
  }) {
    return _client
        .from('user_profiles')
        .update({'display_name': displayName, 'username': username})
        .eq('user_id', userId);
  }

  /// Uploads a new avatar image and points the profile at it. Returns the
  /// public URL of the uploaded file.
  Future<String> uploadAvatar({
    required String userId,
    required Uint8List bytes,
    required String extension,
  }) async {
    final ext = extension.toLowerCase();
    final safeExtension = _avatarTypes.containsKey(ext) ? ext : 'jpg';
    final path =
        '$userId/avatar-${DateTime.now().millisecondsSinceEpoch}.$safeExtension';
    final storage = _client.storage.from(_avatarBucket);
    await storage.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(
        contentType: _avatarTypes[safeExtension],
        upsert: true,
      ),
    );
    final avatarUrl = storage.getPublicUrl(path);
    await _client
        .from('user_profiles')
        .update({'avatar_url': avatarUrl})
        .eq('user_id', userId);
    return avatarUrl;
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(ref.watch(supabaseClientProvider));
});

/// Profile of the signed-in user, or null when signed out.
final currentUserProfileProvider = FutureProvider.autoDispose<UserProfile?>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return ref.watch(profileRepositoryProvider).fetch(user.id);
});
