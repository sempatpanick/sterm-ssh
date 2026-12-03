// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'types.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$SshSessionEventDto {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SshSessionEventDto()';
}


}

/// @nodoc
class $SshSessionEventDtoCopyWith<$Res>  {
$SshSessionEventDtoCopyWith(SshSessionEventDto _, $Res Function(SshSessionEventDto) __);
}


/// Adds pattern-matching-related methods to [SshSessionEventDto].
extension SshSessionEventDtoPatterns on SshSessionEventDto {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SshSessionEventDto_StageChanged value)?  stageChanged,TResult Function( SshSessionEventDto_HostKeyPrompt value)?  hostKeyPrompt,TResult Function( SshSessionEventDto_KbiPrompt value)?  kbiPrompt,TResult Function( SshSessionEventDto_Connected value)?  connected,TResult Function( SshSessionEventDto_Output value)?  output,TResult Function( SshSessionEventDto_Closed value)?  closed,TResult Function( SshSessionEventDto_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SshSessionEventDto_StageChanged() when stageChanged != null:
return stageChanged(_that);case SshSessionEventDto_HostKeyPrompt() when hostKeyPrompt != null:
return hostKeyPrompt(_that);case SshSessionEventDto_KbiPrompt() when kbiPrompt != null:
return kbiPrompt(_that);case SshSessionEventDto_Connected() when connected != null:
return connected(_that);case SshSessionEventDto_Output() when output != null:
return output(_that);case SshSessionEventDto_Closed() when closed != null:
return closed(_that);case SshSessionEventDto_Failed() when failed != null:
return failed(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SshSessionEventDto_StageChanged value)  stageChanged,required TResult Function( SshSessionEventDto_HostKeyPrompt value)  hostKeyPrompt,required TResult Function( SshSessionEventDto_KbiPrompt value)  kbiPrompt,required TResult Function( SshSessionEventDto_Connected value)  connected,required TResult Function( SshSessionEventDto_Output value)  output,required TResult Function( SshSessionEventDto_Closed value)  closed,required TResult Function( SshSessionEventDto_Failed value)  failed,}){
final _that = this;
switch (_that) {
case SshSessionEventDto_StageChanged():
return stageChanged(_that);case SshSessionEventDto_HostKeyPrompt():
return hostKeyPrompt(_that);case SshSessionEventDto_KbiPrompt():
return kbiPrompt(_that);case SshSessionEventDto_Connected():
return connected(_that);case SshSessionEventDto_Output():
return output(_that);case SshSessionEventDto_Closed():
return closed(_that);case SshSessionEventDto_Failed():
return failed(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SshSessionEventDto_StageChanged value)?  stageChanged,TResult? Function( SshSessionEventDto_HostKeyPrompt value)?  hostKeyPrompt,TResult? Function( SshSessionEventDto_KbiPrompt value)?  kbiPrompt,TResult? Function( SshSessionEventDto_Connected value)?  connected,TResult? Function( SshSessionEventDto_Output value)?  output,TResult? Function( SshSessionEventDto_Closed value)?  closed,TResult? Function( SshSessionEventDto_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case SshSessionEventDto_StageChanged() when stageChanged != null:
return stageChanged(_that);case SshSessionEventDto_HostKeyPrompt() when hostKeyPrompt != null:
return hostKeyPrompt(_that);case SshSessionEventDto_KbiPrompt() when kbiPrompt != null:
return kbiPrompt(_that);case SshSessionEventDto_Connected() when connected != null:
return connected(_that);case SshSessionEventDto_Output() when output != null:
return output(_that);case SshSessionEventDto_Closed() when closed != null:
return closed(_that);case SshSessionEventDto_Failed() when failed != null:
return failed(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String endpoint,  String stage)?  stageChanged,TResult Function( HostKeyChallengeDto challenge)?  hostKeyPrompt,TResult Function( KbiChallengeDto challenge)?  kbiPrompt,TResult Function( String sessionId,  String hostId,  String label,  String hostname,  int port,  String username)?  connected,TResult Function( Uint8List data)?  output,TResult Function( String reason)?  closed,TResult Function( String stage,  String endpoint,  String message,  String redactedReport,  bool isAuthError)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SshSessionEventDto_StageChanged() when stageChanged != null:
return stageChanged(_that.endpoint,_that.stage);case SshSessionEventDto_HostKeyPrompt() when hostKeyPrompt != null:
return hostKeyPrompt(_that.challenge);case SshSessionEventDto_KbiPrompt() when kbiPrompt != null:
return kbiPrompt(_that.challenge);case SshSessionEventDto_Connected() when connected != null:
return connected(_that.sessionId,_that.hostId,_that.label,_that.hostname,_that.port,_that.username);case SshSessionEventDto_Output() when output != null:
return output(_that.data);case SshSessionEventDto_Closed() when closed != null:
return closed(_that.reason);case SshSessionEventDto_Failed() when failed != null:
return failed(_that.stage,_that.endpoint,_that.message,_that.redactedReport,_that.isAuthError);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String endpoint,  String stage)  stageChanged,required TResult Function( HostKeyChallengeDto challenge)  hostKeyPrompt,required TResult Function( KbiChallengeDto challenge)  kbiPrompt,required TResult Function( String sessionId,  String hostId,  String label,  String hostname,  int port,  String username)  connected,required TResult Function( Uint8List data)  output,required TResult Function( String reason)  closed,required TResult Function( String stage,  String endpoint,  String message,  String redactedReport,  bool isAuthError)  failed,}) {final _that = this;
switch (_that) {
case SshSessionEventDto_StageChanged():
return stageChanged(_that.endpoint,_that.stage);case SshSessionEventDto_HostKeyPrompt():
return hostKeyPrompt(_that.challenge);case SshSessionEventDto_KbiPrompt():
return kbiPrompt(_that.challenge);case SshSessionEventDto_Connected():
return connected(_that.sessionId,_that.hostId,_that.label,_that.hostname,_that.port,_that.username);case SshSessionEventDto_Output():
return output(_that.data);case SshSessionEventDto_Closed():
return closed(_that.reason);case SshSessionEventDto_Failed():
return failed(_that.stage,_that.endpoint,_that.message,_that.redactedReport,_that.isAuthError);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String endpoint,  String stage)?  stageChanged,TResult? Function( HostKeyChallengeDto challenge)?  hostKeyPrompt,TResult? Function( KbiChallengeDto challenge)?  kbiPrompt,TResult? Function( String sessionId,  String hostId,  String label,  String hostname,  int port,  String username)?  connected,TResult? Function( Uint8List data)?  output,TResult? Function( String reason)?  closed,TResult? Function( String stage,  String endpoint,  String message,  String redactedReport,  bool isAuthError)?  failed,}) {final _that = this;
switch (_that) {
case SshSessionEventDto_StageChanged() when stageChanged != null:
return stageChanged(_that.endpoint,_that.stage);case SshSessionEventDto_HostKeyPrompt() when hostKeyPrompt != null:
return hostKeyPrompt(_that.challenge);case SshSessionEventDto_KbiPrompt() when kbiPrompt != null:
return kbiPrompt(_that.challenge);case SshSessionEventDto_Connected() when connected != null:
return connected(_that.sessionId,_that.hostId,_that.label,_that.hostname,_that.port,_that.username);case SshSessionEventDto_Output() when output != null:
return output(_that.data);case SshSessionEventDto_Closed() when closed != null:
return closed(_that.reason);case SshSessionEventDto_Failed() when failed != null:
return failed(_that.stage,_that.endpoint,_that.message,_that.redactedReport,_that.isAuthError);case _:
  return null;

}
}

}

