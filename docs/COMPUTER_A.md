# Computer A runbook: upload TCC COGs to Source Cooperative

Audience: a person on computer A, with no Claude access. Follow the steps in order. Do not skip the test year.

**Goal:** copy the 41 yearly TCC GeoTIFFs (1985-2025) to Source Cooperative, unchanged. Computer B builds the catalog afterward.

**You do not:** install Portolan, edit the files, convert them, or create any catalog files. You only upload.

## Destination (fixed, do not change)

```
s3://rcr/usfs-tcc/v2025-6/conus/<YEAR>/<YEAR>.tif
```

Example: `s3://rcr/usfs-tcc/v2025-6/conus/2020/2020.tif`

- Endpoint for every command: `https://data.source.coop`
- The file name must be exactly the 4-digit year plus `.tif`, inside a folder with the same year.

Source Cooperative page: https://source.coop/rcr/usfs-tcc. Data is the official USFS NLCD Tree Canopy Cover v2025-6 release, CONUS, 1985-2025.

> **Before handing this to A, B confirms:** (1) the destination above is final (it replaces the `redcastle-resources/tcc-v2025-6` path in `PLAN.md`), and (2) the temporary keys from `source-coop creds` can write to the `rcr` org's `usfs-tcc` repo. Changing the path later means re-uploading.

---

## Part 0. What B gives you (before you start)

B sends you these over a private channel (chat or in person, **not** email or git):

1. Three values: `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`.
2. The time they were generated. They are temporary and expire.

If a command later fails with `403` or `AccessDenied`, the keys expired. Ask B for new ones and redo Step 4. Re-running an upload is safe.

## Step 1. Check the tools

Open a terminal (Git Bash or WSL on Windows, any shell on Mac/Linux) and run:

```
aws --version
```

- If it prints a version (2.x), continue.
- If not found, install the AWS CLI v2 from https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html and run it again. If you cannot install it, stop and tell B.

## Step 2. List the files and make a year table

1. Find the folder with the COGs. Write its path down: `DATA_DIR`.
2. Make a working folder `tcc-upload` somewhere outside `DATA_DIR`. Do all work below in it.
3. Save a listing with sizes:
   - Git Bash / WSL / Mac / Linux: `ls -l "DATA_DIR" > files.txt`
   - PowerShell: `Get-ChildItem "DATA_DIR" | Select-Object Name,Length | Out-File files.txt`
4. Create `years.csv` in `tcc-upload`. One line per file: the year, then the full path of the file. No header. Example:

   ```
   1985,/path/to/the_1985_file.tif
   1986,/path/to/the_1986_file.tif
   ```

   Rules:
   - Exactly 41 lines, years 1985 to 2025, no duplicates and no gaps.
   - Read the year from the file name. If a file name does not clearly show a year, **stop and ask B**. Do not guess.
   - Only files ending in `.tif`. Skip `.aux.xml`, `.ovr`, `.tfw` and any other extra files. Do not upload them.

If the count is not 41, stop and tell B what you found.

## Step 3. Checksum manifest (optional, skip for now)

Not needed for the upload. Uploads are verified by file size in Steps 5 and 7. Hashing reads every file once and is slow, so **skip this step and go to Step 4**. If B asks for hashes later, run it after the upload finishes (or on a few files only), in `tcc-upload`:

- Git Bash / WSL / Linux: `sha256sum DATA_DIR/*.tif > manifest.txt`
- Mac: `shasum -a 256 DATA_DIR/*.tif > manifest.txt`
- PowerShell: `Get-FileHash -Algorithm SHA256 DATA_DIR\*.tif | Out-File manifest.txt`

(Replace `DATA_DIR` with your folder.)

## Step 4. Load the temporary keys

Paste the three values from B into the same terminal you will use for the uploads.

Bash (Git Bash / WSL / Mac / Linux):
```
export AWS_ACCESS_KEY_ID="PASTE"
export AWS_SECRET_ACCESS_KEY="PASTE"
export AWS_SESSION_TOKEN="PASTE"
export AWS_DEFAULT_REGION="us-east-1"
export AWS_REQUEST_CHECKSUM_CALCULATION="when_required"
```

PowerShell:
```
$env:AWS_ACCESS_KEY_ID="PASTE"
$env:AWS_SECRET_ACCESS_KEY="PASTE"
$env:AWS_SESSION_TOKEN="PASTE"
$env:AWS_DEFAULT_REGION="us-east-1"
$env:AWS_REQUEST_CHECKSUM_CALCULATION="when_required"
```

