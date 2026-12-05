import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/app/router/app_routes.dart';
import 'package:white_cloud_customer/core/widgets/async_value_view.dart';
import 'package:white_cloud_customer/features/posts/presentation/providers/posts_providers.dart';
import 'package:white_cloud_customer/features/posts/presentation/widgets/post_tile.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

/// Screen that lists posts fetched from the network.
///
/// Demonstrates the full data flow: data source â†’ repository â†’ use case â†’
/// controller â†’ UI, with loading, error and pull-to-refresh handled through
/// the shared [AsyncValueView].
class PostsPage extends ConsumerWidget {
  const PostsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final postsAsync = ref.watch(postsControllerProvider);

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.postsTitle)),
      body: AsyncValueView(
        value: postsAsync,
        onRetry: () => ref.read(postsControllerProvider.notifier).refresh(),
        data: (posts) {
          if (posts.isEmpty) {
            return Center(child: Text(context.l10n.emptyPosts));
          }
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(postsControllerProvider.notifier).refresh(),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: posts.length,
              itemBuilder: (context, index) {
                final post = posts[index];
                return PostTile(
                  post: post,
                  onTap: () => context.pushNamed(
                    AppRoute.postDetail.name,
                    pathParameters: {'id': '${post.id}'},
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
