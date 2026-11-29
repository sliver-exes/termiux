// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'transfer.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$DestAuth {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DestAuth);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'DestAuth()';
}


}

/// @nodoc
class $DestAuthCopyWith<$Res>  {
$DestAuthCopyWith(DestAuth _, $Res Function(DestAuth) __);
}


/// Adds pattern-matching-related methods to [DestAuth].
extension DestAuthPatterns on DestAuth {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( DestAuth_Key value)?  key,TResult Function( DestAuth_Password value)?  password,required TResult orElse(),}){
final _that = this;
switch (_that) {
case DestAuth_Key() when key != null:
return key(_that);case DestAuth_Password() when password != null:
return password(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( DestAuth_Key value)  key,required TResult Function( DestAuth_Password value)  password,}){
final _that = this;
switch (_that) {
case DestAuth_Key():
return key(_that);case DestAuth_Password():
return password(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( DestAuth_Key value)?  key,TResult? Function( DestAuth_Password value)?  password,}){
final _that = this;
switch (_that) {
case DestAuth_Key() when key != null:
return key(_that);case DestAuth_Password() when password != null:
return password(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  key,TResult Function( String field0)?  password,required TResult orElse(),}) {final _that = this;
switch (_that) {
case DestAuth_Key() when key != null:
return key();case DestAuth_Password() when password != null:
return password(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  key,required TResult Function( String field0)  password,}) {final _that = this;
switch (_that) {
case DestAuth_Key():
return key();case DestAuth_Password():
return password(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  key,TResult? Function( String field0)?  password,}) {final _that = this;
switch (_that) {
case DestAuth_Key() when key != null:
return key();case DestAuth_Password() when password != null:
return password(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class DestAuth_Key extends DestAuth {
  const DestAuth_Key(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DestAuth_Key);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'DestAuth.key()';
}


}




/// @nodoc


class DestAuth_Password extends DestAuth {
  const DestAuth_Password(this.field0): super._();
  

 final  String field0;

/// Create a copy of DestAuth
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DestAuth_PasswordCopyWith<DestAuth_Password> get copyWith => _$DestAuth_PasswordCopyWithImpl<DestAuth_Password>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DestAuth_Password&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'DestAuth.password(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $DestAuth_PasswordCopyWith<$Res> implements $DestAuthCopyWith<$Res> {
  factory $DestAuth_PasswordCopyWith(DestAuth_Password value, $Res Function(DestAuth_Password) _then) = _$DestAuth_PasswordCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$DestAuth_PasswordCopyWithImpl<$Res>
    implements $DestAuth_PasswordCopyWith<$Res> {
  _$DestAuth_PasswordCopyWithImpl(this._self, this._then);

  final DestAuth_Password _self;
  final $Res Function(DestAuth_Password) _then;

/// Create a copy of DestAuth
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(DestAuth_Password(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$TransferEvent {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransferEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TransferEvent()';
}


}

/// @nodoc
class $TransferEventCopyWith<$Res>  {
$TransferEventCopyWith(TransferEvent _, $Res Function(TransferEvent) __);
}


/// Adds pattern-matching-related methods to [TransferEvent].
extension TransferEventPatterns on TransferEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TransferEvent_Started value)?  started,TResult Function( TransferEvent_Progress value)?  progress,TResult Function( TransferEvent_Log value)?  log,TResult Function( TransferEvent_Finished value)?  finished,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TransferEvent_Started() when started != null:
return started(_that);case TransferEvent_Progress() when progress != null:
return progress(_that);case TransferEvent_Log() when log != null:
return log(_that);case TransferEvent_Finished() when finished != null:
return finished(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TransferEvent_Started value)  started,required TResult Function( TransferEvent_Progress value)  progress,required TResult Function( TransferEvent_Log value)  log,required TResult Function( TransferEvent_Finished value)  finished,}){
final _that = this;
switch (_that) {
case TransferEvent_Started():
return started(_that);case TransferEvent_Progress():
return progress(_that);case TransferEvent_Log():
return log(_that);case TransferEvent_Finished():
return finished(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TransferEvent_Started value)?  started,TResult? Function( TransferEvent_Progress value)?  progress,TResult? Function( TransferEvent_Log value)?  log,TResult? Function( TransferEvent_Finished value)?  finished,}){
final _that = this;
switch (_that) {
case TransferEvent_Started() when started != null:
return started(_that);case TransferEvent_Progress() when progress != null:
return progress(_that);case TransferEvent_Log() when log != null:
return log(_that);case TransferEvent_Finished() when finished != null:
return finished(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String tool)?  started,TResult Function( BigInt bytes,  int percent,  String rate,  String eta)?  progress,TResult Function( String line)?  log,TResult Function( int exitCode,  bool cleanupOk)?  finished,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TransferEvent_Started() when started != null:
return started(_that.tool);case TransferEvent_Progress() when progress != null:
return progress(_that.bytes,_that.percent,_that.rate,_that.eta);case TransferEvent_Log() when log != null:
return log(_that.line);case TransferEvent_Finished() when finished != null:
return finished(_that.exitCode,_that.cleanupOk);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String tool)  started,required TResult Function( BigInt bytes,  int percent,  String rate,  String eta)  progress,required TResult Function( String line)  log,required TResult Function( int exitCode,  bool cleanupOk)  finished,}) {final _that = this;
switch (_that) {
case TransferEvent_Started():
return started(_that.tool);case TransferEvent_Progress():
return progress(_that.bytes,_that.percent,_that.rate,_that.eta);case TransferEvent_Log():
return log(_that.line);case TransferEvent_Finished():
return finished(_that.exitCode,_that.cleanupOk);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String tool)?  started,TResult? Function( BigInt bytes,  int percent,  String rate,  String eta)?  progress,TResult? Function( String line)?  log,TResult? Function( int exitCode,  bool cleanupOk)?  finished,}) {final _that = this;
switch (_that) {
case TransferEvent_Started() when started != null:
return started(_that.tool);case TransferEvent_Progress() when progress != null:
return progress(_that.bytes,_that.percent,_that.rate,_that.eta);case TransferEvent_Log() when log != null:
return log(_that.line);case TransferEvent_Finished() when finished != null:
return finished(_that.exitCode,_that.cleanupOk);case _:
  return null;

}
}

}

/// @nodoc


class TransferEvent_Started extends TransferEvent {
  const TransferEvent_Started({required this.tool}): super._();
  

 final  String tool;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TransferEvent_StartedCopyWith<TransferEvent_Started> get copyWith => _$TransferEvent_StartedCopyWithImpl<TransferEvent_Started>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransferEvent_Started&&(identical(other.tool, tool) || other.tool == tool));
}


@override
int get hashCode => Object.hash(runtimeType,tool);

@override
String toString() {
  return 'TransferEvent.started(tool: $tool)';
}


}

/// @nodoc
abstract mixin class $TransferEvent_StartedCopyWith<$Res> implements $TransferEventCopyWith<$Res> {
  factory $TransferEvent_StartedCopyWith(TransferEvent_Started value, $Res Function(TransferEvent_Started) _then) = _$TransferEvent_StartedCopyWithImpl;
@useResult
$Res call({
 String tool
});




}
/// @nodoc
class _$TransferEvent_StartedCopyWithImpl<$Res>
    implements $TransferEvent_StartedCopyWith<$Res> {
  _$TransferEvent_StartedCopyWithImpl(this._self, this._then);

  final TransferEvent_Started _self;
  final $Res Function(TransferEvent_Started) _then;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? tool = null,}) {
  return _then(TransferEvent_Started(
tool: null == tool ? _self.tool : tool // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TransferEvent_Progress extends TransferEvent {
  const TransferEvent_Progress({required this.bytes, required this.percent, required this.rate, required this.eta}): super._();
  

 final  BigInt bytes;
 final  int percent;
 final  String rate;
 final  String eta;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TransferEvent_ProgressCopyWith<TransferEvent_Progress> get copyWith => _$TransferEvent_ProgressCopyWithImpl<TransferEvent_Progress>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransferEvent_Progress&&(identical(other.bytes, bytes) || other.bytes == bytes)&&(identical(other.percent, percent) || other.percent == percent)&&(identical(other.rate, rate) || other.rate == rate)&&(identical(other.eta, eta) || other.eta == eta));
}


@override
int get hashCode => Object.hash(runtimeType,bytes,percent,rate,eta);

@override
String toString() {
  return 'TransferEvent.progress(bytes: $bytes, percent: $percent, rate: $rate, eta: $eta)';
}


}

/// @nodoc
abstract mixin class $TransferEvent_ProgressCopyWith<$Res> implements $TransferEventCopyWith<$Res> {
  factory $TransferEvent_ProgressCopyWith(TransferEvent_Progress value, $Res Function(TransferEvent_Progress) _then) = _$TransferEvent_ProgressCopyWithImpl;
@useResult
$Res call({
 BigInt bytes, int percent, String rate, String eta
});




}
/// @nodoc
class _$TransferEvent_ProgressCopyWithImpl<$Res>
    implements $TransferEvent_ProgressCopyWith<$Res> {
  _$TransferEvent_ProgressCopyWithImpl(this._self, this._then);

  final TransferEvent_Progress _self;
  final $Res Function(TransferEvent_Progress) _then;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? bytes = null,Object? percent = null,Object? rate = null,Object? eta = null,}) {
  return _then(TransferEvent_Progress(
bytes: null == bytes ? _self.bytes : bytes // ignore: cast_nullable_to_non_nullable
as BigInt,percent: null == percent ? _self.percent : percent // ignore: cast_nullable_to_non_nullable
as int,rate: null == rate ? _self.rate : rate // ignore: cast_nullable_to_non_nullable
as String,eta: null == eta ? _self.eta : eta // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TransferEvent_Log extends TransferEvent {
  const TransferEvent_Log({required this.line}): super._();
  

 final  String line;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TransferEvent_LogCopyWith<TransferEvent_Log> get copyWith => _$TransferEvent_LogCopyWithImpl<TransferEvent_Log>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransferEvent_Log&&(identical(other.line, line) || other.line == line));
}


@override
int get hashCode => Object.hash(runtimeType,line);

@override
String toString() {
  return 'TransferEvent.log(line: $line)';
}


}

