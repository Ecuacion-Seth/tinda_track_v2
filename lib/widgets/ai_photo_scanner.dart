import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:provider/provider.dart';

import '../models/item.dart';
import '../providers/cart_provider.dart';
import '../providers/inventory_provider.dart';
import '../repositories/item_repository.dart';
import '../services/object_detection_service.dart';
import '../utils/camera_handoff.dart';
import '../utils/item_matcher.dart';

enum _ScanStage { idle, processing, review }

/// In-app camera that analyzes a single captured photo:
enum AiPhotoScanMode { checkout, restock }

/// In-app camera that analyzes a single captured photo:
/// object detection counts the products and OCR identifies them against the
/// full inventory catalog. Supports both checkout mode and restock mode.
class AiPhotoScanner extends StatefulWidget {
  final AiPhotoScanMode mode;
  final Item? targetItem;
  final void Function(Item item, int quantity)? onRestock;

  const AiPhotoScanner({
    super.key,
    this.mode = AiPhotoScanMode.checkout,
    this.targetItem,
    this.onRestock,
  });

  @override
  State<AiPhotoScanner> createState() => _AiPhotoScannerState();
}

class _AiPhotoScannerState extends State<AiPhotoScanner>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _isCameraReady = false;

  /// In-flight [_initializeCamera]; awaited on dispose so a camera that is
  /// still opening is released before the barcode scanner takes over.
  Future<void>? _initFuture;
  String? _errorMessage;

  final ObjectDetectionService _objectDetection = ObjectDetectionService();
  TextRecognizer? _textRecognizer;

  _ScanStage _stage = _ScanStage.idle;

  /// Findings awaiting user confirmation (qty > 1 or multiple products).
  List<ResolvedAddition>? _pendingReview;
  Set<String> _lastKeywords = {};
  String? _resultMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initFuture = _initializeCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _releaseCamera();
    final init = _initFuture;
    if (init != null) CameraHandoff.registerRelease(init);
    _objectDetection.close();
    _textRecognizer?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && _controller != null) {
      _releaseCamera();
      if (mounted) setState(() => _isCameraReady = false);
    } else if (state == AppLifecycleState.resumed &&
        !_isCameraReady &&
        _errorMessage == null) {
      _initFuture = _initializeCamera();
    }
  }

  /// Closes the camera and tells [CameraHandoff] when it is actually free.
  void _releaseCamera() {
    final controller = _controller;
    _controller = null;
    if (controller != null) CameraHandoff.registerRelease(controller.dispose());
  }

  Future<void> _initializeCamera() async {
    // The barcode scanner may still be closing the camera.
    await CameraHandoff.waitForRelease();
    if (!mounted) return;
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        back,
        // 720p: small sachet print is too few pixels for OCR at 480p.
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _isCameraReady = true;
        _errorMessage = null;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _isCameraReady = false;
        _errorMessage =
            e.description ?? 'Camera unavailable. Grant camera access.';
      });
    }
  }

  // ------------------------------------------------------------------
  // Capture & analysis
  // ------------------------------------------------------------------

  Future<void> _captureAndAnalyze() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    HapticFeedback.mediumImpact();
    setState(() {
      _stage = _ScanStage.processing;
      _pendingReview = null;
      _resultMessage = null;
    });

    // Load the whole catalog (not just the inventory screen's first page) in
    // parallel with the camera + ML work, so every product can be matched.
    final catalogFuture = widget.targetItem == null
        ? context.read<ItemRepository>().getAllItems()
        : Future.value(const <Item>[]);
    // Errors still reach the `await` below; this only stops them being
    // reported as unhandled if the scan exits before awaiting.
    catalogFuture.ignore();

    XFile? photo;
    try {
      photo = await controller.takePicture();
      final inputImage = InputImage.fromFilePath(photo.path);

      _textRecognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

      // Object detection counts products; Latin OCR reads their labels.
      final results = await Future.wait([
        _objectDetection.detectSingle(inputImage),
        _textRecognizer!.processImage(inputImage),
      ]);

      final detectedObjects = results[0] as List<DetectedObject>;
      final recognizedText = results[1] as RecognizedText;
      final objectCount = max(detectedObjects.length, 1);

      final keywords = extractKeywords(
        recognizedText.blocks.map((block) => block.text),
      );

      final additions = <ResolvedAddition>[];
      if (widget.targetItem != null) {
        additions.add(
          ResolvedAddition(item: widget.targetItem!, quantity: objectCount),
        );
      } else {
        final catalog = await catalogFuture;
        final matches = matchItemsToKeywords(catalog, keywords);

        _lastKeywords = keywords;

        if (!mounted) return;
        if (keywords.isEmpty) {
          setState(() {
            _stage = _ScanStage.review;
            _resultMessage =
                'Nothing recognizable in that photo.\nGet closer and make sure labels face the camera.';
          });
          return;
        }

        additions.addAll(
          resolveAdditions(
            matchedItems: matches,
            detectedObjectCount: objectCount,
            allowOutOfStock: widget.mode == AiPhotoScanMode.restock,
          ),
        );
      }

      if (!mounted) return;
      if (additions.isEmpty) {
        setState(() {
          _stage = _ScanStage.review;
          _resultMessage = 'No inventory items matched that photo.';
        });
        return;
      }

      // In checkout mode, unambiguous single find adds straight away.
      // In restock mode, always show confirmation so cashier/owner verifies the count.
      if (widget.mode == AiPhotoScanMode.checkout &&
          additions.length == 1 &&
          additions.first.quantity == 1) {
        _commitAdd(additions.first);
        setState(() => _stage = _ScanStage.idle);
        return;
      }

      setState(() {
        _stage = _ScanStage.review;
        _pendingReview = List<ResolvedAddition>.from(additions);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _ScanStage.review;
        _resultMessage = 'Could not analyze that photo. Try again.';
      });
    } finally {
      if (photo != null) {
        try {
          await File(photo.path).delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _commitAdd(ResolvedAddition addition) async {
    if (widget.mode == AiPhotoScanMode.restock) {
      final messenger = ScaffoldMessenger.of(context);
      int? newQty;
      if (widget.onRestock != null) {
        widget.onRestock!(addition.item, addition.quantity);
        newQty = addition.item.quantity + addition.quantity;
      } else {
        newQty = await context.read<InventoryProvider>().restock(
          addition.item.id,
          addition.quantity,
          reason: 'AI Camera Restock',
        );
      }

      if (newQty == null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Could not restock ${addition.item.name}. Try again.'),
            backgroundColor: Colors.red.shade400,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Restocked ${addition.item.name} (+${addition.quantity}) • Stock: $newQty',
          ),
          backgroundColor: Colors.green.shade800,
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final cart = context.read<CartProvider>();
    if (!cart.addItem(addition.item, quantity: addition.quantity)) return;

    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          addition.quantity > 1
              ? '${addition.item.name} x${addition.quantity} added to receipt'
              : '${addition.item.name} added to receipt',
        ),
        duration: const Duration(milliseconds: 900),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _commitSingleAddition(ResolvedAddition addition) {
    _commitAdd(addition);
    setState(() {
      _pendingReview = null;
      _stage = _ScanStage.idle;
    });
  }

  void _updateQuantity(int index, int delta) {
    final pending = _pendingReview;
    if (pending == null || index < 0 || index >= pending.length) return;
    final current = pending[index];
    final maxQty = widget.mode == AiPhotoScanMode.restock ? 9999 : current.item.quantity;
    final newQty = (current.quantity + delta).clamp(1, maxQty);
    if (newQty == current.quantity) return;
    setState(() {
      pending[index] = ResolvedAddition(item: current.item, quantity: newQty);
    });
  }

  void _acceptReview() {
    final additions = _pendingReview;
    if (additions == null) return;
    for (final addition in additions) {
      _commitAdd(addition);
    }
    setState(() {
      _pendingReview = null;
      _stage = _ScanStage.idle;
    });
  }

  void _rejectReview() {
    setState(() {
      _pendingReview = null;
      _resultMessage = null;
      _stage = _ScanStage.idle;
    });
  }

  // ------------------------------------------------------------------
  // Build
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (!_isCameraReady) {
      return Container(
        color: Colors.black87,
        width: double.infinity,
        child: Center(
          child:
              _errorMessage == null
                  ? const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: Colors.amber),
                      SizedBox(height: 12),
                      Text(
                        'Starting camera...',
                        style: TextStyle(color: Colors.white70, fontSize: 16),
                      ),
                    ],
                  )
                  : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.no_photography_outlined,
                          size: 56,
                          color: Colors.red.shade300,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _initializeCamera,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        _CoverPreview(controller: _controller!),
        Align(
          alignment: Alignment.center,
          child: IgnorePointer(
            child: Container(
              width: 260,
              height: 200,
              decoration: BoxDecoration(
                border: Border.all(
                  color: Colors.amber.withValues(alpha: 0.9),
                  width: 3,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),

        Positioned(
          top: 10,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                switch (_stage) {
                  _ScanStage.processing => 'Analyzing photo...',
                  _ScanStage.review => 'Review findings below',
                  _ScanStage.idle =>
                    'Lay items flat, then tap the shutter',
                },
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ),
        ),

        // Shutter button.
        Positioned(
          bottom: 14,
          right: 14,
          child: FloatingActionButton.large(
            heroTag: 'ai_shutter',
            backgroundColor:
                _stage == _ScanStage.processing
                    ? Colors.black38
                    : Colors.amber.shade700,
            foregroundColor: Colors.black,
            tooltip: 'Take photo & scan',
            onPressed:
                _stage == _ScanStage.processing ? null : _captureAndAnalyze,
            child:
                _stage == _ScanStage.processing
                    ? const SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    )
                    : const Icon(Icons.camera_alt, size: 32),
          ),
        ),

        // Review / result card.
        if (_stage == _ScanStage.review)
          Positioned(left: 10, right: 10, bottom: 14, child: _buildResultCard()),
      ],
    );
  }

  Widget _buildResultCard() {
    final pending = _pendingReview;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blueGrey.shade900.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color:
              pending != null ? Colors.amber : Colors.tealAccent.shade100,
          width: 2,
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pending != null) ...[
              Text(
                widget.mode == AiPhotoScanMode.restock
                    ? (pending.length == 1
                        ? 'Item recognized for restock:'
                        : 'Select item to restock:')
                    : (pending.length == 1
                        ? 'Item detected in photo:'
                        : 'Multiple matches found (tap Add to pick):'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (int i = 0; i < pending.length; i++) ...[
                Builder(
                  builder: (context) {
                    final addition = pending[i];
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 20,
                            color: Colors.tealAccent.shade100,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  addition.item.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  widget.mode == AiPhotoScanMode.restock
                                      ? 'Stock: ${addition.item.quantity} ➔ ${addition.item.quantity + addition.quantity}'
                                      : '₱${addition.item.price.toStringAsFixed(2)} • Stock: ${addition.item.quantity}',
                                  style: TextStyle(
                                    color:
                                        widget.mode == AiPhotoScanMode.restock
                                            ? Colors.tealAccent.shade100
                                            : Colors.white.withValues(
                                              alpha: 0.65,
                                            ),
                                    fontSize: 12,
                                    fontWeight:
                                        widget.mode == AiPhotoScanMode.restock
                                            ? FontWeight.w600
                                            : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Quantity Stepper
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                                icon: const Icon(
                                  Icons.remove_circle_outline,
                                  size: 20,
                                  color: Colors.white70,
                                ),
                                onPressed:
                                    addition.quantity > 1
                                        ? () => _updateQuantity(i, -1)
                                        : null,
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  '${addition.quantity}',
                                  style: const TextStyle(
                                    color: Colors.tealAccent,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                                icon: const Icon(
                                  Icons.add_circle_outline,
                                  size: 20,
                                  color: Colors.white70,
                                ),
                                onPressed:
                                    addition.quantity <
                                            (widget.mode ==
                                                    AiPhotoScanMode.restock
                                                ? 9999
                                                : addition.item.quantity)
                                        ? () => _updateQuantity(i, 1)
                                        : null,
                              ),
                            ],
                          ),
                          if (pending.length > 1) ...[
                            const SizedBox(width: 6),
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => _commitSingleAddition(addition),
                              child: Text(
                                widget.mode == AiPhotoScanMode.restock
                                    ? '+ Restock'
                                    : 'Add',
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.green.shade600,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _acceptReview,
                      icon: const Icon(Icons.check),
                      label: Text(
                        widget.mode == AiPhotoScanMode.restock
                            ? (pending.length == 1
                                ? 'RESTOCK (+${pending.first.quantity})'
                                : 'RESTOCK ALL')
                            : (pending.length == 1
                                ? 'CONFIRM ADD'
                                : 'ADD ALL'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: _rejectReview,
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ] else ...[
              Text(
                _resultMessage ?? '',
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: _rejectReview,
                  child: const Text('OK'),
                ),
              ),
            ],
            // Debug chips: which words drove this result.
            if (_lastKeywords.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final keyword in _lastKeywords.take(10))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        keyword,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Camera preview that fills its box without distortion.
///
/// [CameraPreview] keeps the sensor's aspect ratio only under loose
/// constraints; in a `StackFit.expand` it is forced to the box's shape and
/// the image stretches (things look too wide). Here the preview is laid out
/// at its true portrait size and scaled to cover the box, cropping the
/// overflow, like the barcode scanner and the phone's camera app.
class _CoverPreview extends StatelessWidget {
  const _CoverPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.previewSize;
    if (size == null) return CameraPreview(controller);
    // previewSize is reported in landscape (sensor) orientation.
    final portrait = Size(size.shortestSide, size.longestSide);
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: portrait.width,
          height: portrait.height,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}
