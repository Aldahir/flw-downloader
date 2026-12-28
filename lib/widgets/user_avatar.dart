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
  static String? _owner;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// A foto é pedida uma vez por conta e partilhada por todos os ecrãs.
  Future<void> _load({bool force = false}) async {
    final user = AppSettingsController.instance.userId;
    if (user.isEmpty || (!force && _owner == user)) return;
    if (_owner != user) _photo.value = null;
    _owner = user;
    final bytes = await ApiService.instance.fetchAvatar();
    if (_owner == user) _photo.value = bytes;
  }

  Future<void> _change() async {
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Escolher da galeria'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tirar uma foto'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            if (_photo.value != null)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: AppColors.danger),
                title: const Text('Remover a foto'),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    ActionResult res;
    if (choice == 'remove') {
      res = await ApiService.instance.deleteAvatar();
    } else {
      final XFile? file;
      try {
        file = await ImagePicker().pickImage(
          source:
              choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
          imageQuality: 80,
        );
      } catch (_) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Sem acesso à câmara ou às fotos.')));
        return;
      }
      if (file == null) return;
      res = await ApiService.instance.uploadAvatar(file.path);
    }
    if (res.ok) await _load(force: true);
    messenger.showSnackBar(SnackBar(content: Text(res.message)));
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final avatar = ListenableBuilder(
      listenable:
          Listenable.merge([_photo, AppSettingsController.instance]),
      builder: (context, _) {
        final name = AppSettingsController.instance.userName;
        final bytes = _photo.value;
        return CircleAvatar(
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
        );
      },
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
