// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'error.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$TxError {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TxError()';
}


}

/// @nodoc
class $TxErrorCopyWith<$Res>  {
$TxErrorCopyWith(TxError _, $Res Function(TxError) __);
}


/// Adds pattern-matching-related methods to [TxError].
extension TxErrorPatterns on TxError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TxError_AuthFailed value)?  authFailed,TResult Function( TxError_HostKeyRejected value)?  hostKeyRejected,TResult Function( TxError_Connect value)?  connect,TResult Function( TxError_Ssh value)?  ssh,TResult Function( TxError_Sftp value)?  sftp,TResult Function( TxError_Io value)?  io,TResult Function( TxError_Key value)?  key,TResult Function( TxError_PassphraseRequired value)?  passphraseRequired,TResult Function( TxError_WrongPassphrase value)?  wrongPassphrase,TResult Function( TxError_Vault value)?  vault,TResult Function( TxError_Cancelled value)?  cancelled,TResult Function( TxError_DestUnreachable value)?  destUnreachable,TResult Function( TxError_MissingTool value)?  missingTool,TResult Function( TxError_Transfer value)?  transfer,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TxError_AuthFailed() when authFailed != null:
return authFailed(_that);case TxError_HostKeyRejected() when hostKeyRejected != null:
return hostKeyRejected(_that);case TxError_Connect() when connect != null:
return connect(_that);case TxError_Ssh() when ssh != null:
return ssh(_that);case TxError_Sftp() when sftp != null:
return sftp(_that);case TxError_Io() when io != null:
return io(_that);case TxError_Key() when key != null:
return key(_that);case TxError_PassphraseRequired() when passphraseRequired != null:
return passphraseRequired(_that);case TxError_WrongPassphrase() when wrongPassphrase != null:
return wrongPassphrase(_that);case TxError_Vault() when vault != null:
return vault(_that);case TxError_Cancelled() when cancelled != null:
return cancelled(_that);case TxError_DestUnreachable() when destUnreachable != null:
return destUnreachable(_that);case TxError_MissingTool() when missingTool != null:
return missingTool(_that);case TxError_Transfer() when transfer != null:
return transfer(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TxError_AuthFailed value)  authFailed,required TResult Function( TxError_HostKeyRejected value)  hostKeyRejected,required TResult Function( TxError_Connect value)  connect,required TResult Function( TxError_Ssh value)  ssh,required TResult Function( TxError_Sftp value)  sftp,required TResult Function( TxError_Io value)  io,required TResult Function( TxError_Key value)  key,required TResult Function( TxError_PassphraseRequired value)  passphraseRequired,required TResult Function( TxError_WrongPassphrase value)  wrongPassphrase,required TResult Function( TxError_Vault value)  vault,required TResult Function( TxError_Cancelled value)  cancelled,required TResult Function( TxError_DestUnreachable value)  destUnreachable,required TResult Function( TxError_MissingTool value)  missingTool,required TResult Function( TxError_Transfer value)  transfer,}){
final _that = this;
switch (_that) {
case TxError_AuthFailed():
return authFailed(_that);case TxError_HostKeyRejected():
return hostKeyRejected(_that);case TxError_Connect():
return connect(_that);case TxError_Ssh():
return ssh(_that);case TxError_Sftp():
return sftp(_that);case TxError_Io():
return io(_that);case TxError_Key():
return key(_that);case TxError_PassphraseRequired():
return passphraseRequired(_that);case TxError_WrongPassphrase():
return wrongPassphrase(_that);case TxError_Vault():
return vault(_that);case TxError_Cancelled():
return cancelled(_that);case TxError_DestUnreachable():
return destUnreachable(_that);case TxError_MissingTool():
return missingTool(_that);case TxError_Transfer():
return transfer(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TxError_AuthFailed value)?  authFailed,TResult? Function( TxError_HostKeyRejected value)?  hostKeyRejected,TResult? Function( TxError_Connect value)?  connect,TResult? Function( TxError_Ssh value)?  ssh,TResult? Function( TxError_Sftp value)?  sftp,TResult? Function( TxError_Io value)?  io,TResult? Function( TxError_Key value)?  key,TResult? Function( TxError_PassphraseRequired value)?  passphraseRequired,TResult? Function( TxError_WrongPassphrase value)?  wrongPassphrase,TResult? Function( TxError_Vault value)?  vault,TResult? Function( TxError_Cancelled value)?  cancelled,TResult? Function( TxError_DestUnreachable value)?  destUnreachable,TResult? Function( TxError_MissingTool value)?  missingTool,TResult? Function( TxError_Transfer value)?  transfer,}){
final _that = this;
switch (_that) {
case TxError_AuthFailed() when authFailed != null:
return authFailed(_that);case TxError_HostKeyRejected() when hostKeyRejected != null:
return hostKeyRejected(_that);case TxError_Connect() when connect != null:
return connect(_that);case TxError_Ssh() when ssh != null:
return ssh(_that);case TxError_Sftp() when sftp != null:
return sftp(_that);case TxError_Io() when io != null:
return io(_that);case TxError_Key() when key != null:
return key(_that);case TxError_PassphraseRequired() when passphraseRequired != null:
return passphraseRequired(_that);case TxError_WrongPassphrase() when wrongPassphrase != null:
return wrongPassphrase(_that);case TxError_Vault() when vault != null:
return vault(_that);case TxError_Cancelled() when cancelled != null:
return cancelled(_that);case TxError_DestUnreachable() when destUnreachable != null:
return destUnreachable(_that);case TxError_MissingTool() when missingTool != null:
return missingTool(_that);case TxError_Transfer() when transfer != null:
return transfer(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  authFailed,TResult Function( String host,  int port,  String keyType,  String fingerprint)?  hostKeyRejected,TResult Function( String field0)?  connect,TResult Function( String field0)?  ssh,TResult Function( String field0)?  sftp,TResult Function( String field0)?  io,TResult Function( String field0)?  key,TResult Function()?  passphraseRequired,TResult Function()?  wrongPassphrase,TResult Function( String field0)?  vault,TResult Function()?  cancelled,TResult Function( String host,  int port)?  destUnreachable,TResult Function( String field0)?  missingTool,TResult Function( String field0)?  transfer,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TxError_AuthFailed() when authFailed != null:
return authFailed();case TxError_HostKeyRejected() when hostKeyRejected != null:
return hostKeyRejected(_that.host,_that.port,_that.keyType,_that.fingerprint);case TxError_Connect() when connect != null:
return connect(_that.field0);case TxError_Ssh() when ssh != null:
return ssh(_that.field0);case TxError_Sftp() when sftp != null:
return sftp(_that.field0);case TxError_Io() when io != null:
return io(_that.field0);case TxError_Key() when key != null:
return key(_that.field0);case TxError_PassphraseRequired() when passphraseRequired != null:
return passphraseRequired();case TxError_WrongPassphrase() when wrongPassphrase != null:
return wrongPassphrase();case TxError_Vault() when vault != null:
return vault(_that.field0);case TxError_Cancelled() when cancelled != null:
return cancelled();case TxError_DestUnreachable() when destUnreachable != null:
return destUnreachable(_that.host,_that.port);case TxError_MissingTool() when missingTool != null:
return missingTool(_that.field0);case TxError_Transfer() when transfer != null:
return transfer(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  authFailed,required TResult Function( String host,  int port,  String keyType,  String fingerprint)  hostKeyRejected,required TResult Function( String field0)  connect,required TResult Function( String field0)  ssh,required TResult Function( String field0)  sftp,required TResult Function( String field0)  io,required TResult Function( String field0)  key,required TResult Function()  passphraseRequired,required TResult Function()  wrongPassphrase,required TResult Function( String field0)  vault,required TResult Function()  cancelled,required TResult Function( String host,  int port)  destUnreachable,required TResult Function( String field0)  missingTool,required TResult Function( String field0)  transfer,}) {final _that = this;
switch (_that) {
case TxError_AuthFailed():
return authFailed();case TxError_HostKeyRejected():
return hostKeyRejected(_that.host,_that.port,_that.keyType,_that.fingerprint);case TxError_Connect():
return connect(_that.field0);case TxError_Ssh():
return ssh(_that.field0);case TxError_Sftp():
return sftp(_that.field0);case TxError_Io():
return io(_that.field0);case TxError_Key():
return key(_that.field0);case TxError_PassphraseRequired():
return passphraseRequired();case TxError_WrongPassphrase():
return wrongPassphrase();case TxError_Vault():
return vault(_that.field0);case TxError_Cancelled():
return cancelled();case TxError_DestUnreachable():
return destUnreachable(_that.host,_that.port);case TxError_MissingTool():
return missingTool(_that.field0);case TxError_Transfer():
return transfer(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  authFailed,TResult? Function( String host,  int port,  String keyType,  String fingerprint)?  hostKeyRejected,TResult? Function( String field0)?  connect,TResult? Function( String field0)?  ssh,TResult? Function( String field0)?  sftp,TResult? Function( String field0)?  io,TResult? Function( String field0)?  key,TResult? Function()?  passphraseRequired,TResult? Function()?  wrongPassphrase,TResult? Function( String field0)?  vault,TResult? Function()?  cancelled,TResult? Function( String host,  int port)?  destUnreachable,TResult? Function( String field0)?  missingTool,TResult? Function( String field0)?  transfer,}) {final _that = this;
switch (_that) {
case TxError_AuthFailed() when authFailed != null:
return authFailed();case TxError_HostKeyRejected() when hostKeyRejected != null:
return hostKeyRejected(_that.host,_that.port,_that.keyType,_that.fingerprint);case TxError_Connect() when connect != null:
return connect(_that.field0);case TxError_Ssh() when ssh != null:
return ssh(_that.field0);case TxError_Sftp() when sftp != null:
return sftp(_that.field0);case TxError_Io() when io != null:
return io(_that.field0);case TxError_Key() when key != null:
return key(_that.field0);case TxError_PassphraseRequired() when passphraseRequired != null:
return passphraseRequired();case TxError_WrongPassphrase() when wrongPassphrase != null:
return wrongPassphrase();case TxError_Vault() when vault != null:
return vault(_that.field0);case TxError_Cancelled() when cancelled != null:
return cancelled();case TxError_DestUnreachable() when destUnreachable != null:
return destUnreachable(_that.host,_that.port);case TxError_MissingTool() when missingTool != null:
return missingTool(_that.field0);case TxError_Transfer() when transfer != null:
return transfer(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class TxError_AuthFailed extends TxError {
  const TxError_AuthFailed(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_AuthFailed);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TxError.authFailed()';
}


}




/// @nodoc


class TxError_HostKeyRejected extends TxError {
  const TxError_HostKeyRejected({required this.host, required this.port, required this.keyType, required this.fingerprint}): super._();
  

 final  String host;
 final  int port;
 final  String keyType;
 final  String fingerprint;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_HostKeyRejectedCopyWith<TxError_HostKeyRejected> get copyWith => _$TxError_HostKeyRejectedCopyWithImpl<TxError_HostKeyRejected>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_HostKeyRejected&&(identical(other.host, host) || other.host == host)&&(identical(other.port, port) || other.port == port)&&(identical(other.keyType, keyType) || other.keyType == keyType)&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint));
}


@override
int get hashCode => Object.hash(runtimeType,host,port,keyType,fingerprint);

@override
String toString() {
  return 'TxError.hostKeyRejected(host: $host, port: $port, keyType: $keyType, fingerprint: $fingerprint)';
}


}

/// @nodoc
abstract mixin class $TxError_HostKeyRejectedCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_HostKeyRejectedCopyWith(TxError_HostKeyRejected value, $Res Function(TxError_HostKeyRejected) _then) = _$TxError_HostKeyRejectedCopyWithImpl;
@useResult
$Res call({
 String host, int port, String keyType, String fingerprint
});




}
/// @nodoc
class _$TxError_HostKeyRejectedCopyWithImpl<$Res>
    implements $TxError_HostKeyRejectedCopyWith<$Res> {
  _$TxError_HostKeyRejectedCopyWithImpl(this._self, this._then);

  final TxError_HostKeyRejected _self;
  final $Res Function(TxError_HostKeyRejected) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? host = null,Object? port = null,Object? keyType = null,Object? fingerprint = null,}) {
  return _then(TxError_HostKeyRejected(
host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,keyType: null == keyType ? _self.keyType : keyType // ignore: cast_nullable_to_non_nullable
as String,fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_Connect extends TxError {
  const TxError_Connect(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_ConnectCopyWith<TxError_Connect> get copyWith => _$TxError_ConnectCopyWithImpl<TxError_Connect>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Connect&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.connect(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_ConnectCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_ConnectCopyWith(TxError_Connect value, $Res Function(TxError_Connect) _then) = _$TxError_ConnectCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_ConnectCopyWithImpl<$Res>
    implements $TxError_ConnectCopyWith<$Res> {
  _$TxError_ConnectCopyWithImpl(this._self, this._then);

  final TxError_Connect _self;
  final $Res Function(TxError_Connect) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_Connect(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_Ssh extends TxError {
  const TxError_Ssh(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_SshCopyWith<TxError_Ssh> get copyWith => _$TxError_SshCopyWithImpl<TxError_Ssh>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Ssh&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.ssh(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_SshCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_SshCopyWith(TxError_Ssh value, $Res Function(TxError_Ssh) _then) = _$TxError_SshCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_SshCopyWithImpl<$Res>
    implements $TxError_SshCopyWith<$Res> {
  _$TxError_SshCopyWithImpl(this._self, this._then);

  final TxError_Ssh _self;
  final $Res Function(TxError_Ssh) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_Ssh(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_Sftp extends TxError {
  const TxError_Sftp(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_SftpCopyWith<TxError_Sftp> get copyWith => _$TxError_SftpCopyWithImpl<TxError_Sftp>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Sftp&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.sftp(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_SftpCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_SftpCopyWith(TxError_Sftp value, $Res Function(TxError_Sftp) _then) = _$TxError_SftpCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_SftpCopyWithImpl<$Res>
    implements $TxError_SftpCopyWith<$Res> {
  _$TxError_SftpCopyWithImpl(this._self, this._then);

  final TxError_Sftp _self;
  final $Res Function(TxError_Sftp) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_Sftp(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_Io extends TxError {
  const TxError_Io(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_IoCopyWith<TxError_Io> get copyWith => _$TxError_IoCopyWithImpl<TxError_Io>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Io&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.io(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_IoCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_IoCopyWith(TxError_Io value, $Res Function(TxError_Io) _then) = _$TxError_IoCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_IoCopyWithImpl<$Res>
    implements $TxError_IoCopyWith<$Res> {
  _$TxError_IoCopyWithImpl(this._self, this._then);

  final TxError_Io _self;
  final $Res Function(TxError_Io) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_Io(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_Key extends TxError {
  const TxError_Key(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_KeyCopyWith<TxError_Key> get copyWith => _$TxError_KeyCopyWithImpl<TxError_Key>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Key&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.key(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_KeyCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_KeyCopyWith(TxError_Key value, $Res Function(TxError_Key) _then) = _$TxError_KeyCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_KeyCopyWithImpl<$Res>
    implements $TxError_KeyCopyWith<$Res> {
  _$TxError_KeyCopyWithImpl(this._self, this._then);

  final TxError_Key _self;
  final $Res Function(TxError_Key) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_Key(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_PassphraseRequired extends TxError {
  const TxError_PassphraseRequired(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_PassphraseRequired);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TxError.passphraseRequired()';
}


}




/// @nodoc


class TxError_WrongPassphrase extends TxError {
  const TxError_WrongPassphrase(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_WrongPassphrase);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TxError.wrongPassphrase()';
}


}




/// @nodoc


class TxError_Vault extends TxError {
  const TxError_Vault(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_VaultCopyWith<TxError_Vault> get copyWith => _$TxError_VaultCopyWithImpl<TxError_Vault>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Vault&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.vault(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_VaultCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_VaultCopyWith(TxError_Vault value, $Res Function(TxError_Vault) _then) = _$TxError_VaultCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_VaultCopyWithImpl<$Res>
    implements $TxError_VaultCopyWith<$Res> {
  _$TxError_VaultCopyWithImpl(this._self, this._then);

  final TxError_Vault _self;
  final $Res Function(TxError_Vault) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_Vault(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_Cancelled extends TxError {
  const TxError_Cancelled(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Cancelled);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TxError.cancelled()';
}


}




/// @nodoc


class TxError_DestUnreachable extends TxError {
  const TxError_DestUnreachable({required this.host, required this.port}): super._();
  

 final  String host;
 final  int port;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_DestUnreachableCopyWith<TxError_DestUnreachable> get copyWith => _$TxError_DestUnreachableCopyWithImpl<TxError_DestUnreachable>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_DestUnreachable&&(identical(other.host, host) || other.host == host)&&(identical(other.port, port) || other.port == port));
}


@override
int get hashCode => Object.hash(runtimeType,host,port);

@override
String toString() {
  return 'TxError.destUnreachable(host: $host, port: $port)';
}


}

/// @nodoc
abstract mixin class $TxError_DestUnreachableCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_DestUnreachableCopyWith(TxError_DestUnreachable value, $Res Function(TxError_DestUnreachable) _then) = _$TxError_DestUnreachableCopyWithImpl;
@useResult
$Res call({
 String host, int port
});




}
/// @nodoc
class _$TxError_DestUnreachableCopyWithImpl<$Res>
    implements $TxError_DestUnreachableCopyWith<$Res> {
  _$TxError_DestUnreachableCopyWithImpl(this._self, this._then);

  final TxError_DestUnreachable _self;
  final $Res Function(TxError_DestUnreachable) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? host = null,Object? port = null,}) {
  return _then(TxError_DestUnreachable(
host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class TxError_MissingTool extends TxError {
  const TxError_MissingTool(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_MissingToolCopyWith<TxError_MissingTool> get copyWith => _$TxError_MissingToolCopyWithImpl<TxError_MissingTool>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_MissingTool&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.missingTool(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_MissingToolCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_MissingToolCopyWith(TxError_MissingTool value, $Res Function(TxError_MissingTool) _then) = _$TxError_MissingToolCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_MissingToolCopyWithImpl<$Res>
    implements $TxError_MissingToolCopyWith<$Res> {
  _$TxError_MissingToolCopyWithImpl(this._self, this._then);

  final TxError_MissingTool _self;
  final $Res Function(TxError_MissingTool) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_MissingTool(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TxError_Transfer extends TxError {
  const TxError_Transfer(this.field0): super._();
  

 final  String field0;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TxError_TransferCopyWith<TxError_Transfer> get copyWith => _$TxError_TransferCopyWithImpl<TxError_Transfer>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TxError_Transfer&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'TxError.transfer(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $TxError_TransferCopyWith<$Res> implements $TxErrorCopyWith<$Res> {
  factory $TxError_TransferCopyWith(TxError_Transfer value, $Res Function(TxError_Transfer) _then) = _$TxError_TransferCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$TxError_TransferCopyWithImpl<$Res>
    implements $TxError_TransferCopyWith<$Res> {
  _$TxError_TransferCopyWithImpl(this._self, this._then);

  final TxError_Transfer _self;
  final $Res Function(TxError_Transfer) _then;

/// Create a copy of TxError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(TxError_Transfer(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