/// @nodoc


class SshSessionEventDto_StageChanged extends SshSessionEventDto {
  const SshSessionEventDto_StageChanged({required this.endpoint, required this.stage}): super._();
  

 final  String endpoint;
 final  String stage;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshSessionEventDto_StageChangedCopyWith<SshSessionEventDto_StageChanged> get copyWith => _$SshSessionEventDto_StageChangedCopyWithImpl<SshSessionEventDto_StageChanged>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto_StageChanged&&(identical(other.endpoint, endpoint) || other.endpoint == endpoint)&&(identical(other.stage, stage) || other.stage == stage));
}


@override
int get hashCode => Object.hash(runtimeType,endpoint,stage);

@override
String toString() {
  return 'SshSessionEventDto.stageChanged(endpoint: $endpoint, stage: $stage)';
}


}

/// @nodoc
abstract mixin class $SshSessionEventDto_StageChangedCopyWith<$Res> implements $SshSessionEventDtoCopyWith<$Res> {
  factory $SshSessionEventDto_StageChangedCopyWith(SshSessionEventDto_StageChanged value, $Res Function(SshSessionEventDto_StageChanged) _then) = _$SshSessionEventDto_StageChangedCopyWithImpl;
@useResult
$Res call({
 String endpoint, String stage
});




}
/// @nodoc
class _$SshSessionEventDto_StageChangedCopyWithImpl<$Res>
    implements $SshSessionEventDto_StageChangedCopyWith<$Res> {
  _$SshSessionEventDto_StageChangedCopyWithImpl(this._self, this._then);

  final SshSessionEventDto_StageChanged _self;
  final $Res Function(SshSessionEventDto_StageChanged) _then;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? endpoint = null,Object? stage = null,}) {
  return _then(SshSessionEventDto_StageChanged(
endpoint: null == endpoint ? _self.endpoint : endpoint // ignore: cast_nullable_to_non_nullable
as String,stage: null == stage ? _self.stage : stage // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SshSessionEventDto_HostKeyPrompt extends SshSessionEventDto {
  const SshSessionEventDto_HostKeyPrompt({required this.challenge}): super._();
  

 final  HostKeyChallengeDto challenge;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshSessionEventDto_HostKeyPromptCopyWith<SshSessionEventDto_HostKeyPrompt> get copyWith => _$SshSessionEventDto_HostKeyPromptCopyWithImpl<SshSessionEventDto_HostKeyPrompt>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto_HostKeyPrompt&&(identical(other.challenge, challenge) || other.challenge == challenge));
}


@override
int get hashCode => Object.hash(runtimeType,challenge);

@override
String toString() {
  return 'SshSessionEventDto.hostKeyPrompt(challenge: $challenge)';
}


}

