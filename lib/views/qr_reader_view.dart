import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import 'video_downloader_view.dart';

/// Leitor de QR: pela câmara ou a partir de uma imagem. Tudo no aparelho.
class QrReaderView extends StatefulWidget {
  const QrReaderView({super.key});

  @override
  State<QrReaderView> createState() => _QrReaderViewState();
}

class _QrReaderViewState extends State<QrReaderView> {
  String? _result;
  bool _reading = false;

  void _notify(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
    );
  }

  Future<void> _scanCamera() async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _CameraScanView()),
    );
    if (value != null && mounted) setState(() => _result = value);
  }

  Future<void> _scanImage() async {
    if (_reading) return;
    setState(() => _reading = true);
    MobileScannerController? scanner;
    try {
      final image =
          await ImagePicker().pickImage(source: ImageSource.gallery);
      if (image == null) return;
      scanner = MobileScannerController(autoStart: false);
      final capture = await scanner.analyzeImage(
        image.path,
        formats: const [BarcodeFormat.qrCode],
      );
      final value = capture?.barcodes.firstOrNull?.rawValue;
      if (!mounted) return;
      if (value == null || value.isEmpty) {
        setState(() => _result = null);
        _notify('Não foi encontrado nenhum QR Code nesta imagem.');
      } else {
        setState(() => _result = value);
      }
    } catch (_) {
      if (mounted) _notify('Não foi possível ler esta imagem.');
    } finally {
      await scanner?.dispose();
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _result!));
    if (mounted) _notify('Conteúdo copiado.');
  }

  Future<void> _share() async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: _result!,
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Widget _source({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Material(
        color: AppColors.surfaceOf(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.borderOf(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.all(AppSpacing.md),
          leading: Icon(icon, color: AppColors.accentTextOf(context)),
          title: Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final scheme = result == null ? null : Uri.tryParse(result)?.scheme;
    final isLink = scheme == 'http' || scheme == 'https';

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Leitor de QR',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  Text(
                    'A leitura acontece no aparelho. Nada é enviado para o servidor.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppColors.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _source(
                    icon: Icons.camera_alt_outlined,
                    title: 'Ler pela câmara',
                    subtitle: 'Aponta para um código QR.',
                    onTap: _scanCamera,
                  ),
                  _source(
                    icon: Icons.image_outlined,
                    title: 'Ler de uma imagem',
                    subtitle: _reading
                        ? 'A ler...'
                        : 'Escolhe uma foto ou captura de ecrã da galeria.',
                    onTap: _scanImage,
                  ),
                  if (result != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceTintOf(context),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: SelectableText(
                        result,
                        style: TextStyle(color: AppColors.textOf(context)),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _copy,
                            icon: const Icon(Icons.copy_rounded),
                            label: const Text('Copiar'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _share,
                            icon: const Icon(Icons.share_outlined),
                            label: const Text('Partilhar'),
                          ),
                        ),
                      ],
                    ),
                    if (isLink) ...[
                      const SizedBox(height: AppSpacing.md),
                      GradientButton(
                        label: 'Descarregar deste link',
                        icon: Icons.download_rounded,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                VideoDownloaderView(initialUrl: result),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pré-visualização da câmara; fecha e devolve o primeiro QR lido.
class _CameraScanView extends StatefulWidget {
  const _CameraScanView();

  @override
  State<_CameraScanView> createState() => _CameraScanViewState();
}

class _CameraScanViewState extends State<_CameraScanView> {
  // Sem controlador próprio, o MobileScanner gere o ciclo de vida da câmara.
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    final value = capture.barcodes.firstOrNull?.rawValue;
    if (_done || value == null || value.isEmpty) return;
    _done = true;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Ler pela câmara',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: MobileScanner(
                onDetect: _onDetect,
                errorBuilder: (context, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text(
                      error.errorCode ==
                              MobileScannerErrorCode.permissionDenied
                          ? 'Sem acesso à câmara. Autoriza-o nas Definições do telemóvel.'
                          : 'Câmara indisponível neste aparelho.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
