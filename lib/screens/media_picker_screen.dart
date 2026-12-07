import 'dart:typed_data';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart';
import '../models/message.dart';
import '../services/chat_repository.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_motion.dart';

const _maxPick = 10;
const _maxBytes = 100 * 1024 * 1024; // keep in sync with storage.rules

/// Our own "Send media" screen (replaces the phone's default picker).
/// Pops with List<OutgoingMedia> (or null when cancelled).
class MediaPickerScreen extends StatefulWidget {
  const MediaPickerScreen({super.key});
  @override
  State<MediaPickerScreen> createState() => _MediaPickerScreenState();
}

class _MediaPickerScreenState extends State<MediaPickerScreen> {
  String _f = 'All'; // All | Photos | Videos | Files
  int _cols = 3;
  bool _loading = true, _denied = false, _limited = false, _busy = false, _more = true, _loadingMore = false;
  AssetPathEntity? _path;
  int _page = 0;
  final List<AssetEntity> _assets = [];
  final List<AssetEntity> _sel = [];
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  RequestType get _type =>
      _f == 'Photos' ? RequestType.image : (_f == 'Videos' ? RequestType.video : RequestType.common);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _assets.clear();
      _page = 0;
      _more = true;
    });
    final ps = await PhotoManager.requestPermissionExtend();
    final ok = ps == PermissionState.authorized || ps == PermissionState.limited;
    if (!ok) {
      if (mounted) setState(() {
            _loading = false;
            _denied = true;
          });
      return;
    }
    _limited = ps == PermissionState.limited;
    final paths = await PhotoManager.getAssetPathList(
      onlyAll: true,
      type: _type,
      filterOption: FilterOptionGroup(orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)]),
    );
    _path = paths.isEmpty ? null : paths.first;
    await _loadMore(first: true);
    if (mounted) setState(() {
          _loading = false;
          _denied = false;
        });
  }

  Future<void> _loadMore({bool first = false}) async {
    if (_path == null || !_more || _loadingMore) return;
    _loadingMore = true;
    final l = await _path!.getAssetListPaged(page: _page, size: 90);
    _page++;
    if (l.length < 90) _more = false;
    _assets.addAll(l);
    _loadingMore = false;
    if (!first && mounted) setState(() {});
  }

  // ------------------------------------------------------------- selecting
  int _selIndex(AssetEntity a) => _sel.indexWhere((x) => x.id == a.id);

  void _toggle(AssetEntity a) {
    final i = _selIndex(a);
    setState(() {
      if (i >= 0) {
        _sel.removeAt(i);
      } else if (_sel.length < _maxPick) {
        _sel.add(a);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You can send up to $_maxPick at once.')));
      }
    });
  }

  // ----------------------------------------------------------------- tabs
  Future<void> _setFilter(String f) async {
    if (f == 'Files') return _pickFiles();
    if (f == _f) return;
    setState(() => _f = f);
    await _load();
  }

  Future<void> _pickFiles() async {
    final r = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (r == null || r.files.isEmpty) return;
    final out = <OutgoingMedia>[];
    for (final f in r.files) {
      if (f.path == null) continue;
      if (f.size > _maxBytes) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${f.name} is over 100 MB.')));
        continue;
      }
      out.add(OutgoingMedia(type: MsgType.file, name: f.name, file: File(f.path!), size: f.size));
    }
    if (out.isNotEmpty && mounted) Navigator.of(context).pop(out);
  }

  Future<void> _camera() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 1600);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    double? ar;
    try {
      final img = await decodeImageFromList(bytes);
      ar = img.width / img.height;
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pop([OutgoingMedia(type: MsgType.image, name: x.name, bytes: bytes, size: bytes.length, ar: ar)]);
  }

  // ----------------------------------------------------------------- send
  ThumbnailSize _fit(AssetEntity a, int maxSide) {
    final w = a.orientatedWidth, h = a.orientatedHeight;
    if (w <= 0 || h <= 0) return ThumbnailSize(maxSide, maxSide);
    final s = maxSide / (w > h ? w : h);
    final k = s > 1 ? 1.0 : s;
    return ThumbnailSize((w * k).round(), (h * k).round());
  }

  Future<void> _send() async {
    if (_sel.isEmpty || _busy) return;
    setState(() => _busy = true);
    final out = <OutgoingMedia>[];
    try {
      for (final a in _sel) {
        final w = a.orientatedWidth, h = a.orientatedHeight;
        final ar = (w > 0 && h > 0) ? w / h : null;
        final thumb = await a.thumbnailDataWithSize(_fit(a, 480), quality: 80);
        final title = (await a.titleAsync).replaceAll(RegExp(r'\.[^.]+$'), '');
        if (a.type == AssetType.image) {
          // photos are resized to 1600px jpeg (fast upload, like Telegram)
          final bytes = await a.thumbnailDataWithSize(_fit(a, 1600), quality: 85);
          if (bytes == null) continue;
          out.add(OutgoingMedia(type: MsgType.image, name: '$title.jpg', bytes: bytes, thumb: thumb, size: bytes.length, ar: ar));
        } else {
          final file = await a.originFile;
          if (file == null) continue;
          final size = await file.length();
          if (size > _maxBytes) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A video is over 100 MB - skipped.')));
            continue;
          }
          out.add(OutgoingMedia(type: MsgType.video, name: '$title.mp4', file: file, thumb: thumb, size: size, ar: ar));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read media: $e')));
    }
    if (!mounted) return;
    if (out.isEmpty) {
      setState(() => _busy = false);
      return;
    }
    Navigator.of(context).pop(out);
  }

  String _dur(Duration d) {
    final m = d.inMinutes, s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  // ----------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    return MochiBg(
      asset: Bg.bokeh,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            _header(),
            _tabs(),
            if (_limited)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Glass(
                  radius: 20,
                  blur: 0,
                  fill: const Color(0xCCFFFFFF),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(children: [
                    const Icon(Icons.lock_outline_rounded, size: 18, color: C.violetDeep),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Limited access \u2013 only selected photos are shown.', style: ts(13, FontWeight.w700, C.ink))),
                    GestureDetector(
                      onTap: () async {
                        await PhotoManager.presentLimited();
                        _load();
                      },
                      child: Text('Manage', style: ts(13.5, FontWeight.w900, C.violet)),
                    ),
                  ]),
                ),
              ),
            Expanded(child: _body()),
            _bottomBar(),
          ]),
        ),
      ),
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 6),
        child: Row(children: [
          IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 30),
              onPressed: () => Navigator.of(context).pop()),
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(colors: [Color(0xFF6C8CFF), Color(0xFF8E5CF7)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: Colors.white.withOpacity(0.7)),
            ),
            child: const Icon(Icons.photo_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text('Send Media', style: ts(24, FontWeight.w900, Colors.white))),
          GlassIconButton(icon: Icons.grid_view_rounded, onTap: () => setState(() => _cols = _cols == 3 ? 4 : 3)),
        ]),
      );

  Widget _tabs() => Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: Glass(
          radius: 34,
          blur: 0,
          fill: const Color(0x40FFFFFF),
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            for (final f in const [
              ['All', Icons.photo_library_rounded],
              ['Photos', Icons.image_outlined],
              ['Videos', Icons.play_circle_outline_rounded],
              ['Files', Icons.description_outlined],
            ])
              Expanded(
                child: Squish(
                  onTap: () => _setFilter(f[0] as String),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      color: _f == f[0] ? Colors.white.withOpacity(0.8) : Colors.white.withOpacity(0.18),
                      border: Border.all(color: Colors.white.withOpacity(0.6)),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(f[1] as IconData, size: 20, color: C.violetDeep),
                      const SizedBox(width: 4),
                      Flexible(child: Text(f[0] as String, overflow: TextOverflow.ellipsis, style: ts(14, FontWeight.w800, C.violetDeep))),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      );

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: Colors.white));
    if (_denied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Glass(
            radius: 28,
            blur: 0,
            fill: const Color(0xCCFFFFFF),
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/mochi/sprite_blue.png', width: 90),
              const SizedBox(height: 10),
              Text('Allow photo access', style: ts(20, FontWeight.w900, C.ink)),
              const SizedBox(height: 6),
              Text('Mochi needs permission to show your photos and videos here.',
                  textAlign: TextAlign.center, style: ts(14.5, FontWeight.w600, C.inkSoft)),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => PhotoManager.openSetting(),
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(30)),
                  child: Text('Open settings', style: ts(17, FontWeight.w800, Colors.white)),
                ),
              ),
              TextButton(onPressed: _load, child: Text('Try again', style: ts(15, FontWeight.w800, C.violet))),
            ]),
          ),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels > n.metrics.maxScrollExtent - 600) _loadMore();
        return false;
      },
      child: GridView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _cols, mainAxisSpacing: 4, crossAxisSpacing: 4, childAspectRatio: 0.9),
        itemCount: _assets.length + 1,
        itemBuilder: (_, i) => i == 0 ? _cameraTile() : _tile(_assets[i - 1]),
      ),
    );
  }

  Widget _cameraTile() => Squish(
        onTap: _camera,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFFB9A4FF), Color(0xFF8FB4FF)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
            child: const Center(child: Icon(Icons.photo_camera_rounded, color: Colors.white, size: 42)),
          ),
        ),
      );

  Widget _tile(AssetEntity a) {
    final idx = _selIndex(a);
    final sel = idx >= 0;
    final isVideo = a.type == AssetType.video;
    return Squish(
      depth: 0.05,
      onTap: () => _toggle(a),
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(fit: StackFit.expand, children: [
            _AssetThumb(asset: a),
            if (sel) Container(color: const Color(0x667B4DFF)),
            if (sel)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ),
            Positioned(
              top: 8,
              right: 8,
              child: sel
                  ? Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                          shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF9B6BFF), Color(0xFF6C63F2)])),
                      child: Text('${idx + 1}', style: ts(14, FontWeight.w900, Colors.white)),
                    )
                  : Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(12)),
                      child: Icon(isVideo ? Icons.play_arrow_rounded : Icons.image_rounded, color: Colors.white, size: 20),
                    ),
            ),
            if (isVideo)
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(14)),
                  child: Text(_dur(a.videoDuration), style: ts(13, FontWeight.w800, Colors.white)),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    final pad = MediaQuery.of(context).padding.bottom;
    return AnimatedSize(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      alignment: Alignment.bottomCenter,
      child: _sel.isEmpty
          ? SizedBox(width: double.infinity, height: pad)
          : Padding(
              padding: EdgeInsets.fromLTRB(14, 6, 14, pad + 10),
              child: Glass(
                radius: 34,
                blur: 0,
                fill: const Color(0xCCFFFFFF),
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: Text('${_sel.length} selected', style: ts(17, FontWeight.w900, C.violetDeep)),
                  ),
                  Squish(
                    onTap: _send,
                    depth: 0.1,
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        gradient: const LinearGradient(colors: [Color(0xFF9B6BFF), Color(0xFF6C63F2)]),
                        boxShadow: const [BoxShadow(color: Color(0x557B4DFF), blurRadius: 12, offset: Offset(0, 4))],
                      ),
                      child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                          : Row(mainAxisSize: MainAxisSize.min, children: [
                              Text('Send', style: ts(18, FontWeight.w900, Colors.white)),
                              const SizedBox(width: 8),
                              const Icon(Icons.send_rounded, color: Colors.white, size: 22),
                            ]),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }
}


/// Thumbnail loaded via photo_manager only (no photo_manager_image_provider needed).
class _AssetThumb extends StatefulWidget {
  final AssetEntity asset;
  const _AssetThumb({required this.asset});
  @override
  State<_AssetThumb> createState() => _AssetThumbState();
}

class _AssetThumbState extends State<_AssetThumb> {
  late Future<Uint8List?> _f;

  @override
  void initState() {
    super.initState();
    _f = widget.asset.thumbnailDataWithSize(const ThumbnailSize.square(260));
  }

  @override
  void didUpdateWidget(covariant _AssetThumb old) {
    super.didUpdateWidget(old);
    if (old.asset.id != widget.asset.id) {
      _f = widget.asset.thumbnailDataWithSize(const ThumbnailSize.square(260));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _f,
      builder: (_, snap) {
        final d = snap.data;
        if (d == null) return const ColoredBox(color: Colors.white24);
        return Image.memory(d, fit: BoxFit.cover, gaplessPlayback: true);
      },
    );
  }
}
