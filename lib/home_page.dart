import 'dart:async';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'ads.dart';
import 'app_colors.dart';
import 'built_in_drawings.dart';
import 'guide_image.dart';
import 'l10n.dart';
import 'saved_drawings.dart';
import 'settings_page.dart';
import 'trace_page.dart';
import 'unlocks.dart';

enum _Library { builtIn, mine }

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ImagePicker _picker = ImagePicker();
  final SavedImageStore _store = SavedImageStore();
  final ExtraDrawingsUnlock _unlocks = ExtraDrawingsUnlock();
  List<SavedDrawing> _saved = [];
  Uint8List? _source;
  Uint8List? _outline;
  Uint8List? _photo;
  int _width = 0;
  int _height = 0;
  double _detail = 0.4;
  int _thickness = 1;
  bool _busy = false;
  bool _picking = false;
  _Library _openLibrary = _Library.builtIn;
  int _request = 0;
  Timer? _rebuildTimer;

  @override
  void initState() {
    super.initState();
    _unlocks.addListener(_onUnlocks);
    _unlocks.load();
    _refreshSaved();
  }

  @override
  void dispose() {
    _rebuildTimer?.cancel();
    _unlocks.removeListener(_onUnlocks);
    _unlocks.dispose();
    super.dispose();
  }

  void _onUnlocks() {
    if (mounted) setState(() {});
  }

  Future<void> _pickImage() async {
    if (_picking) return;
    _picking = true;
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        imageQuality: 92,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _source = bytes;
        _outline = null;
        _photo = null;
      });
      try {
        await _store.save(bytes);
        await _refreshSaved();
      } catch (_) {
        if (mounted) {
          _showMessage(S.of(context).saveFailed);
        }
      }
      await _rebuild();
    } on PlatformException {
      if (!mounted) return;
      _showMessage(S.of(context).galleryFailed);
    } finally {
      _picking = false;
    }
  }

  void _scheduleRebuild() {
    _rebuildTimer?.cancel();
    _rebuildTimer = Timer(const Duration(milliseconds: 280), () {
      _rebuild();
    });
  }

  Future<void> _rebuild() async {
    final source = _source;
    if (source == null) return;
    final request = ++_request;
    setState(() => _busy = true);
    try {
      final guide = await buildGuide(
        source,
        detail: _detail,
        thickness: _thickness,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _outline = guide.outline;
        _photo = guide.photo;
        _width = guide.width;
        _height = guide.height;
        _busy = false;
      });
    } on FormatException {
      if (!mounted || request != _request) return;
      setState(() => _busy = false);
      _showMessage(S.of(context).unreadable);
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() => _busy = false);
      _showMessage(S.of(context).outlineFailed);
    }
  }

  Future<void> _startDrawing() async {
    final source = _source;
    final outline = _outline;
    final photo = _photo;
    if (source == null || outline == null || photo == null || _busy) return;
    await InterstitialAds.show();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => TracePage(
          sourceBytes: source,
          outline: outline,
          photo: photo,
          imageWidth: _width,
          imageHeight: _height,
          detail: _detail,
          thickness: _thickness,
        ),
      ),
    );
  }

  Future<void> _refreshSaved() async {
    try {
      final images = await _store.list();
      if (!mounted) return;
      setState(() => _saved = images);
    } catch (_) {}
  }

  Future<void> _openBuiltIn(BuiltInDrawing drawing) async {
    if (_busy) return;
    if (_isLocked(drawing.id)) {
      await _offerUnlock(drawing);
      return;
    }
    try {
      final data = await rootBundle.load(drawing.asset);
      if (!mounted) return;
      setState(() {
        _source = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        _outline = null;
        _photo = null;
      });
      await _rebuild();
    } catch (_) {
      if (!mounted) return;
      _showMessage(S.of(context).openFailed);
    }
  }

  Future<void> _openSaved(SavedDrawing image) async {
    if (_busy) return;
    try {
      final bytes = await _store.load(image);
      if (!mounted) return;
      setState(() {
        _source = bytes;
        _outline = null;
        _photo = null;
      });
      await _rebuild();
    } catch (_) {
      if (!mounted) return;
      _showMessage(S.of(context).savedOpenFailed);
    }
  }

  Future<void> _deleteSaved(SavedDrawing image) async {
    final s = S.of(context);
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.card,
          title: Text(s.deleteTitle),
          content: Text(s.deleteBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(s.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.accent),
              child: Text(s.delete),
            ),
          ],
        );
      },
    );
    if (remove != true || !mounted) return;
    try {
      await _store.delete(image);
      await _refreshSaved();
    } catch (_) {
      if (!mounted) return;
      _showMessage(S.of(context).deleteFailed);
    }
  }

  bool _isLocked(String id) {
    return AdPlacements.supported && _unlocks.isLocked(id);
  }

  Future<void> _offerUnlock(BuiltInDrawing drawing) async {
    final s = S.of(context);
    final watch = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.card,
          title: Text(s.unlockExtrasTitle),
          content: Text(s.unlockExtrasBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(s.watchAd),
            ),
          ],
        );
      },
    );
    if (watch != true || !mounted) return;
    final earned = await RewardedAds.show();
    if (!mounted) return;
    if (!earned) {
      _showMessage(S.of(context).rewardedFailed);
      return;
    }
    await _unlocks.grant();
    if (!mounted) return;
    _showMessage(S.of(context).extraUnlocked);
    await _openBuiltIn(drawing);
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (context) => const SettingsPage()),
    );
  }

  void _leaveImage() {
    setState(() {
      _source = null;
      _outline = null;
      _photo = null;
    });
  }

  Future<void> _showSaved() {
    var images = List<SavedDrawing>.from(_saved);
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.paper,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final s = S.of(context);
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.savedSheetTitle,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (images.isEmpty)
                    Text(
                      s.savedSheetEmpty,
                      style: const TextStyle(color: AppColors.muted, height: 1.4),
                    )
                  else
                    SizedBox(
                      height: 112,
                      child: _SavedGallery(
                        images: images,
                        store: _store,
                        onOpen: (image) {
                          Navigator.of(context).pop();
                          _openSaved(image);
                        },
                        onDelete: (image) async {
                          await _deleteSaved(image);
                          if (!context.mounted) return;
                          setSheetState(() {
                            images = List<SavedDrawing>.from(_saved);
                          });
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                const Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _PaperBackdropPainter()),
                  ),
                ),
                SafeArea(
                  child: _source == null ? _buildEmpty() : _buildReady(),
                ),
              ],
            ),
          ),
          if (_source == null) const HomeBannerAd(),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    final mine = _openLibrary == _Library.mine;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HomeHeader(onPickImage: _pickImage, onSettings: _openSettings),
                const SizedBox(height: 16),
                _LibrarySwitcher(
                  selected: _openLibrary,
                  builtInCount: builtInDrawings.length,
                  savedCount: _saved.length,
                  onSelect: (library) => setState(() => _openLibrary = library),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        if (mine) ..._buildMyPhotosSlivers() else ..._buildAppPhotosSlivers(),
      ],
    );
  }

  List<Widget> _buildAppPhotosSlivers() {
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        sliver: SliverToBoxAdapter(
          child: _SectionHeader(
            title: S.of(context).readyToTrace,
            caption: S.of(context).tapToStart,
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        sliver: _BuiltInGallerySliver(
          onOpen: _openBuiltIn,
          isLocked: _isLocked,
        ),
      ),
    ];
  }

  List<Widget> _buildMyPhotosSlivers() {
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        sliver: SliverToBoxAdapter(child: _PickCard(onPressed: _pickImage)),
      ),
      if (_saved.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: _EmptySavedCard(onPickImage: _pickImage),
            ),
          ),
        )
      else ...[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
          sliver: SliverToBoxAdapter(
            child: _SectionHeader(
              title: S.of(context).savedPhotos,
              caption: S.of(context).photoCount(_saved.length),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          sliver: _SavedGridSliver(
            images: _saved,
            store: _store,
            onOpen: _openSaved,
            onDelete: _deleteSaved,
          ),
        ),
      ],
    ];
  }

  String _thicknessLabel(int value) => S.of(context).thickness(value);

  Widget _buildReady() {
    final outline = _outline;
    final photo = _photo;
    final s = S.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              _CircleIconAction(
                icon: backArrow(context),
                tooltip: s.back,
                onPressed: _busy ? null : _leaveImage,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.adjustOutline,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.previewBeforeCamera,
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              _CircleIconAction(
                icon: Icons.folder_outlined,
                tooltip: s.savedPhotos,
                onPressed: _showSaved,
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: _busy ? null : _pickImage,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.card,
                  foregroundColor: AppColors.ink,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(s.anotherPhoto),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x141C1714),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(23),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photo != null)
                      Opacity(
                        opacity: 0.34,
                        child: Image.memory(
                          photo,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                      ),
                    if (outline != null)
                      ColorFiltered(
                        colorFilter: const ColorFilter.mode(
                          AppColors.accent,
                          BlendMode.srcIn,
                        ),
                        child: Image.memory(
                          outline,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xECFFFCF8),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _busy
                                    ? Icons.hourglass_top_rounded
                                    : Icons.gesture_rounded,
                                size: 14,
                                color: AppColors.accent,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _busy ? s.preparing : s.linePreview,
                                style: const TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (outline == null || _busy)
                      ColoredBox(
                        color: outline == null
                            ? Colors.white
                            : const Color(0x99FFFFFF),
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D1C1714),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: AppColors.accent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            s.lineDetail,
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _ValueBadge(text: '${(_detail * 100).round()}%'),
                      ],
                    ),
                    Slider(
                      value: _detail,
                      activeColor: AppColors.accent,
                      onChanged: _busy
                          ? null
                          : (value) {
                              setState(() => _detail = value);
                              _scheduleRebuild();
                            },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.clearerLines,
                          style: const TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                        Text(
                          s.moreDetail,
                          style: const TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Divider(height: 1, color: AppColors.border),
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.line_weight_rounded,
                          size: 18,
                          color: AppColors.accent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            s.lineThickness,
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _ValueBadge(text: _thicknessLabel(_thickness)),
                      ],
                    ),
                    Slider(
                      value: _thickness.toDouble(),
                      min: 0,
                      max: 3,
                      divisions: 3,
                      activeColor: AppColors.accent,
                      onChanged: _busy
                          ? null
                          : (value) {
                              setState(() => _thickness = value.round());
                              _scheduleRebuild();
                            },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.thin,
                          style: const TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                        Text(
                          s.thick,
                          style: const TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.cameraTip,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: FilledButton.icon(
            onPressed: outline == null || _busy ? null : _startDrawing,
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(s.openCamera),
          ),
        ),
      ],
    );
  }
}

