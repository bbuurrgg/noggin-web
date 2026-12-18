import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_providers.dart';
import '../domain/repositories/activity_repository.dart';
import '../domain/repositories/board_chat_repository.dart';
import '../domain/repositories/board_membership_repository.dart';
import '../domain/repositories/board_repository.dart';
import '../domain/repositories/comment_repository.dart';
import '../domain/repositories/stage_repository.dart';
import '../domain/repositories/task_repository.dart';
import 'supabase/supabase_activity_repository.dart';
import 'supabase/supabase_board_chat_repository.dart';
import 'supabase/supabase_board_membership_repository.dart';
import 'supabase/supabase_board_repository.dart';
import 'supabase/supabase_comment_repository.dart';
import 'supabase/supabase_stage_repository.dart';
import 'supabase/supabase_task_repository.dart';

// One provider per area. Widgets and services depend on the narrow
// interface they need; tests override these with fakes.

final boardRepositoryProvider = Provider<BoardRepository>(
  (ref) => SupabaseBoardRepository(ref.watch(supabaseClientProvider)),
);

final stageRepositoryProvider = Provider<StageRepository>(
  (ref) => SupabaseStageRepository(ref.watch(supabaseClientProvider)),
);

final taskRepositoryProvider = Provider<TaskRepository>(
  (ref) => SupabaseTaskRepository(ref.watch(supabaseClientProvider)),
);

final boardMembershipRepositoryProvider = Provider<BoardMembershipRepository>(
  (ref) => SupabaseBoardMembershipRepository(ref.watch(supabaseClientProvider)),
);

final commentRepositoryProvider = Provider<CommentRepository>(
  (ref) => SupabaseCommentRepository(ref.watch(supabaseClientProvider)),
);

final boardChatRepositoryProvider = Provider<BoardChatRepository>(
  (ref) => SupabaseBoardChatRepository(ref.watch(supabaseClientProvider)),
);

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => SupabaseActivityRepository(ref.watch(supabaseClientProvider)),
);
