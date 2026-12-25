# bigbio/quantmsdiann: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.4.0] bigbio/quantmsdiann — Valencia - 2026-12-10

### `Added`

- **MS2 scan numbers in the QPX export.** `feature.scan` is filled from the `*_ms_info.parquet` tables when `--mzml_statistics true` produces one for every run. qpx keeps only the runs it has MS info for, so the tables are not passed when some runs have none (for example Bruker `.d` or Thermo `.raw` read natively by DIA-NN); `feature.scan` is then empty ([#152](https://github.com/bigbio/quantmsdiann/pull/152)).
- **Protein sequence columns in the QPX export.** The search database is now passed to the QPX step, so `pg.sequence_coverage`, `pg.molecular_weight` and `feature.pg_positions` are filled (DIA-NN reports no protein sequences, so they were always null). Rows for DIA-NN's internal decoys stay null, as they are not in the FASTA ([#125](https://github.com/bigbio/quantmsdiann/pull/125)).
- Documentation on exporting decoys with `--report_decoys true` (`docs/usage.md`, "Exporting decoys") ([#139](https://github.com/bigbio/quantmsdiann/pull/139)).

### `Changed`

- Bumped `qpx` to `1.4.0` (QPX specification 1.4) via the shared `bigbio/qpx/diann` nf-module, which now installs qpx from Bioconda and runs the BioContainers image instead of PyPI and `ghcr.io/bigbio/qpx`, and no longer passes `--compression`, which qpx 1.4.0 ignores (it always writes zstd). In the QPX output, `additional_scores` and `cv_params` of `feature` and `pg` are structs with one field per score or parameter instead of lists of name/value entries; the precursor and global q-values move from `additional_scores` to the `precursor_qvalue` and `global_qvalue` columns; the scores, parameters and additional intensities keep DIA-NN report columns that were dropped before, such as `Empirical.Quality` and `FWHM`, where the report has them (bigbio/qpx#422); `sample` gains a `factor_<name>` column for each SDRF `factor value[<name>]` and a `<characteristic>_accession` column with the ontology accessions the SDRF gives a characteristic; `pg` gains `anchor_run`, the first run of `grouped_runs`; the dataset adds a `pepmap` view (every protein each target peptidoform maps to), a `protein` view (from the FASTA) and a copy of the SDRF (`<prefix>.sdrf.tsv`); feature ids change ([#152](https://github.com/bigbio/quantmsdiann/pull/152)).
- The default DIA-NN 1.8.1 images are now `ghcr.io/bigbio/diann-public:1.8.1` (Docker) and `oras://ghcr.io/bigbio/diann-public-sif:1.8.1` (Singularity). The BioContainers depot that served the previous Singularity image no longer responds, so every Singularity run on the default version failed at image pull ([#129](https://github.com/bigbio/quantmsdiann/pull/129)).
- **Summary step (pmultiqc):** `msstats_in.csv` is no longer staged into it. pmultiqc then builds the same peptide and protein tables from the DIA-NN report, which it already reads, instead of loading the MSstats CSV, the step's largest memory cost on large datasets. `msstats_in.csv` is still produced and published ([#124](https://github.com/bigbio/quantmsdiann/pull/124)). The step is now retried on an out-of-memory exit (137 or 140) up to twice, with 72 GB × attempt memory ([#122](https://github.com/bigbio/quantmsdiann/pull/122)).
- Synced the nf-core template from **4.1.0** to **4.2.1** (infrastructure files only; no pipeline logic changed): updated `.github/` workflows and composite actions (new `pr-comment.yml` and `fix-linting.yml`, which replace `linting_comment.yml` and `fix_linting.yml`), prettier 3.9.10 in `.pre-commit-config.yaml`, nf-schema 2.7.3 plugin, nft-utils 1.2.1 in `nf-test.config`, `.vscode/extensions.json`, `.nf-test` entries in `.gitignore`, the `multiqc_reports.isBound()` guard in `PIPELINE_COMPLETION`, and the template version in `.nf-core.yml` and the README badge ([#135](https://github.com/bigbio/quantmsdiann/pull/135)).
- Removed the stale `--diann_speclib` references from the documentation. The parameter is named `--speclib` (`nextflow.config`, `nextflow_schema.json`, and the `params.speclib` branch in `workflows/dia.nf` that skips `INSILICO_LIBRARY_GENERATION`); `--diann_speclib` was never read by the pipeline, so anyone following the GUI-flag mapping table in `docs/usage.md` would have their spectral library silently ignored and an in-silico library predicted from the FASTA instead. Passing `--diann_speclib` is flagged by nf-schema parameter validation as unrecognised. The workflow diagram (`docs/images/quantmsdiann_workflow.svg`) now also reads `skip if --speclib` ([#119](https://github.com/bigbio/quantmsdiann/pull/119)).

### `Fixed`

- **QPX q-value cutoff:** the QPX export now converts at the same precursor q-value as the rest of the run (`--precursor_qvalue`, or by default 0.01 for DIA-NN < 2.5 and 0.05 for 2.5 and later). It used a flat 0.05, so with DIA-NN < 2.5 on the defaults the QPX dataset kept features at 5 % FDR while the report and MSstats outputs were filtered at 1 % ([#121](https://github.com/bigbio/quantmsdiann/pull/121)).
- **Calibration in `FINAL_QUANTIFICATION`:** the step now reuses the mass accuracy and scan window that generated the `.quant` files. `--mass-acc`, `--mass-acc-ms1` and `--window` are pipeline-managed in that step and are stripped from `--extra_args` ([#151](https://github.com/bigbio/quantmsdiann/pull/151)).
- DIA-NN steps no longer fail when `diann_config.cfg` contains no modification flags ([#151](https://github.com/bigbio/quantmsdiann/pull/151)).
- Absent SDRF mass tolerances stay unknown when automatic mass-accuracy calibration is enabled and preliminary analysis is run, and the log reports the calibration mode in use instead of a misleading default-tolerance warning. Manual fallback and calibration-failure warnings remain; malformed or incomplete SDRF value/unit pairs are rejected in either mode ([#151](https://github.com/bigbio/quantmsdiann/pull/151)).
- The pmultiqc version is recorded in `versions.yml`. The `bigbio/pmultiqc` module called `multiqc --pmultiqc_version`, which MultiQC 1.35 rejects, so the version was empty; it now calls `--pmultiqc-version` ([#151](https://github.com/bigbio/quantmsdiann/pull/151)).
- **InfinDIA:** `--enable_infin_dia` passed `--infin-dia`, which is not a DIA-NN option, to the in-silico library step. DIA-NN ignored it and predicted a library for the whole FASTA. A new `INFIN_DIA_PRESEARCH` step now runs `--pre-search` on the MS files, and its library replaces the predicted one. `--enable_infin_dia` now stops with an error when combined with `--speclib` or `--enable_fine_tuning` ([#148](https://github.com/bigbio/quantmsdiann/pull/148)).
- **In-silico library ignored the SDRF m/z range** ([#142](https://github.com/bigbio/quantmsdiann/issues/142)). `INSILICO_LIBRARY_GENERATION` appended `--min/max-pr-mz` and `--min/max-fr-mz` from the params after the SDRF-derived flags in `diann_config.cfg`; DIA-NN keeps the last value of a repeated flag, so the params defaults (400-2400 precursor m/z) always won, while the per-run steps used the SDRF range. The SDRF range now takes precedence and the params fill in only a limit the SDRF does not give (logged when skipped) ([#144](https://github.com/bigbio/quantmsdiann/pull/144)).
- **`-resume` re-ran the DIA-NN steps on every launch** ([#143](https://github.com/bigbio/quantmsdiann/issues/143)). `PRELIMINARY_ANALYSIS`, `ASSEMBLE_EMPIRICAL_LIBRARY` and `INDIVIDUAL_ANALYSIS` (`VersionUtils.isNativeRawMode`) and `FINAL_QUANTIFICATION` and `DIANN_MSSTATS` (`VersionUtils.resolvePrecursorQvalue`) passed the whole `params` map from their script blocks, so Nextflow hashed every parameter, including the launch-time `trace_report_suffix`. The helpers now take only the two values they read ([#145](https://github.com/bigbio/quantmsdiann/pull/145)).
- Parameters are now validated against `nextflow_schema.json` at start-up (`UTILS_NFSCHEMA_PLUGIN` was vendored but never called), and the run stops when a parameter name from an older release is set (e.g. `--diann_extra_args`, `--diann_normalize`, `--protein_level_fdr_cutoff`), naming its replacement. Before, such keys were dropped silently and the defaults were used ([#132](https://github.com/bigbio/quantmsdiann/issues/132)) ([#133](https://github.com/bigbio/quantmsdiann/pull/133)).
- **Native `.raw`/`.d` staging:** `PRELIMINARY_ANALYSIS`, `INDIVIDUAL_ANALYSIS` and `ASSEMBLE_EMPIRICAL_LIBRARY` no longer use `stageInMode 'copy'`, which copied every input (including the predicted spectral library) into every task; only the MS file is now materialised in place. On a 145-file run this removed ~18.7 TB of duplicated library copies ([#126](https://github.com/bigbio/quantmsdiann/pull/126)).
- **PR comment poster and webhook URL:** `pr-comment.yml` posts with a write token but took the PR number and the sticky-comment header from the producer's artifact, which a fork PR controls. A fork PR could therefore comment on any PR of the repository, either by naming its number or by putting a newline and a second `pr_number=` line in `header.txt`. The header must now be a plain identifier, and the comment is posted only when the named PR's head commit is the commit of the triggering run, which also skips results a newer push has made stale. The start-up parameter summary added in this release would also print `hook_url` (a Slack or Teams webhook URL that lets anyone post to the channel) when it is set; it is now excluded with `validation.summary.hideParams` ([#141](https://github.com/bigbio/quantmsdiann/pull/141)).
- **Singularity CI:** the `Singularity [...]` jobs of `extended_ci.yml` failed in `Install Singularity with defaults` since `ubuntu-latest` moved to Ubuntu 26.04: singularity-ce 4.0.0, which the action builds from source, does not compile with C23, that compiler's default (`starter.h: cannot use keyword 'false' as enumeration constant`). The job now runs on `ubuntu-24.04`, where it last passed ([#146](https://github.com/bigbio/quantmsdiann/pull/146)).
- **Bruker archives with nested directories:** `DECOMPRESS` finds the `.d` directory at any depth of the archive. It only looked at the top level, so archives that keep the directories above it, such as the `.d.zip` files of the Proteomic Data Commons, failed with ``Missing output file(s) `*.d` ``. An archive with several `.d` directories now stops with an error that lists them. The `.d` of a `run.d.tar.gz` is named `run.d` instead of `run.d.d`.
- **PTM site localization with DIA-NN 1.8.1:** `--enable_mod_localization` had no effect. sdrf-pipelines writes `--var-mod Phospho,79.966331,STY` with `--monitor-mod UNIMOD:21`, and DIA-NN 1.8.1 ignores a `--monitor-mod` that names no `--var-mod`, so the report had no `PTM.*` columns. `SDRF_PARSING` now names the monitored modification `UniMod:21` in both flags of `diann_config.cfg`, so that DIA-NN scores its sites.

### `Dependencies`

| Dependency           | Old version | New version |
| -------------------- | ----------- | ----------- |
| `qpx`                | 1.1.2       | 1.4.0       |
| `pmultiqc`           | 0.0.47      | 0.0.48      |
| `nf-schema` (plugin) | 2.6.1       | 2.7.3       |
| nf-core template     | 4.1.0       | 4.2.1       |

## [2.3.0] bigbio/quantmsdiann — Guangzhou - 2026-08-14

### `Added`

- nf-test coverage for the `bigbio/pmultiqc` module (`main.nf.test`, `multiqc_config.yml`, plus `nextflow.config` variants for the `diann` and `quantms` plugins).

### `Changed`

- Migrated the DIA-NN → QPX export to the shared `bigbio/qpx/diann` nf-module (qpx **1.1.2**, container `ghcr.io/bigbio/qpx:1.1.2`). The local `modules/bigbio/qpx/` module and its tests were removed; qpx 1.1.x flattens the protein-group Parquet schema and ships updated converters.
- Replaced the local `modules/local/pmultiqc/` module with the shared `bigbio/pmultiqc` nf-module (pmultiqc **0.0.47**). The MultiQC flags previously hard-coded in the local module (`--quantms-plugin`, `--disable-table`, `--ignored-idxml`, `--contaminant-affix`, `--config`) moved into `ext.args` in `conf/modules` — behaviour-preserving.
- Recorded the nf-core template version as **4.1.0** in `.nf-core.yml` (matching quantms), so the `template-version-comment` workflow no longer flags the template as outdated.

### `Fixed`

- **XIC export (`--export_xic`):** the `--xic` flag and `_xic/*.parquet` staging moved from `FINAL_QUANTIFICATION` to `INDIVIDUAL_ANALYSIS`, where DIA-NN actually emits the XIC traces; `--out ./` is now passed so the per-run `_xic/*.parquet` files land in the work directory and are published (`optional: true`). See [vdemichev/DiaNN#1260](https://github.com/vdemichev/DiaNN/issues/1260).

### `Dependencies`

| Dependency | Old version | New version |
| ---------- | ----------- | ----------- |
| `qpx`      | 1.0.2       | 1.1.2       |
| `pmultiqc` | 0.0.44      | 0.0.47      |

## [2.2.0] bigbio/quantmsdiann — Chongqing - 2026-06-16

### `Added`

- New `--strip_unknown_mods` parameter (default `false`) that adds `--strip-unknown-mods` to the DIA-NN steps. Some declared variable modifications are not built into the DIA-NN deep-learning predictor — for example **Oxidation on proline**. During in-silico library generation DIA-NN **silently skips** those precursors (logged as `skipping N precursors, unrecognised modifications`), so they never enter the library and are never identified. Enabling `--strip_unknown_mods` forces DIA-NN to predict spectra/RTs/IMs for them so they are retained and searchable; it is a no-op when every declared modification is already recognised. Documented under [Where each GUI flag goes](docs/usage.md) and [Common pitfalls](docs/usage.md).
- New protein-inference parameters `relaxed_prot_inf` and `no_prot_inf` (both default `false`, mutually exclusive). By default the pipeline now uses DIA-NN's **standard** protein inference (no flag) in INDIVIDUAL_ANALYSIS + FINAL_QUANTIFICATION, matching DIA-NN's documented default. `relaxed_prot_inf` adds `--relaxed-prot-inf` (FragPipe/Spectronaut-style grouping); `no_prot_inf` adds `--no-prot-inf` (reuse the empirical-library inference). This replaces the previously hardcoded `--relaxed-prot-inf` (INDIVIDUAL_ANALYSIS) and `--no-prot-inf` (FINAL_QUANTIFICATION).
- DIA-NN **2.5.1** (academic) version profile `-profile diann_v2_5_1` (container `ghcr.io/bigbio/diann:2.5.1`).
- **DIA-NN Enterprise (2.5.1) support** via `-profile diann_v2_5_1_enterprise` (container `ghcr.io/bigbio/diann-enterprise:2.5.1`). New `--enable_kb` flag adds the Enterprise Knowledge Base (`--kb`) to the first-pass search to boost identifications (mainly human data); it is gated to the Enterprise build and **on by default** under the `diann_v2_5_1_enterprise` profile (disable with `--enable_kb false`). New `--diann_license <file>` stages the Enterprise license key into each DIA-NN step as `--license`, with fallback to a key bundled next to the binary when unset. The license key is a per-user secret and is never committed or bundled into the shared image.

### `Changed`

- Removed the stale `diann_extra_args` references. The parameter was renamed to `extra_args`, but the documented worked example still used the old name — which is silently ignored, so flags such as `--smart-profiling`/`--peak-center` were dropped. The worked example now uses `extra_args`, and passing `diann_extra_args` is flagged by nf-schema parameter validation as unrecognised. Use `extra_args` (or, better, the dedicated parameters where they exist).
- Documentation: clarified DIA-NN container licensing. Only DIA-NN 1.8.1 is publicly redistributable (pulled from BioContainers as the default); releases from 1.9 onward must be built locally from the [quantms-containers](https://github.com/bigbio/quantms-containers) recipes and tagged `ghcr.io/bigbio/diann:<version>` so the matching `-profile diann_v<version>` resolves them. Added the missing DIA-NN 2.5.0 row to the README support table.
- QPX export now publishes the Parquet dataset files and the `.h5mu` MuData file directly under `results/qpx/`, removing the intermediate `qpx/qpx_output/` subfolder. The `bigbio/qpx` module emits the dataset as `qpx_output/*` files (bigbio/nf-modules#39) so `publishDir` can flatten them.
- `--precursor_qvalue` default is now **version-aware**: unset resolves by `--diann_version` to `0.01` (1%) for DIA-NN < 2.5 and `0.05` (5%) for >= 2.5, matching DIA-NN's recommended precursor q-value. An explicit `--precursor_qvalue` always overrides and is never replaced by the version default. Applies to both the DIA-NN main report (`--qvalue`) and the MSstats input; the matrix thresholds (`--matrix_qvalue`, `--matrix_spec_q`) are unchanged.
- `--performance_mode` now defaults to **`false`**. The DIA-NN calibration speed flags `--min-corr 2 --corr-diff 1 --time-corr-only` can drop identifications on some data (per DIA-NN guidance) and are now opt-in. `--quick_mass_acc` is unchanged (still `true`).
- **QuantUMS** is now used by default for DIA-NN >= 1.9.2 (`--quantums true`, DIA-NN's recommended quantification). Set `--quantums false` to fall back to legacy quantification (adds `--direct-quant`). New `--quantums_sel_runs` (default `20`, maps to `--quant-sel-runs N`) auto-selects N runs to optimise QuantUMS parameters, keeping QuantUMS fast on large cohorts; the QuantUMS tuning flags are gated by DIA-NN version and only applied when QuantUMS is active.

### `Fixed`

- **Multi-residue modification sites are no longer silently dropped** (via the sdrf-pipelines 0.1.5 bump below). `parse_sdrf convert-diann` in 0.1.4 emitted multi-residue sites comma-separated (e.g. `Phospho,79.966331,S,T,Y`), which DIA-NN truncated to the first residue only (`S`) — dropping pT/pY (confirmed on PXD049692) and any modification spanning multiple residues. 0.1.5 concatenates sites (`S,T,Y` → `STY`, `M,P` → `MP`).
- Mass accuracy handling for DIA-NN >= 2.5.0: when `--mass_acc_automatic` is set, the optimised MS1/MS2 mass accuracy is now read back from the `PRELIMINARY_ANALYSIS` logs and reused in later passes. When calibration can't be parsed, the pipeline falls back to the SDRF-declared tolerances and then to the `--mass_acc_ms2`/`--mass_acc_ms1` defaults (now `20`/`10` ppm). The fallback order is `calibration > SDRF ppm > defaults` (auto on) or `SDRF ppm > defaults` (auto off).
- Per-run mass-accuracy triples are now collected with `toList()` instead of `collect()`, fixing channel cardinality when staging the per-run values.
- The Enterprise Knowledge Base (`--kb`) and the QuantUMS tuning flags are now registered in the centralized `lib/BlockedFlags.groovy` registry so they can't be smuggled in twice via `--extra_args`, and the schema defaults were synced to match.

### `Dependencies`

| Dependency       | Old version | New version |
| ---------------- | ----------- | ----------- |
| `sdrf-pipelines` | 0.1.4       | 0.1.5       |

## [2.1.0] bigbio/quantmsdiann — Sao Pablo - 2026-05-05

### `Added`

- Optional PRIDE Archive download via [pridepy](https://github.com/PRIDE-Archive/pridepy) (`--pridepy_download`). Downloads raw files before analysis using Globus, FTP, or Aspera. Controlled by `--pridepy_protocol` and `--aspera_maximum_bandwidth`.
- `--mzml_convert` parameter to control Thermo `.raw` conversion. Default (unset) auto-selects based on `--diann_version`: converts via ThermoRawFileParser for DIA-NN < 2.1.0, passes `.raw` natively to DIA-NN for >= 2.1.0. Explicit `true` forces conversion (useful for `--mzml_statistics` or to work around DIA-NN Thermo reader issues like [DiaNN#1468](https://github.com/vdemichev/DiaNN/issues/1468)); explicit `false` requires DIA-NN >= 2.1.0 and skips TRFP entirely (closes [#66](https://github.com/bigbio/quantmsdiann/issues/66)).
- Schema-level enum validation for `--local_input_type`, with a matching runtime guard in `CREATE_INPUT_CHANNEL` that fails fast and lists the supported values when an unknown type is supplied under `--root_folder`.
- Bruker `.d` archive variants `d.tar`, `d.tar.gz`, and `d.zip` as accepted `--local_input_type` values; archives are decompressed automatically by the workflow.
- Support for [QPX](https://github.com/bigbio/qpx) file format as a first-class output of the pipeline (Parquet + MuData `.h5mu`).
- **QPX export (experimental)**: convert DIA-NN outputs to [QPX Parquet](https://github.com/bigbio/qpx) + [MuData](https://mudata.readthedocs.io/) `.h5mu` in a single step — enabled with `--enable_qpx_export`
- Parameters: `--project_accession`
- New module: `QPX_EXPORT` (`modules/bigbio/qpx/`)
- New test profile: `test_dia_qpx`
- New output directory: `results/qpx/` (Parquet dataset + `.h5mu`)
- SCIEX `.wiff` + `.wiff.scan` format support via [WiffConverter](https://github.com/bigbio/quantms-containers) (`ghcr.io/bigbio/wiffconverter:0.10`). New module `WIFF_CONVERT` (`modules/local/utils/wiff_convert/`) routes `.wiff` files through wiff-to-mzML conversion in `FILE_PREPARATION`. Uses the `IsWiff` and `Associated_URI` columns now emitted by `parse_sdrf convert-diann` (sdrf-pipelines >= 0.1.4) to detect wiff rows and pair each `.wiff` with its `.wiff.scan` companion file. `wiff` is also accepted as a `--local_input_type`.

### `Changed`

- Default for `--local_input_type` switched from `mzML` to `raw` to match the typical local-input flow (SDRF-referenced `.raw` files staged via `--root_folder`). **Migration:** users who point `--root_folder` at a local mzML cache must now pass `--local_input_type mzML` explicitly.
- Default for `--reindex_mzml` switched from `true` to `false`. ThermoRawFileParser and the wiff converter both emit indexed mzML, and DIA-NN handles unindexed mzML on its own, so the OpenMS `FileConverter` step is redundant in the common flow. **Migration:** users who feed pre-built mzML files that may be unindexed should pass `--reindex_mzml true` explicitly.
- `ASSEMBLE_EMPIRICAL_LIBRARY` resource scaling in `conf/pride_codon_slurm.config` simplified: the manual `Math.min` clamps were removed because `resourceLimits` already caps memory and cpus.
- `--input` is now restricted to files with the `.sdrf.tsv` extension (schema pattern `^\S+\.sdrf\.tsv$`). Inputs ending in `.sdrf`, `.tsv`, or `.csv` are rejected at startup by nf-schema validation. **Migration:** rename existing samplesheets (e.g. `experiment.tsv` → `experiment.sdrf.tsv`); users with `.csv` inputs must convert to TSV beforehand. The `SAMPLESHEET_CHECK` module no longer carries the in-process pandas-based CSV→TSV conversion or `.sdrf → .sdrf.tsv` renaming, since the file extension is now guaranteed by the schema.
- Default for `--enable_qpx_export` flipped from `true` to `false`. QPX export is now opt-in; supply `--enable_qpx_export` together with `--project_accession` to enable it.

### `Fixed`

- DIA-NN per-file processes (`PRELIMINARY_ANALYSIS`, `INDIVIDUAL_ANALYSIS`, `ASSEMBLE_EMPIRICAL_LIBRARY`) now use `stageInMode 'copy'` when native `.raw` mode is active. DIA-NN's native Thermo reader fails when `.raw` files are staged as symlinks (Thermo SDK limitation); the copy-mode closure only kicks in for DIA-NN >= 2.1.0 with `--mzml_convert != true`.

### `Dependencies`

| Dependency        | Old version | New version                             |
| ----------------- | ----------- | --------------------------------------- |
| `sdrf-pipelines`  | 0.1.2       | 0.1.4                                   |
| `quantms-utils`   | 0.0.29      | 0.0.30                                  |
| `qpx` (container) | —           | `biocontainers/qpx:1.0.2--pyhdfd78af_1` |

## [2.0.0] bigbio/quantmsdiann — Rome - 2026-04-18

### `Added`

- DDA analysis mode support (requires DIA-NN >= 2.3.2), auto-detected from SDRF or set via `--dda`
- DIA-NN 2.3.2 and 2.5.0 version profiles (`-profile diann_v2_3_2`, `-profile diann_v2_5_0`)
- DIA-NN 2.5.0 support: up to 70% more protein IDs, deep learning model fine-tuning and selection
- Optional integrated fine-tuning step (`--enable_fine_tuning`): trains RT/IM/fragment models on a file subset before the main analysis, then regenerates the in-silico library with tuned models — no need for two separate pipeline runs
- Fine-tuning parameters: `--tune_n_files`, `--tune_fr`, `--tune_lr`
- Support for user-provided fine-tuned models via `--extra_args` (`--tokens`, `--rt-model`, `--fr-model`, `--im-model`)
- Scoring mode parameter (`--scoring_mode`): `generic` (default), `proteoforms` (proteogenomics/variant detection, >= 2.0), `peptidoforms` (PTM analysis)
- Amino acid equivalence parameter (`--aa_eq`) for entrapment FDR benchmarks (maps to `--aa-eq`)
- FDR controls: `--precursor_qvalue`, `--matrix_qvalue`, `--matrix_spec_q` replacing the misleadingly named `protein_level_fdr_cutoff`
- Channel normalization flags: `--channel_run_norm`, `--channel_spec_norm` for multiplexing workflows (plexDIA/SILAC)
- InfinDIA support: `--enable_infin_dia`, `--pre_select` for ultra-large search spaces (DIA-NN >= 2.3.0)
- Fragment-level export: `--export_quant` for parquet fragment data (DIA-NN >= 2.0)
- MS1 PTM quantification: `--site_ms1_quant` (DIA-NN >= 2.0)
- Skip preliminary analysis: `--skip_preliminary_analysis` to use a provided spectral library directly
- Centralized blocked-flags registry (`lib/BlockedFlags.groovy`) with documented rationale for each blocked flag
- Version guards for all DIA-NN version-dependent features with clear error messages
- `VersionUtils.groovy` for semantic version comparison (replaces fragile string comparisons)
- Log capture via `tee` fallback in all DIA-NN modules for robust log handling across versions
- CI: `test_dda` and `test_dia_skip_preanalysis` test profiles
- `CITATION.cff` for standardized citation metadata

### `Changed`

- Removed `diann_` prefix from all user-facing parameters (e.g., `--diann_report_decoys` → `--report_decoys`, `--diann_normalize` → `--normalize`)
- Removed `diann_no_peptidoforms` parameter (superseded by `--scoring_mode`)
- Separated FINAL_QUANTIFICATION report output into parquet and TSV channels (DIA-NN >= 1.9 produces parquet)
- Matrix/stats outputs in FINAL_QUANTIFICATION now `optional: true` for DIA-NN 2.x compatibility
- Decoupled container engine from DIA-NN version configs (engine selected via `-profile`, not version config)
- Removed hardcoded DIA-NN container from `pride_codon_slurm.config`
- `--parent` flag blocked in all DIA-NN modules (container-managed model path)
- Updated Zenodo DOI to 10.5281/zenodo.19437128

### `Removed`

- `tdf2mzml` module and all references (Bruker .d files handled natively by DIA-NN >= 2.0)
- `protein_level_fdr_cutoff` parameter (replaced by `precursor_qvalue`)
- `diann_no_peptidoforms` parameter (replaced by `scoring_mode`)

### `Fixed`

- DIA-NN log file handling for versions >= 2.x that don't produce `*.log.txt` files
- `DIANN_MSSTATS` receiving both parquet and TSV when both exist (now only one format reaches downstream)
- Missing blocked flags: `--no-prot-inf` in ASSEMBLE/INDIVIDUAL/FINAL, `--channel-run-norm`/`--channel-spec-norm` in FINAL, `--var-mod`/`--fixed-mod`/`--channels` in INSILICO
- Unnecessary `.first()` warning on `ch_sdrf` value channel
- `--out` added to in-silico library generation to produce a log file with DIA-NN 2.3.2
- Calibration log parsing updated for DIA-NN 2.5.0 format changes

### `Dependencies`

| Dependency            | Version   |
| --------------------- | --------- |
| `nextflow`            | >=25.04.0 |
| `dia-nn`              | 1.8.1+    |
| `thermorawfileparser` | 2.0.0.dev |
| `sdrf-pipelines`      | 0.1.2     |
| `pmultiqc`            | 0.0.44    |
| `quantms-utils`       | 0.0.29    |

---

## [1.0.0] bigbio/quantmsdiann - 2026-04-03

Initial release of the standalone DIA-NN quantitative proteomics pipeline, refactored from [bigbio/quantms](https://github.com/bigbio/quantms).

### `Added`

- Complete DIA-NN-based proteomics analysis pipeline built following nf-core guidelines
- Multi-format input support: Thermo RAW, mzML, Bruker .d, and .dia files
- DIA-NN version management with support for versions 1.8.1, 2.1.0, and 2.2.0
- In-silico spectral library generation with configurable parameters
- Preliminary analysis with automatic mass accuracy calibration
- Empirical library assembly from DIA-NN .quant files
- Individual file analysis with per-file DIA-NN settings from SDRF
- Final quantification with protein-group, precursor, and gene-group matrices
- MSstats-compatible output generation (format conversion, no MSstats analysis)
- Quality control reporting via pmultiqc with interactive dashboards
- SDRF-driven experimental design with automatic parameter extraction
- Comprehensive CI/CD with test profiles for multiple DIA-NN versions

### `Dependencies`

| Dependency            | Version   |
| --------------------- | --------- |
| `nextflow`            | >=25.04.0 |
| `dia-nn`              | 1.8.1     |
| `thermorawfileparser` | 2.0.0.dev |
| `sdrf-pipelines`      | 0.1.2     |
| `pmultiqc`            | 0.0.43    |
| `quantms-utils`       | 0.0.28    |
