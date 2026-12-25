process SDRF_PARSING {
    tag "$sdrf.name"
    label 'process_tiny'

    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/sdrf-pipelines:0.1.5--pyhdfd78af_0' :
        'biocontainers/sdrf-pipelines:0.1.5--pyhdfd78af_0' }"

    input:
    path sdrf

    output:
    path "diann_design.tsv"  , emit: ch_expdesign
    path "diann_config.cfg"  , emit: ch_diann_cfg
    path "*.log"             , emit: log
    path "versions.yml"      , emit: versions

    script:
    def args = task.ext.args ?: ''
    def mod_loc_flag = (params.enable_mod_localization && params.mod_localization) ?
        "--mod_localization '${params.mod_localization}'" : ''
    def diann_version_flag = params.diann_version ? "--diann_version '${params.diann_version}'" : ''

    """
    set -o pipefail
    parse_sdrf convert-diann \\
        -s ${sdrf} \\
        ${mod_loc_flag} \\
        ${diann_version_flag} \\
        $args \\
        2>&1 | tee ${sdrf.baseName}_parsing.log

    # DIA-NN 1.8.x ignores a --monitor-mod that names no --var-mod, such as the UNIMOD:21 that
    # sdrf-pipelines writes for Phospho. Naming it Phospho is not enough either: DIA-NN renames a
    # --var-mod Phospho to UniMod:21, so the sites are never scored and the empirical library drops
    # every phosphopeptide. The monitored --var-mod and its --monitor-mod are both named UniMod:21.
    python <<'EOF'
    import re
    from sdrf_pipelines.converters.diann.modifications import DiannModificationConverter

    with open('diann_config.cfg') as handle:
        config = handle.read()
    find = DiannModificationConverter().find_unimod_by_name
    monitored = set(re.findall(r'--monitor-mod (UNIMOD:\\d+)', config))

    def rename(match):
        accession = find(match.group(1))
        return '--var-mod ' + (accession.replace('UNIMOD', 'UniMod') if accession in monitored else match.group(1)) + ','

    config = re.sub(r'--var-mod ([^,\\s]+),', rename, config)
    config = re.sub(r'--monitor-mod UNIMOD:(\\d+)', r'--monitor-mod UniMod:\\1', config)
    with open('diann_config.cfg', 'w') as handle:
        handle.write(config)
    EOF

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        sdrf-pipelines: \$(parse_sdrf --version 2>/dev/null | awk -F ' ' '{print \$2}')
    END_VERSIONS
    """
}
