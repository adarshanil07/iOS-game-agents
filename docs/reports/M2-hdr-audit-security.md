# M2 name-audit hit in sky_clear.hdr: security-compliance ruling

Owner: security-compliance. Date: 22 Dec 2026. Banned names are referred to by list entry number only.

## Finding

File: `Packages/WorldAssets/Sources/WorldAssets/Resources/Sky/sky_clear.hdr` (shipped as
`WorldAssets_WorldAssets.bundle/sky_clear.hdr`). MD5 c69498687e876bf68d2a8b8a62234eb9, identical in main and
the release/m2 worktree, and equal to the MD5 recorded in the CREDITS row (Poly Haven, CC0).

Layout, found by walking the file with a scratch script (not committed):

| Bytes | Part | Contents |
|---|---|---|
| 0 to 34 | Text header | Exactly 3 lines: the `#?RADIANCE` magic, `FORMAT=32-bit_rle_rgbe`, blank line. No comment, software or other lines. |
| 35 to 49 | Resolution string | `-Y 512 +X 1024` |
| 50 to 1435118 | Pixel data | 512 new-style RLE scanlines (each starts `02 02` + width 1024), all 4 channels decode to exactly 1024 pixels. |
| after 1435119 | Trailing data | None (0 bytes). |

Entry 11 is a 2-character ASCII name. It occurs 23 times case-insensitively in the raw bytes; 6 of those have no
letter or digit next to them, which is what the audit regex reports. Those 6 sit at byte offsets 189654, 365871,
488518, 584291, 671854 and 806762. All are inside the RLE pixel data (offset 50 and up). None is in the header,
the resolution string or trailing data. There is no UTF-16 match.

**Verdict: noise.** A 2-letter name with only alphabet-boundary checks is expected to turn up by chance in 1.4 MB of
compressed pixel bytes. The header holds no text that could be stripped, so art-audio has nothing to do.

## Ruling for M2 upload

**M2 can be uploaded as is.** The hit carries no trademark, copyright or metadata risk. No change to the asset.

- The current upload route is manual (Xcode Organizer, release plan step 4), because `scripts/testflight.sh`
  is blocked on signing. This ruling is enough for that route.
- If `scripts/testflight.sh` is used for M2, its name audit will still fail on this hit. Do **not** add an
  allowlist line for an image: the script's rule is that images are audited by metadata only and none is
  allowlisted. Land the parser fix below first, then the script passes without an allowlist change.
- Any other new hit on a re-run still needs a ruling.

## Required audit fix (follow-up to T-112)

Owner: technical-architect (`tools/MapPipeline/Sources/MapPipelineCore/Audit.swift`); tests in
`tools/MapPipeline/Tests/MapPipelineCoreTests/ImageMetadataAuditTests.swift` (qa-engineer, or the engineer under
the "own unit tests" rule). Same rules as T-112: recognise by magic bytes, never by extension; any parse problem
makes the file get more scanning, never less.

1. In `ImageMetadata.auditableBytes`, recognise Radiance by content: bytes start with `#?RADIANCE\n` or `#?RGBE\n`
   (Radiance also accepts any `#?` program name; accept `#?` followed by a printable line to be safe).
2. `static func radiance(_ b: [UInt8]) -> [UInt8]`:
   - Header = from 0 up to and including the first empty line (`\n\n`). If there is no empty line in the first
     64 KiB, return `b` (raw scan).
   - Resolution line = next line; must match `^[-+][YX] [0-9]+ [-+][XY] [0-9]+$` with dims 1 to 32768 each.
     Otherwise return `b`.
   - Walk scanlines from the byte after the resolution line. For each of the H scanlines (W pixels each):
     - New-style RLE (only when 8 <= W <= 32767): 4 bytes `02 02 hi lo` with `(hi<<8|lo) == W` and `hi & 0x80 == 0`.
       Then for each of 4 channels read runs until exactly W values: count byte `n`; if `n > 128`, run of `n-128`
       (1 value byte follows); else `n` literal bytes follow (n must be > 0). Count overshooting W, a zero count,
       or running past the end of the file: return `excluding(b, rangesSoFar)` with the rest from the bad offset
       on scanned raw (i.e. stop and treat everything from the break as non-payload).
     - Anything else (flat RGBE or old-style RLE): stop; scan the rest of the file raw. Old-style files are rare
       and the raw scan is the safe fallback.
     - Record each scanline's byte range as payload.
   - Return `excluding(b, payload)`: header, resolution line and every byte after the last scanline are scanned.
3. Tests (Swift Testing, build tiny files in the test like the existing PNG and KTX helpers; use a fake list name,
   never a real one):
   - `radianceHeaderCommentIsCaught`: header with `# made by <fake name>` line, pixels clean: 1 hit.
   - `radiancePixelBytesAreNotScanned`: header clean, RLE literal run containing the fake name's bytes
     with non-letter neighbours: 0 hits (and the same bytes fed raw give 1 hit, to prove the test bites).
   - `radianceTrailingDataAfterLastScanlineIsCaught`: name appended after the last scanline: 1 hit.
   - `radianceIsRecognisedByContentNotExtension`: same file under a `.bin` name behaves the same.
   - `radianceBadRunLengthFallsBackToRawScan`: overshooting run count with the name after it: 1 hit.
   - `radianceMissingBlankLineOrBadResolutionScansWholeFile`: 1 hit for a name in the would-be pixel area.
   - `radianceOldStyleScanlineScansRestRaw`: a scanline not starting `02 02`: name in it is caught.
4. Acceptance: running `map-pipeline audit --banned secrets/banned-names.txt` on the shipped sky_clear.hdr gives
   0 hits; `scripts/gate.sh` passes; code-reviewer and security-compliance approve the diff. Do not touch the
   allowlist in `scripts/testflight.sh`.

## Risks for the user

None from this asset. The fix only narrows what is scanned inside Radiance pixel data, which can never carry
readable text; the header and anything after the pixels are still scanned.
