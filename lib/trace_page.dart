import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'app_colors.dart';
import 'guide_image.dart';
import 'l10n.dart';

class TracePage extends StatefulWidget {
  const TracePage({
    super.key,
    required this.sourceBytes,
    required this.outline,
    required this.photo,
    required this.imageWidth,
    required this.imageHeight,
    required this.detail,
    required this.thickness,
  });

  final Uint8List sourceBytes;
  final Uint8List outline;
  final Uint8List photo;
  final int imageWidth;
  final int imageHeight;
  final double detail;
  final int thickness;

  @override
  State<TracePage> createState() => _TracePageState();
}

class _TracePageState extends State<TracePage> with WidgetsBindingObserver {
  CameraController? _controller;
  CameraDescription? _preferred;
  int _generation = 0;
  bool _leaving = false;
  bool _ready = false;
  bool _flashOn = false;
  double _zoom = 1;
  double _minZoom = 1;
  double _maxZoom = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    if (!mounted || _leaving) return;
    await _openCamera();
  }

  @override
  void dispose() {
    _leaving = true;
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    controller?.dispose();
    unawaited(WakelockPlus.disable());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_leaving) return;
    if (state == AppLifecycleState.inactive) {
      final controller = _controller;
      _preferred = controller?.description ?? _preferred;
      _controller = null;
      _ready = false;
      _flashOn = false;
      controller?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed) {
      _openCamera(_preferred);
    }
  }

  Future<void> _openCamera([CameraDescription? preferred]) async {
    final generation = ++_generation;
    final previous = _controller;
    _controller = null;
    if (mounted) {
      setState(() {
        _ready = false;
        _error = null;
        _flashOn = false;
      });
    }
    await previous?.dispose();
    if (generation != _generation || !mounted) return;

    try {
      final cameras = await availableCameras();
      if (generation != _generation || !mounted) return;
      if (cameras.isEmpty) {
        setState(() => _error = S.of(context).noCamera);
        return;
      }

      final camera = _selectCamera(cameras, preferred);
      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (generation != _generation || !mounted) {
        await controller.dispose();
        return;
      }

      var minZoom = 1.0;
      var maxZoom = 1.0;
      try {
        minZoom = await controller.getMinZoomLevel();
        maxZoom = await controller.getMaxZoomLevel();
      } catch (_) {}
      if (generation != _generation || !mounted) {
        await controller.dispose();
        return;
      }

      final zoom = _zoom.clamp(minZoom, maxZoom).toDouble();
      try {
        await controller.setZoomLevel(zoom);
      } catch (_) {}
      if (generation != _generation || !mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _preferred = camera;
        _minZoom = minZoom;
        _maxZoom = maxZoom;
        _zoom = zoom;
        _ready = true;
        _error = null;
      });
    } on CameraException catch (error) {
      if (generation != _generation || !mounted) return;
      setState(() => _error = _cameraMessage(error));
    } on MissingPluginException {
      if (generation != _generation || !mounted) return;
      setState(() => _error = S.of(context).cameraDesktop);
    } catch (_) {
      if (generation != _generation || !mounted) return;
      setState(() => _error = S.of(context).cameraFailed);
    }
  }

  CameraDescription _selectCamera(
    List<CameraDescription> cameras,
    CameraDescription? preferred,
  ) {
    if (preferred != null) {
      for (final camera in cameras) {
        if (camera.name == preferred.name) return camera;
      }
    }
    for (final camera in cameras) {
      if (camera.lensDirection == CameraLensDirection.back) return camera;
    }
    return cameras.first;
  }

  String _cameraMessage(CameraException error) {
    final s = S.of(context);
    switch (error.code) {
      case 'CameraAccessDenied':
      case 'CameraAccessDeniedWithoutPrompt':
        return s.cameraPermission;
      default:
        return s.cameraFailed;
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final next = _flashOn ? FlashMode.off : FlashMode.torch;
    try {
      await controller.setFlashMode(next);
      if (!mounted) return;
      setState(() => _flashOn = next == FlashMode.torch);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).flashUnavailable)),
      );
    }
  }

  Future<void> _setZoom(double zoom) async {
    _zoom = zoom;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller.setZoomLevel(zoom.clamp(_minZoom, _maxZoom).toDouble());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.black),
          if (_ready && controller != null)
            Positioned.fill(child: _CoveredPreview(controller: controller)),
          if (!_ready && _error == null)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          Positioned.fill(
            child: _GuideLayer(
              sourceBytes: widget.sourceBytes,
              outline: widget.outline,
              photo: widget.photo,
              imageWidth: widget.imageWidth,
              imageHeight: widget.imageHeight,
              detail: widget.detail,
              thickness: widget.thickness,
              flashOn: _flashOn,
              cameraReady: _ready,
              minZoom: _minZoom,
              maxZoom: _maxZoom,
              onFlash: _toggleFlash,
              onZoom: _setZoom,
            ),
          ),
          if (_error != null)
            Positioned.fill(
              child: _CameraMessage(
                message: _error!,
                onBack: () => Navigator.of(context).maybePop(),
                onRetry: () => _openCamera(_preferred),
              ),
            ),
        ],
      ),
    );
  }
}