/// @nodoc
abstract mixin class $SshSessionEventDto_HostKeyPromptCopyWith<$Res> implements $SshSessionEventDtoCopyWith<$Res> {
  factory $SshSessionEventDto_HostKeyPromptCopyWith(SshSessionEventDto_HostKeyPrompt value, $Res Function(SshSessionEventDto_HostKeyPrompt) _then) = _$SshSessionEventDto_HostKeyPromptCopyWithImpl;
@useResult
$Res call({
 HostKeyChallengeDto challenge
});




}
/// @nodoc
class _$SshSessionEventDto_HostKeyPromptCopyWithImpl<$Res>
    implements $SshSessionEventDto_HostKeyPromptCopyWith<$Res> {
  _$SshSessionEventDto_HostKeyPromptCopyWithImpl(this._self, this._then);

  final SshSessionEventDto_HostKeyPrompt _self;
  final $Res Function(SshSessionEventDto_HostKeyPrompt) _then;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? challenge = null,}) {
  return _then(SshSessionEventDto_HostKeyPrompt(
challenge: null == challenge ? _self.challenge : challenge // ignore: cast_nullable_to_non_nullable
as HostKeyChallengeDto,
  ));
}


}

/// @nodoc


class SshSessionEventDto_KbiPrompt extends SshSessionEventDto {
  const SshSessionEventDto_KbiPrompt({required this.challenge}): super._();
  

 final  KbiChallengeDto challenge;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshSessionEventDto_KbiPromptCopyWith<SshSessionEventDto_KbiPrompt> get copyWith => _$SshSessionEventDto_KbiPromptCopyWithImpl<SshSessionEventDto_KbiPrompt>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto_KbiPrompt&&(identical(other.challenge, challenge) || other.challenge == challenge));
}


@override
int get hashCode => Object.hash(runtimeType,challenge);

@override
String toString() {
  return 'SshSessionEventDto.kbiPrompt(challenge: $challenge)';
}


}

/// @nodoc
abstract mixin class $SshSessionEventDto_KbiPromptCopyWith<$Res> implements $SshSessionEventDtoCopyWith<$Res> {
  factory $SshSessionEventDto_KbiPromptCopyWith(SshSessionEventDto_KbiPrompt value, $Res Function(SshSessionEventDto_KbiPrompt) _then) = _$SshSessionEventDto_KbiPromptCopyWithImpl;
@useResult
$Res call({
 KbiChallengeDto challenge
});




}
/// @nodoc
class _$SshSessionEventDto_KbiPromptCopyWithImpl<$Res>
    implements $SshSessionEventDto_KbiPromptCopyWith<$Res> {
  _$SshSessionEventDto_KbiPromptCopyWithImpl(this._self, this._then);

  final SshSessionEventDto_KbiPrompt _self;
  final $Res Function(SshSessionEventDto_KbiPrompt) _then;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? challenge = null,}) {
  return _then(SshSessionEventDto_KbiPrompt(
challenge: null == challenge ? _self.challenge : challenge // ignore: cast_nullable_to_non_nullable
as KbiChallengeDto,
  ));
}


}

