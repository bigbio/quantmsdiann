/*
========================================================================================
    IMPORT LOCAL MODULES/SUBWORKFLOWS
========================================================================================
*/

//
// MODULES: Local to the pipeline
//
include { DIANN_MSSTATS               } from '../modules/local/diann/diann_msstats/main'
include { PRELIMINARY_ANALYSIS        } from '../modules/local/diann/preliminary_analysis/main'
include { PRELIMINARY_ANALYSIS        as TUNE_PRELIMINARY_ANALYSIS   } from '../modules/local/diann/preliminary_analysis/main'
include { ASSEMBLE_EMPIRICAL_LIBRARY  } from '../modules/local/diann/assemble_empirical_library/main'
include { ASSEMBLE_EMPIRICAL_LIBRARY  as TUNE_ASSEMBLE_LIBRARY      } from '../modules/local/diann/assemble_empirical_library/main'
include { INSILICO_LIBRARY_GENERATION } from '../modules/local/diann/insilico_library_generation/main'
include { INFIN_DIA_PRESEARCH         } from '../modules/local/diann/infin_dia_presearch/main'
include { INSILICO_LIBRARY_GENERATION as TUNED_LIBRARY_GENERATION   } from '../modules/local/diann/insilico_library_generation/main'
include { FINE_TUNE_MODELS            } from '../modules/local/diann/fine_tune_models/main'
include { INDIVIDUAL_ANALYSIS         } from '../modules/local/diann/individual_analysis/main'
include { FINAL_QUANTIFICATION        } from '../modules/local/diann/final_quantification/main'
include { QPX_DIANN                    } from '../modules/bigbio/qpx/diann/main'

//
// SUBWORKFLOWS: Consisting of a mix of local and nf-core/modules
//

/*
========================================================================================
    RUN MAIN WORKFLOW
========================================================================================
*/


