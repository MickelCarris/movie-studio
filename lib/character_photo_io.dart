import 'dart:io';

import 'package:material_ui/material_ui.dart';

Widget characterPhoto(String? path, {double radius = 27}) {
  if (path != null && File(path).existsSync()) {
    return CircleAvatar(radius: radius, backgroundImage: FileImage(File(path)));
  }
  return CircleAvatar(
    radius: radius,
    backgroundColor: const Color(0xFF302719),
    child: const Icon(Icons.person_outline, color: Color(0xFFD6AD62)),
  );
}