/// @nodoc


class SshSessionEventDto_Connected extends SshSessionEventDto {
  const SshSessionEventDto_Connected({required this.sessionId, required this.hostId, required this.label, required this.hostname, required this.port, required this.username}): super._();
  

 final  String sessionId;
 final  String hostId;
 final  String label;
 final  String hostname;
 final  int port;
 final  String username;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshSessionEventDto_ConnectedCopyWith<SshSessionEventDto_Connected> get copyWith => _$SshSessionEventDto_ConnectedCopyWithImpl<SshSessionEventDto_Connected>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto_Connected&&(identical(other.sessionId, sessionId) || other.sessionId == sessionId)&&(identical(other.hostId, hostId) || other.hostId == hostId)&&(identical(other.label, label) || other.label == label)&&(identical(other.hostname, hostname) || other.hostname == hostname)&&(identical(other.port, port) || other.port == port)&&(identical(other.username, username) || other.username == username));
}


@override
int get hashCode => Object.hash(runtimeType,sessionId,hostId,label,hostname,port,username);

@override
String toString() {
  return 'SshSessionEventDto.connected(sessionId: $sessionId, hostId: $hostId, label: $label, hostname: $hostname, port: $port, username: $username)';
}


}

/// @nodoc
abstract mixin class $SshSessionEventDto_ConnectedCopyWith<$Res> implements $SshSessionEventDtoCopyWith<$Res> {
  factory $SshSessionEventDto_ConnectedCopyWith(SshSessionEventDto_Connected value, $Res Function(SshSessionEventDto_Connected) _then) = _$SshSessionEventDto_ConnectedCopyWithImpl;
@useResult
$Res call({
 String sessionId, String hostId, String label, String hostname, int port, String username
});




}
/// @nodoc
class _$SshSessionEventDto_ConnectedCopyWithImpl<$Res>
    implements $SshSessionEventDto_ConnectedCopyWith<$Res> {
  _$SshSessionEventDto_ConnectedCopyWithImpl(this._self, this._then);

  final SshSessionEventDto_Connected _self;
  final $Res Function(SshSessionEventDto_Connected) _then;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? sessionId = null,Object? hostId = null,Object? label = null,Object? hostname = null,Object? port = null,Object? username = null,}) {
  return _then(SshSessionEventDto_Connected(
sessionId: null == sessionId ? _self.sessionId : sessionId // ignore: cast_nullable_to_non_nullable
as String,hostId: null == hostId ? _self.hostId : hostId // ignore: cast_nullable_to_non_nullable
as String,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,hostname: null == hostname ? _self.hostname : hostname // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,username: null == username ? _self.username : username // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SshSessionEventDto_Output extends SshSessionEventDto {
  const SshSessionEventDto_Output({required this.data}): super._();
  

 final  Uint8List data;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshSessionEventDto_OutputCopyWith<SshSessionEventDto_Output> get copyWith => _$SshSessionEventDto_OutputCopyWithImpl<SshSessionEventDto_Output>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto_Output&&const DeepCollectionEquality().equals(other.data, data));
}


@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(data));

@override
String toString() {
  return 'SshSessionEventDto.output(data: $data)';
}


}

/// @nodoc
abstract mixin class $SshSessionEventDto_OutputCopyWith<$Res> implements $SshSessionEventDtoCopyWith<$Res> {
  factory $SshSessionEventDto_OutputCopyWith(SshSessionEventDto_Output value, $Res Function(SshSessionEventDto_Output) _then) = _$SshSessionEventDto_OutputCopyWithImpl;
@useResult
$Res call({
 Uint8List data
});




}
/// @nodoc
class _$SshSessionEventDto_OutputCopyWithImpl<$Res>
    implements $SshSessionEventDto_OutputCopyWith<$Res> {
  _$SshSessionEventDto_OutputCopyWithImpl(this._self, this._then);

  final SshSessionEventDto_Output _self;
  final $Res Function(SshSessionEventDto_Output) _then;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? data = null,}) {
  return _then(SshSessionEventDto_Output(
data: null == data ? _self.data : data // ignore: cast_nullable_to_non_nullable
as Uint8List,
  ));
}


}

