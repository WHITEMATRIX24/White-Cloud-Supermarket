import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

/// Also used to leave space after the last scrollable product.
final reminderCartProvider = Provider.autoDispose<Cart?>((ref) {
  final cart = ref.watch(cartProvider).value;
  if (ref.watch(customerIdProvider) == null ||
      cart == null ||
      cart.pendingOrderId != null ||
      cart.lines.isEmpty) {
    return null;
  }
  return cart;
});

class FloatingCart extends ConsumerWidget {
  const FloatingCart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(reminderCartProvider);
    if (cart == null || MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    final l = context.l10n;
    final count = cart.lines.fold<int>(0, (n, line) => n + line.quantity);
    final priced = cart.lines.every(
      (line) => line.status != 'UNAVAILABLE' && line.currentPrice != null,
    );
    final subtotal = cart.lines.fold<int>(
      0,
      (n, line) => n + line.quantity * (line.currentPrice ?? 0),
    );
    final summary = [
      l.redesignItems(count),
      if (priced) compactMoney(subtotal),
    ].join(' · ');
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final color = context.wcDark
        ? const Color(0xff5145b5)
        : CustomerColors.indigo;
    void open() => context.go('/cart');
    return Center(
      heightFactor: 1,
      child: TweenAnimationBuilder<double>(
        duration: duration,
        curve: Curves.easeOutCubic,
        tween: Tween(begin: 0, end: 1),
        builder: (_, value, child) => Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - value)),
            child: child,
          ),
        ),
        child: Semantics(
          button: true,
          liveRegion: true,
          excludeSemantics: true,
          label: '${l.homeViewCart}, $summary',
          onTap: open,
          child: Material(
            color: color,
            elevation: 6,
            shadowColor: const Color(0x80231a65),
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 14, 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Photos(cart, color),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.homeViewCart,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: duration,
                            child: Text(
                              summary,
                              key: ValueKey(summary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: CustomerColors.mint,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Icon(
                      LucideIcons.chevronRight,
                      color: Colors.white,
                      size: 21,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Photos extends StatelessWidget {
  const _Photos(this.cart, this.color);
  final Cart cart;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(16) > 20;
    final rows = cart.lines.reversed.take(compact ? 1 : 3).toList();
    return SizedBox(
      height: 40,
      width: 40 + 22.0 * (rows.length - 1),
      child: Stack(
        children: [
          for (final (i, line) in rows.indexed)
            PositionedDirectional(
              key: ValueKey(line.sku),
              start: i * 22.0,
              child: CircleAvatar(
                radius: 20,
                backgroundColor: color,
                child: ClipOval(
                  child: ColoredBox(
                    color: Colors.white,
                    child: SizedBox.square(
                      dimension: 36,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: _Thumbnail(cart, line),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Thumbnail extends ConsumerWidget {
  const _Thumbnail(this.cart, this.line);
  final Cart cart;
  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const fallback = Icon(
      LucideIcons.shoppingBag,
      color: CustomerColors.indigo,
      size: 19,
    );
    if (line.hasThumbnail) {
      final data = ref.watch(cartThumbnailProvider((cart.id, line.sku))).value;
      if (data == null) return fallback;
      try {
        return Image.memory(
          base64Decode(data),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallback,
        );
      } on FormatException {
        return fallback;
      }
    }
    if (line.status == 'UNAVAILABLE') return fallback;
    final product = ref.watch(productProvider((cart.storeId, line.sku))).value;
    if (product == null) return fallback;
    final photo = ref
        .watch(mediaProvider((cart.storeId, product.version)))
        .value
        ?.firstOrNull;
    if (photo == null) return fallback;
    final url = photo.url.replace(
      queryParameters: {...photo.url.queryParameters, 'size': '200'},
    );
    return Image.network(
      url.toString(),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
