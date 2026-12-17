class SingleInstanceGuardImpl {
  Future<bool> acquire() async => true;

  Future<void> release() async {}
}
