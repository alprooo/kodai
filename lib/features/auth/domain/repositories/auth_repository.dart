import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failure.dart';
import '../entities/app_user.dart';

enum SessionChange { signedIn, signedOut, passwordRecovery }

abstract class AuthRepository {
  Stream<SessionChange> get sessionChanges;

  Future<Either<Failure, AppUser?>> restoreSession();
  Future<Either<Failure, AppUser>> signIn({
    required String username,
    required String password,
  });
  Future<Either<Failure, AppUser?>> signUp({
    required String email,
    required String password,
    required String name,
  });
  Future<Either<Failure, void>> requestPasswordReset(String email);
  Future<Either<Failure, AppUser?>> changePassword(String password);
  Future<void> signOut();
}
