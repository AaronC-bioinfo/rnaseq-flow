#!/usr/bin/env bash
# nf-core/rnaseq secondary check (M4-T08) on the 8 airway samples.
# Start it from the repo root, by hand, inside tmux (it takes hours on the laptop):
#   bash analysis/validation/nfcore/run_nfcore.sh
# Extra options are passed on, e.g. a dry check without running any task:
#   bash analysis/validation/nfcore/run_nfcore.sh -preview
#
# Why the script changes into analysis/validation/nfcore before launching:
#   Nextflow always reads nextflow.config from the launch folder. In the repo root
#   that is OUR pipeline's config (nf-schema 3.1.0, our manifest, params, profiles),
#   which gets merged over nf-core's own config and breaks it (wrong plugin version,
#   "Missing process or function paramsSummaryLog"). This folder has no
#   nextflow.config, so nf-core runs with only its own config plus ours below.
#   Nextflow's .nextflow/ cache and .nextflow.log land here (both are git-ignored);
#   -resume works as long as every run starts through this script.
#
# Options:
#   nextflow run nf-core/rnaseq   run the nf-core pipeline from GitHub (cached by nextflow pull)
#   -r 3.28.0                     pin the pipeline release, so the run can be repeated exactly
#   -profile docker               run every tool in its pinned nf-core container
#   -params-file ...yaml          all pipeline inputs (samplesheet, reference, Salmon-only mode)
#   -c ...nfcore_laptop.config    cap each task at 8 CPUs / 6 GB / 24 h for the WSL laptop
#   -w <repo>/work_nfcore         own work folder, kept apart from our pipeline's work/
#   -resume                       reuse finished tasks if the run stops and is started again
set -euo pipefail

if [[ ! -f main.nf || ! -d analysis/validation/nfcore ]]; then
    echo "Run this from the rnaseq-flow repo root." >&2
    exit 1
fi
REPO=$(pwd)
cd "$REPO/analysis/validation/nfcore"

NXF_AGENT_MODE=false nextflow run nf-core/rnaseq -r 3.28.0 \
    -profile docker \
    -params-file "$REPO/analysis/validation/nfcore/nfcore_params.yaml" \
    -c "$REPO/analysis/validation/nfcore/nfcore_laptop.config" \
    -w "$REPO/work_nfcore" \
    -resume \
    "$@"
