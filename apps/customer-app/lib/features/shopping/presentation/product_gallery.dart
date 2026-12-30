part of 'catalogue_pages.dart';

const _studio = Color(0xffefeafa);

class _ProductPhoto extends StatelessWidget {
  const _ProductPhoto({
    required this.media,
    required this.height,
    required this.resolution,
    this.isLoading = false,
    this.fullWidth = false,
  });
  final ProductMedia? media;
  final double height;
  final int resolution;
  final bool isLoading;
  final bool fullWidth;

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
    final image = media == null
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
          );
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: fullWidth ? _studio : Colors.white,
          borderRadius: BorderRadius.circular(fullWidth ? 0 : 14),
        ),
        child: fullWidth
            ? ColorFiltered(
                // Blend white studio backdrops into the gallery. Zoom retains original colors.
                colorFilter: const ColorFilter.mode(
                  _studio,
                  BlendMode.modulate,
                ),
                child: ColoredBox(color: Colors.white, child: image),
              )
            : Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: image,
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
    this.highlights,
    this.initialPhoto = 0,
    this.onPhotoChanged,
    super.key,
  });
  final String store;
  final String version;
  final String name;
  final List<Widget> controls;
  final Widget? highlights;
  final int initialPhoto;
  final ValueChanged<int>? onPhotoChanged;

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
    return LayoutBuilder(
      builder: (context, box) {
        final height = box.hasBoundedHeight && widget.highlights == null
            ? box.maxHeight
            : (MediaQuery.sizeOf(context).height * .40)
                  .clamp(210.0, 510.0)
                  .toDouble();
        final highlights = widget.highlights;
        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_studio, _studio, _studio, context.wcCanvas],
                    stops: const [0, .72, .82, 1],
                  ),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (photos.isEmpty)
                  SizedBox(
                    height: height,
                    child: Stack(
                      children: [
                        _ProductPhoto(
                          media: null,
                          height: height,
                          fullWidth: true,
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
                    ),
                  )
                else
                  _PhotoPages(
                    key: ValueKey(photos.map((photo) => photo.url).join('|')),
                    photos: photos,
                    height: height,
                    name: widget.name,
                    controls: widget.controls,
                    initialPhoto: widget.initialPhoto.clamp(
                      0,
                      photos.length - 1,
                    ),
                    onPhotoChanged: widget.onPhotoChanged,
                  ),
                if (highlights != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: highlights,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _PhotoPages extends StatefulWidget {
  const _PhotoPages({
    required this.photos,
    required this.height,
    required this.name,
    required this.controls,
    required this.initialPhoto,
    required this.onPhotoChanged,
    super.key,
  });
  final List<ProductMedia> photos;
  final int initialPhoto;
  final ValueChanged<int>? onPhotoChanged;
  final double height;
  final String name;
  final List<Widget> controls;
  @override
  State<_PhotoPages> createState() => _PhotoPagesState();
}

class _PhotoPagesState extends State<_PhotoPages> {
  late final _pages = PageController(
    keepPage: false,
    initialPage: widget.initialPhoto,
  );
  late int _selected = widget.initialPhoto;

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
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    child: Stack(
      children: [
        Positioned.fill(
          top: 24,
          bottom: 26,
          child: PageView.builder(
            controller: _pages,
            itemCount: widget.photos.length,
            onPageChanged: (value) {
              setState(() => _selected = value);
              widget.onPhotoChanged?.call(value);
            },
            itemBuilder: (_, index) => Tooltip(
              message: context.l10n.zoomPhoto,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _zoom,
                child: _ProductPhoto(
                  media: widget.photos[index],
                  height: widget.height - 50,
                  resolution: 1200,
                  fullWidth: true,
                ),
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, .1),
                  radius: .77,
                  colors: [
                    Color(0x00a188e0),
                    Color(0x00a188e0),
                    Color(0x1aa188e0),
                  ],
                  stops: [0, .45, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Center(
              child: Container(
                width: 128,
                height: 4,
                margin: const EdgeInsets.only(bottom: 29),
                decoration: const BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x442e155d),
                      blurRadius: 20,
                      spreadRadius: 3,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ...widget.controls,
        if (widget.photos.length > 1)
          Positioned(
            left: 62,
            right: 62,
            bottom: 0,
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (index, photo) in widget.photos.indexed)
                      Semantics(
                        selected: _selected == index,
                        button: true,
                        label: context.l10n.photoLabel(photo.alt),
                        child: GestureDetector(
                          key: ValueKey('photo-dot-$index'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _pages.jumpToPage(index),
                          child: SizedBox(
                            width: 16,
                            height: 36,
                            child: Center(
                              child: AnimatedContainer(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 160),
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: index == _selected
                                      ? CustomerColors.indigo
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
