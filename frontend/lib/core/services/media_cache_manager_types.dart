class MediaDiskCleanupResult {
  final int deletedByTtl;
  final int deletedBySize;
  final int remainingBytes;
  final int fileCount;

  const MediaDiskCleanupResult({
    this.deletedByTtl = 0,
    this.deletedBySize = 0,
    this.remainingBytes = 0,
    this.fileCount = 0,
  });
}

class MediaStorageInspection {
  final int diskBytes;
  final int diskFiles;
  final int? webUsageBytes;
  final int? webQuotaBytes;
  final bool isWebManaged;

  const MediaStorageInspection({
    this.diskBytes = 0,
    this.diskFiles = 0,
    this.webUsageBytes,
    this.webQuotaBytes,
    this.isWebManaged = false,
  });
}
