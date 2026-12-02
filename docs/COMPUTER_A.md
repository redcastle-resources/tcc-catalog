# Runbook for computer A

You run the kit in `a-kit\`. You make no decisions, never edit JSON, and never run `portolan` by hand. B tells you which stage to run next. After each stage, copy the `PASS ...` or `FAIL ...` line **and** the `PASTE:` line below it and send both to B.

Never run `portolan check --fix` on any folder. Never copy credentials into a file that is saved in git.

## One-time setup

1. Install Python and `uv`, then `uv tool install "portolan-cli[aws]"` and the `source-coop` CLI (0.3.0 or later). `portolan --version` must say 0.9.0.
2. Run `source-coop login` once (a browser opens, or use `source-coop login --port 8400` with an SSH port forward).
3. Add this to `%USERPROFILE%\.aws\config` (create the file if needed):

   ```ini
   [profile source-coop]
   credential_process = source-coop creds
   endpoint_url = https://data.source.coop
   ```

4. In `a-kit\`, copy `local.ps1.example` to `local.ps1` and fill in the two lines (the share folder that holds `CONUS`, `HAWAII`, `SEAK`, `PRUSVI`, and a local work folder with about 200 GB free). `local.ps1` is never committed.
5. Open PowerShell in `a-kit\`. Every command below is `.\publish.ps1 -Stage <name> ...`.

## Stages

| Order | Command | What it does |
|---|---|---|
| 1 | `.\publish.ps1 -Stage check-tools` | Checks tools, credentials, network, free disk and copy speed. Paste the PASTE line to B. |
| 2 | `.\publish.ps1 -Stage layout -Region conus` | Copies the `.tif` files (only) for one region to local disk and prints the year table. Stops on a missing or extra file. |
| 3 | `.\publish.ps1 -Stage add-one -Region conus -Year 2020` | Builds the catalog with one year, as a test. |
| 4 | `.\publish.ps1 -Stage push-dry -Region conus` | Shows what a push would upload. Uploads nothing. |
| 5 | `.\publish.ps1 -Stage push -Region conus -Approved` | Uploads. Only when B says to add `-Approved`. |
| 6 | `.\publish.ps1 -Stage add-all -Region conus` | Adds every year, makes the region thumbnail, and runs the checks. |
| 7 | `.\publish.ps1 -Stage push-dry -Region conus`, then `... push -Region conus -Approved` | Uploads the whole region. |
| 8 | Repeat 2, 6 and 7 for `-Region hi`, `seak`, `prvi` | Same steps for each remaining region. |

Regions are `conus`, `hi`, `seak` and `prvi`. CONUS is about 150 GB. Do the small regions first if disk is tight.

## When something fails

- Every stage is safe to rerun. Run the same command again.
- `AccessDenied` or `403` during a push: run `source-coop creds` once, then rerun the push. It resumes.
- Any other FAIL: send the FAIL and PASTE lines to B and wait.

## What the stages do (for B)

- The catalog lives in `<work>\catalog`. Metadata and `AGENTS.md` files are copied from `a-kit\metadata` and `a-kit\agents` before the first `add`.
- Each year is added with `--datetime <year>-01-01`. `tools\patch_catalog.py` then sets the calendar-year interval, registers the palette thumbnail, and `portolan rm --keep` untracks the baseline item thumbnails before the patcher deletes them. Do not use `portolan rm -f` on an item thumbnail: it deletes the whole item folder.
- `tools\make_thumbnail.py` renders the latest year with the palette stored in the COG.
