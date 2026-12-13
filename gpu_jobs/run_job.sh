#!/usr/bin/env bash
# One entry point for hosted GPU jobs on Kaggle, Google Colab and Lightning AI.
#
#   bash gpu_jobs/run_job.sh <JOB_ID>                 # short smoke run (default)
#   APPROVED=yes MODE=full bash gpu_jobs/run_job.sh <JOB_ID>
#
# MODE=full refuses to start unless APPROVED=yes: full runs need the owner's
# approval of job, platform, dataset and budget.
# Outputs go to $OUTPUT_ROOT/<JOB_ID>/<RUN_ID>; rerunning with the same RUN_ID
# resumes from the last checkpoint after a preempted session.
set -euo pipefail
JOB=${1:?usage: run_job.sh <JOB_ID>}
MODE=${MODE:-smoke}
REPO=$(cd "$(dirname "$0")/.." && pwd)

if [ -d /kaggle/working ]; then PLATFORM=kaggle; DEFAULT_OUT=/kaggle/working/runs
elif [ -n "${COLAB_RELEASE_TAG:-}" ] || [ -d /content ]; then PLATFORM=colab
  # Prefer Google Drive (survives runtime resets) when it is mounted.
  if [ -d /content/drive/MyDrive ]; then DEFAULT_OUT=/content/drive/MyDrive/medical-rag-assistant-runs; else DEFAULT_OUT=/content/runs; fi
elif [ -d /teamspace/studios/this_studio ]; then PLATFORM=lightning; DEFAULT_OUT=/teamspace/studios/this_studio/runs
else PLATFORM=other; DEFAULT_OUT=$REPO/outputs/gpu_runs; fi
OUTPUT_ROOT=${OUTPUT_ROOT:-$DEFAULT_OUT}
DATA=${DATA_ROOT:-$OUTPUT_ROOT/data}
RUN_ID=${RUN_ID:-$(git -C "$REPO" rev-parse --short HEAD)-$MODE}
RUN_DIR=$OUTPUT_ROOT/$JOB/$RUN_ID
mkdir -p "$RUN_DIR" "$DATA"

if [ "$MODE" = full ] && [ "${APPROVED:-}" != yes ]; then
  echo "Refusing MODE=full for $JOB without APPROVED=yes (owner approval of job, platform, data, budget)." >&2
  exit 3
fi
case "$MODE" in smoke|full) ;; *) echo "MODE must be smoke or full" >&2; exit 2 ;; esac

{
  echo "{"
  echo "  \"job\": \"$JOB\", \"mode\": \"$MODE\", \"platform\": \"$PLATFORM\","
  echo "  \"git_sha\": \"$(git -C "$REPO" rev-parse HEAD)\", \"started_utc\": \"$(date -u +%FT%TZ)\","
  echo "  \"gpu\": \"$(nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>/dev/null | head -1 || echo none)\","
  echo "  \"disk_free\": \"$(df -h "$OUTPUT_ROOT" | awk 'NR==2{print $4}')\""
  echo "}"
} > "$RUN_DIR/run_env.json"
cat "$RUN_DIR/run_env.json"
nvidia-smi >/dev/null 2>&1 || { echo "No NVIDIA GPU visible; choose a GPU runtime." >&2; exit 5; }

req() { python -m pip install -q -r "$REPO/gpu_jobs/requirements/$1.txt"; python -m pip freeze > "$RUN_DIR/pip_freeze.txt"; }
bash "$REPO/gpu_jobs/fetch_data.sh" "$JOB" "$DATA"
smoke() { [ "$MODE" = smoke ]; }

case "$JOB" in
  MED-05)
    req med05
    cd "$REPO"
    python scripts/dense_liveqa_eval.py --medquad "$DATA/MedQuAD" --liveqa "$DATA/LiveQA_MedicalTask_TREC2017" \
      --qrels-dir "$DATA/liveqa_qrels" --model "${MED_ENCODER:-sentence-transformers/all-MiniLM-L6-v2}" \
      --model-revision "${MED_ENCODER_REVISION:-1110a243fdf4706b3f48f1d95db1a4f5529b4d41}" \
      --output "$RUN_DIR/dense_eval.json" ;;
  *) echo "Unknown job $JOB" >&2; exit 2 ;;
esac
echo "Finished $JOB ($MODE). Artifacts: $RUN_DIR"
