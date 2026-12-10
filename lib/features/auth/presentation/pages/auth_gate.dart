import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/widgets/gate_navigator.dart';
import '../../../store/presentation/store_gate.dart';
import '../bloc/auth_bloc.dart';
import 'login_page.dart';

class AuthGate extends StatelessWidget {
  final Widget child;
  final VoidCallback resetNavigation;

  const AuthGate(
      {super.key, required this.child, required this.resetNavigation});

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthBloc, AuthState>(
        listenWhen: (before, after) =>
            before is Authenticated && after is! Authenticated,
        listener: (_, __) => resetNavigation(),
        builder: (context, state) {
          if (state is Authenticated) {
            return StoreGate(
              key: ValueKey(state.user.id),
              user: state.user,
              resetNavigation: resetNavigation,
              child: child,
            );
          }
          if (state is AuthLoading || state is AuthInitial) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          if (state is AuthFailure) {
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(state.message, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: () =>
                          context.read<AuthBloc>().add(const AuthStarted()),
                      child: const Text('Coba lagi'),
                    ),
                    TextButton(
                      onPressed: () => context
                          .read<AuthBloc>()
                          .add(const AuthSignOutRequested()),
                      child: const Text('Keluar'),
                    ),
                  ]),
                ),
              ),
            );
          }
          return GateNavigator(
              child: LoginPage(key: ValueKey(state is AuthPasswordRecovery)));
        },
      );
}
