import 'dart:io';

import 'diary_store.dart';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

Future<XFile?> pickCamera(BuildContext context, ImagePicker picker) =>
    picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1080,
      requestFullMetadata: false,
    );

Future<DiaryPhoto> pickedPhoto(XFile file) async => File(file.path);
ImageProvider diaryImage(DiaryPhoto photo) => FileImage(photo);
