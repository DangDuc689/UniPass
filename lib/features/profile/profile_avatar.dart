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
          width: 96,
          height: 96,
          padding: EdgeInsets.all(edit ? 1 : 6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: edit ? const Color(0xffbec9c4) : const Color(0xffd6f5ed),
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
        Positioned(
          right: edit ? 0 : 4,
          bottom: edit ? 0 : 4,
          child: Container(
            width: edit ? 32 : 16,
            height: edit ? 32 : 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: edit ? teal : const Color(0xfffdcf4b),
              border: Border.all(width: 2, color: Colors.white),
            ),
            child: edit
                ? const Icon(Icons.photo_camera, size: 16, color: Colors.white)
                : null,
          ),
        ),
      ],
    );
  }
}