`AWS_REQUEST_CHECKSUM_CALCULATION` stops the AWS CLI from hashing each file again during upload. It speeds up uploads and avoids `x-amz-checksum` errors on this endpoint.

Do not save these in a file, script, git repo or email. They exist only in this terminal window. Closing the window removes them.

Check that they work:
```
aws s3 ls s3://rcr/usfs-tcc/ --endpoint-url https://data.source.coop
```
An empty result or a short list is fine. An error means stop and tell B the exact message.

## Step 5. Upload ONE test year (2020)

Take the 2020 path from `years.csv` and run (replace `PATH_TO_2020_FILE`):

```
aws s3 cp "PATH_TO_2020_FILE" s3://rcr/usfs-tcc/v2025-6/conus/2020/2020.tif --endpoint-url https://data.source.coop
```

Then confirm it arrived:

```
aws s3 ls s3://rcr/usfs-tcc/v2025-6/conus/2020/ --endpoint-url https://data.source.coop
```

The size shown must equal the size of the local file in `files.txt`. If it does not, stop and tell B.

**Stop here.** Tell B "2020 uploaded." B checks that file and replies "go." Do not upload the rest until B says go.

## Step 6. Upload all the years (only after B says go)

If keys expired while you waited, get new ones from B and redo Step 4.

Bash (run in `tcc-upload`):
```
while IFS=, read -r year path; do
  echo "Uploading $year"
  aws s3 cp "$path" "s3://rcr/usfs-tcc/v2025-6/conus/$year/$year.tif" --endpoint-url https://data.source.coop || echo "FAILED $year" >> failed.txt
done < years.csv
```

PowerShell (run in `tcc-upload`):
```
Import-Csv -Header year,path years.csv | ForEach-Object {
  Write-Host "Uploading $($_.year)"
  aws s3 cp $_.path "s3://rcr/usfs-tcc/v2025-6/conus/$($_.year)/$($_.year).tif" --endpoint-url https://data.source.coop
  if ($LASTEXITCODE -ne 0) { Add-Content failed.txt "FAILED $($_.year)" }
}
```

When it finishes:
- If `failed.txt` exists, get new keys if the error was `403` or `AccessDenied`, then re-run only the years listed in it (put just those lines in a new CSV and run the loop again). Delete `failed.txt` before the re-run.
- It is safe to upload a year twice; the file is overwritten with the same content.

## Step 7. Verify and save the final listing

```
aws s3 ls s3://rcr/usfs-tcc/v2025-6/conus/ --recursive --endpoint-url https://data.source.coop > remote-listing.txt
```

Check by eye:
- There are exactly 41 lines, all ending in `/<year>/<year>.tif`.
- Each size matches the size for that year in `files.txt`.

If anything is missing or the size is off, re-upload that year (Step 6) and list again.

## Step 8. Clean up and hand back

1. Delete the temporary keys: close the terminal window. If you saved them anywhere, delete that.
2. Send B (private channel) these files from `tcc-upload`: `files.txt`, `years.csv`, `remote-listing.txt`, and `manifest.txt` only if you made one.
3. Also send B anything unusual you noticed: odd file names, a count other than 41, extra files in `DATA_DIR`, errors you worked around.

You are done. Everything after this happens on B.

---

## For B: pickup after A finishes

1. Check A's files: `remote-listing.txt` has 41 entries, sizes match `files.txt`.
2. Confirm from B: `aws s3 ls s3://rcr/usfs-tcc/ --profile source-coop --recursive --endpoint-url https://data.source.coop`.
3. Run `rio cogeo validate` (or `gdalinfo`) on a few public URLs under `https://data.source.coop/rcr/usfs-tcc/v2025-6/conus/<year>/<year>.tif`: tiling, overviews, CRS, nodata, value codes (0-100, 254, 255).
4. Continue at `PLAN.md` step 6 using `portolan add-external` (see "T2a"). First test on one year that `push` does not re-upload the COGs.
5. Do not re-run `source-coop creds` for A once they report done. Keys expire on their own.

Notes for B:
- Hashes: `manifest.txt` is optional and may not exist. S3 ETags will not match sha256 anyway. Verify sizes from the listing, and spot-check with a download and `sha256sum` if needed.
- Provenance of A's files (official USFS v2025-6 vs self-generated) is still open. Do not write version claims in the catalog until it is settled.
