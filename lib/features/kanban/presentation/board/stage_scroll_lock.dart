import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

void handleHorizontalStagePointerSignal(
  PointerSignalEvent event,
  ScrollController controller,
) {
  if (event is! PointerScrollEvent || !controller.hasClients) {
    return;
  }

  final delta =
      event.scrollDelta.dx.abs() > event.scrollDelta.dy.abs()
          ? event.scrollDelta.dx
          : event.scrollDelta.dy;
  if (delta == 0.0) {
    return;
  }

  GestureBinding.instance.pointerSignalResolver.register(event, (
    PointerSignalEvent resolvedEvent,
  ) {
    if (resolvedEvent is! PointerScrollEvent || !controller.hasClients) {
      return;
    }

    final position = controller.position;
    final nextOffset =
        (controller.offset + delta)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    if (nextOffset != controller.offset) {
      controller.jumpTo(nextOffset);
    }
    resolvedEvent.respond(allowPlatformDefault: false);
  });
}

class StageTaskScrollLock extends SingleChildRenderObjectWidget {
  const StageTaskScrollLock({
    super.key,
    required this.taskScrollController,
    required this.stageScrollController,
    required super.child,
  });

  final ScrollController taskScrollController;
  final ScrollController stageScrollController;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderStageTaskScrollLock(
      taskScrollController: taskScrollController,
      stageScrollController: stageScrollController,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderStageTaskScrollLock renderObject,
  ) {
    renderObject
      ..taskScrollController = taskScrollController
      ..stageScrollController = stageScrollController;
  }
}

class RenderStageTaskScrollLock extends RenderProxyBox {
  RenderStageTaskScrollLock({
    required ScrollController taskScrollController,
    required ScrollController stageScrollController,
  }) : _taskScrollController = taskScrollController,
       _stageScrollController = stageScrollController;

  ScrollController _taskScrollController;
  set taskScrollController(ScrollController value) {
    _taskScrollController = value;
  }

  ScrollController _stageScrollController;
  set stageScrollController(ScrollController value) {
    _stageScrollController = value;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) {
      return false;
    }
    result.add(BoxHitTestEntry(this, position));
    return hitTestChildren(result, position: position) || hitTestSelf(position);
  }

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is! PointerScrollEvent) {
      return;
    }

    final isShiftScroll =
        HardwareKeyboard.instance.isShiftPressed &&
        event.kind == PointerDeviceKind.mouse;
    final isHorizontalScroll =
        isShiftScroll ||
        event.scrollDelta.dx.abs() > event.scrollDelta.dy.abs();

    if (isHorizontalScroll) {
      handleHorizontalStagePointerSignal(event, _stageScrollController);
      return;
    }

    final hasVerticalOverflow =
        _taskScrollController.hasClients &&
        _taskScrollController.position.maxScrollExtent >
            _taskScrollController.position.minScrollExtent;

    if (!hasVerticalOverflow) {
      handleHorizontalStagePointerSignal(event, _stageScrollController);
      return;
    }

    if (event.scrollDelta.dy == 0.0) {
      return;
    }

    GestureBinding.instance.pointerSignalResolver.register(event, (
      PointerSignalEvent resolvedEvent,
    ) {
      if (resolvedEvent is! PointerScrollEvent ||
          !_taskScrollController.hasClients) {
        return;
      }

      final position = _taskScrollController.position;
      final nextOffset =
          (position.pixels + resolvedEvent.scrollDelta.dy)
              .clamp(position.minScrollExtent, position.maxScrollExtent)
              .toDouble();
      if (nextOffset != position.pixels) {
        position.pointerScroll(resolvedEvent.scrollDelta.dy);
      }
      resolvedEvent.respond(allowPlatformDefault: false);
    });
  }
}
