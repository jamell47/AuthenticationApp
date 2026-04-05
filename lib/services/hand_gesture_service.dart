import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart'
    show PoseDetector, PoseDetectorOptions, Pose, PoseLandmark, InputImage;
import 'dart:math' as math;
import 'package:flutter/material.dart';

class GestureRecognition {
  final String gestureName;
  final double confidence;
  final List<PoseLandmark> landmarks;

  GestureRecognition({
    required this.gestureName,
    required this.confidence,
    required this.landmarks,
  });
}

class HandGestureService {
  late PoseDetector poseDetector;
  final List<GestureRecognition> gestureHistory = [];
  final int historyLength = 10;

  // Landmark type indices for pose detection
  // Hand pose landmarks (21 points)
  static const int WRIST = 0;
  static const int THUMB_CMC = 1;
  static const int THUMB_MCP = 2;
  static const int THUMB_IP = 3;
  static const int THUMB_TIP = 4;
  static const int INDEX_MCP = 5;
  static const int INDEX_PIP = 6;
  static const int INDEX_DIP = 7;
  static const int INDEX_TIP = 8;
  static const int MIDDLE_MCP = 9;
  static const int MIDDLE_PIP = 10;
  static const int MIDDLE_DIP = 11;
  static const int MIDDLE_TIP = 12;
  static const int RING_MCP = 13;
  static const int RING_PIP = 14;
  static const int RING_DIP = 15;
  static const int RING_TIP = 16;
  static const int PINKY_MCP = 17;
  static const int PINKY_PIP = 18;
  static const int PINKY_DIP = 19;
  static const int PINKY_TIP = 20;

  // Gesture thresholds
  static const double GESTURE_CONFIDENCE_THRESHOLD = 0.7;
  static const double THUMB_UP_THRESHOLD = 0.15;
  static const double PEACE_SIGN_THRESHOLD = 0.2;
  static const double OPEN_PALM_THRESHOLD = 0.3;

  HandGestureService() {
    final options = PoseDetectorOptions();
    poseDetector = PoseDetector(options: options);
  }

  /// Recognize hand gestures from pose landmarks
  GestureRecognition? recognizeGesture(
      List<Pose> poses, double imageWidth, double imageHeight) {
    if (poses.isEmpty) return null;

    final pose = poses.first;
    final landmarksMap = pose.landmarks;
    
    // Convert map to list for easier indexing
    final landmarks = landmarksMap.values.toList();

    if (landmarks.length < 21) return null; // Need at least 21 hand landmarks

    // Recognize specific gestures in order of priority
    final thumbsUp = _detectThumbsUp(landmarks);
    if (thumbsUp != null && thumbsUp.confidence > GESTURE_CONFIDENCE_THRESHOLD) {
      _addToHistory(thumbsUp);
      return thumbsUp;
    }

    final thumbsDown = _detectThumbsDown(landmarks);
    if (thumbsDown != null && thumbsDown.confidence > GESTURE_CONFIDENCE_THRESHOLD) {
      _addToHistory(thumbsDown);
      return thumbsDown;
    }

    final peaceSig = _detectPeaceSign(landmarks);
    if (peaceSig != null && peaceSig.confidence > GESTURE_CONFIDENCE_THRESHOLD) {
      _addToHistory(peaceSig);
      return peaceSig;
    }

    final openPalm = _detectOpenPalm(landmarks);
    if (openPalm != null && openPalm.confidence > GESTURE_CONFIDENCE_THRESHOLD) {
      _addToHistory(openPalm);
      return openPalm;
    }

    final okSign = _detectOkSign(landmarks);
    if (okSign != null && okSign.confidence > GESTURE_CONFIDENCE_THRESHOLD) {
      _addToHistory(okSign);
      return okSign;
    }

    return null;
  }

  /// Recognize hand gestures from InputImage (for camera stream processing)
  Future<GestureRecognition?> recognizeGestureFromImage(
    InputImage inputImage,
    double imageWidth,
    double imageHeight,
  ) async {
    final poses = await poseDetector.processImage(inputImage);
    return recognizeGesture(poses, imageWidth, imageHeight);
  }

  /// 👍 Detect thumbs up gesture
  GestureRecognition? _detectThumbsUp(List<PoseLandmark> landmarks) {
    if (landmarks.length < 21) return null;

    final thumbTip = landmarks[THUMB_TIP];
    final wrist = landmarks[WRIST];
    final indexTip = landmarks[INDEX_TIP];
    final middleTip = landmarks[MIDDLE_TIP];

    // Thumbs up: thumb tip above wrist, other fingers pointing down
    final thumbAboveWrist = thumbTip.y < wrist.y - 50;
    final otherFingersDown =
        indexTip.y > wrist.y && middleTip.y > wrist.y;

    if (thumbAboveWrist && otherFingersDown) {
      final distance = _calculateDistance(Offset(thumbTip.x, thumbTip.y), Offset(wrist.x, wrist.y));
      return GestureRecognition(
        gestureName: 'THUMBS_UP',
        confidence: math.min(distance / 200, 1.0),
        landmarks: landmarks,
      );
    }

    return null;
  }