workflow DIA {
    take:
    ch_file_preparation_results
    ch_expdesign
    ch_diann_cfg
    ch_ms_info // [ *_ms_info.parquet ] from --mzml_statistics, or empty

    main:

    ch_software_versions = channel.empty()

    // Version guard for DDA mode (when explicitly set via param)
    if (params.dda && VersionUtils.versionLessThan(params.diann_version, '2.3.2')) {
        error("DDA mode (--dda) requires DIA-NN >= 2.3.2. Current version: ${params.diann_version}. Use -profile diann_v2_3_2")
    }

    // Version guard for InfinDIA
    if (params.enable_infin_dia && VersionUtils.versionLessThan(params.diann_version, '2.3.0')) {
        error("InfinDIA requires DIA-NN >= 2.3.0. Current version: ${params.diann_version}. Use -profile diann_v2_3_2")
    }
    // InfinDIA builds the library itself, so it replaces both of these library sources
    if (params.enable_infin_dia && (params.speclib || params.enable_fine_tuning)) {
        error("--enable_infin_dia cannot be combined with --speclib or --enable_fine_tuning.")
    }

    // Version guard for scoring mode
    if (params.scoring_mode == 'proteoforms' && VersionUtils.versionLessThan(params.diann_version, '2.0')) {
        error("--proteoforms scoring mode requires DIA-NN >= 2.0. Current version: ${params.diann_version}. Use -profile diann_v2_1_0 or later")
    }

    // Version guard for DIA-NN 2.0+ features
    if ((params.light_models || params.export_quant || params.site_ms1_quant || params.channel_run_norm || params.channel_spec_norm) && VersionUtils.versionLessThan(params.diann_version, '2.0')) {
        def enabled = []
        if (params.light_models) enabled << '--light-models'
        if (params.export_quant) enabled << '--export-quant'
        if (params.site_ms1_quant) enabled << '--site-ms1-quant'
        if (params.channel_run_norm) enabled << '--channel-run-norm'
        if (params.channel_spec_norm) enabled << '--channel-spec-norm'
        error("${enabled.join(', ')} require DIA-NN >= 2.0. Current version: ${params.diann_version}. Use -profile diann_v2_1_0 or later")
    }

    // Version guard for DIA-NN 2.8.0 features
    if ((params.quant_qvalue != null || params.protein_quant_qvalue != null || params.protein_norm) && VersionUtils.versionLessThan(params.diann_version, '2.8.0')) {
        def enabled = []
        if (params.quant_qvalue != null) enabled << '--quant-qvalue'
        if (params.protein_quant_qvalue != null) enabled << '--protein-quant-qvalue'
        if (params.protein_norm) enabled << '--prot-norm'
        error("${enabled.join(', ')} require DIA-NN >= 2.8.0. Current version: ${params.diann_version}. Use -profile diann_v2_8_0_enterprise")
    }

    // Version guard for model fine-tuning
    if (params.enable_fine_tuning && VersionUtils.versionLessThan(params.diann_version, '2.3.2')) {
        error("Model fine-tuning requires DIA-NN >= 2.3.2. Current version: ${params.diann_version}. Use -profile diann_v2_3_2 or later")
    }

    // Protein inference opt-ins are mutually exclusive; default (both off) = DIA-NN standard inference.
    if (params.relaxed_prot_inf && params.no_prot_inf) {
        error("--relaxed_prot_inf and --no_prot_inf are mutually exclusive. Set at most one (default: neither = DIA-NN standard inference).")
    }

    // Enterprise guard: the Knowledge Base (--kb) is only available in the DIA-NN Enterprise build
    if (params.enable_kb && !params.diann_enterprise) {
        error("--enable_kb requires the DIA-NN Enterprise build. Use -profile diann_v2_5_1_enterprise or diann_v2_8_0_enterprise.")
    }
    // Enterprise needs a license: either --diann_license <file> or a key bundled next to the binary
    if (params.enable_kb && !params.diann_license) {
        log.warn "--enable_kb is set without --diann_license. DIA-NN Enterprise requires a license; " +
            "the run will fail unless a license key is present next to the binary in the container."
    }

    // Warn about contradictory normalization flags
    if (!params.normalize && (params.channel_run_norm || params.channel_spec_norm)) {
        log.warn "Both --normalize false (adds --no-norm) and channel normalization flags are set. " +
            "These may conflict — --no-norm disables cross-run normalization while channel normalization requires it."
    }

    ch_searchdb = channel.fromPath(params.database, checkIfExists: true)
        .ifEmpty { error("No protein database found at '${params.database}'. Provide --database <path/to/proteins.fasta>") }
        .first()

    ch_file_preparation_results.multiMap {
        result ->
        meta:   preprocessed_meta(result[0])
        ms_file:result[1]
    }.set { ch_result }

    ch_experiment_meta = ch_result.meta.unique { m -> m.experiment_id }
        .ifEmpty { error("No valid input files found after SDRF parsing. Check your SDRF file and input paths.") }
        .first()

    // Determine DDA mode: true if explicitly set via param OR auto-detected from SDRF
    ch_is_dda = ch_experiment_meta.map { meta ->
        def dda = params.dda || meta.acquisition_method == 'dda'
        if (dda && VersionUtils.versionLessThan(params.diann_version, '2.3.2')) {
            error("DDA mode (detected from SDRF) requires DIA-NN >= 2.3.2. Current version: ${params.diann_version}. Use -profile diann_v2_3_2")
        }
        return dda
    }

    // diann_config.cfg comes directly from SDRF_PARSING (convert-diann)
    // Use as value channel so it can be consumed by all per-file processes
    ch_diann_cfg_val = ch_diann_cfg

    // DIA-NN Enterprise license key (optional). Staged into every DIA-NN process and passed
    // as --license. Empty list when unset, so DIA-NN falls back to a key next to the binary.
    // The key is a per-user secret and must never be committed or pushed.
    ch_diann_license = params.diann_license
        ? Channel.fromPath(params.diann_license, checkIfExists: true).first()
        : []

    //
    // PHASE 0 (optional): FINE-TUNE DL MODELS
    //
    // Per DIA-NN author's recommendation (Vadim Demichev):
    // 1. Run InfinDIA on a subset of files with RT/IM filtering set to Relaxed
    // 2. Fine-tune models using the resulting empirical library
    // 3. Then run the full pipeline from in-silico library generation with tuned models
    //
    // The tuned models feed into INSILICO_LIBRARY_GENERATION at the very start.
    //
    ch_tuned_tokens = Channel.empty()
    ch_tuned_rt     = Channel.empty()
    ch_tuned_im     = Channel.empty()

    if (params.enable_fine_tuning) {
        // Step 0a: Generate a tuning library via InfinDIA on a subset of files
        // Use a deterministic subset (or all files if small dataset) for the tuning search
        tuning_files = ch_file_preparation_results
            .toSortedList{ a, b -> file(a[1]).getName() <=> file(b[1]).getName() }
            .flatMap()
            .take(params.tune_n_files)

        // Run in-silico library generation first (with default models) for the tuning search
        INSILICO_LIBRARY_GENERATION(ch_searchdb, ch_diann_cfg_val, ch_is_dda, [], [], [], ch_diann_license)
        tune_speclib = INSILICO_LIBRARY_GENERATION.out.predict_speclib

        // Run preliminary analysis on the tuning subset to produce .quant files
        TUNE_PRELIMINARY_ANALYSIS(tuning_files.combine(tune_speclib), ch_diann_cfg_val, ch_diann_license)

        // Assemble the tuning empirical library from the subset
        tune_lib_files = tuning_files
            .map { result -> result[1] }
            .collect( sort: { a, b -> file(a).getName() <=> file(b).getName() } )

        TUNE_ASSEMBLE_LIBRARY(
            tune_lib_files,
            ch_experiment_meta,
            TUNE_PRELIMINARY_ANALYSIS.out.diann_quant.collect(),
            tune_speclib,
            ch_diann_cfg_val,
            ch_diann_license
        )
        ch_software_versions = ch_software_versions
            .mix(TUNE_PRELIMINARY_ANALYSIS.out.versions)
            .mix(TUNE_ASSEMBLE_LIBRARY.out.versions)

        // Step 0b: Fine-tune models on the empirical library
        FINE_TUNE_MODELS(
            TUNE_ASSEMBLE_LIBRARY.out.empirical_library,
            ch_searchdb,
            ch_diann_cfg_val,
            ch_diann_license
        )
        ch_software_versions = ch_software_versions
            .mix(FINE_TUNE_MODELS.out.versions)

        ch_tuned_tokens = FINE_TUNE_MODELS.out.tokens
        ch_tuned_rt     = FINE_TUNE_MODELS.out.rt_model
        ch_tuned_im     = FINE_TUNE_MODELS.out.im_model

        // Step 0c: Re-generate in-silico library with tuned models
        TUNED_LIBRARY_GENERATION(
            ch_searchdb,
            ch_diann_cfg_val,
            ch_is_dda,
            ch_tuned_tokens,
            ch_tuned_rt,
            ch_tuned_im,
            ch_diann_license
        )
        ch_software_versions = ch_software_versions
            .mix(TUNED_LIBRARY_GENERATION.out.versions)

        speclib = TUNED_LIBRARY_GENERATION.out.predict_speclib
    }

    //
    // MODULE: INSILICO_LIBRARY_GENERATION (standard, when not fine-tuning)
    //
    if (!params.enable_fine_tuning) {
        if (params.speclib != null && params.speclib.toString() != "") {
            speclib = channel.from(file(params.speclib, checkIfExists: true))
        } else if (params.enable_infin_dia) {
            // InfinDIA searches the MS files directly instead of predicting a library for the whole FASTA
            INFIN_DIA_PRESEARCH(
                ch_file_preparation_results
                    .map { result -> result[1] }
                    .collect( sort: { a, b -> file(a).getName() <=> file(b).getName() } ),
                ch_searchdb, ch_diann_cfg_val, ch_is_dda, ch_diann_license
            )
            ch_software_versions = ch_software_versions.mix(INFIN_DIA_PRESEARCH.out.versions)
            speclib = INFIN_DIA_PRESEARCH.out.library
        } else {
            INSILICO_LIBRARY_GENERATION(ch_searchdb, ch_diann_cfg_val, ch_is_dda, [], [], [], ch_diann_license)
            speclib = INSILICO_LIBRARY_GENERATION.out.predict_speclib
        }
    }

    if (params.skip_preliminary_analysis) {
        // Users who skip preliminary analysis provide mass accuracy and scan window directly
        ch_parsed_vals = channel.value("${params.mass_acc_ms2},${params.mass_acc_ms1},${params.scan_window}")
        indiv_fin_analysis_in = ch_file_preparation_results
            .combine(ch_searchdb)
            .combine(speclib)
            .combine(ch_parsed_vals)
            .map { meta_map, ms_file, fasta, library, param_string ->
                def values = param_string.trim().split(',')
                def new_meta = meta_map + [
                    mass_acc_ms2 : values[0],
                    mass_acc_ms1 : values[1],
                    scan_window  : values[2]
                ]
                return [ new_meta, ms_file, fasta, library ]
            }
        empirical_lib = speclib
    } else {
        //
        // MODULE: PRELIMINARY_ANALYSIS
        //
        if (params.random_preanalysis) {
            preanalysis_subset = ch_file_preparation_results
                .toSortedList{ a, b -> file(a[1]).getName() <=> file(b[1]).getName() }
                .flatMap()
                .randomSample(params.empirical_assembly_ms_n, params.random_preanalysis_seed)
            empirical_lib_files = preanalysis_subset
                .map { result -> result[1] }
                .collect( sort: { a, b -> file(a).getName() <=> file(b).getName() } )
            PRELIMINARY_ANALYSIS(preanalysis_subset.combine(speclib), ch_diann_cfg_val, ch_diann_license)
        } else {
            empirical_lib_files = ch_file_preparation_results
                .map { result -> result[1] }
                .collect( sort: { a, b -> file(a).getName() <=> file(b).getName() } )
            PRELIMINARY_ANALYSIS(ch_file_preparation_results.combine(speclib), ch_diann_cfg_val, ch_diann_license)
        }
        ch_software_versions = ch_software_versions
            .mix(PRELIMINARY_ANALYSIS.out.versions)

        //
        // MODULE: ASSEMBLE_EMPIRICAL_LIBRARY
        //
        // Order matters in DIANN, This should be sorted for reproducible results.
        ASSEMBLE_EMPIRICAL_LIBRARY(
            empirical_lib_files,
            ch_experiment_meta,
            PRELIMINARY_ANALYSIS.out.diann_quant.collect(),
            speclib,
            ch_diann_cfg_val,
            ch_diann_license
        )
        ch_software_versions = ch_software_versions
            .mix(ASSEMBLE_EMPIRICAL_LIBRARY.out.versions)
        // Capture the optimised mass accuracy / scan window for the per-file search.
        //
        // DIA-NN >= 2.5.0 emits an UNRELIABLE "Averaged recommended settings" line in the
        // ASSEMBLE_EMPIRICAL_LIBRARY log: that step combines --use-quant with
        // --individual-mass-acc, which DIA-NN flags as "strongly not recommended" and then
        // falls back to a default MS1 = 20 ppm (far too wide e.g. for Orbitrap Astral),
        // decoupled from the genuine per-run optimisation. So for >= 2.5.0 we read the real
        // optimised values from each PRELIMINARY log ("Recommended MS1 mass accuracy setting"
        // = MS1, "Suggested mass accuracy" = MS2, "Scan window radius set to" = window) and
        // average across runs. DIA-NN < 2.5.0 keeps the (correct, for that format) ASSEMBLE
        // "Averaged recommended settings" line.
        if (VersionUtils.versionAtLeast(params.diann_version, '2.5.0')) {
            ch_parsed_vals = PRELIMINARY_ANALYSIS.out.log
                .map { _meta, log_file ->
                    Double ms1 = null
                    Double ms2 = null
                    Double sw  = null
                    log_file.text.readLines().each { line ->
                        def m1 = line =~ /Recommended MS1 mass accuracy setting:\s*([0-9.]+)/
                        if (m1.find()) ms1 = m1.group(1) as Double
                        def m2 = line =~ /Suggested mass accuracy:\s*([0-9.]+)/
                        if (m2.find()) ms2 = m2.group(1) as Double
                        def ws = line =~ /Scan window radius set to\s*([0-9.]+)/
                        if (ws.find()) sw = ws.group(1) as Double
                    }
                    return [ ms2, ms1, sw ]
                }
                .toList()  // toList (not collect): keep per-run [ms2,ms1,sw] triples; collect() would flatten them
                .map { rows ->
                    def ms2s = rows.collect { it[0] }.findAll { it != null }
                    def ms1s = rows.collect { it[1] }.findAll { it != null }
                    def sws  = rows.collect { it[2] }.findAll { it != null }
                    if (ms2s && ms1s) {
                        def ms2 = ((ms2s.sum() as Double) / ms2s.size()).round(1)
                        def ms1 = ((ms1s.sum() as Double) / ms1s.size()).round(1)
                        def sw  = sws ? Math.round((sws.sum() as Double) / sws.size()) : params.scan_window
                        log.info "DIA-NN >= 2.5.0: optimised mass accuracy from PRELIMINARY logs " +
                                 "(averaged over ${ms1s.size()} run(s)): MS2=${ms2} ppm, MS1=${ms1} ppm, scan window=${sw}"
                        return "${ms2},${ms1},${sw}"
                    }
                    // Calibration could not be parsed -> emit a 0,0,0 sentinel so
                    // INDIVIDUAL_ANALYSIS falls back to the previous reliable value
                    // (SDRF ppm tolerances if annotated, otherwise the param defaults).
                    log.warn "DIA-NN >= 2.5.0: could not parse optimised mass accuracy from PRELIMINARY " +
                             "logs; INDIVIDUAL_ANALYSIS will use SDRF ppm tolerances or mass_acc_ms1/ms2 defaults."
                    return "0,0,0"
                }
        } else {
            // DIA-NN < 2.5.0: the ASSEMBLE "Averaged recommended settings" line is reliable.
            ch_parsed_vals = ASSEMBLE_EMPIRICAL_LIBRARY.out.log
                .map { log_file ->
                    def match = log_file.text.readLines().find { it.contains("Averaged recommended settings") }
                    if (match) {
                        def ms1 = null
                        def ms2 = null
                        def sw  = null
                        def ms1_match = match =~ /MS1 accuracy\s*=\s*([0-9.]+)/
                        if (ms1_match.find()) ms1 = ms1_match.group(1)
                        def ms2_match = match =~ /(?:MS2|Mass) accuracy\s*=\s*([0-9.]+)/
                        if (ms2_match.find()) ms2 = ms2_match.group(1)
                        def sw_match = match =~ /Scan window\s*=\s*([0-9.]+)/
                        if (sw_match.find()) sw = sw_match.group(1)
                        if (ms1 != null && ms2 != null) {
                            return "${ms2},${ms1},${sw ?: params.scan_window}"
                        }
                    }
                    // Calibration could not be parsed -> sentinel, fall back to SDRF/params downstream.
                    log.warn "DIA-NN < 2.5.0: could not parse 'Averaged recommended settings' from the " +
                             "ASSEMBLE log; INDIVIDUAL_ANALYSIS will use SDRF ppm tolerances or mass_acc_ms1/ms2 defaults."
                    return "0,0,0"
                }
        }
        indiv_fin_analysis_in = ch_file_preparation_results
            .combine(ch_searchdb)
            .combine(ASSEMBLE_EMPIRICAL_LIBRARY.out.empirical_library)
            .combine(ch_parsed_vals)
            .map { meta_map, ms_file, fasta, library, param_string ->
                def values = param_string.trim().split(',')
                def new_meta = meta_map + [
                    mass_acc_ms2 : values[0],
                    mass_acc_ms1 : values[1],
                    scan_window  : values[2]
                ]
                return [ new_meta, ms_file, fasta, library ]
            }
        empirical_lib = ASSEMBLE_EMPIRICAL_LIBRARY.out.empirical_library
    }

    //
    // MODULE: INDIVIDUAL_ANALYSIS
    //
    INDIVIDUAL_ANALYSIS(indiv_fin_analysis_in, ch_diann_cfg_val, ch_diann_license)
    ch_software_versions = ch_software_versions
        .mix(INDIVIDUAL_ANALYSIS.out.versions)

    //
    // MODULE: DIANNSUMMARY
    //
    // Order matters in DIANN, This should be sorted for reproducible results.
    // NOTE: ch_results.ms_file contains the name of the ms file, not the path.
    // The next step only needs the name (since it uses the cached .quant)
    // Converting to a file object and using its name is necessary because ch_result.ms_file contains
    // locally, every element in ch_result is a string, whilst on cloud it is a path.
    ch_result
        .ms_file.map { msfile -> file(msfile).getName() }
        .collect(sort: true)
        .set { ms_file_names }

    FINAL_QUANTIFICATION(
        ms_file_names,
        ch_experiment_meta,
        ch_parsed_vals,
        empirical_lib,
        INDIVIDUAL_ANALYSIS.out.diann_quant.collect(),
        ch_searchdb,
        ch_diann_cfg_val,
        ch_diann_license)

    ch_software_versions = ch_software_versions.mix(
        FINAL_QUANTIFICATION.out.versions
    )

    // Only one format is produced per DIA-NN version: parquet (>= 1.9) or TSV (< 1.9)
    diann_main_report = FINAL_QUANTIFICATION.out.main_report_parquet
        .mix(FINAL_QUANTIFICATION.out.main_report_tsv)

    //
    // MODULE: DIANN_MSSTATS — Convert DIA-NN report to MSstats-compatible format
    //
    DIANN_MSSTATS(
        diann_main_report,
        ch_expdesign
    )
    ch_software_versions = ch_software_versions
        .mix(DIANN_MSSTATS.out.versions)

    //
    // MODULE: QPX_DIANN — Convert DIA-NN output to QPX Parquet + MuData (optional)
    //
    qpx_dataset_ch = Channel.empty()
    mudata_ch      = Channel.empty()
    if (params.enable_qpx_export) {
        if (!params.project_accession) {
            error("--project_accession is required when --enable_qpx_export is set (used as the QPX output prefix and PRIDE/PX provenance metadata).")
        }
        ch_sdrf_original = channel.fromPath(params.input, checkIfExists: true).first()
        // qpx keeps only the runs it has MS info for, so the tables are passed only
        // when every run has one (mzML inputs with --mzml_statistics).
        ch_qpx_ms_info = ch_ms_info
            .ifEmpty([])
            .map { files -> [files] }
            .combine(ch_file_preparation_results.count())
            .map { files, runs ->
                if (files && files.size() != runs) {
                    log.warn("QPX export: MS info covers ${files.size()} of ${runs} runs, so feature scans are left empty.")
                }
                files.size() == runs ? files : []
            }
            .first()

        QPX_DIANN(
            diann_main_report,
            FINAL_QUANTIFICATION.out.pg_matrix,
            ch_sdrf_original,
            FINAL_QUANTIFICATION.out.log,
            params.project_accession ?: '',
            // The database the search used. DIA-NN reports no protein sequences, so
            // qpx fills null pg.sequence_coverage, pg.molecular_weight and
            // feature.pg_positions from it for target rows; proteins absent from it
            // (DIA-NN's internal decoys) stay null. ch_searchdb is already a value
            // channel shared with the library and search steps.
            ch_searchdb,
            ch_qpx_ms_info
        )
        ch_software_versions = ch_software_versions.mix(QPX_DIANN.out.versions)
        qpx_dataset_ch = QPX_DIANN.out.qpx_dataset
        mudata_ch      = QPX_DIANN.out.mudata
    }

    emit:
    versions                = ch_software_versions
    diann_report            = diann_main_report
    diann_log               = FINAL_QUANTIFICATION.out.log
    msstats_in              = DIANN_MSSTATS.out.out_msstats
    qpx_dataset             = qpx_dataset_ch
    mudata                  = mudata_ch
}

// remove meta.id to make sure cache identical HashCode
def preprocessed_meta(LinkedHashMap meta) {
    def parameters = [:]
    parameters['experiment_id']                 = meta.experiment_id
    parameters['acquisition_method']            = meta.acquisition_method
    parameters['dissociationmethod']            = meta.dissociationmethod
    parameters['labelling_type']                = meta.labelling_type
    parameters['fixedmodifications']            = meta.fixedmodifications
    parameters['variablemodifications']         = meta.variablemodifications
    parameters['precursormasstolerance']        = meta.precursormasstolerance
    parameters['precursormasstoleranceunit']    = meta.precursormasstoleranceunit
    parameters['fragmentmasstolerance']         = meta.fragmentmasstolerance
    parameters['fragmentmasstoleranceunit']     = meta.fragmentmasstoleranceunit
    parameters['enzyme']                        = meta.enzyme
    parameters['ms1minmz']                      = meta.ms1minmz
    parameters['ms1maxmz']                      = meta.ms1maxmz
    parameters['ms2minmz']                      = meta.ms2minmz
    parameters['ms2maxmz']                      = meta.ms2maxmz

    return parameters
}

/*
========================================================================================
    THE END
========================================================================================
*/