/// @nodoc
abstract mixin class $TransferEvent_LogCopyWith<$Res> implements $TransferEventCopyWith<$Res> {
  factory $TransferEvent_LogCopyWith(TransferEvent_Log value, $Res Function(TransferEvent_Log) _then) = _$TransferEvent_LogCopyWithImpl;
@useResult
$Res call({
 String line
});




}
/// @nodoc
class _$TransferEvent_LogCopyWithImpl<$Res>
    implements $TransferEvent_LogCopyWith<$Res> {
  _$TransferEvent_LogCopyWithImpl(this._self, this._then);

  final TransferEvent_Log _self;
  final $Res Function(TransferEvent_Log) _then;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? line = null,}) {
  return _then(TransferEvent_Log(
line: null == line ? _self.line : line // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TransferEvent_Finished extends TransferEvent {
  const TransferEvent_Finished({required this.exitCode, required this.cleanupOk}): super._();
  

 final  int exitCode;
 final  bool cleanupOk;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TransferEvent_FinishedCopyWith<TransferEvent_Finished> get copyWith => _$TransferEvent_FinishedCopyWithImpl<TransferEvent_Finished>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransferEvent_Finished&&(identical(other.exitCode, exitCode) || other.exitCode == exitCode)&&(identical(other.cleanupOk, cleanupOk) || other.cleanupOk == cleanupOk));
}


@override
int get hashCode => Object.hash(runtimeType,exitCode,cleanupOk);

@override
String toString() {
  return 'TransferEvent.finished(exitCode: $exitCode, cleanupOk: $cleanupOk)';
}


}

/// @nodoc
abstract mixin class $TransferEvent_FinishedCopyWith<$Res> implements $TransferEventCopyWith<$Res> {
  factory $TransferEvent_FinishedCopyWith(TransferEvent_Finished value, $Res Function(TransferEvent_Finished) _then) = _$TransferEvent_FinishedCopyWithImpl;
@useResult
$Res call({
 int exitCode, bool cleanupOk
});




}
/// @nodoc
class _$TransferEvent_FinishedCopyWithImpl<$Res>
    implements $TransferEvent_FinishedCopyWith<$Res> {
  _$TransferEvent_FinishedCopyWithImpl(this._self, this._then);

  final TransferEvent_Finished _self;
  final $Res Function(TransferEvent_Finished) _then;

/// Create a copy of TransferEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? exitCode = null,Object? cleanupOk = null,}) {
  return _then(TransferEvent_Finished(
exitCode: null == exitCode ? _self.exitCode : exitCode // ignore: cast_nullable_to_non_nullable
as int,cleanupOk: null == cleanupOk ? _self.cleanupOk : cleanupOk // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
