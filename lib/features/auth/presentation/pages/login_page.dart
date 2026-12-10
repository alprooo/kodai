import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/auth_bloc.dart';

enum _Mode { signIn, signUp, reset }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _identity = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.signIn;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _identity.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit(bool recovery) {
    if (!_formKey.currentState!.validate()) return;
    final email = _identity.text.trim();
    final password = _password.text;
    final event = recovery
        ? AuthPasswordChangeRequested(password)
        : switch (_mode) {
            _Mode.signIn =>
              AuthSignInRequested(username: email, password: password),
            _Mode.signUp => AuthSignUpRequested(
                email: email, password: password, name: _name.text.trim()),
            _Mode.reset => AuthResetRequested(email),
          };
    context.read<AuthBloc>().add(event);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AuthBloc>().state;
    final recovery = state is AuthPasswordRecovery;
    final mode = _mode;
    final emailOnly = mode != _Mode.signIn;
    final title = recovery
        ? 'Kata sandi baru'
        : switch (mode) {
            _Mode.signIn => 'Masuk',
            _Mode.signUp => 'Daftar',
            _Mode.reset => 'Kirim tautan pemulihan',
          };
    final message = switch (state) {
      AuthUnauthenticated(:final message) => message,
      AuthPasswordRecovery(:final message) => message,
      _ => null,
    };
    final busy = state is AuthPasswordRecovery && state.isWorking;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Image.asset('logo-new.png', height: 88),
                    const SizedBox(height: 20),
                    const Text('Kodai',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 28, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 24),
                    if (!recovery && mode == _Mode.signUp) ...[
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        maxLength: 100,
                        decoration: const InputDecoration(labelText: 'Nama'),
                        validator: (value) => value!.trim().isEmpty
                            ? 'Masukkan nama Anda.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!recovery) ...[
                      TextFormField(
                        controller: _identity,
                        autocorrect: false,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                            labelText: emailOnly
                                ? 'Email'
                                : 'Email atau nama pengguna'),
                        validator: (value) {
                          final text = value!.trim();
                          if (emailOnly &&
                              !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                  .hasMatch(text)) {
                            return 'Masukkan email yang valid.';
                          }
                          return text.isEmpty
                              ? 'Masukkan email atau nama pengguna.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (recovery || mode != _Mode.reset)
                      TextFormField(
                        controller: _password,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText:
                              recovery ? 'Kata sandi baru' : 'Kata sandi',
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Tampilkan kata sandi'
                                : 'Sembunyikan kata sandi',
                            onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword),
                            icon: Icon(_obscurePassword
                                ? Icons.visibility
                                : Icons.visibility_off),
                          ),
                        ),
                        validator: (value) {
                          final minimum =
                              recovery || mode == _Mode.signUp ? 8 : 6;
                          return value!.length >= minimum
                              ? null
                              : 'Kata sandi minimal $minimum karakter.';
                        },
                        onFieldSubmitted: (_) {
                          if (!busy) _submit(recovery);
                        },
                      ),
                    if (message != null) ...[
                      const SizedBox(height: 12),
                      Text(message,
                          style: TextStyle(
                            color:
                                state is AuthUnauthenticated && state.isNotice
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).colorScheme.error,
                          )),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: busy ? null : () => _submit(recovery),
                      child: Text(recovery ? 'Simpan kata sandi' : title),
                    ),
                    if (!recovery && mode == _Mode.signIn) ...[
                      TextButton(
                          onPressed: () => setState(() => _mode = _Mode.signUp),
                          child: const Text('Daftar akun baru')),
                      TextButton(
                          onPressed: () => setState(() => _mode = _Mode.reset),
                          child: const Text('Lupa kata sandi?')),
                    ] else if (!recovery)
                      TextButton(
                          onPressed: () => setState(() => _mode = _Mode.signIn),
                          child: const Text('Kembali ke masuk')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
