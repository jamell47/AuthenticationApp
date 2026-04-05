import 'package:http/http.dart' as http;

class ApiService {
  // 🔧 Update this to your server IP
  static const String baseUrl = "http://192.168.180.25:5000/api/auth";

  /// Register face with comprehensive security metadata
  static Future<http.StreamedResponse> register(
    String email,
    String imagePath, {
    Map<String, dynamic>? livenessData,
    Map<String, dynamic>? qualityData,
    Map<String, dynamic>? expressionData,
  }) async {
    var req = http.MultipartRequest('POST', Uri.parse("$baseUrl/register"));
    
    req.fields['email'] = email;
    
    // Add metadata
    if (livenessData != null) {
      req.fields['liveness'] = livenessData.toString();
    }
    if (qualityData != null) {
      req.fields['quality'] = qualityData.toString();
    }
    if (expressionData != null) {
      req.fields['expressions'] = expressionData.toString();
    }
    
    req.files.add(await http.MultipartFile.fromPath('image', imagePath));
    return await req.send();
  }

  /// Login with comprehensive security checks
  static Future<http.StreamedResponse> login(
    String imagePath, {
    Map<String, dynamic>? livenessData,
    Map<String, dynamic>? qualityData,
    Map<String, dynamic>? expressionData,
    Map<String, dynamic>? eyeMetrics,
    double? confidenceScore,
  }) async {
    var req = http.MultipartRequest('POST', Uri.parse("$baseUrl/login"));
    
    // Add all security metadata
    if (livenessData != null) {
      req.fields['liveness'] = livenessData.toString();
    }
    if (qualityData != null) {
      req.fields['quality'] = qualityData.toString();
    }
    if (expressionData != null) {
      req.fields['expressions'] = expressionData.toString();
    }
    if (eyeMetrics != null) {
      req.fields['eyeMetrics'] = eyeMetrics.toString();
    }
    if (confidenceScore != null) {
      req.fields['confidenceScore'] = confidenceScore.toString();
    }
    
    req.files.add(await http.MultipartFile.fromPath('image', imagePath));
    return await req.send();
  }

  /// Verify hand gesture
  static Future<http.Response> verifyGesture(
    String token,
    String gestureName,
    double confidence,
  ) async {
    return await http.post(
      Uri.parse("$baseUrl/verify-gesture"),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: {
        'gesture': gestureName,
        'confidence': confidence.toString(),
      },
    );
  }

  /// Get security status
  static Future<http.Response> getSecurityStatus(String token) async {
    return await http.get(
      Uri.parse("$baseUrl/security-status"),
      headers: {
        'Authorization': 'Bearer $token',
      },
    );
  }
}