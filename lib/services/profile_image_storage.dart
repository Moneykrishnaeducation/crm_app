import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

Future<Directory> getProfileImagesDirectory({bool create = true}) async {
  Directory baseDirectory;
  try {
    baseDirectory = await getApplicationDocumentsDirectory();
  } on MissingPluginException {
    baseDirectory = Directory.systemTemp;
  }
  final imageDirectory = Directory('${baseDirectory.path}/profile_images');
  if (create && !await imageDirectory.exists()) {
    await imageDirectory.create(recursive: true);
  }
  return imageDirectory;
}

Future<void> clearProfileImages() async {
  final imageDirectory = await getProfileImagesDirectory(create: false);
  if (await imageDirectory.exists()) {
    await for (final entity in imageDirectory.list(followLinks: false)) {
      if (entity is File) {
        await FileImage(entity).evict();
      }
    }
    await imageDirectory.delete(recursive: true);
  }
}
