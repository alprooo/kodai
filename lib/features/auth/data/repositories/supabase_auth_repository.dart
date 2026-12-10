import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/error/failure.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient _client;

  SupabaseAuthRepository(this._client);

  String get _redirectUrl =>
      kIsWeb ? Uri.base.origin : 'io.kodai.app://auth-callback';

  @override
  Stream<SessionChange> get sessionChanges => _client.auth.onAuthStateChange
      .map((state) => switch (state.event) {
            AuthChangeEvent.signedIn => SessionChange.signedIn,
            AuthChangeEvent.signedOut => SessionChange.signedOut,
            AuthChangeEvent.passwordRecovery => SessionChange.passwordRecovery,
            _ => null,
          })
      .where((event) => event != null)
      .cast<SessionChange>();

  @override
  Future<Either<Failure, AppUser?>> restoreSession() async {
    final user = _client.auth.currentUser;
    if (user == null) return const Right(null);
    return _loadProfile(user);
  }

  @override
  Future<Either<Failure, AppUser>> signIn({
    required String username,
    required String password,
  }) async {
    try {
      final identifier = username.trim();
      final AuthResponse response;
      if (identifier.contains('@')) {
        response = await _client.auth.signInWithPassword(
          email: identifier,
          password: password,
        );
      } else {
        final result = await _client.functions.invoke('login-with-username',
            body: {'username': identifier, 'password': password});
        final data = result.data as Map<String, dynamic>;
        response = await _client.auth.setSession(
          data['refresh_token'] as String,
          accessToken: data['access_token'] as String,
        );
      }
      final user = response.user;
      if (user == null) return const Left(RemoteFailure('Gagal masuk.'));
      return _loadProfile(user);
    } on AuthException catch (error) {
      return Left(RemoteFailure(error.message));
    } catch (_) {
      return const Left(
          RemoteFailure('Nama pengguna atau kata sandi tidak valid.'));
    }
  }

  @override
  Future<Either<Failure, AppUser?>> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': name.trim()},
        emailRedirectTo: _redirectUrl,
      );
      final user = response.user;
      if (response.session == null || user == null) return const Right(null);
      return _loadProfile(user);
    } on AuthException catch (error) {
      return Left(RemoteFailure(error.message));
    } catch (_) {
      return const Left(RemoteFailure('Pendaftaran gagal. Coba lagi.'));
    }
  }

  @override
  Future<Either<Failure, void>> requestPasswordReset(String email) async {
    try {
      await _client.auth
          .resetPasswordForEmail(email.trim(), redirectTo: _redirectUrl);
      return const Right(null);
    } on AuthException catch (error) {
      return Left(RemoteFailure(error.message));
    } catch (_) {
      return const Left(
          RemoteFailure('Tidak dapat mengirim tautan pemulihan.'));
    }
  }

  @override
  Future<Either<Failure, AppUser?>> changePassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
      return restoreSession();
    } on AuthException catch (error) {
      return Left(RemoteFailure(error.message));
    } catch (_) {
      return const Left(
          RemoteFailure('Tidak dapat menyimpan kata sandi baru.'));
    }
  }

  Future<Either<Failure, AppUser>> _loadProfile(User user) async {
    try {
      final data = await _client
          .from('profiles')
          .select('display_name')
          .eq('id', user.id)
          .single();
      final name = (data['display_name'] as String?)?.trim();
      return Right(AppUser(
        id: user.id,
        email: user.email ?? '',
        displayName:
            name != null && name.isNotEmpty ? name : (user.email ?? 'Pengguna'),
        role: AppRole.staff,
      ));
    } catch (_) {
      return const Left(RemoteFailure('Gagal memuat profil Anda. Coba lagi.'));
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}
