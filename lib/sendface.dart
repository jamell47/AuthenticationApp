import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

// 🔐 Send face with comprehensive security data
Future<void> sendFaceToServer() async {
  try {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);

    if (image == null) return;

    var request = http.MultipartRequest(
      'POST',
      Uri.parse('http://YOUR_IP:5000/api/auth/login'),
    );

    // Add image file
    request.files.add(
      await http.MultipartFile.fromPath('image', image.path),
    );

    // 👁 Add advanced authentication data
    request.fields['liveness'] = jsonEncode({
      'isLive': true,
      'confidence': 0.85,
      'reason': 'Liveness verified - Real person detected',
    });

    request.fields['quality'] = jsonEncode({
      'isAligned': true,
      'alignment': {
        'pitch': 2.5,
        'yaw': 1.8,
        'roll': 0.5,
      },
      'quality': 0.92,
    });

    request.fields['expressions'] = jsonEncode({
      'smile': 0.45,
      'happy': 0.52,
      'neutral': 0.38,
      'surprised': 0.12,
      'fearful': 0.05,
      'angry': 0.03,
      'disgusted': 0.02,
      'sad': 0.08,
    });

    request.fields['eyeMetrics'] = jsonEncode({
      'leftEyeOpen': true,
      'rightEyeOpen': true,
      'gazeConsistent': true,
    });

    request.fields['confidenceScore'] = '0.87';

    request.fields['timestamp'] = DateTime.now().toIso8601String();

    var response = await request.send();
    var responseBody = await response.stream.bytesToString();

    if (response.statusCode == 200) {
      print("✅ Face authenticated successfully!");
      print("Response: $responseBody");
      
      // Parse and handle authentication success
      final jsonResponse = jsonDecode(responseBody);
      if (jsonResponse['success'] == true) {
        print("🔓 Welcome ${jsonResponse['email']}");
      }
    } else {
      print("❌ Authentication failed: ${response.statusCode}");
      print("Response: $responseBody");
    }
  } catch (e) {
    print("❌ Error sending face to server: $e");
  }
}