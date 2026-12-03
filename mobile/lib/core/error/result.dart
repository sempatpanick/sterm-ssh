import 'package:sterm_mobile/core/error/app_failure.dart';

/// Pure Dart Result union returned by every domain repository and use case.
sealed class Result<T> {
  const Result();

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Failure<T>;

  T? get valueOrNull => switch (this) {
    Success<T>(:final value) => value,
    Failure<T>() => null,
  };

  AppFailure? get failureOrNull => switch (this) {
    Success<T>() => null,
    Failure<T>(:final failure) => failure,
  };

  R when<R>({
    required R Function(T value) success,
    required R Function(AppFailure failure) failure,
  }) => switch (this) {
    Success<T>(:final value) => success(value),
    Failure<T>(failure: final err) => failure(err),
  };

  Result<U> map<U>(U Function(T value) transform) => switch (this) {
    Success<T>(:final value) => Success<U>(transform(value)),
    Failure<T>(:final failure) => Failure<U>(failure),
  };
}

final class Success<T> extends Result<T> {
  const Success(this.value);

  final T value;
}

final class Failure<T> extends Result<T> {
  const Failure(this.failure);

  final AppFailure failure;
}
