#!/usr/bin/env bash
# Download the pinned, licence-checked inputs for one GPU job and verify SHA-256.
# Usage: bash gpu_jobs/fetch_data.sh <JOB_ID> <DATA_ROOT>
# Nothing here is committed to git.
set -euo pipefail
JOB=${1:?job id}
DATA=${2:?data root}
mkdir -p "$DATA"

fetch() {  # url sha256 destination
  local url=$1 sha=$2 dest=$3
  if [ -f "$dest" ] && echo "$sha  $dest" | sha256sum -c --status 2>/dev/null; then
    echo "ok (cached) $dest"; return
  fi
  curl -fL --retry 3 --max-time 1800 -o "$dest.part" "$url"
  echo "$sha  $dest.part" | sha256sum -c --status || { echo "SHA-256 mismatch for $url" >&2; rm -f "$dest.part"; exit 4; }
  mv "$dest.part" "$dest"; echo "ok $dest"
}

HF=https://huggingface.co/datasets
case "$JOB" in
  MED-05)
    # MedQuAD and TREC 2017 LiveQA-Med (both CC BY 4.0), pinned commits
    [ -d "$DATA/MedQuAD" ] || git clone -q https://github.com/abachaa/MedQuAD "$DATA/MedQuAD"
    git -C "$DATA/MedQuAD" checkout -q 577bd37b96c02d1833b2c9eed2de9f96964e96cb
    [ -d "$DATA/LiveQA_MedicalTask_TREC2017" ] || git clone -q https://github.com/abachaa/LiveQA_MedicalTask_TREC2017 "$DATA/LiveQA_MedicalTask_TREC2017"
    git -C "$DATA/LiveQA_MedicalTask_TREC2017" checkout -q 725a2d914e9794afbb897ac2006e3b0c6a7834c4
    echo "23d339357e5a10066542cc1e12f458f7002a8a86731369c8f4a8c4e337bf9ba1  $DATA/MedQuAD/QA-TestSet-LiveQA-Med-Qrels-2479-Answers.zip" | sha256sum -c --status
    unzip -q -o "$DATA/MedQuAD/QA-TestSet-LiveQA-Med-Qrels-2479-Answers.zip" -d "$DATA/liveqa_qrels" ;;
  *) echo "Unknown job $JOB" >&2; exit 2 ;;
esac