class _PaperBackdropPainter extends CustomPainter {
  const _PaperBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final glowRect = Rect.fromCircle(
      center: Offset(size.width * 0.5, 40),
      radius: size.width * 0.72,
    );
    final glowPaint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0x28FFE4D2), Color(0x00FFE4D2)],
      ).createShader(glowRect);
    canvas.drawRect(Offset.zero & size, glowPaint);

    final dotPaint = Paint()..color = const Color(0x0F1C1714);
    const step = 22.0;
    for (double y = 14; y < size.height; y += step) {
      for (double x = 14; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.onPickImage, required this.onSettings});

  final VoidCallback onPickImage;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.card, Color(0xFFFBF2E6)],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x121C1714),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -28,
            left: -24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent.withValues(alpha: 0.06),
                ),
                child: const SizedBox(width: 112, height: 112),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    tooltip: s.settings,
                    onPressed: onSettings,
                    icon: const Icon(
                      Icons.settings_outlined,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x141C1714),
                            blurRadius: 12,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: const ClipRRect(
                        borderRadius: BorderRadius.all(Radius.circular(19)),
                        child: Image(
                          image: AssetImage('assets/brand/icon.png'),
                          width: 66,
                          height: 66,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Draw: Ar Easy Draw',
                            maxLines: 2,
                            style: TextStyle(
                              color: AppColors.ink,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                color: AppColors.accentSoft,
                                borderRadius: BorderRadius.all(
                                  Radius.circular(999),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                child: Text(
                                  s.cameraBadge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.accent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            s.headerHint,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const _QuickStepsStrip(),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onPickImage,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
                  label: Text(s.uploadFromDevice),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickStepsStrip extends StatelessWidget {
  const _QuickStepsStrip();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final next = Directionality.of(context) == TextDirection.rtl
        ? Icons.arrow_back
        : Icons.arrow_forward;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            Expanded(child: _StepItem(number: '1', label: s.stepPick)),
            Icon(next, size: 14, color: AppColors.muted),
            Expanded(child: _StepItem(number: '2', label: s.stepAdjust)),
            Icon(next, size: 14, color: AppColors.muted),
            Expanded(child: _StepItem(number: '3', label: s.stepDraw)),
          ],
        ),
      ),
    );
  }
}

