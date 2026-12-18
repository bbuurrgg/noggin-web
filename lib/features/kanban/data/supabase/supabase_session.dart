import 'package:supabase_flutter/supabase_flutter.dart';

/// Session helpers shared by the Supabase repositories.
extension SupabaseSession on SupabaseClient {
  /// Id of the signed-in user. Throws if nobody is signed in.
  String get requireUserId {
    final id = auth.currentUser?.id;
    if (id == null) throw StateError('Sign in to continue.');
    return id;
  }

  /// Refreshes an expired session and hands the current access token to the
  /// realtime socket, so new channels are not rejected after the app was
  /// idle.
  Future<void> ensureFreshRealtimeAuth() async {
    var session = auth.currentSession;
    if (session?.isExpired ?? false) {
      final response = await auth.refreshSession();
      session = response.session ?? auth.currentSession;
    }
    await realtime.setAuth(session?.accessToken);
  }

  /// Opens a realtime stream after [ensureFreshRealtimeAuth].
  Stream<T> realtimeStream<T>(Stream<T> Function() open) async* {
    await ensureFreshRealtimeAuth();
    yield* open();
  }
}

/// Realtime can deliver the same row twice during reconnects; keep the
/// latest copy of each id.
List<Map<String, dynamic>> uniqueRowsById(List<Map<String, dynamic>> rows) {
  final byId = <String, Map<String, dynamic>>{};
  for (final row in rows) {
    final id = row['id'];
    if (id is String) byId[id] = row;
  }
  return byId.values.toList();
}
