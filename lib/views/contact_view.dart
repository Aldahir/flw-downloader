import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import '../widgets/segmented_tabs.dart';

/// Contact, Complaint & Refund Request view recreated from web/js/pages/contact.js.
class ContactView extends StatefulWidget {
  const ContactView({
    super.key,
    this.initialKind = 0,
    this.initialSubject = '',
    this.initialMessage = '',
  });

  final int initialKind;
  final String initialSubject;
  final String initialMessage;

  @override
  State<ContactView> createState() => _ContactViewState();
}

class _ContactViewState extends State<ContactView> {
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();

  int _kindIndex = 0; // 0: contact, 1: complaint, 2: refund, 3: report
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _kindIndex = widget.initialKind;
    _subjectController.text = widget.initialSubject;
    _messageController.text = widget.initialMessage;
    final c = AppSettingsController.instance;
    if (c.isLoggedIn) {
      _nameController.text = c.userName;
      _emailController.text = c.userEmail;
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    final kinds = ['contact', 'complaint', 'refund', 'report'];
    final res = await ApiService.instance.sendContact(
      kind: kinds[_kindIndex],
      name: _nameController.text.trim(),
      email: _emailController.text.trim(),
      subject: _subjectController.text.trim(),
      message: _messageController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (res.id != null) {
      _subjectController.clear();
      _messageController.clear();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          res.id != null
              ? 'Mensagem enviada! Protocolo: ${res.id}'
              : 'Não foi enviada: ${res.error}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Fala connosco',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedPillTabs(
                        labels: const ['Contacto', 'Reclamação', 'Devolução', 'Denúncia'],
                        selectedIndex: _kindIndex,
                        onChanged: (i) => setState(() => _kindIndex = i),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextFormField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: 'Nome',
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Obrigatório' : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Email',
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        validator: (v) =>
                            (v == null || !v.contains('@')) ? 'Email inválido' : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _subjectController,
                        decoration: InputDecoration(
                          labelText: 'Assunto',
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Obrigatório' : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _messageController,
                        maxLines: 5,
                        decoration: InputDecoration(
                          labelText: 'Mensagem',
                          filled: true,
                          fillColor: AppColors.surfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().length < 10)
                            ? 'Mínimo 10 caracteres'
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      GradientButton(
                        label: _sending ? 'A enviar...' : 'Enviar',
                        icon: Icons.send_rounded,
                        onPressed: _sending ? null : _submit,
                      ),
                    ],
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
