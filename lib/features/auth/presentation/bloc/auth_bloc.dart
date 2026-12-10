import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

part 'auth_event.dart';
part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _repository;
  late final StreamSubscription<SessionChange> _session;

  AuthBloc(this._repository) : super(const AuthInitial()) {
    on<AuthStarted>(_onStarted);
    on<AuthSignInRequested>(_onSignIn);
    on<AuthSignOutRequested>(_onSignOut);
    on<AuthSignUpRequested>(_onSignUp);
    on<AuthResetRequested>(_onResetRequest);
    on<AuthPasswordChangeRequested>(_onChangePassword);
    on<_SessionChanged>(_onSessionChanged);
    _session = _repository.sessionChanges.listen(
      (event) => add(_SessionChanged(event)),
      onError: (Object _) {},
    );
  }

  Future<void> _onSessionChanged(
      _SessionChanged event, Emitter<AuthState> emit) async {
    switch (event.change) {
      case SessionChange.passwordRecovery:
        emit(const AuthPasswordRecovery());
      case SessionChange.signedOut:
        if (state is! AuthLoading) emit(const AuthUnauthenticated());
      case SessionChange.signedIn:
        if (state is AuthUnauthenticated || state is AuthFailure) {
          await _onStarted(const AuthStarted(), emit);
        }
    }
  }

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    if (state is AuthPasswordRecovery) return;
    emit(const AuthLoading());
    final result = await _repository.restoreSession();
    if (state is! AuthLoading) return;
    result.fold(
      (failure) => emit(AuthFailure(failure.message)),
      (user) => emit(
          user == null ? const AuthUnauthenticated() : Authenticated(user)),
    );
  }

  Future<void> _onSignIn(
      AuthSignInRequested event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    final result = await _repository.signIn(
        username: event.username, password: event.password);
    if (state is! AuthLoading) return;
    result.fold(
      (failure) => emit(AuthUnauthenticated(message: failure.message)),
      (user) => emit(Authenticated(user)),
    );
  }

  Future<void> _onSignUp(
      AuthSignUpRequested event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    final result = await _repository.signUp(
        email: event.email, password: event.password, name: event.name);
    if (state is! AuthLoading) return;
    result.fold(
      (failure) => emit(AuthUnauthenticated(message: failure.message)),
      (user) => emit(user == null
          ? const AuthUnauthenticated(
              message: 'Buka email konfirmasi untuk melanjutkan.',
              isNotice: true)
          : Authenticated(user)),
    );
  }

  Future<void> _onResetRequest(
      AuthResetRequested event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    final result = await _repository.requestPasswordReset(event.email);
    if (state is! AuthLoading) return;
    result.fold(
      (failure) => emit(AuthUnauthenticated(message: failure.message)),
      (_) => emit(const AuthUnauthenticated(
        message: 'Jika email terdaftar, tautan pemulihan akan dikirim.',
        isNotice: true,
      )),
    );
  }

  Future<void> _onChangePassword(
      AuthPasswordChangeRequested event, Emitter<AuthState> emit) async {
    if (state is! AuthPasswordRecovery) return;
    emit(const AuthPasswordRecovery(isWorking: true));
    final result = await _repository.changePassword(event.password);
    if (state is! AuthPasswordRecovery) return;
    result.fold(
      (failure) => emit(AuthPasswordRecovery(message: failure.message)),
      (user) => emit(
          user == null ? const AuthUnauthenticated() : Authenticated(user)),
    );
  }

  Future<void> _onSignOut(
      AuthSignOutRequested event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      await _repository.signOut();
      emit(const AuthUnauthenticated());
    } catch (_) {
      emit(const AuthFailure('Tidak dapat keluar. Coba lagi.'));
    }
  }

  @override
  Future<void> close() async {
    await _session.cancel();
    return super.close();
  }
}
