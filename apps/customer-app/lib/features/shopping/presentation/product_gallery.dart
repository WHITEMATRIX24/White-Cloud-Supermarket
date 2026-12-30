part of 'catalogue_pages.dart';

class _ProductPhoto extends StatelessWidget {
  const _ProductPhoto({
    required this.media,
    required this.height,
    required this.resolution,
    this.isLoading = false,
  });
  final ProductMedia? media;
  final double height;
  final int resolution;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final media = this.media;
    const loading = Center(
      child: SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
    final placeholder = Center(
      child: Icon(
        Icons.inventory_2_outlined,
        color: CustomerColors.indigo,
        size: height * .28,
      ),
    );
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: media == null
                  ? (isLoading ? loading : placeholder)
                  : Image.network(
                      media.url
                          .replace(
                            queryParameters: {
                              ...media.url.queryParameters,
                              'size': resolution.toString(),
                            },
                          )
                          .toString(),
                      semanticLabel: context.l10n.photoLabel(media.alt),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      frameBuilder: (_, child, frame, synchronous) =>
                          synchronous || frame != null ? child : loading,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProductGallery extends ConsumerStatefulWidget {
  const ProductGallery({
    required this.store,
    required this.version,
    required this.name,
    this.controls = const [],
    super.key,
  });
  final String store;
  final String version;
  final String name;
  final List<Widget> controls;

  @override
  ConsumerState<ProductGallery> createState() => _ProductGalleryState();
}

class _ProductGalleryState extends ConsumerState<ProductGallery> {
  @override
  void initState() {
    super.initState();
    // Photos can be republished without changing the product version.
    final provider = mediaProvider((widget.store, widget.version));
    if (!ref.read(provider).isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(provider);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = mediaProvider((widget.store, widget.version));
    final reading = ref.watch(provider);
    final photos = reading.value ?? const <ProductMedia>[];
    final height =
        MediaQuery.sizeOf(context).width.clamp(200.0, 280.0).toDouble() * .85;
    if (photos.isEmpty) {
      return Stack(
        children: [
          _ProductPhoto(
            media: null,
            height: height,
            resolution: 1200,
            isLoading: reading.isLoading,
          ),
          ...widget.controls,
          if (reading.hasError)
            PositionedDirectional(
              bottom: 6,
              end: 6,
              child: TextButton.icon(
                onPressed: () => ref.invalidate(provider),
                icon: const Icon(Icons.refresh),
                label: Text(context.l10n.retry),
              ),
            ),
        ],
      );
    }
    return _PhotoPages(
      key: ValueKey(photos.map((photo) => photo.url).join('|')),
      photos: photos,
      height: height,
      name: widget.name,
      controls: widget.controls,
    );
  }
}

class _PhotoPages extends StatefulWidget {
  const _PhotoPages({
    required this.photos,
    required this.height,
    required this.name,
    required this.controls,
    super.key,
  });
  final List<ProductMedia> photos;
  final double height;
  final String name;
  final List<Widget> controls;
  @override
  State<_PhotoPages> createState() => _PhotoPagesState();
}

class _PhotoPagesState extends State<_PhotoPages> {
  final _pages = PageController(keepPage: false);
  int _selected = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Widget _thumbnails(
    BuildContext context,
    int selected,
    ValueChanged<int> select,
  ) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 4),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          for (final (index, photo) in widget.photos.indexed)
            Semantics(
              button: true,
              selected: index == selected,
              label: context.l10n.photoLabel(photo.alt),
              child: GestureDetector(
                key: ValueKey('photo-thumbnail-$index'),
                onTap: () => select(index),
                child: Container(
                  width: 60,
                  height: 60,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: index == selected
                          ? context.wcPrimary
                          : context.wcBorder,
                      width: index == selected ? 2.5 : 1,
                    ),
                  ),
                  child: ExcludeSemantics(
                    child: _ProductPhoto(
                      media: photo,
                      height: 52,
                      resolution: 200,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Future<void> _zoom() async {
    var index = _selected;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => Dialog.fullscreen(
          child: SafeArea(
            child: Column(
              children: [
                AppBar(leading: const CloseButton(), title: Text(widget.name)),
                Expanded(
                  child: InteractiveViewer(
                    key: ValueKey(widget.photos[index].url),
                    maxScale: 5,
                    child: Center(
                      child: _ProductPhoto(
                        media: widget.photos[index],
                        height: MediaQuery.sizeOf(context).width,
                        resolution: 1200,
                      ),
                    ),
                  ),
                ),
                if (widget.photos.length > 1)
                  _thumbnails(
                    context,
                    index,
                    (value) => update(() => index = value),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && _pages.hasClients) _pages.jumpToPage(index);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: ColoredBox(
              color: Colors.white,
              child: SizedBox(
                height: widget.height,
                child: PageView.builder(
                  controller: _pages,
                  itemCount: widget.photos.length,
                  onPageChanged: (value) => setState(() => _selected = value),
                  itemBuilder: (context, index) => _ProductPhoto(
                    media: widget.photos[index],
                    height: widget.height,
                    resolution: 1200,
                  ),
                ),
              ),
            ),
          ),
          ...widget.controls,
          PositionedDirectional(
            end: 9,
            bottom: 9,
            child: IconButton.filledTonal(
              tooltip: context.l10n.zoomPhoto,
              icon: const Icon(LucideIcons.zoomIn),
              onPressed: _zoom,
            ),
          ),
          if (widget.photos.length > 1)
            PositionedDirectional(
              start: 12,
              bottom: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.wcTint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    '${_selected + 1} / ${widget.photos.length}',
                    style: TextStyle(
                      color: context.wcPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      if (widget.photos.length > 1)
        _thumbnails(context, _selected, _pages.jumpToPage),
    ],
  );
}
