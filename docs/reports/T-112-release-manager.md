# T-112 Name audit scans image metadata only (release-manager)

- `NameAudit.run` now routes every file through `ImageMetadata.auditableBytes` (by magic bytes, not extension).
  - JPEG: APP0-15 and COM segments; entropy data skipped (restart and stuffed bytes handled); bytes after EOI scanned.
  - PNG: all chunks except IHDR/PLTE/IDAT/fdAT/IEND (tEXt, iTXt, zTXt, eXIf, iCCP...); zTXt and compressed iTXt inflated; bytes after IEND scanned.
  - KTX 1 and KTX 2: key/value data (KTX1 header fields also scanned).
  - Fail closed: a truncated or out-of-sync image gets the rest of the file scanned raw. Unrecognised files are scanned whole, as before.
- testflight.sh: the `.png` clause is gone from the entry-11 allowlist. Binary and `Assets.car` anchors stay. No `*.jpg` clause.
- Tests: `tools/MapPipeline/Tests/MapPipelineCoreTests/ImageMetadataAuditTests.swift` (synthetic placeholder word in a temp list file). Covers JPEG COM caught, random and word-in-pixel bytes not flagged (JPEG and PNG), trailing data, PNG tEXt and zTXt, KTX2.
- Verified: Audit.swift plus a standalone copy of the test cases built with swiftc (12/12 pass, warnings as errors). `swift test` and xcodebuild not run (disk); the Testing suite itself is compiled only by the next gate.
- Known limit: audited images lose the old raw scan of pixels, which is the intent. Names drawn in pixels remain a review item.