/// @nodoc


class SshSessionEventDto_Closed extends SshSessionEventDto {
  const SshSessionEventDto_Closed({required this.reason}): super._();
  

 final  String reason;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshSessionEventDto_ClosedCopyWith<SshSessionEventDto_Closed> get copyWith => _$SshSessionEventDto_ClosedCopyWithImpl<SshSessionEventDto_Closed>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto_Closed&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode => Object.hash(runtimeType,reason);

@override
String toString() {
  return 'SshSessionEventDto.closed(reason: $reason)';
}


}

/// @nodoc
abstract mixin class $SshSessionEventDto_ClosedCopyWith<$Res> implements $SshSessionEventDtoCopyWith<$Res> {
  factory $SshSessionEventDto_ClosedCopyWith(SshSessionEventDto_Closed value, $Res Function(SshSessionEventDto_Closed) _then) = _$SshSessionEventDto_ClosedCopyWithImpl;
@useResult
$Res call({
 String reason
});




}
/// @nodoc
class _$SshSessionEventDto_ClosedCopyWithImpl<$Res>
    implements $SshSessionEventDto_ClosedCopyWith<$Res> {
  _$SshSessionEventDto_ClosedCopyWithImpl(this._self, this._then);

  final SshSessionEventDto_Closed _self;
  final $Res Function(SshSessionEventDto_Closed) _then;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? reason = null,}) {
  return _then(SshSessionEventDto_Closed(
reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SshSessionEventDto_Failed extends SshSessionEventDto {
  const SshSessionEventDto_Failed({required this.stage, required this.endpoint, required this.message, required this.redactedReport, required this.isAuthError}): super._();
  

 final  String stage;
 final  String endpoint;
 final  String message;
 final  String redactedReport;
 final  bool isAuthError;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshSessionEventDto_FailedCopyWith<SshSessionEventDto_Failed> get copyWith => _$SshSessionEventDto_FailedCopyWithImpl<SshSessionEventDto_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SshSessionEventDto_Failed&&(identical(other.stage, stage) || other.stage == stage)&&(identical(other.endpoint, endpoint) || other.endpoint == endpoint)&&(identical(other.message, message) || other.message == message)&&(identical(other.redactedReport, redactedReport) || other.redactedReport == redactedReport)&&(identical(other.isAuthError, isAuthError) || other.isAuthError == isAuthError));
}


@override
int get hashCode => Object.hash(runtimeType,stage,endpoint,message,redactedReport,isAuthError);

@override
String toString() {
  return 'SshSessionEventDto.failed(stage: $stage, endpoint: $endpoint, message: $message, redactedReport: $redactedReport, isAuthError: $isAuthError)';
}


}

/// @nodoc
abstract mixin class $SshSessionEventDto_FailedCopyWith<$Res> implements $SshSessionEventDtoCopyWith<$Res> {
  factory $SshSessionEventDto_FailedCopyWith(SshSessionEventDto_Failed value, $Res Function(SshSessionEventDto_Failed) _then) = _$SshSessionEventDto_FailedCopyWithImpl;
@useResult
$Res call({
 String stage, String endpoint, String message, String redactedReport, bool isAuthError
});




}
/// @nodoc
class _$SshSessionEventDto_FailedCopyWithImpl<$Res>
    implements $SshSessionEventDto_FailedCopyWith<$Res> {
  _$SshSessionEventDto_FailedCopyWithImpl(this._self, this._then);

  final SshSessionEventDto_Failed _self;
  final $Res Function(SshSessionEventDto_Failed) _then;

/// Create a copy of SshSessionEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? stage = null,Object? endpoint = null,Object? message = null,Object? redactedReport = null,Object? isAuthError = null,}) {
  return _then(SshSessionEventDto_Failed(
stage: null == stage ? _self.stage : stage // ignore: cast_nullable_to_non_nullable
as String,endpoint: null == endpoint ? _self.endpoint : endpoint // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,redactedReport: null == redactedReport ? _self.redactedReport : redactedReport // ignore: cast_nullable_to_non_nullable
as String,isAuthError: null == isAuthError ? _self.isAuthError : isAuthError // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
