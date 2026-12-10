part of 'auth_bloc.dart';

sealed class AuthEvent extends Equatable {
  const AuthEvent();
  @override
  List<Object> get props => [];
}

class AuthStarted extends AuthEvent {
  const AuthStarted();
}

class AuthSignInRequested extends AuthEvent {
  final String username;
  final String password;
  const AuthSignInRequested({required this.username, required this.password});
  @override
  List<Object> get props => [username, password];
}

class AuthSignOutRequested extends AuthEvent {
  const AuthSignOutRequested();
}

class AuthSignUpRequested extends AuthEvent {
  final String email;
  final String password;
  final String name;
  const AuthSignUpRequested(
      {required this.email, required this.password, required this.name});
}

class AuthResetRequested extends AuthEvent {
  final String email;
  const AuthResetRequested(this.email);
}

class AuthPasswordChangeRequested extends AuthEvent {
  final String password;
  const AuthPasswordChangeRequested(this.password);
}

class _SessionChanged extends AuthEvent {
  final SessionChange change;
  const _SessionChanged(this.change);
}
