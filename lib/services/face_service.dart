import 'dart:io';
import 'dart:math';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class FaceService {
  late FaceDetector _faceDetector;
  Interpreter? _interpreter;
  bool _isModelLoaded = false;

  // No-op constructor, but we'll start loading immediately
  FaceService() {
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableContours: true,
        enableClassification: true,
      ),
    );
    _initFuture = initialize();
  }

  Future<void>? _initFuture;

  Future<void> initialize() async {
    if (_isModelLoaded) return;
    await _loadModel();
  }

  Future<void> _loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/mobilefacenet.tflite');
      _isModelLoaded = true;
      print('Model loaded successfully');
    } catch (e) {
      print('Failed to load model: $e');
    }
  }

  Future<bool> detectFace(InputImage inputImage) async {
    try {
      final List<Face> faces = await _faceDetector.processImage(inputImage);
      return faces.isNotEmpty;
    } catch (e) {
      print('Face detection failed: $e');
      return false;
    }
  }

  Future<List<Face>> getFaces(InputImage inputImage) async {
    return _faceDetector.processImage(inputImage);
  }

  Future<List<double>?> getFaceEmbedding(File imageFile, Face face) async {
    // Ensure model is loaded
    await _initFuture;

    if (!_isModelLoaded || _interpreter == null) {
      print('Model not loaded');
      // Attempt verify logic
      if (_interpreter == null) print('_interpreter is null');
      return null;
    }

    try {
      final bytes = await imageFile.readAsBytes();
      final image = img.decodeImage(bytes);
      if (image == null) return null;

      // Crop the face
      final x = face.boundingBox.left.toInt();
      final y = face.boundingBox.top.toInt();
      final w = face.boundingBox.width.toInt();
      final h = face.boundingBox.height.toInt();

      final safeX = max(0, x);
      final safeY = max(0, y);
      final safeW = min(w, image.width - safeX);
      final safeH = min(h, image.height - safeY);

      final croppedImage = img.copyCrop(
        image,
        x: safeX,
        y: safeY,
        width: safeW,
        height: safeH,
      );
      final resizedImage = img.copyResize(
        croppedImage,
        width: 112,
        height: 112,
      );

      // Preprocess for MobileFaceNet
      // Input: [1, 112, 112, 3]
      // Normalization: (pixel - 128) / 128

      // Flatten input for tflite_flutter input tensor
      // Note: check if input needs to be [1, 112, 112, 3] or flat
      // tflite_flutter usually handles multidimensional arrays nicely if passed as such.

      var input = List.generate(
        1,
        (i) => List.generate(
          112,
          (y) => List.generate(112, (x) => List.filled(3, 0.0)),
        ),
      );

      for (int y = 0; y < 112; y++) {
        for (int x = 0; x < 112; x++) {
          final pixel = resizedImage.getPixel(x, y);
          // image package v4+ uses getters r, g, b
          input[0][y][x][0] = (pixel.r - 128) / 128.0;
          input[0][y][x][1] = (pixel.g - 128) / 128.0;
          input[0][y][x][2] = (pixel.b - 128) / 128.0;
        }
      }

      // Output: [1, 192]
      var output = List.filled(1 * 192, 0.0).reshape([1, 192]);

      _interpreter!.run(input, output);

      return List<double>.from(output[0]);
    } catch (e) {
      print('Error generating embedding: $e');
      return null;
    }
  }

  // Calculate Euclidean Distance
  // Threshold is typically around 0.8 - 1.2 for MobileFaceNet
  double euclideanDistance(List<double> e1, List<double> e2) {
    if (e1.length != e2.length) return 10.0; // Mismatch
    double sum = 0.0;
    for (int i = 0; i < e1.length; i++) {
      sum += pow((e1[i] - e2[i]), 2);
    }
    return sqrt(sum);
  }

  void dispose() {
    _faceDetector.close();
    _interpreter?.close();
  }
}
