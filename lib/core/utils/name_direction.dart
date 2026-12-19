import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' as intl;

/// Product and brand names are shown exactly as written, in the direction of
/// their own script. In a Hebrew layout "10% Vitamin C" would otherwise be
/// drawn as "Vitamin C 10%".
TextDirection nameDirection(String name) =>
    intl.Bidi.startsWithRtl(name) ? TextDirection.rtl : TextDirection.ltr;

/// [name] wrapped for use inside a sentence, so neither reorders the other.
String isolateName(String name) => '\u2068$name\u2069';
