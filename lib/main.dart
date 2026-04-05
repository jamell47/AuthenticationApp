import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:flutter/foundation.dart' show WriteBuffer;
import 'package:local_auth/local_auth.dart';
import 'sendface.dart';
import 'services/advanced_face_service.dart';
import 'services/hand_gesture_service.dart';

late List<CameraDescription> cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: FaceUnlockScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class FaceUnlockScreen extends StatefulWidget {
  @override
  _FaceUnlockScreenState createState() => _FaceUnlockScreenState();
}

class _FaceUnlockScreenState extends State<FaceUnlockScreen> {
  CameraController? controller;
  bool isUnlocked = false;
  bool isProcessing = false;
  String statusMessage = "📱 Position your face in the frame";
  double securityScore = 0.0;
  int frameCount = 0;

  late AdvancedFaceService advancedFaceService;
  late HandGestureService gestureService;
  late FaceDetector faceDetector;

  final LocalAuthentication auth = LocalAuthentication();

  // Laser scanning animation
  double _laserPosition = 0.0;
  bool _isScanning = true;

  @override
  void initState() {
    super.initState();
    advancedFaceService = AdvancedFaceService();
    gestureService = HandGestureService();
    faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        enableContours: true,
        enableLandmarks: true,
      ),
    );
    initCamera();
    _startLaserScanning();
  }

  Future<void> initCamera() async {
    final frontCamera = cameras.firstWhere(
      (cam) => cam.lensDirection == CameraLensDirection.front,
    );

    controller = CameraController(
      frontCamera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    await controller!.initialize();

    controller!.startImageStream((image) async {
      if (!isProcessing) {
        isProcessing = true;
        await processImage(image);
        isProcessing = false;
      }
    });

    if (mounted) setState(() {});
  }

  Future<void> processImage(CameraImage image) async {
    try {
      frameCount++;
      final WriteBuffer allBytes = WriteBuffer();

      for (Plane plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }

      final bytes = allBytes.done().buffer.asUint8List();

      final inputImage = InputImage.fromBytes(
        bytes: bytes,
        inputImageData: InputImageData(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          imageRotation: InputImageRotation.rotation90deg,
          inputImageFormat: InputImageFormat.nv21,
          planeData: image.planes
              .map((plane) => InputImagePlaneMetadata(
                    bytesPerRow: plane.bytesPerRow,
                    height: plane.height,
                    width: plane.width,
                  ))
              .toList(),
        ),
      );

      // 👁 Face Detection
      final faces = await faceDetector.processImage(inputImage);

      if (faces.isNotEmpty) {
        final face = faces.first;

        // 🎯 Perform comprehensive Face ID checks
        final checkResult = advancedFaceService.performComprehensiveCheck(face);
        final isPassed = checkResult['isPassed'] as bool;
        securityScore = checkResult['overallScore'] as double;

        // 👁 Eye Tracking
        final eyeGaze = checkResult['eyeGaze'] as Map<String, dynamic>;
        final gazeDirection = eyeGaze['direction'] as String;

        // 🙂 Smile Detection
        final smileDetected = checkResult['smileDetected'] as bool;
        final smileConfidence = checkResult['smileConfidence'] as double;

        // 🎯 Face Alignment
        final faceAlignment =
            checkResult['faceAlignment'] as Map<String, dynamic>;
        final isAligned = faceAlignment['isAligned'] as bool;

        // 🧠 Liveness Check (Anti-spoofing)
        final livenessCheck =
            checkResult['livenessCheck'] as Map<String, dynamic>;
        final isLive = livenessCheck['isLive'] as bool;
        final livenessReason = livenessCheck['reason'] as String;

        // Update UI Status
        if (!isAligned) {
          _updateStatus("📐 Align your face properly");
        } else if (!isLive) {
          _updateStatus("⚠️ ${livenessReason}");
        } else if (smileDetected) {
          _updateStatus("😊 Smile detected! Score: ${(smileConfidence * 100).toStringAsFixed(0)}%");
        } else if (isPassed && securityScore > 85) {
          _updateStatus("✅ Face verified! Checking hand gesture...");
          
          // Hand Gesture Detection (MediaPipe)
          try {
            // Use gesture service's recognizeGestureFromImage for efficiency
            final gesture = await gestureService.recognizeGestureFromImage(
              inputImage,
              image.width.toDouble(),
              image.height.toDouble(),
            );

            if (gesture != null &&
                gesture.gestureName == 'THUMBS_UP' &&
                gesture.confidence > 0.7) {
              _updateStatus("👍 Gesture confirmed! Unlocking...");
              await Future.delayed(Duration(milliseconds: 500));
              unlock();
            } else if (gesture != null) {
              _updateStatus(
                "👉 Show thumbs up gesture (${gesture.gestureName})",
              );
            } else {
              _updateStatus("👉 Show thumbs up to unlock");
            }
          } catch (e) {
            _updateStatus("👉 Show thumbs up to unlock");
            print("Gesture detection error: $e");
          }
        } else {
          _updateStatus(
            "🔒 Move your face • Gaze: $gazeDirection • Score: ${securityScore.toStringAsFixed(0)}%",
          );
        }

        if (mounted) setState(() {});
      } else {
        _updateStatus("📱 Face not detected - Center your face");
      }
    } catch (e) {
      print("Error: $e");
    }
  }

  void _updateStatus(String message) {
    if (mounted) {
      setState(() {
        statusMessage = message;
      });
    }
  }

  void unlock() {
    if (!isUnlocked) {
      if (mounted) {
        setState(() {
          isUnlocked = true;
        });
      }

      sendFaceToServer();
      controller?.stopImageStream();
    }
  }

  void _startLaserScanning() {
    Future.delayed(Duration(milliseconds: 100), () {
      if (mounted && _isScanning) {
        setState(() {
          _laserPosition = (_laserPosition + 0.02) % 1.0;
        });
        _startLaserScanning();
      }
    });
  }

  Widget _buildLaserScanner() {
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: LaserScannerPainter(_laserPosition),
        ),
      ),
    );
  }

  @override
  void dispose() {
    controller?.dispose();
    faceDetector.close();
    advancedFaceService.dispose();
    gestureService.dispose();
    _isScanning = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (controller == null || !controller!.value.isInitialized) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text("🔐 Advanced Face ID"),
        backgroundColor: Colors.black87,
        centerTitle: true,
      ),
      body: Center(
        child: Container(
          width: 450, // Constrained width for advanced look
          height: MediaQuery.of(context).size.height - 80,
          margin: EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.blue.withOpacity(0.3), width: 2),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.blue.withOpacity(0.1),
                blurRadius: 20,
                spreadRadius: 5,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                // Camera Preview
                AspectRatio(
                  aspectRatio: controller!.value.aspectRatio,
                  child: CameraPreview(controller!),
                ),
                // Green Laser Scanner
                if (!isUnlocked) _buildLaserScanner(),
                // Overlay UI
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withOpacity(0.8),
                          Colors.black.withOpacity(0.4),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    padding: EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isUnlocked)
                          Container(
                            padding: EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.9),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.greenAccent, width: 1),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  "🔓 UNLOCKED",
                                  style: TextStyle(
                                    fontSize: 24,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 8),
                                Text(
                                  "Face authenticated with liveness check",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            padding: EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.blue.withOpacity(0.9),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.blueAccent, width: 1),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  statusMessage,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: 8),
                                LinearProgressIndicator(
                                  value: securityScore / 100,
                                  color: securityScore > 85
                                      ? Colors.green
                                      : Colors.orange,
                                  backgroundColor: Colors.white30,
                                  minHeight: 4,
                                ),
                                SizedBox(height: 6),
                                Text(
                                  "Security: ${securityScore.toStringAsFixed(1)}% | Frames: $frameCount",
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white70,
                                  ),
                                ),
                                       Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withOpacity(0.8),
                            Colors.black.withOpacity(0.4),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      padding: EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () => {
                                  setState(() {
                                    isUnlocked = false;
                                    statusMessage =
                                        "📱 Position your face in the frame";
                                    securityScore = 0;
                                  })
                                },
                                icon: Icon(Icons.refresh),
                                label: Text("Reset"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.orange,
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 8),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              "✨ Advanced Features: Eye Tracking • Smile Detection • Face Alignment • Anti-Spoofing • Hand Gesture",
                              style: TextStyle(
                                fontSize: 9,
                                color: Colors.white70,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Bottom Controls
           
                )
                ],
              ),
            ),
          ),
        ),
      );
  }
}