class _CoveredPreview extends StatelessWidget {
  const _CoveredPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final orientation =
            controller.value.previewPauseOrientation ??
            controller.value.lockedCaptureOrientation ??
            controller.value.deviceOrientation;
        final isLandscape =
            orientation == DeviceOrientation.landscapeLeft ||
            orientation == DeviceOrientation.landscapeRight;
        final ratio = controller.value.aspectRatio;
        if (ratio <= 0) return CameraPreview(controller);
        final aspect = isLandscape ? ratio : 1 / ratio;
        var width = constraints.maxWidth;
        var height = width / aspect;
        if (height < constraints.maxHeight) {
          height = constraints.maxHeight;
          width = height * aspect;
        }
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.center,
            minWidth: width,
            maxWidth: width,
            minHeight: height,
            maxHeight: height,
            child: SizedBox(
              width: width,
              height: height,
              child: CameraPreview(controller),
            ),
          ),
        );
      },
    );
  }
}

class _GuideLayer extends StatefulWidget {
  const _GuideLayer({
    required this.sourceBytes,
    required this.outline,
    required this.photo,
    required this.imageWidth,
    required this.imageHeight,
    required this.detail,
    required this.thickness,
    required this.flashOn,
    required this.cameraReady,
    required this.minZoom,
    required this.maxZoom,
    required this.onFlash,
    required this.onZoom,
  });

  final Uint8List sourceBytes;
  final Uint8List outline;
  final Uint8List photo;
  final int imageWidth;
  final int imageHeight;
  final double detail;
  final int thickness;
  final bool flashOn;
  final bool cameraReady;
  final double minZoom;
  final double maxZoom;
  final Future<void> Function() onFlash;
  final Future<void> Function(double zoom) onZoom;

  @override
  State<_GuideLayer> createState() => _GuideLayerState();
}

class _GuideLayerState extends State<_GuideLayer> {
  static bool _helpShown = false;

  late Uint8List _outline;
  late Uint8List _photo;
  late int _imageWidth;
  late int _imageHeight;
  late double _detail;
  late int _thickness;
  double _lineOpacity = 0.9;
  double _photoOpacity = 0.4;
  double _scale = 1;
  double _rotation = 0;
  Offset _offset = Offset.zero;
  double _baseScale = 1;
  double _baseRotation = 0;
  Color _color = const Color(0xFFFF3B30);
  bool _showPhoto = false;
  bool _locked = false;
  bool _panelOpen = true;
  bool _busy = false;
  bool _offeredHelp = false;
  double? _zoom;
  int _request = 0;
  Timer? _rebuildTimer;

  static const _colors = [
    Color(0xFFFF3B30),
    Color(0xFF0A84FF),
    Color(0xFF1C1C1E),
    Color(0xFFFFFFFF),
    Color(0xFF34C759),
  ];

  @override
  void initState() {
    super.initState();
    _outline = widget.outline;
    _photo = widget.photo;
    _imageWidth = widget.imageWidth;
    _imageHeight = widget.imageHeight;
    _detail = widget.detail;
    _thickness = widget.thickness;
  }

