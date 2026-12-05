import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_customer/core/widgets/async_value_view.dart';
import 'package:white_cloud_customer/features/posts/presentation/providers/posts_providers.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

/// Detail screen for a single post.
///
/// Demonstrates navigation with a path parameter (`/posts/:id`) and a
/// `FutureProvider.family` that loads data keyed by that parameter.
class PostDetailPage extends ConsumerWidget {
  const PostDetailPage({required this.postId, super.key});

  final int postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final postAsync = ref.watch(postDetailProvider(postId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.postDetailTitle)),
      body: AsyncValueView(
        value: postAsync,
        onRetry: () => ref.invalidate(postDetailProvider(postId)),
        data: (post) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(post.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                context.l10n.postAuthor(post.userId),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Text(post.body, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
      ),
    );
  }
}
