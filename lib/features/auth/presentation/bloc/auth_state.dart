part of 'auth_bloc.dart';

sealed class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

class AuthInitial extends AuthState {
  const AuthInitial();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class Authenticated extends AuthState {
  final AppUser user;
  const Authenticated(this.user);
  @override
  List<Object> get props => [user];
}

class AuthUnauthenticated extends AuthState {
  final String? message;
  final bool isNotice;
  const AuthUnauthenticated({this.message, this.isNotice = false});
  @override
  List<Object?> get props => [message, isNotice];
}

class AuthFailure extends AuthState {
  final String message;
  const AuthFailure(this.message);
  @override
  List<Object> get props => [message];
}

class AuthPasswordRecovery extends AuthState {
  final String? message;
  final bool isWorking;
  const AuthPasswordRecovery({this.message, this.isWorking = false});
  @override
  List<Object?> get props => [message, isWorking];
}
