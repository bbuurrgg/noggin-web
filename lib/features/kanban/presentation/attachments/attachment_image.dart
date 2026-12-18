import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/kanban_repository_providers.dart';

/// How long a signed link is valid, and how long the app reuses it. Reusing
/// it keeps the image cache warm; refreshing before expiry avoids broken
/// images on long-open screens.
const _linkLifetime = Duration(hours: 1);
const _linkReuse = Duration(minutes: 50);

/// A link that opens an attachment for the signed-in user. Cached per
/// attachment for [_linkReuse] after the last widget stops using it.
final attachmentDisplayUrlProvider = FutureProvider.autoDispose
    .family<String, String>((ref, attachmentUrl) async {
      final url = await ref
          .watch(taskRepositoryProvider)
          .attachmentDisplayUrl(attachmentUrl, validFor: _linkLifetime);
      final link = ref.keepAlive();
      final timer = Timer(_linkReuse, link.close);
      ref.onDispose(timer.cancel);
      return url;
    });

/// Shows an item attachment. Attachments are private, so this first gets a
/// signed link, then loads the image from it. While the link is being
/// fetched it shows [loadingBuilder] (or an empty box) just as it does while
/// the image downloads.
class AttachmentImage extends ConsumerWidget {
  const AttachmentImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit,
    this.loadingBuilder,
    this.errorBuilder,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final ImageLoadingBuilder? loadingBuilder;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(attachmentDisplayUrlProvider(url));
    return link.when(
      data:
          (signedUrl) => Image.network(
            signedUrl,
            width: width,
            height: height,
            fit: fit,
            loadingBuilder: loadingBuilder,
            errorBuilder: errorBuilder,
          ),
      loading: () {
        final placeholder = SizedBox(width: width, height: height);
        return loadingBuilder?.call(
              context,
              placeholder,
              const ImageChunkEvent(
                cumulativeBytesLoaded: 0,
                expectedTotalBytes: null,
              ),
            ) ??
            placeholder;
      },
      error:
          (error, stackTrace) =>
              errorBuilder?.call(context, error, stackTrace) ??
              SizedBox(
                width: width,
                height: height,
                child: const Icon(Icons.broken_image_outlined),
              ),
    );
  }
}
