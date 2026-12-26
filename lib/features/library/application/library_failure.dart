enum LibraryFailure implements Exception {
  storage,
  inUse,
  schema,
  overlap,
  sourceLimit,
  unavailable,
  mismatch,
  changed,
  stopped,
  busy,
  inspection,
  operation,
  selection;

  static LibraryFailure from(Object error) =>
      error is LibraryFailure ? error : LibraryFailure.storage;
}
