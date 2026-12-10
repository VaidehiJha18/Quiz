// import 'dart:ui';
// import 'package:camera/camera.dart';
// import 'package:flutter/foundation.dart';
// import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
// import 'package:flutter/services.dart';

// enum ProctorIssue {
//   none,
//   noFace,
//   multipleFaces,
//   lookingAway,
// }

// class ProctorFaceService {
//   final FaceDetector _detector = FaceDetector(
//     options: FaceDetectorOptions(
//       enableClassification: false,
//       enableLandmarks: false,
//       enableContours: false,
//       enableTracking: true,
//       performanceMode: FaceDetectorMode.fast,
//       minFaceSize: 0.15,
//     ),
//   );

//   int _noFaceStreak = 0;
//   int _multiFaceStreak = 0;
//   int _lookingAwayStreak = 0;

//   void resetStreaks() {
//     _noFaceStreak = 0;
//     _multiFaceStreak = 0;
//     _lookingAwayStreak = 0;
//   }

//   /// Checks if a single face is present and facing reasonably forward before starting the quiz.
//   Future<String?> verifySingleFaceReady(
//     CameraImage image,
//     CameraDescription camera,
//     DeviceOrientation deviceOrientation,
//   ) async {
//     final inputImage =
//     _inputImageFromCameraImage(image, camera, deviceOrientation);
//     if (inputImage == null) {
//       return 'Preparing camera stream... Hold steady and face the camera.';
//     }

//     final faces = await _detector.processImage(inputImage);
//     if (faces.isEmpty) {
//       return 'No face detected. Position your face clearly in the camera.';
//     }
//     if (faces.length > 1) {
//       return 'Multiple faces detected. Only you should be in frame.';
//     }

//     final face = faces.first;
//     final yaw = face.headEulerAngleY ?? 0.0;
//     final pitch = face.headEulerAngleX ?? 0.0;
//     if (yaw.abs() > 25 || pitch.abs() > 25) {
//       return 'Please look straight at the screen to verify your face.';
//     }
//     return null; // null means verified!
//   }

//   /// Evaluates live quiz frames and returns a violation only after consecutive detections.
//   Future<ProctorIssue> evaluateLiveFrame(
//     CameraImage image,
//     CameraDescription camera,
//     DeviceOrientation deviceOrientation,
//   ) async {
//     final inputImage =
//         _inputImageFromCameraImage(image, camera, deviceOrientation);
//     if (inputImage == null) return ProctorIssue.none;

//     final faces = await _detector.processImage(inputImage);

//     if (faces.isEmpty) {
//       _noFaceStreak += 1;
//       _multiFaceStreak = 0;
//       _lookingAwayStreak = 0;
//       if (_noFaceStreak >= 3) {
//         _noFaceStreak = 0;
//         return ProctorIssue.noFace;
//       }
//       return ProctorIssue.none;
//     }

//     _noFaceStreak = 0;

//     if (faces.length > 1) {
//       _multiFaceStreak += 1;
//       _lookingAwayStreak = 0;
//       if (_multiFaceStreak >= 2) {
//         _multiFaceStreak = 0;
//         return ProctorIssue.multipleFaces;
//       }
//       return ProctorIssue.none;
//     }

//     _multiFaceStreak = 0;

//     final face = faces.first;
//     final yaw = face.headEulerAngleY ?? 0.0; // left / right turn
//     final pitch = face.headEulerAngleX ?? 0.0; // up / down tilt
//     final isLookingAway = yaw.abs() > 28 || pitch.abs() > 25;

//     if (isLookingAway) {
//       _lookingAwayStreak += 1;
//       if (_lookingAwayStreak >= 3) {
//         _lookingAwayStreak = 0;
//         return ProctorIssue.lookingAway;
//       }
//     } else {
//       _lookingAwayStreak = 0;
//     }

//     return ProctorIssue.none;
//   }

