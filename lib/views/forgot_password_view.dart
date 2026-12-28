import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';

/// Reposição da palavra-passe: pedir o código por email e definir a nova.
class ForgotPasswordView extends StatefulWidget {
  const ForgotPasswordView({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<ForgotPasswordView> createState() => _ForgotPasswordViewState();
}

enum _Step { email, code, password, done }

class _ForgotPasswordViewState extends State<ForgotPasswordView> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  _Step _step = _Step.email;
  bool _busy = false;
  bool _obscure = true;
  bool _emailConfigured = true;
  String? _error;
  String? _info;
  String? _token;
  bool _smsAvailable = false;
  bool _sms = false;

  @override
  void initState() {
    super.initState();
    ApiService.instance.recoverySmsAvailable().then((value) {
      if (mounted) setState(() => _smsAvailable = value);
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_busy || !(_form.currentState?.validate() ?? true)) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final res = await ApiService.instance.forgotPassword(_email.text, sms: _sms);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res.ok) {
        _step = _Step.code;
        _code.clear();
        _info = res.message;
        _emailConfigured = res.emailConfigured;
      } else {
        _error = res.message;
      }
    });
  }

  Future<void> _verify() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final res =
        await ApiService.instance.verifyResetCode(_email.text, _code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _token = res.token;
      if (res.token != null) {
        _step = _Step.password;
      } else {
        _error = res.message;
      }
    });
  }

  Future<void> _reset() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ApiService.instance.resetPassword(
      token: _token!,
      password: _password.text,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res.ok) {
        _step = _Step.done;
        _info = res.message;
      } else {
        _error = res.message;
      }
    });
  }

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: suffix,
      counterText: '',
      filled: true,
      fillColor: AppColors.surfaceOf(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: AppColors.borderOf(context)),
      ),
    );
  }

  Widget _text(String value, {Color? color}) => Text(
        value,
        style: TextStyle(
          fontSize: 13,
          height: 1.45,
          color: color ?? AppColors.mutedOf(context),
        ),
      );

  List<Widget> _fields() {
    const gap = SizedBox(height: AppSpacing.md);
    switch (_step) {
      case _Step.email:
        return [
          _text('Escreve o email da tua conta. Enviamos um código de 6 '
              'algarismos para definires uma nova palavra-passe.'),
          gap,
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: _decoration('Email', Icons.mail_outline),
            validator: (v) =>
                v == null || !v.contains('@') ? 'Email inválido' : null,
            onFieldSubmitted: (_) => _requestCode(),
          ),
          if (_smsAvailable) ...[
            gap,
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Por email')),
                ButtonSegment(value: true, label: Text('Por SMS')),
              ],
              selected: {_sms},
              onSelectionChanged: (value) =>
                  setState(() => _sms = value.first),
            ),
          ],
        ];
      case _Step.code:
        return [
          _text(_info ?? ''),
          if (!_emailConfigured && !_sms) ...[
            gap,
            _text(
              'O servidor ainda não envia email. O código fica no ficheiro '
              'flw-py/logs/emails.log do computador que corre a API.',
              color: AppColors.textOf(context),
            ),
          ],
          gap,
          TextFormField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: _decoration('Código', Icons.pin_outlined),
            validator: (v) =>
                v?.length == 6 ? null : 'O código tem 6 algarismos',
            onFieldSubmitted: (_) => _verify(),
          ),
        ];
      case _Step.password:
        return [
          _text('Código confirmado. Define a nova palavra-passe.'),
          gap,
          TextFormField(
            controller: _password,
            obscureText: _obscure,
            decoration: _decoration(
              'Nova palavra-passe',
              Icons.lock_outline,
              suffix: IconButton(
                tooltip: _obscure ? 'Mostrar' : 'Ocultar',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
              ),
            ),
            validator: (v) =>
                (v?.length ?? 0) < 8 ? 'Mínimo 8 caracteres' : null,
          ),
          gap,
          TextFormField(
            controller: _confirm,
            obscureText: _obscure,
            decoration:
                _decoration('Repetir palavra-passe', Icons.lock_outline),
            validator: (v) => v == _password.text
                ? null
                : 'As palavras-passe não coincidem',
            onFieldSubmitted: (_) => _reset(),
          ),
        ];
      case _Step.done:
        return [
          Icon(Icons.check_circle_outline,
              size: 56, color: AppColors.accentTextOf(context)),
          gap,
          Center(child: _text(_info ?? '', color: AppColors.textOf(context))),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Repor palavra-passe',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ..._fields(),
                      if (_error != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        _text(_error!,
                            color: Theme.of(context).colorScheme.error),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      GradientButton(
                        label: _busy
                            ? 'Aguarda...'
                            : switch (_step) {
                                _Step.email => 'Enviar código',
                                _Step.code => 'Confirmar código',
                                _Step.password => 'Definir nova palavra-passe',
                                _Step.done => 'Voltar ao início de sessão',
                              },
                        onPressed: _busy
                            ? null
                            : switch (_step) {
                                _Step.email => _requestCode,
                                _Step.code => _verify,
                                _Step.password => _reset,
                                _Step.done => () =>
                                    Navigator.of(context).maybePop(),
                              },
                      ),
                      if (_step == _Step.code || _step == _Step.password) ...[
                        TextButton(
                          onPressed: _busy ? null : _requestCode,
                          child: const Text('Reenviar código'),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _step = _Step.email;
                                    _error = null;
                                  }),
                          child: const Text('Usar outro email'),
                        ),
                      ],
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
