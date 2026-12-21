import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

/// Where the gallery reads its list of artwork from, relative to the site.
/// `tools/update_gallery.py` writes this file (a GitHub Action runs it for
/// you whenever new art is pushed).
const String artFolder = 'art';
const String manifestFile = '$artFolder/manifest.json';

void main() {
  runApp(const GalleryApp());
}

class Artwork {
  const Artwork({required this.full, required this.thumb});

  final String full;
  final String thumb;

  factory Artwork.fromJson(Map<String, dynamic> json) {
    final file = json['file'] as String;
    final thumb = json['thumb'] as String? ?? file;
    return Artwork(full: '$artFolder/$file', thumb: '$artFolder/$thumb');
  }
}

Future<List<Artwork>> loadArtworks() async {
  try {
    // A cache-busting query keeps browsers from showing a stale list
    // right after new art is added.
    final uri = Uri.base.resolve(
      '$manifestFile?t=${DateTime.now().millisecondsSinceEpoch}',
    );
    final response = await http.get(uri);
    if (response.statusCode != 200) return const [];
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final images = (data['images'] as List?) ?? const [];
    return images
        .whereType<Map<String, dynamic>>()
        .map(Artwork.fromJson)
        .toList();
  } catch (_) {
    return const [];
  }
}

class GalleryApp extends StatelessWidget {
  const GalleryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '',
      color: Colors.black,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        colorScheme: const ColorScheme.dark(surface: Colors.black),
      ),
      home: const GalleryPage(),
    );
  }
}

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  late final Future<List<Artwork>> _artworks = loadArtworks();

  void _open(List<Artwork> artworks, int index) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) =>
            ViewerPage(artworks: artworks, initialIndex: index),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: FutureBuilder<List<Artwork>>(
        future: _artworks,
        builder: (context, snapshot) {
          final artworks = snapshot.data ?? const <Artwork>[];
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              // Roomy margins on big screens, tighter on phones.
              final gap = width < 600 ? 6.0 : 14.0;
              final columns = width < 600
                  ? 2
                  : width < 1000
                  ? 3
                  : width < 1600
                  ? 4
                  : 5;
              final margin = width < 600 ? gap : width * 0.04;
              return CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.symmetric(
                      horizontal: margin,
                      vertical: width < 600 ? gap : 48,
                    ),
                    sliver: SliverGrid.builder(
                      itemCount: artworks.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: gap,
                        crossAxisSpacing: gap,
                      ),
                      itemBuilder: (context, index) => ArtTile(
                        artwork: artworks[index],
                        onTap: () => _open(artworks, index),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class ArtTile extends StatefulWidget {
  const ArtTile({super.key, required this.artwork, required this.onTap});

  final Artwork artwork;
  final VoidCallback onTap;

  @override
  State<ArtTile> createState() => _ArtTileState();
}

class _ArtTileState extends State<ArtTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hovered ? 1.025 : 1.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: Hero(
            tag: widget.artwork.full,
            child: FadeImage(
              url: widget.artwork.thumb,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    );
  }
}

/// A network image that fades in once it has loaded, over plain black.
class FadeImage extends StatelessWidget {
  const FadeImage({
    super.key,
    required this.url,
    this.fit = BoxFit.contain,
    this.filterQuality = FilterQuality.high,
  });

  final String url;
  final BoxFit fit;
  final FilterQuality filterQuality;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      filterQuality: filterQuality,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOut,
          child: child,
        );
      },
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}

class ViewerPage extends StatefulWidget {
  const ViewerPage({
    super.key,
    required this.artworks,
    required this.initialIndex,
  });

  final List<Artwork> artworks;
  final int initialIndex;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;
  final FocusNode _focus = FocusNode();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precacheNeighbours();
  }

  // Warm the cache for the neighbours so swiping feels instant.
  void _precacheNeighbours() {
    for (final i in [_index - 1, _index + 1]) {
      if (i >= 0 && i < widget.artworks.length) {
        precacheImage(NetworkImage(widget.artworks[i].full), context);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final target = _index + delta;
    if (target < 0 || target >= widget.artworks.length) return;
    _controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.escape): _close,
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              PageView.builder(
                controller: _controller,
                itemCount: widget.artworks.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  _precacheNeighbours();
                },
                itemBuilder: (context, i) => _ArtPage(
                  artwork: widget.artworks[i],
                  onTapOutside: _close,
                ),
              ),
              _EdgeButton(
                alignment: Alignment.centerLeft,
                icon: Icons.chevron_left,
                visible: _index > 0,
                onTap: () => _go(-1),
              ),
              _EdgeButton(
                alignment: Alignment.centerRight,
                icon: Icons.chevron_right,
                visible: _index < widget.artworks.length - 1,
                onTap: () => _go(1),
              ),
              _EdgeButton(
                alignment: Alignment.topRight,
                icon: Icons.close,
                visible: true,
                onTap: _close,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtPage extends StatelessWidget {
  const _ArtPage({required this.artwork, required this.onTapOutside});

  final Artwork artwork;
  final VoidCallback onTapOutside;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTapOutside,
      child: InteractiveViewer(
        maxScale: 4,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AspectRatio(
              aspectRatio: 1,
              child: GestureDetector(
                // Taps on the art itself don't close the viewer.
                onTap: () {},
                child: Hero(
                  tag: artwork.full,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // The small thumbnail shows at once (it's already
                      // cached from the grid), then the full image fades in.
                      Image.network(
                        artwork.thumb,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                      FadeImage(url: artwork.full),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EdgeButton extends StatefulWidget {
  const _EdgeButton({
    required this.alignment,
    required this.icon,
    required this.visible,
    required this.onTap,
  });

  final Alignment alignment;
  final IconData icon;
  final bool visible;
  final VoidCallback onTap;

  @override
  State<_EdgeButton> createState() => _EdgeButtonState();
}

class _EdgeButtonState extends State<_EdgeButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: widget.alignment,
      child: IgnorePointer(
        ignoring: !widget.visible,
        child: AnimatedOpacity(
          opacity: widget.visible ? (_hovered ? 0.9 : 0.35) : 0,
          duration: const Duration(milliseconds: 180),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Icon(widget.icon, size: 36, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
