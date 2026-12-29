import 'package:equatable/equatable.dart';
import '../../../core/entities/app_user.dart';

abstract class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

class AuthLoading extends AuthState {}

class AuthUnauthenticated extends AuthState {
  final List<AppUser> availableUsers;
  final String? errorMessage;

  const AuthUnauthenticated({
    required this.availableUsers,
    this.errorMessage,
  });

  @override
  List<Object?> get props => [availableUsers, errorMessage];
}

class AuthAuthenticated extends AuthState {
  final AppUser activeUser;
  final List<AppUser> allUsers;
  final String? feedbackMessage;
  final bool isErrorFeedback;

  const AuthAuthenticated({
    required this.activeUser,
    this.allUsers = const [],
    this.feedbackMessage,
    this.isErrorFeedback = false,
  });

  @override
  List<Object?> get props => [
        activeUser,
        allUsers,
        feedbackMessage,
        isErrorFeedback,
      ];
}