import 'package:jni/jni.dart';

final _classes = <String, JClass>{};
JClass jclass(String path) =>
    _classes.putIfAbsent(path, () => JClass.forName(path));
final _methods = <String, JInstanceMethodId>{};
JInstanceMethodId method(String path, String name, String signature) =>
    _methods.putIfAbsent(
      '$path.$name$signature',
      () => jclass(path).instanceMethodId(name, signature),
    );
