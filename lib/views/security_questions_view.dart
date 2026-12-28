import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/app_content.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';

/// Três perguntas que o apoio usa para confirmar quem és antes de mexer na conta.
class SecurityQuestionsView extends StatefulWidget {
  const SecurityQuestionsView({super.key});

  @override
  State<SecurityQuestionsView> createState() => _SecurityQuestionsViewState();
}

class _SecurityQuestionsViewState extends State<SecurityQuestionsView> {
  final _form = GlobalKey<FormState>();
  final _answers = List.generate(3, (_) => TextEditingController());
  final _password = TextEditingController();
  final List<int?> _selected = [null, null, null];
  bool _loading = true;
  bool _configured = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (AppContent.instance.questions.isEmpty) {
      await AppContent.instance.refresh();
    }
    final current = await ApiService.instance.getJson('/api/account/questions');
    if (!mounted) return;
    setState(() {
      _loading = false;
      _configured = current?['configured'] == true;
      final chosen = current?['selected'];
      if (chosen is List && chosen.length == 3) {
        for (var i = 0; i < 3; i++) {
          _selected[i] = chosen[i] as int;
        }
      }
    });
  }

  @override
  void dispose() {
    for (final c in _answers) {
      c.dispose();
    }
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final res = await ApiService.instance.saveQuestions(_password.text, [
      for (var i = 0; i < 3; i++)
        {'question': _selected[i], 'answer': _answers[i].text.trim()},
    ]);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (res.ok) _configured = true;
    });
    if (res.ok) {
      _password.clear();
      for (final c in _answers) {
        c.clear();
      }
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(res.message)));
  }

  @override
  Widget build(BuildContext context) {
    final questions = AppContent.instance.questions;
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Perguntas de segurança',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : questions.isEmpty
                  ? const Center(
                      child: Text('Sem ligação ao servidor. Tenta mais tarde.'),
                    )
                  : Form(
                      key: _form,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _configured
                                  ? 'Já tens perguntas guardadas. Preenche tudo para as substituir.'
                                  : 'Se precisares de ajuda com a conta, o apoio vai fazer-te estas perguntas.',
                            ),
                            for (var i = 0; i < 3; i++) ...[
                              const SizedBox(height: AppSpacing.lg),
                              DropdownButtonFormField<int>(
                                initialValue: _selected[i],
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: 'Pergunta ${i + 1}',
                                ),
                                items: [
                                  for (final q in questions)
                                    DropdownMenuItem(
                                      value: q['id'] as int,
                                      child: Text(
                                        '${q['text']}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _selected[i] = v),
                                validator: (v) => v == null
                                    ? 'Escolhe uma pergunta'
                                    : _selected.where((s) => s == v).length > 1
                                    ? 'Escolhe perguntas diferentes'
                                    : null,
                              ),
                              TextFormField(
                                controller: _answers[i],
                                decoration: const InputDecoration(
                                  labelText: 'Resposta',
                                ),
                                validator: (v) => (v?.trim().length ?? 0) < 2
                                    ? 'Escreve a resposta'
                                    : null,
                              ),
                            ],
                            const SizedBox(height: AppSpacing.lg),
                            TextFormField(
                              controller: _password,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Palavra-passe atual',
                              ),
                              validator: (v) =>
                                  (v ?? '').isEmpty ? 'Obrigatório' : null,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            GradientButton(
                              label: _saving
                                  ? 'A guardar…'
                                  : 'Guardar perguntas',
                              icon: Icons.shield_outlined,
                              onPressed: _saving ? () {} : _save,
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
