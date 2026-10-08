import 'dart:math';
import 'dart:ui';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';

/// Thin lifecycle wrapper around ML Kit's Object Detection & Tracking,
/// with spatial non-maximum suppression (NMS) and containment filtering
/// to prevent multi-detection false positives on a single physical product.
class ObjectDetectionService {
  ObjectDetector? _streamDetector;
  ObjectDetector? _singleDetector;

  /// Detector for live camera frames: tracks up to 5 objects and assigns
  /// stable tracking IDs across frames.
  ObjectDetector get streamDetector {
    return _streamDetector ??= ObjectDetector(
      options: ObjectDetectorOptions(
        mode: DetectionMode.stream,
        classifyObjects: false,
        multipleObjects: true,
      ),
    );
  }

  /// Detector for still photos: no tracking IDs, but complete boxes.
  ObjectDetector get singleDetector {
    return _singleDetector ??= ObjectDetector(
      options: ObjectDetectorOptions(
        mode: DetectionMode.single,
        classifyObjects: false,
        multipleObjects: true,
      ),
    );
  }

  Future<List<DetectedObject>> detectStream(InputImage image) =>
      streamDetector.processImage(image);

  Future<List<DetectedObject>> detectSingle(InputImage image) async {
    final raw = await singleDetector.processImage(image);
    return filterDistinctObjects(raw, imageSize: image.metadata?.size);
  }

  /// Filters raw bounding boxes to suppress sub-component boxes (logos,
  /// labels, barcodes inside a product) and duplicate detections via
  /// containment check and IoU non-maximum suppression.
  static List<Rect> filterDistinctBoxes(
    List<Rect> rawBoxes, {
    Size? imageSize,
  }) {
    if (rawBoxes.isEmpty) return const [];

    // 1. Minimum size thresholding
    final double minAbsoluteArea;
    if (imageSize != null && imageSize.width > 0 && imageSize.height > 0) {
      minAbsoluteArea = (imageSize.width * imageSize.height) * 0.025;
    } else {
      final maxBoxArea = rawBoxes
          .map((b) => b.width * b.height)
          .fold<double>(0.0, max);
      minAbsoluteArea = max(2500.0, maxBoxArea * 0.06);
    }

    final validBoxes = rawBoxes.where((b) {
      if (b.width < 40 || b.height < 40) return false;
      final area = b.width * b.height;
      return area >= minAbsoluteArea;
    }).toList();

    if (validBoxes.isEmpty) {
      if (rawBoxes.isNotEmpty) {
        final largest = rawBoxes.reduce(
          (a, b) => (a.width * a.height) >= (b.width * b.height) ? a : b,
        );
        if (largest.width >= 30 && largest.height >= 30) {
          return [largest];
        }
      }
      return const [];
    }

    // Sort by area descending so largest enclosing objects are evaluated first
    validBoxes.sort(
      (a, b) => (b.width * b.height).compareTo(a.width * a.height),
    );

    final distinct = <Rect>[];

    for (final box in validBoxes) {
      final boxArea = box.width * box.height;
      bool isDuplicateOrContained = false;

      for (final kept in distinct) {
        final intersection = box.intersect(kept);
        if (intersection.width > 0 && intersection.height > 0) {
          final interArea = intersection.width * intersection.height;
          final keptArea = kept.width * kept.height;

          // Containment test: is `box` substantially inside `kept`?
          final containmentInKept = interArea / boxArea;
          if (containmentInKept > 0.50) {
            isDuplicateOrContained = true;
            break;
          }

          // IoU test: do `box` and `kept` largely overlap?
          final unionArea = boxArea + keptArea - interArea;
          if (unionArea > 0 && (interArea / unionArea) > 0.35) {
            isDuplicateOrContained = true;
            break;
          }
        }
      }

      if (!isDuplicateOrContained) {
        distinct.add(box);
      }
    }

    return distinct;
  }

  /// Applies box deduplication to a list of ML Kit [DetectedObject]s.
  static List<DetectedObject> filterDistinctObjects(
    List<DetectedObject> rawObjects, {
    Size? imageSize,
  }) {
    if (rawObjects.isEmpty) return const [];
    final keptBoxes = filterDistinctBoxes(
      rawObjects.map((o) => o.boundingBox).toList(),
      imageSize: imageSize,
    );

    final result = <DetectedObject>[];
    final remainingRaw = List<DetectedObject>.from(rawObjects);

    for (final keptBox in keptBoxes) {
      final index = remainingRaw.indexWhere((o) => o.boundingBox == keptBox);
      if (index != -1) {
        result.add(remainingRaw.removeAt(index));
      }
    }
    return result;
  }

  void close() {
    _streamDetector?.close();
    _singleDetector?.close();
    _streamDetector = null;
    _singleDetector = null;
  }
}
