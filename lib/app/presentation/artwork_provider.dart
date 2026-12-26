import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

FileImage artworkFile(String path) => FileImage(File(path));

ImageProvider? artworkProvider({String? path, Uint8List? bytes}) =>
    bytes != null
    ? MemoryImage(bytes)
    : path != null
    ? artworkFile(path)
    : null;