class LaserScannerPainter extends CustomPainter {
  final double position;

  LaserScannerPainter(this.position);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.green.withOpacity(0.8)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    // Create glow effect
    final glowPaint = Paint()
      ..color = Colors.green.withOpacity(0.3)
      ..strokeWidth = 8.0
      ..style = PaintingStyle.stroke
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3.0);

    final y = size.height * position;

    // Draw horizontal scanning line
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      glowPaint,
    );

    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      paint,
    );

    // Add scanning dots at the ends
    final dotPaint = Paint()
      ..color = Colors.green
      ..style = PaintingStyle.fill;

    final glowDotPaint = Paint()
      ..color = Colors.green.withOpacity(0.5)
      ..style = PaintingStyle.fill
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.0);

    // Left dot
    canvas.drawCircle(Offset(0, y), 6, glowDotPaint);
    canvas.drawCircle(Offset(0, y), 3, dotPaint);

    // Right dot
    canvas.drawCircle(Offset(size.width, y), 6, glowDotPaint);
    canvas.drawCircle(Offset(size.width, y), 3, dotPaint);

    // Add vertical scanning lines for more effect
    final verticalPaint = Paint()
      ..color = Colors.green.withOpacity(0.4)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // Draw some vertical lines that pulse
    for (int i = 0; i < 5; i++) {
      final x = (size.width / 5) * i;
      final distance = (y - size.height / 2).abs() / (size.height / 2);
      final opacity = (1.0 - distance) * 0.6;

      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        verticalPaint..color = Colors.green.withOpacity(opacity),
      );
    }
  }

  @override
  bool shouldRepaint(LaserScannerPainter oldDelegate) {
    return oldDelegate.position != position;
  }
}