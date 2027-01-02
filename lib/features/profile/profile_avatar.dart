import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

const teal = Color(0xff006b58);
const mint = Color(0xffddfaf2);
const ink = Color(0xff05201b);

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.bytes, {super.key, this.edit = false});
  final Uint8List? bytes;
  final bool edit;

  @override
  Widget build(BuildContext context) {
    const fallback = Icon(Icons.person, color: teal, size: 50);
    return Stack(
      children: [
        Container(
          width: edit ? 96 : 80,
          height: edit ? 96 : 80,
          padding: EdgeInsets.all(edit ? 1 : 5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: edit ? const Color(0xffbec9c4) : Colors.white,
          ),
          child: ClipOval(
            child: ColoredBox(
              color: mint,
              child: bytes == null
                  ? fallback
                  : Image.memory(
                      bytes!,
                      fit: BoxFit.cover,
                      cacheWidth: 288,
                      errorBuilder: (_, _, _) => fallback,
                    ),
            ),
          ),
        ),
        if (edit)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: teal,
                border: Border.all(width: 2, color: Colors.white),
              ),
              child: const Icon(
                Icons.photo_camera,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}
