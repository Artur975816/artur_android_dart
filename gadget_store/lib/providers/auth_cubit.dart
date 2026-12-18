import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'auth_manager.dart';
import '../services/api_client.dart';

sealed class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object> get props => [];
}

final class AuthInitial extends AuthState {}

final class AuthLoading extends AuthState {}

final class AuthSuccess extends AuthState {
  final String username, email;
  const AuthSuccess(this.username, this.email);
  @override
  List<Object> get props => [username, email];
}

final class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
  @override
  List<Object> get props => [message];
}

class AuthCubit extends Cubit<AuthState> {
  final AuthManager auth;
  AuthCubit(this.auth)
    : super(
        auth.user == null
            ? AuthInitial()
            : AuthSuccess(auth.user!.username, auth.user!.email),
      );
  Future<void> login(String email, String password) async {
    if (state is AuthLoading) return;
    emit(AuthLoading());
    try {
      await auth.login(email.trim(), password);
      emit(AuthSuccess(auth.user!.username, auth.user!.email));
    } on ApiException catch (e) {
      emit(AuthError(e.message));
    } catch (_) {
      emit(const AuthError('Could not log in. Please try again.'));
    }
  }

  Future<void> logout() async {
    await auth.logout();
    emit(AuthInitial());
  }

  void sessionExpired() => emit(AuthInitial());
}
