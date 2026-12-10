import 'package:material_ui/material_ui.dart';

RoundedRectangleBorder libraryItemShape(int index, int count) {
  const radius = Radius.circular(16);
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: index == 0 ? radius : Radius.zero,
      bottom: index == count - 1 ? radius : Radius.zero,
    ),
  );
}