  @override
  void didUpdateWidget(_GuideLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cameraReady && !oldWidget.cameraReady) {
      _offerHelp();
    }
  }

  @override
  void dispose() {
    _rebuildTimer?.cancel();
    super.dispose();
  }

  void _offerHelp() {
    if (_helpShown || _offeredHelp) return;
    _offeredHelp = true;
    _helpShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openHelp();
    });
  }

  Future<void> _openHelp() {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.paper,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _HelpSheet(),
    );
  }

  void _onScaleStart(ScaleStartDetails details) {
    _baseScale = _scale;
    _baseRotation = _rotation;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    setState(() {
      _scale = (_baseScale * details.scale).clamp(0.2, 8).toDouble();
      _rotation = _baseRotation + details.rotation;
      _offset += details.focalPointDelta;
    });
  }

  void _resetPlacement() {
    setState(() {
      _scale = 1;
      _rotation = 0;
      _offset = Offset.zero;
    });
  }

  void _toggleLock() {
    HapticFeedback.lightImpact();
    setState(() {
      _locked = !_locked;
      if (_locked) _panelOpen = false;
    });
  }

  void _scheduleRebuild() {
    _rebuildTimer?.cancel();
    _rebuildTimer = Timer(const Duration(milliseconds: 280), _rebuild);
  }

  Future<void> _rebuild() async {
    final request = ++_request;
    setState(() => _busy = true);
    try {
      final guide = await buildGuide(
        widget.sourceBytes,
        detail: _detail,
        thickness: _thickness,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _outline = guide.outline;
        _photo = guide.photo;
        _imageWidth = guide.width;
        _imageHeight = guide.height;
        _busy = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() => _busy = false);
    }
  }

  Size _frameSize(Size screen) {
    final maxWidth = screen.width * 0.9;
    final maxHeight = screen.height * 0.68;
    final aspect = _imageWidth / _imageHeight;
    if (maxWidth / maxHeight > aspect) {
      final height = maxHeight;
      return Size(height * aspect, height);
    }
    final width = maxWidth;
    return Size(width, width / aspect);
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final frame = _frameSize(screen);
    final shownZoom = (_zoom ?? widget.minZoom)
        .clamp(widget.minZoom, math.max(widget.minZoom, widget.maxZoom))
        .toDouble();
    final s = S.of(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: _locked ? null : _onScaleStart,
            onScaleUpdate: _locked ? null : _onScaleUpdate,
            onDoubleTap: _locked ? null : _resetPlacement,
            child: Center(
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
                  ..rotateZ(_rotation)
                  ..scaleByDouble(_scale, _scale, 1, 1),
                child: SizedBox(
                  width: frame.width,
                  height: frame.height,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _showPhoto
                          ? _LightPhoto(
                              bytes: _photo,
                              opacity: _photoOpacity,
                            )
                          : Opacity(
                              opacity: _lineOpacity,
                              child: _OutlineImage(
                                bytes: _outline,
                                color: _color,
                              ),
                            ),
                      if (!_locked)
                        const IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.fromBorderSide(
                                BorderSide(color: Colors.white, width: 1.6),
                              ),
                            ),
                            child: CustomPaint(
                              painter: _CornerMarksPainter(Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  _RoundButton(
                    icon: backArrow(context),
                    tooltip: s.back,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  _RoundButton(
                    icon: Icons.help_outline,
                    tooltip: s.howToDraw,
                    onTap: _openHelp,
                  ),
                  const Spacer(),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsetsDirectional.only(end: 8),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  _RoundButton(
                    icon: widget.flashOn ? Icons.flash_on : Icons.flash_off,
                    tooltip: s.flash,
                    active: widget.flashOn,
                    onTap: widget.cameraReady ? widget.onFlash : null,
                  ),
                  const SizedBox(width: 8),
                  _RoundButton(
                    icon: _locked ? Icons.lock : Icons.lock_open,
                    tooltip: _locked ? s.unlock : s.lock,
                    active: _locked,
                    onTap: _toggleLock,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!_locked)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 62,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Center(
                child: _StatusPill(
                  label: _showPhoto ? s.dragPhoto : s.dragOutline,
                ),
              ),
            ),
          ),
        if (_locked)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 62,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Center(
                child: _StatusPill(
                  label: _showPhoto ? s.photoLocked : s.outlineLocked,
                ),
              ),
            ),
          ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: _panelOpen ? _openPanel(shownZoom) : _closedPanel(),
          ),
        ),
      ],
    );
  }

  Widget _closedPanel() {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xCC111111),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: () => setState(() => _panelOpen = true),
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(
                  _locked ? Icons.lock : Icons.tune,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _locked ? s.outlineLockedShort : s.outlineTools,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_up, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _openPanel(double shownZoom) {
    final s = S.of(context);
    final canZoom =
        widget.cameraReady && widget.maxZoom - widget.minZoom > 0.05;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: DecoratedBox(
            decoration: const BoxDecoration(color: Color(0xD9111111)),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.46,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.outlineTools,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _panelOpen = false),
                          icon: const Icon(
                            Icons.keyboard_arrow_down,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _ModeButton(
                            label: s.outlineMode,
                            selected: !_showPhoto,
                            onTap: () => setState(() => _showPhoto = false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ModeButton(
                            label: s.lightPhoto,
                            selected: _showPhoto,
                            onTap: () => setState(() => _showPhoto = true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _showPhoto ? s.lightPhotoHint : s.outlineHint,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                    if (!_showPhoto) ...[
                      const SizedBox(height: 12),
                      Text(
                        s.lineColor,
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final color in _colors) ...[
                            _ColorDot(
                              color: color,
                              selected: _color == color,
                              onTap: () => setState(() => _color = color),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ],
                    _slider(
                      label: _showPhoto ? s.photoClarity : s.lineClarity,
                      value: _showPhoto ? _photoOpacity : _lineOpacity,
                      max: _showPhoto ? 0.75 : 1,
                      onChanged: (value) {
                        setState(() {
                          if (_showPhoto) {
                            _photoOpacity = value;
                          } else {
                            _lineOpacity = value;
                          }
                        });
                      },
                    ),
                    if (!_showPhoto) ...[
                      _slider(
                        label: s.lineDetail,
                        value: _detail,
                        onChanged: (value) {
                          setState(() => _detail = value);
                          _scheduleRebuild();
                        },
                      ),
                      _slider(
                        label: s.lineThickness,
                        value: _thickness.toDouble(),
                        min: 0,
                        max: 3,
                        divisions: 3,
                        onChanged: (value) {
                          final next = value.round();
                          if (next == _thickness) return;
                          setState(() => _thickness = next);
                          _scheduleRebuild();
                        },
                      ),
                    ],
                    if (canZoom)
                      _slider(
                        label: s.cameraZoom,
                        value: shownZoom,
                        min: widget.minZoom,
                        max: widget.maxZoom,
                        onChanged: (value) {
                          setState(() => _zoom = value);
                          widget.onZoom(value);
                        },
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: _resetPlacement,
                        icon: const Icon(
                          Icons.restart_alt,
                          color: Colors.white,
                        ),
                        label: Text(
                          s.resetPlace,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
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

  Widget _slider({
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
    double min = 0,
    double max = 1,
    int? divisions,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: Colors.white,
            inactiveTrackColor: Colors.white24,
            thumbColor: AppColors.accent,
            overlayColor: AppColors.accent.withValues(alpha: 0.2),
          ),
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _LightPhoto extends StatelessWidget {
  const _LightPhoto({required this.bytes, required this.opacity});

  final Uint8List bytes;
  final double opacity;

  static const _wash = ColorFilter.matrix(<double>[
    0.42, 0, 0, 0, 130,
    0, 0.42, 0, 0, 130,
    0, 0, 0.42, 0, 130,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity,
      child: ColorFiltered(
        colorFilter: _wash,
        child: Image.memory(
          bytes,
          fit: BoxFit.fill,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}

class _OutlineImage extends StatelessWidget {
  const _OutlineImage({required this.bytes, required this.color});

  final Uint8List bytes;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Transform.translate(
          offset: const Offset(1, 1),
          child: Opacity(opacity: 0.55, child: _tinted(Colors.black)),
        ),
        _tinted(color),
      ],
    );
  }

  Widget _tinted(Color color) {
    return ColorFiltered(
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      child: Image.memory(
        bytes,
        fit: BoxFit.fill,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? AppColors.accent : const Color(0xB3000000),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.white : const Color(0x33FFFFFF),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? AppColors.ink : Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.white : const Color(0x66FFFFFF),
            width: selected ? 3 : 1,
          ),
        ),
        child: const SizedBox(width: 28, height: 28),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _CornerMarksPainter extends CustomPainter {
  const _CornerMarksPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = Paint()
      ..color = const Color(0xCC000000)
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final light = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const length = 18.0;
    final width = size.width;
    final height = size.height;
    final paths = <Path>[
      Path()
        ..moveTo(0, length)
        ..lineTo(0, 0)
        ..lineTo(length, 0),
      Path()
        ..moveTo(width - length, 0)
        ..lineTo(width, 0)
        ..lineTo(width, length),
      Path()
        ..moveTo(0, height - length)
        ..lineTo(0, height)
        ..lineTo(length, height),
      Path()
        ..moveTo(width - length, height)
        ..lineTo(width, height)
        ..lineTo(width, height - length),
    ];
    for (final path in paths) {
      canvas.drawPath(path, dark);
      canvas.drawPath(path, light);
    }
  }

  @override
  bool shouldRepaint(covariant _CornerMarksPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _HelpSheet extends StatelessWidget {
  const _HelpSheet();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final steps = s.helpSteps;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.howToDraw,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          for (var index = 0; index < steps.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '${index + 1}. ${steps[index]}',
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 15,
                  height: 1.45,
                ),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.letsDraw),
          ),
        ],
      ),
    );
  }
}

class _CameraMessage extends StatelessWidget {
  const _CameraMessage({
    required this.message,
    required this.onBack,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onBack;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ColoredBox(
      color: AppColors.paper,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.photo_camera_outlined,
                color: AppColors.accent,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 18,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: onRetry,
                child: Text(s.tryAgain),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: onBack, child: Text(s.back)),
            ],
          ),
        ),
      ),
    );
  }
}