class _StepItem extends StatelessWidget {
  const _StepItem({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.accentSoft,
            shape: BoxShape.circle,
          ),
          child: SizedBox(
            width: 20,
            height: 20,
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _LibrarySwitcher extends StatelessWidget {
  const _LibrarySwitcher({
    required this.selected,
    required this.builtInCount,
    required this.savedCount,
    required this.onSelect,
  });

  final _Library selected;
  final int builtInCount;
  final int savedCount;
  final ValueChanged<_Library> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.paperWarm,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Row(
          children: [
            Expanded(
              child: _LibraryTab(
                title: s.fromApp,
                icon: Icons.palette_outlined,
                count: builtInCount,
                selected: selected == _Library.builtIn,
                onTap: () => onSelect(_Library.builtIn),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _LibraryTab(
                title: s.myPhotos,
                icon: Icons.photo_library_outlined,
                count: savedCount,
                selected: selected == _Library.mine,
                onTap: () => onSelect(_Library.mine),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryTab extends StatelessWidget {
  const _LibraryTab({
    required this.title,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : AppColors.ink;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selected ? AppColors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(15),
        boxShadow: selected
            ? const [
                BoxShadow(
                  color: Color(0x28D24A2D),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 17,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 6),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0x33FFFFFF)
                            : AppColors.card,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            color: selected ? Colors.white : AppColors.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.caption});

  final String title;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          caption,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PickCard extends StatelessWidget {
  const _PickCard({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0x40D24A2D)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x101C1714),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(
                      Icons.add_photo_alternate_outlined,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.pickFromGallery,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.pickSubtitle,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Icon(
                  forwardChevron(context),
                  size: 16,
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptySavedCard extends StatelessWidget {
  const _EmptySavedCard({required this.onPickImage});

  final VoidCallback onPickImage;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0E1C1714),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                shape: BoxShape.circle,
              ),
              child: SizedBox(
                width: 64,
                height: 64,
                child: Icon(
                  Icons.collections_bookmark_outlined,
                  color: AppColors.accent,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.noUploadsYet,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.noUploadsBody,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 13.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onPickImage,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accent,
                side: const BorderSide(color: AppColors.accent),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.upload_outlined, size: 18),
              label: Text(
                s.openGallery,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BuiltInGallerySliver extends StatelessWidget {
  const _BuiltInGallerySliver({required this.onOpen, required this.isLocked});

  final ValueChanged<BuiltInDrawing> onOpen;
  final bool Function(String id) isLocked;

  @override
  Widget build(BuildContext context) {
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.84,
      ),
      delegate: SliverChildBuilderDelegate((context, index) {
        final drawing = builtInDrawings[index];
        return _BuiltInCard(
          drawing: drawing,
          locked: isLocked(drawing.id),
          onTap: () => onOpen(drawing),
        );
      }, childCount: builtInDrawings.length),
    );
  }
}

class _BuiltInCard extends StatelessWidget {
  const _BuiltInCard({
    required this.drawing,
    required this.locked,
    required this.onTap,
  });

  final BuiltInDrawing drawing;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x101C1714),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.canvas,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(drawing.asset, fit: BoxFit.contain),
                          if (locked)
                            ColoredBox(
                              color: const Color(0x66FFFCF8),
                              child: Center(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: AppColors.card,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.lock_outline,
                                          size: 14,
                                          color: AppColors.accent,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          s.lockedBadge,
                                          style: const TextStyle(
                                            color: AppColors.ink,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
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
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.drawing(drawing.id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: Icon(
                          Icons.brush_outlined,
                          size: 14,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedGridSliver extends StatelessWidget {
  const _SavedGridSliver({
    required this.images,
    required this.store,
    required this.onOpen,
    required this.onDelete,
  });

  final List<SavedDrawing> images;
  final SavedImageStore store;
  final ValueChanged<SavedDrawing> onOpen;
  final ValueChanged<SavedDrawing> onDelete;

  @override
  Widget build(BuildContext context) {
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.96,
      ),
      delegate: SliverChildBuilderDelegate((context, index) {
        final image = images[index];
        return _SavedTile(
          key: ValueKey(image.id),
          store: store,
          image: image,
          onOpen: () => onOpen(image),
          onDelete: () => onDelete(image),
        );
      }, childCount: images.length),
    );
  }
}

class _SavedGallery extends StatelessWidget {
  const _SavedGallery({
    required this.images,
    required this.store,
    required this.onOpen,
    required this.onDelete,
  });

  final List<SavedDrawing> images;
  final SavedImageStore store;
  final ValueChanged<SavedDrawing> onOpen;
  final ValueChanged<SavedDrawing> onDelete;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: images.length,
      separatorBuilder: (context, index) => const SizedBox(width: 10),
      itemBuilder: (context, index) {
        final image = images[index];
        return SizedBox(
          width: 96,
          height: 112,
          child: _SavedTile(
            key: ValueKey(image.id),
            store: store,
            image: image,
            onOpen: () => onOpen(image),
            onDelete: () => onDelete(image),
          ),
        );
      },
    );
  }
}

class _SavedTile extends StatefulWidget {
  const _SavedTile({
    super.key,
    required this.store,
    required this.image,
    required this.onOpen,
    required this.onDelete,
  });

  final SavedImageStore store;
  final SavedDrawing image;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  State<_SavedTile> createState() => _SavedTileState();
}

class _SavedTileState extends State<_SavedTile> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.store.load(widget.image);
      if (!mounted) return;
      setState(() => _bytes = bytes);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final time = widget.image.savedAt.toLocal();
    final label =
        '${time.day.toString().padLeft(2, '0')}/${time.month.toString().padLeft(2, '0')}';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x101C1714),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onOpen,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (bytes == null)
                const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.accent,
                    ),
                  ),
                )
              else
                Image.memory(bytes, fit: BoxFit.cover),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 44,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0x661C1714), Color(0x001C1714)],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xF5FFFCF8),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Material(
                  color: const Color(0xF5FFFCF8),
                  shape: const CircleBorder(),
                  elevation: 1,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: widget.onDelete,
                    child: const SizedBox(
                      width: 28,
                      height: 28,
                      child: Icon(Icons.close, color: AppColors.ink, size: 16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleIconAction extends StatelessWidget {
  const _CircleIconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: AppColors.ink, size: 20),
      ),
    );
  }
}

class _ValueBadge extends StatelessWidget {
  const _ValueBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
