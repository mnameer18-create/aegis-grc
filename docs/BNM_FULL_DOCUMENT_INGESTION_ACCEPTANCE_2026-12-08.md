# BNM PDF full-document ingestion — implementation and acceptance
Status: **CODED IN GITHUB; NOT LIVE; NOT ACCEPTED** (8 December 2026)

## User requirement
A single uploaded BNM Policy Document must be read in full, converted into traceable numbered clauses with explicit S/G classifications, and made available to the existing Regulatory Library and dashboard perspectives without a second upload.

## Change in this branch
The existing `Noventra_Secure_Upload_Intake_v1.json` export now processes PDF pages in batches rather than sending the entire document to one LLM request.
- Preserve PDF page numbers; halt on missing pages or empty text pages (OCR/review required).
- Form bounded page batches with one-page overlap to support cross-page clauses.
- Make one AI extraction request per batch, parse **every** response and reject missing/malformed responses.
- Validate extracted clause page references against the associated batch.
- Dedupe candidates by clause number, retaining the longest visible text candidate.
- Ensure all PDF pages were included in the extraction requests.
- Keep all new clauses in **review_required** state; no automated gap conclusion or assertion of verified source truth.
- Do not send expiring private Supabase signed URLs as permanent source links.

## Limitations / required follow-up
- This workflow JSON is **not deployed to Hostinger n8n** by committing GitHub; it must be imported/updated there and configured using its existing private credentials. The exported workflow is marked inactive.
- This is *processing coverage*, NOT proof of exhaustive clause extraction. Reconcile paragraph counts, source layouts, tables and appendices against the PDF; cross-page splitting can still produce partial or repeated clauses.
- PDF pages with no text require secure OCR or an explicit review path, not silent success.
- Existing staging documents (BCM, E-Money, RMiT, TECHPSR, ORR) remain unverified and are not automatically promoted to the authoritative Regulatory Library. One existing library record is mislabeled RMiT while referencing an E-Money filename; fix via audited approved workflow before client use.
- Existing metadata checksum is a legacy noncryptographic fingerprint; implement real SHA-256 in the controlled upload pipeline before treating it as evidence of file integrity.
- The batch pipeline currently assembles a final payload before calling `ingest_regulatory_document_v1`; large payload database limits, workflow timeouts, high-volume processing and rate limits need real tests.
- If n8n executes one item per AI request, verify its per-item output and error behavior; never mark a partly completed job successful.
- Client-facing Data/Card/Intelligence views must show unverified source status and use authoritative promoted clauses only for actual assessment conclusions.
- Secure-upload failures must be surfaced as failed jobs rather than left processing indefinitely; G4 security and maker/checker acceptance remain required.

## Tests run
Static checks: workflow JSON parsed; modified three Code node JS blocks compiled; all connection targets resolved. **No live n8n run and no end-to-end PDF acceptance yet.**

## Acceptance cases
1. Upload each of five existing BNM PD types through the authenticated Noventra app (including ORR, 366 pages).
2. Original PDF persists privately; every page is indexed, with explicit OCR flags where required.
3. Exact clause and subclause source wording, page references, S/G marker, tables and appendices validated against originals, with maker/checker sign-off.
4. Reopen Regulatory Library without reuploading; consistent Data/Card/Intelligence results; distinguish candidates vs verified obligations.
5. Incomplete parsing, API errors, rate limiting, and retry/resume paths produce accurate error/status and do not silently publish incomplete clauses.
6. Verify role and organisation isolation; no unauthorized document access; no source PDF or secrets in GitHub.

## Next-stage offline verification (8 December 2026)
- Synthetically modeled 366 PDF pages with realistic bounded text lengths: split into **27 batches**, every page included, overlaps on boundary, maximum batch length 10,513 characters.
- Synthetically modeled 12 PDF pages with six AI batch responses: generated six distinct candidates; all candidates retained `review_required` status; private source storage path preserved.
- Negative test removing one AI batch response **correctly rejected** completion.
- Note that these checks exercise workflow Code node logic with mock input. They **do not** test live n8n credentials, execution mode, AI response quality, client database integration, complete extraction, or actual PDFs.
- Browser tab inspection showed Hostinger n8n on sign-in screen; available Chat-mode Browser connector is **read-only**. No live workflow deployment performed.
