import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../controllers/app_settings_controller.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';

/// Foto de perfil guardada na API; sem foto mostra a inicial do nome.
class UserAvatar extends StatefulWidget {
  const UserAvatar({super.key, this.size = 56, this.editable = false});

  final double size;
  final bool editable;

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  static final _photo = ValueNotifier<Uint8List?>(null);
  static String _owner = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final user = AppSettingsController.instance.userId;
    if (!force && _owner == user && _photo.value != null) return;
    if (_owner != user) _photo.value = null;
    _owner = user;
    final bytes = await ApiService.instance.fetchAvatar();
    if (_owner == user) _photo.value = bytes;
  }

  Future<void> _change() async {
    final messenger = ScaffoldMessenger.of(context);
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (file == null) return;
    final res = await ApiService.instance.uploadAvatar(file.path);
    if (res.ok) await _load(force: true);
    messenger.showSnackBar(SnackBar(content: Text(res.message)));
  }

  @override
  Widget build(BuildContext context) {
    final name = AppSettingsController.instance.userName;
    final size = widget.size;
    final avatar = ValueListenableBuilder<Uint8List?>(
      valueListenable: _photo,
      builder: (context, bytes, _) => CircleAvatar(
        radius: size / 2,
        backgroundColor: AppColors.accent,
        backgroundImage: bytes == null ? null : MemoryImage(bytes),
        child: bytes == null
            ? Text(
                name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w800,
                ),
              )
            : null,
      ),
    );
    if (!widget.editable) return avatar;
    return Semantics(
      button: true,
      label: 'Mudar foto de perfil',
      child: GestureDetector(
        onTap: _change,
        child: Stack(
          children: [
            avatar,
            Positioned(
              right: 0,
              bottom: 0,
              child: CircleAvatar(
                radius: size * 0.17,
                backgroundColor: AppColors.highlight,
                child: Icon(Icons.photo_camera_outlined,
                    size: size * 0.2, color: AppColors.dark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
