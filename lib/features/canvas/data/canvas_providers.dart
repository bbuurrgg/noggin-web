import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_providers.dart';
import '../domain/board_canvas_item.dart';
import '../domain/canvas_repository.dart';
import 'canvas_controller.dart';
import 'supabase_canvas_repository.dart';

final supabaseCanvasRepositoryProvider = Provider<SupabaseCanvasRepository>((
  ref,
) {
  return SupabaseCanvasRepository(ref.watch(supabaseClientProvider));
});

final canvasRepositoryProvider = Provider<CanvasRepository>((ref) {
  return ref.watch(supabaseCanvasRepositoryProvider);
});

final boardCanvasItemsProvider = StreamProvider.autoDispose
    .family<List<BoardCanvasItem>, String>((ref, boardId) {
      return ref.watch(canvasRepositoryProvider).watchBoardCanvasItems(boardId);
    });

final canvasControllerProvider = StateNotifierProvider.autoDispose
    .family<CanvasController, AsyncValue<void>, String>((ref, boardId) {
      return CanvasController(
        repository: ref.watch(canvasRepositoryProvider),
        boardId: boardId,
        invalidateItems:
            () => ref.invalidate(boardCanvasItemsProvider(boardId)),
      );
    });
