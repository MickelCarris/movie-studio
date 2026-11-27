import 'package:material_ui/material_ui.dart';

Widget characterPhoto(String? path, {double radius = 27}) => CircleAvatar(
  radius: radius,
  backgroundColor: const Color(0xFF302719),
  child: const Icon(Icons.person_outline, color: Color(0xFFD6AD62)),
);