//   InputImage? _inputImageFromCameraImage(
//     CameraImage image,
//     CameraDescription camera,
//     DeviceOrientation deviceOrientation,
//   ) {
//     final sensorOrientation = camera.sensorOrientation;
//     InputImageRotation? rotation;

//     if (defaultTargetPlatform == TargetPlatform.iOS) {
//       rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
//     } else if (defaultTargetPlatform == TargetPlatform.android) {
//       final orientations = {
//         DeviceOrientation.portraitUp: 0,
//         DeviceOrientation.landscapeLeft: 90,
//         DeviceOrientation.portraitDown: 180,
//         DeviceOrientation.landscapeRight: 270,
//       };
//       final deg = orientations[deviceOrientation] ?? 0;
//       final compensated = camera.lensDirection == CameraLensDirection.front
//           ? (sensorOrientation + deg) % 360
//           : (sensorOrientation - deg + 360) % 360;
//       rotation = InputImageRotationValue.fromRawValue(compensated);
//     }

//     if (rotation == null || image.planes.isEmpty) return null;

//     // 1. iOS BGRA8888 single-plane format
//     if (defaultTargetPlatform == TargetPlatform.iOS) {
//       final plane = image.planes.first;
//       return InputImage.fromBytes(
//         bytes: plane.bytes,
//         metadata: InputImageMetadata(
//           size: Size(image.width.toDouble(), image.height.toDouble()),
//           rotation: rotation,
//           format: InputImageFormat.bgra8888,
//           bytesPerRow: plane.bytesPerRow,
//         ),
//       );
//     }

//     // 2. Android native NV21 single-plane format
//     if (image.planes.length == 1) {
//       final plane = image.planes.first;
//       return InputImage.fromBytes(
//         bytes: plane.bytes,
//         metadata: InputImageMetadata(
//           size: Size(image.width.toDouble(), image.height.toDouble()),
//           rotation: rotation,
//           format: InputImageFormat.nv21,
//           bytesPerRow: plane.bytesPerRow,
//         ),
//       );
//     }

//     // 3. Android 3-plane YUV_420_888 -> packed NV21 conversion (fixes IllegalArgumentException)
//     if (image.planes.length == 3) {
//       final nv21Bytes = _yuv420ToNv21(image);
//       return InputImage.fromBytes(
//         bytes: nv21Bytes,
//         metadata: InputImageMetadata(
//           size: Size(image.width.toDouble(), image.height.toDouble()),
//           rotation: rotation,
//           format: InputImageFormat.nv21,
//           bytesPerRow: image.width,
//         ),
//       );
//     }

//     return null;
//   }

//   Uint8List _yuv420ToNv21(CameraImage image) {
//     final width = image.width;
//     final height = image.height;
//     final yPlane = image.planes[0];
//     final uPlane = image.planes[1];
//     final vPlane = image.planes[2];

//     final nv21 = Uint8List(width * height * 3 ~/ 2);
//     int offset = 0;

//     // Copy Y plane row by row (strips any row stride padding)
//     for (int row = 0; row < height; row++) {
//       final rowStart = row * yPlane.bytesPerRow;
//       nv21.setRange(offset, offset + width, yPlane.bytes, rowStart);
//       offset += width;
//     }

//     // Interleave V and U planes into NV21 format (V first, then U)
//     final uvHeight = height ~/ 2;
//     final uvWidth = width ~/ 2;
//     final uvPixelStride = uPlane.bytesPerPixel ?? 1;

//     for (int row = 0; row < uvHeight; row++) {
//       for (int col = 0; col < uvWidth; col++) {
//         final uvIndex = row * uPlane.bytesPerRow + col * uvPixelStride;
//         nv21[offset++] = vPlane.bytes[uvIndex];
//         nv21[offset++] = uPlane.bytes[uvIndex];
//       }
//     }

//     return nv21;
//   }

