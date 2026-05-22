import 'dart:io';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path/path.dart' as path;

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Uploads a face image to Firebase Storage
  /// Returns the download URL of the uploaded image
  Future<String> uploadFaceImage(
    File image,
    String userId,
    String imageName,
  ) async {
    try {
      // Create a reference to the location you want to upload to in firebase
      // Directory: face_enrollments/{userId}/{imageName}
      // Ensure specific extension or keep original.
      // Using imageName for structural consistency if provided.
      final Reference ref = _storage
          .ref()
          .child('face_enrollments')
          .child(userId)
          .child('$imageName${path.extension(image.path)}');

      // Upload the file
      final UploadTask uploadTask = ref.putFile(image);

      // Wait for the upload to complete
      final TaskSnapshot snapshot = await uploadTask;

      // Get the download URL
      final String downloadUrl = await snapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      print('Error uploading image: $e');
      throw Exception('Failed to upload image: $e');
    }
  }
}
