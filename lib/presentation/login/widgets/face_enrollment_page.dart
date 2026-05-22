import 'dart:io';
import 'package:camera/camera.dart';
import 'package:faculty_assistance_system/presentation/main_layout.dart';
import 'package:faculty_assistance_system/services/face_service.dart';
import 'package:faculty_assistance_system/services/storage_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceEnrollmentPage extends StatefulWidget {
  const FaceEnrollmentPage({super.key});

  @override
  State<FaceEnrollmentPage> createState() => _FaceEnrollmentPageState();
}

class _FaceEnrollmentPageState extends State<FaceEnrollmentPage> {
  CameraController? _cameraController;
  final FaceService _faceService = FaceService();
  final StorageService _storageService = StorageService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool _isCameraInitialized = false;
  bool _isProcessing = false;
  bool _isUploading = false;

  // Enrollment steps
  final List<String> _steps = ['Front', 'Left', 'Right'];
  int _currentStepIndex = 0;

  // Store captured images
  final Map<String, File> _capturedImages = {};

  @override
  void initState() {
    super.initState();
    _initializeCamera();
    _faceService.initialize();
  }

  Future<void> _initializeCamera() async {
    final cameras = await availableCameras();
    // Default to front camera
    final frontCamera = cameras.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _cameraController = CameraController(
      frontCamera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    await _cameraController!.initialize();
    if (mounted) {
      setState(() {
        _isCameraInitialized = true;
      });
    }
  }

  Future<void> _captureImage() async {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized ||
        _isProcessing) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      final XFile file = await _cameraController!.takePicture();
      final File imageFile = File(file.path);
      final InputImage inputImage = InputImage.fromFile(imageFile);

      // Verify face presence
      final hasFace = await _faceService.detectFace(inputImage);

      if (!hasFace) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'No face detected. Please position your face clearly.',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
        setState(() {
          _isProcessing = false;
        });
        return;
      }

      // Store image for current step
      setState(() {
        _capturedImages[_steps[_currentStepIndex]] = imageFile;
      });

      if (_currentStepIndex < _steps.length - 1) {
        // Move to next step
        setState(() {
          _currentStepIndex++;
        });
      }
    } catch (e) {
      print('Error capturing image: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error capturing image')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _finishEnrollment() async {
    if (_capturedImages.length < _steps.length) {
      return;
    }

    setState(() {
      _isUploading = true;
    });

    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('User not logged in');

      Map<String, String> downloadUrls = {};

      // Generate embedding for Front face
      List<double>? embedding;
      if (_capturedImages.containsKey('Front')) {
        final frontImage = _capturedImages['Front']!;
        final inputImage = InputImage.fromFile(frontImage);
        final faces = await _faceService.getFaces(inputImage);
        if (faces.isNotEmpty) {
          embedding = await _faceService.getFaceEmbedding(
            frontImage,
            faces.first,
          );
        }
      }

      if (embedding == null) {
        throw Exception('Failed to generate face embedding from Front image');
      }

      for (var entry in _capturedImages.entries) {
        final url = await _storageService.uploadFaceImage(
          entry.value,
          user.uid,
          entry.key.toLowerCase(),
        );
        downloadUrls[entry.key.toLowerCase()] = url;
      }

      // Update Firestore
      await _firestore.collection('users').doc(user.uid).set({
        'face_registered': true,
        'face_urls': downloadUrls,
        'face_embedding': embedding,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Enrollment Complete!'),
            backgroundColor: Colors.green,
          ),
        );

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => MainLayout()),
          (route) => false,
        );
      }
    } catch (e) {
      print('Error completing enrollment: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Enrollment failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _faceService.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _currentStepIndex = 0;
      _capturedImages.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_isCameraInitialized) {
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final currentStep = _currentStepIndex < _steps.length
        ? _steps[_currentStepIndex]
        : 'Done';
    final isComplete = _capturedImages.length == _steps.length;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('Face Enrollment', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        iconTheme: IconThemeData(color: Colors.white),
      ),
      body: Stack(
        children: [
          // Camera Preview
          Center(child: CameraPreview(_cameraController!)),

          // Overlay
          Positioned(
            top: 20,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isComplete
                      ? 'All Steps Completed'
                      : 'Step ${_currentStepIndex + 1}: Capture $currentStep Face',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),

          // Steps Indicator
          Positioned(
            top: 70,
            left: 20,
            right: 20,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: _steps.map((step) {
                final isCaptured = _capturedImages.containsKey(step);
                final isCurrent = step == currentStep;
                return Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isCaptured
                        ? Colors.green
                        : (isCurrent ? Colors.blue : Colors.grey),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    step[0],
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // Controls
          Positioned(
            bottom: 30,
            left: 0,
            right: 0,
            child: Column(
              children: [
                if (!isComplete)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20.0),
                    child: Text(
                      'Look ${_steps[_currentStepIndex]} and click capture',
                      style: TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                  ),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (!isComplete)
                      FloatingActionButton(
                        onPressed: _isProcessing ? null : _captureImage,
                        backgroundColor: Colors.white,
                        child: _isProcessing
                            ? CircularProgressIndicator()
                            : Icon(Icons.camera_alt, color: Colors.black),
                      ),

                    if (isComplete)
                      ElevatedButton(
                        onPressed: _isUploading ? null : _finishEnrollment,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          padding: EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        child: _isUploading
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  SizedBox(width: 10),
                                  Text('Uploading...'),
                                ],
                              )
                            : Text(
                                'Finish Enrollment',
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Colors.white,
                                ),
                              ),
                      ),

                    if (isComplete && !_isUploading)
                      TextButton(
                        onPressed: _reset,
                        child: Text(
                          "Retake",
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