//   Future<void> dispose() async {
//     await _detector.close();
//   }
// }
import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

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
  int _verifiedFaceStreak = 0;

  void resetStreaks() {
    _noFaceStreak = 0;
    _multiFaceStreak = 0;
    _lookingAwayStreak = 0;
    _verifiedFaceStreak = 0;
  }

  /// Checks if a single face is present and facing reasonably forward across consecutive frames.
  Future<String?> verifySingleFaceReady(
    CameraImage image,
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) async {
    final inputImage =
        _inputImageFromCameraImage(image, camera, deviceOrientation);
    if (inputImage == null) {
      _verifiedFaceStreak = 0;
      return 'Preparing camera stream... Hold steady and face the camera.';
    }

    final faces = await _detector.processImage(inputImage);
    debugPrint('Faces found (verify): ${faces.length}');

    if (faces.isEmpty) {
      _verifiedFaceStreak = 0;
      return 'No face detected. Position your face clearly in the camera.';
    }
    if (faces.length > 1) {
      _verifiedFaceStreak = 0;
      return 'Multiple faces detected. Only you should be in frame.';
    }

    final face = faces.first;
    final yaw = face.headEulerAngleY ?? 0.0;
    final pitch = face.headEulerAngleX ?? 0.0;
    debugPrint('Face angles -> yaw: $yaw, pitch: $pitch');

    if (yaw.abs() > 25 || pitch.abs() > 25) {
      _verifiedFaceStreak = 0;
      return 'Please look straight at the screen to verify your face.';
    }

    _verifiedFaceStreak += 1;
    if (_verifiedFaceStreak < 2) {
      return 'Verifying face... Hold still.';
    }

    _verifiedFaceStreak = 0;
    return null;
  }

  /// Evaluates live quiz frames and returns a violation only after consecutive detections.
  Future<ProctorIssue> evaluateLiveFrame(
    CameraImage image,
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) async {
    final inputImage =
        _inputImageFromCameraImage(image, camera, deviceOrientation);
    if (inputImage == null) return ProctorIssue.none;

    final faces = await _detector.processImage(inputImage);
    debugPrint('Faces found (live): ${faces.length}');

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
    final yaw = face.headEulerAngleY ?? 0.0;
    final pitch = face.headEulerAngleX ?? 0.0;
    debugPrint('Live face angles -> yaw: $yaw, pitch: $pitch');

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
    if (image.planes.isEmpty) return null;

    final sensorOrientation = camera.sensorOrientation;
    InputImageRotation rotation = InputImageRotation.rotation0deg;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation) ??
          InputImageRotation.rotation0deg;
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
      rotation = InputImageRotationValue.fromRawValue(compensated) ??
          InputImageRotation.rotation0deg;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final plane = image.planes.first;
      return InputImage.fromBytes(
        bytes: plane.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.bgra8888,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
    }

    if (image.planes.length == 1) {
      final plane = image.planes.first;
      return InputImage.fromBytes(
        bytes: plane.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
    }

    if (image.planes.length == 3) {
      final nv21Bytes = _yuv420ToNv21(image);
      return InputImage.fromBytes(
        bytes: nv21Bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: image.width,
        ),
      );
    }

    return null;
  }

  Uint8List _yuv420ToNv21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final nv21 = Uint8List(width * height * 3 ~/ 2);
    int offset = 0;

    for (int row = 0; row < height; row++) {
      final rowStart = row * yPlane.bytesPerRow;
      nv21.setRange(offset, offset + width, yPlane.bytes, rowStart);
      offset += width;
    }

    final uvHeight = height ~/ 2;
    final uvWidth = width ~/ 2;
    final uvPixelStride = uPlane.bytesPerPixel ?? 1;

    for (int row = 0; row < uvHeight; row++) {
      for (int col = 0; col < uvWidth; col++) {
        final uvIndex = row * uPlane.bytesPerRow + col * uvPixelStride;
        nv21[offset++] = vPlane.bytes[uvIndex];
        nv21[offset++] = uPlane.bytes[uvIndex];
      }
    }

    return nv21;
  }

  Future<void> dispose() async {
    await _detector.close();
  }
}