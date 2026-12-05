import 'dart:typed_data';
import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:flutter/services.dart';

enum ProctorIssue {
  none,
  noFace,
  multipleFaces,
  lookingAway,
}

class ProctorFaceService {
  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: false,
      enableLandmarks: false,
      enableContours: false,
      enableTracking: true,
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.15,
    ),
  );

  int _noFaceStreak = 0;
  int _multiFaceStreak = 0;
  int _lookingAwayStreak = 0;

  void resetStreaks() {
    _noFaceStreak = 0;
    _multiFaceStreak = 0;
    _lookingAwayStreak = 0;
  }

  /// Checks if a single face is present and facing reasonably forward before starting the quiz.
  Future<String?> verifySingleFaceReady(
    CameraImage image,
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) async {
    final inputImage = _inputImageFromCameraImage(image, camera, deviceOrientation);
    if (inputImage == null) return null;

    final faces = await _detector.processImage(inputImage);
    if (faces.isEmpty) {
      return 'No face detected. Position your face clearly in the camera.';
    }
    if (faces.length > 1) {
      return 'Multiple faces detected. Only you should be in frame.';
    }

    final face = faces.first;
    final yaw = face.headEulerAngleY ?? 0.0;
    final pitch = face.headEulerAngleX ?? 0.0;
    if (yaw.abs() > 25 || pitch.abs() > 25) {
      return 'Please look straight at the screen to verify your face.';
    }
    return null; // null means verified!
  }

  /// Evaluates live quiz frames and returns a violation only after consecutive detections.
  Future<ProctorIssue> evaluateLiveFrame(
    CameraImage image,
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) async {
    final inputImage = _inputImageFromCameraImage(image, camera, deviceOrientation);
    if (inputImage == null) return ProctorIssue.none;

    final faces = await _detector.processImage(inputImage);

    if (faces.isEmpty) {
      _noFaceStreak += 1;
      _multiFaceStreak = 0;
      _lookingAwayStreak = 0;
      if (_noFaceStreak >= 3) {
        _noFaceStreak = 0;
        return ProctorIssue.noFace;
      }
      return ProctorIssue.none;
    }

    _noFaceStreak = 0;

    if (faces.length > 1) {
      _multiFaceStreak += 1;
      _lookingAwayStreak = 0;
      if (_multiFaceStreak >= 2) {
        _multiFaceStreak = 0;
        return ProctorIssue.multipleFaces;
      }
      return ProctorIssue.none;
    }

    _multiFaceStreak = 0;

    final face = faces.first;
    final yaw = face.headEulerAngleY ?? 0.0;   // left / right turn
    final pitch = face.headEulerAngleX ?? 0.0; // up / down tilt
    final isLookingAway = yaw.abs() > 28 || pitch.abs() > 25;

    if (isLookingAway) {
      _lookingAwayStreak += 1;
      if (_lookingAwayStreak >= 3) {
        _lookingAwayStreak = 0;
        return ProctorIssue.lookingAway;
      }
    } else {
      _lookingAwayStreak = 0;
    }

    return ProctorIssue.none;
  }

  InputImage? _inputImageFromCameraImage(
    CameraImage image,
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) {
    final sensorOrientation = camera.sensorOrientation;
    InputImageRotation? rotation;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      final orientations = {
        DeviceOrientation.portraitUp: 0,
        DeviceOrientation.landscapeLeft: 90,
        DeviceOrientation.portraitDown: 180,
        DeviceOrientation.landscapeRight: 270,
      };
      final deg = orientations[deviceOrientation] ?? 0;
      final compensated = camera.lensDirection == CameraLensDirection.front
          ? (sensorOrientation + deg) % 360
          : (sensorOrientation - deg + 360) % 360;
      rotation = InputImageRotationValue.fromRawValue(compensated);
    }

    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    if (defaultTargetPlatform == TargetPlatform.android &&
        format == InputImageFormat.nv21 &&
        image.planes.length == 1) {
      return InputImage.fromBytes(
        bytes: image.planes.first.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );
    }

    // Fallback when multiple planes are present (e.g., BGRA8888 on iOS or YUV420 on Android)
    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: defaultTargetPlatform == TargetPlatform.iOS
            ? InputImageFormat.bgra8888
            : format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  Future<void> dispose() async {
    await _detector.close();
  }
}