  /// 👎 Detect thumbs down gesture
  GestureRecognition? _detectThumbsDown(List<PoseLandmark> landmarks) {
    if (landmarks.length < 21) return null;

    final thumbTip = landmarks[THUMB_TIP];
    final wrist = landmarks[WRIST];
    final indexTip = landmarks[INDEX_TIP];
    final middleTip = landmarks[MIDDLE_TIP];

    // Thumbs down: thumb tip below wrist, other fingers pointing up
    final thumbBelowWrist = thumbTip.y > wrist.y + 50;
    final otherFingersUp =
        indexTip.y < wrist.y && middleTip.y < wrist.y;

    if (thumbBelowWrist && otherFingersUp) {
      final distance = _calculateDistance(Offset(thumbTip.x, thumbTip.y), Offset(wrist.x, wrist.y));
      return GestureRecognition(
        gestureName: 'THUMBS_DOWN',
        confidence: math.min(distance / 200, 1.0),
        landmarks: landmarks,
      );
    }

    return null;
  }

  /// ✌️ Detect peace sign (V gesture)
  GestureRecognition? _detectPeaceSign(List<PoseLandmark> landmarks) {
    if (landmarks.length < 21) return null;

    final indexTip = landmarks[INDEX_TIP];
    final middleTip = landmarks[MIDDLE_TIP];
    final ringTip = landmarks[RING_TIP];
    final pinkyTip = landmarks[PINKY_TIP];
    final wrist = landmarks[WRIST];

    // Peace sign: index and middle fingers extended upward, others folded
    final indexExtended = indexTip.y < wrist.y - 40;
    final middleExtended = middleTip.y < wrist.y - 40;
    final ringFolded = ringTip.y > wrist.y;
    final pinkyFolded = pinkyTip.y > wrist.y;

    if (indexExtended && middleExtended && ringFolded && pinkyFolded) {
      final distance = _calculateDistance(Offset(indexTip.x, indexTip.y), Offset(middleTip.x, middleTip.y));
      return GestureRecognition(
        gestureName: 'PEACE_SIGN',
        confidence: math.min(1.0 - (distance / 100), 1.0),
        landmarks: landmarks,
      );
    }

    return null;
  }

  /// ✋ Detect open palm gesture
  GestureRecognition? _detectOpenPalm(List<PoseLandmark> landmarks) {
    if (landmarks.length < 21) return null;

    final wrist = landmarks[WRIST];
    final indexTip = landmarks[INDEX_TIP];
    final middleTip = landmarks[MIDDLE_TIP];
    final ringTip = landmarks[RING_TIP];
    final pinkyTip = landmarks[PINKY_TIP];

    // Open palm: all fingers extended away from wrist
    final allFingersExtended = indexTip.y < wrist.y - 50 &&
        middleTip.y < wrist.y - 50 &&
        ringTip.y < wrist.y - 50 &&
        pinkyTip.y < wrist.y - 50;

    if (allFingersExtended) {
      return GestureRecognition(
        gestureName: 'OPEN_PALM',
        confidence: 0.9,
        landmarks: landmarks,
      );
    }

    return null;
  }

  /// 👌 Detect OK sign (circle with thumb and index)
  GestureRecognition? _detectOkSign(List<PoseLandmark> landmarks) {
    if (landmarks.length < 21) return null;

    final thumbTip = landmarks[THUMB_TIP];
    final indexTip = landmarks[INDEX_TIP];
    final middleTip = landmarks[MIDDLE_TIP];
    final ringTip = landmarks[RING_TIP];
    final pinkyTip = landmarks[PINKY_TIP];

    // OK sign: thumb and index close together, others extended
    final thumbIndexClose =
        _calculateDistance(Offset(thumbTip.x, thumbTip.y), Offset(indexTip.x, indexTip.y)) < 30;
    final otherFingersExtended = middleTip.y < ringTip.y - 20 &&
        ringTip.y < pinkyTip.y + 10;

    if (thumbIndexClose && otherFingersExtended) {
      return GestureRecognition(
        gestureName: 'OK_SIGN',
        confidence: 0.85,
        landmarks: landmarks,
      );
    }

    return null;
  }

  /// Helper: Calculate Euclidean distance between two points
  double _calculateDistance(Offset p1, Offset p2) {
    return math.sqrt(math.pow(p1.dx - p2.dx, 2) + math.pow(p1.dy - p2.dy, 2));
  }

  /// Track gesture history for consistency
  void _addToHistory(GestureRecognition gesture) {
    gestureHistory.add(gesture);
    if (gestureHistory.length > historyLength) {
      gestureHistory.removeAt(0);
    }
  }

  /// Get most common gesture in recent history
  String? getMostCommonGestureInHistory() {
    if (gestureHistory.isEmpty) return null;

    final gestureCounts = <String, int>{};
    for (final gesture in gestureHistory) {
      gestureCounts[gesture.gestureName] =
          (gestureCounts[gesture.gestureName] ?? 0) + 1;
    }

    String? mostCommon;
    int maxCount = 0;
    gestureCounts.forEach((gesture, count) {
      if (count > maxCount) {
        maxCount = count;
        mostCommon = gesture;
      }
    });

    return maxCount >= historyLength ~/ 2 ? mostCommon : null;
  }

  void dispose() {
    poseDetector.close();
    gestureHistory.clear();
  }
}

// Helper Offset class extension
extension OffsetExtension on Offset {
  double distance(Offset other) {
    return math.sqrt(math.pow(dx - other.dx, 2) + math.pow(dy - other.dy, 2));
  }
}
