#!/bin/bash
# =============================================================================
# ComfyUI provisioning script for Vast.ai (vastai/comfy template)
# Workflows:  [OBVPM]      obvpm Timeline  (h3_obvpm_timeline_r2v_v0_1_4)
#             [SEEDHUNTER] Seed Hunter v3.5 (H3_Seed_Hunter_v3_5 - FoxFurEssence)
#             [BOTH]       needed by both workflows
#
# Template environment variables:
#   CIVITAI_TOKEN   - required for Civitai downloads (LoRAs / models below)
#   HF_TOKEN        - optional (only needed for gated/private HF repos)
#   CIVITAI_HOST    - optional, defaults to civitai.red (use civitai.com if needed)
#   COMFYUI_VERSION - optional: latest (default) | a release tag such as v0.47.0 | skip
#                     Seed Hunter v3.5 was saved with ComfyUI core 0.47.0, and the
#                     template image ships v0.43.0, so the script updates ComfyUI first.
#   MAX_PARALLEL    - optional, number of parallel downloads (default 4)
#   PROGRESS_INTERVAL - optional, seconds between download status lines (default 30)
#
# Plan for roughly 100 GB of disk (all active model entries below).
# Re-runs are cheap: existing files are skipped.
# Log: /workspace/provision.log
# =============================================================================
set -uo pipefail

mkdir -p /workspace
exec > >(tee -a /workspace/provision.log) 2>&1
echo "=== Provisioning (H3 Video) started: $(date) ==="

COMFY="/workspace/ComfyUI"
CIVITAI_HOST="${CIVITAI_HOST:-civitai.red}"
COMFYUI_VERSION="${COMFYUI_VERSION:-latest}"
MAX_PARALLEL="${MAX_PARALLEL:-4}"
PROGRESS_INTERVAL="${PROGRESS_INTERVAL:-30}"
STATE_DIR="/workspace/.provision"
mkdir -p "$STATE_DIR"
FAIL_FILE="$STATE_DIR/failed.$$"
: > "$FAIL_FILE"

# Use the ComfyUI venv if the template provides one
if [ -f /venv/main/bin/activate ]; then
    # shellcheck disable=SC1091
    source /venv/main/bin/activate
fi

# ---------------------------------------------------------------------------
# Hugging Face files
# Format: "target dir below models/|url|optional filename to save as"
# Comment out (#) what you don't need, or swap entries to try other checkpoints.
# ---------------------------------------------------------------------------

COMFY_ORG="https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main"
KIJAI_EXP="https://huggingface.co/Kijai/MiniMax-H3-experimental/resolve/main"
LBH_UPSCALER="https://huggingface.co/LBH-123-AI/Minimax_h3_latent_Upscaler/resolve/main"

HF_FILES=(
    # ---- diffusion models ---------------------------------------------------
    "diffusion_models|https://huggingface.co/OliviaRossi/Minimax-h3_Singularity-x-10Eros-Max_PRISM/resolve/main/PRISM_DMAD_PDMD_int8.safetensors"

    # [SEEDHUNTER] default model of the workflow (FL2VA); also embedded in the obvpm workflow
    #"diffusion_models|${COMFY_ORG}/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors"
    # [SEEDHUNTER, optional] TriPRISM finetune, recommended realism finetune of the Seed Hunter author
    #"diffusion_models|https://huggingface.co/OliviaRossi/Minimax-H3-Sulphur3-10Erosmax-SingularityV2-TriPrism-TurboFusion/resolve/main/Sulphur3_10ErosMax_SingularityV2_TriPRISM_TurboFusion_realism_int8_convrot.safetensors"

    # ---- text encoder -------------------------------------------------------
    # [BOTH] default text encoder of both workflows
    "text_encoders|${COMFY_ORG}/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors"

    # ---- VAEs ---------------------------------------------------------------
    # [BOTH] audio VAE
    "vae|${COMFY_ORG}/vae/minimax_h3_audio_vae_fp32.safetensors"
    # [OBVPM] default video VAE (Seed Hunter lists it too)
    "vae|${COMFY_ORG}/vae/minimax_h3_video_vae_fp16.safetensors"
    # [SEEDHUNTER] default video VAE: Kijai's int8 convrot VAE (faster than the fp16 one)
    "vae|${KIJAI_EXP}/minimax_h3_video_vae_int8_convrot.safetensors"

    # ---- latent upscaler ----------------------------------------------------
    # [BOTH] 3D latent upscaler (Seed Hunter: Latent Upscale Model Loader, obvpm: H3 Latent Upscaler 3D)
    "latent_upscale_models|${LBH_UPSCALER}/minimax_h3_latent_upscaler_3d_conv_v1/minimax_h3_latent_upscaler_3d_conv_v1_fp16.safetensors"

    # ---- live preview decoder -----------------------------------------------
    # [SEEDHUNTER] TAE for the "Model Preview Override" node (cleaner previews)
    "vae_approx|https://huggingface.co/Kijai/MiniMax-H3-TAE/resolve/main/vae_approx/taeh3.safetensors"

    # ---- turbo / distillation LoRAs -----------------------------------------
    "loras/h3|https://huggingface.co/drbaph/MiniMax-H3-Turbo-Lora-ComfyUI/resolve/main/minimax_h3_turbo_v4_step600_ema_pruned_comfyui.safetensors"

    # ---- Google FACE REFINE workflow ----------------------------------------
	"loras|https://huggingface.co/fal/MiniMax-H3-Realism-People-LoRA/resolve/main/h3-realism-people-t2v-i2v-r2v.safetensors"
	"ultralytics/bbox|https://huggingface.co/Bingsu/adetailer/resolve/main/face_yolov8m.pt"
	"upscale_models|https://huggingface.co/dtarnow/UPscaler/resolve/main/RealESRGAN_x2plus.pth"	
    
	# ---- Motion Context ----------------------------------------	
	"loras|https://huggingface.co/Alissonerdx/Minimax-H3-ComfyUI/resolve/main/loras/minimax_h3_lms_v1.0_r64.safetensors"
)

# ---------------------------------------------------------------------------
# Civitai LoRAs  ->  models/loras
# Format: "name|version ID"   (the number after ?modelVersionId= in the URL)
# ---------------------------------------------------------------------------
CIVITAI_LORAS=(
    # sample: https://civitai.red/models/1234567/example-h3-lora?modelVersionId=7654321
    "[MMH3] Mystic XXX|3416478"
	"HMPussy - Pussy/Anus LoRA for MiniMax H3|3436891"	
	"Motion Booster fl2va|3228867"
	#"Realism Slider|3421124"
	"Better Human Motion|3256084"
	#"Minimax - Cumshot|3290361"
	#"CUM : The LG Cum Slider (H3)|3382694"
	"HMPenis - Penis/Cock LoRA for MiniMax H3|3247473"
)

# ---------------------------------------------------------------------------
# Civitai model FILES that go into another folder (e.g. diffusion models)
# Format: "name|version ID|target dir below models/|regex that picks the file"
# A version can hold several files (e.g. int8 + bf16); the regex is matched against
# the file names (case-insensitive) and the first match is downloaded.
# ---------------------------------------------------------------------------
CIVITAI_MODELS=(
    # sample: https://civitai.red/models/1234567/example-h3-finetune?modelVersionId=7654321
    #"Example H3 finetune (int8)|7654321|diffusion_models|int8"
)

# ---------------------------------------------------------------------------
# Custom nodes
# ---------------------------------------------------------------------------
CUSTOM_NODES=(
    # [ALL]
    "https://github.com/kijai/ComfyUI-KJNodes"
    "https://github.com/rgthree/rgthree-comfy"

    # [GOOGLE with FACE REFINE]
	"https://github.com/javawock7618/ComfyUI-H3-Refiner"

    # [MOTION CONTEXT FL2VA]
	"https://github.com/NikoDemon80/ComfyUI-H3-Motion-Context"
	"https://github.com/NikoDemon80/ComfyUI-Image-Oasis"
	"https://github.com/yolain/ComfyUI-Easy-Use"
	"https://github.com/PGCRT/CRT-Nodes"
	"https://github.com/bbaudio-2025/Comfyui-MMH3-UltimateUpscale"

    # [OBVPM]
    "https://github.com/chanon/comfyui-obvpm-timeline"
    "https://github.com/chanon/comfyui-obvpm"
    "https://github.com/LBH-123-AI/Comfyui_Minimax_h3_latent_Upscaler"
    "https://github.com/Larryvrh/ComfyUI-MiniMax-H3-Turbo"
    "https://github.com/xmarre/ComfyUI-Spectrum-MiniMax-H3"

    # [SEEDHUNTER]
    "https://github.com/pixaroma/ComfyUI-Pixaroma"
    "https://github.com/Kosinkadink/ComfyUI-VideoHelperSuite"
    #"https://github.com/yolain/ComfyUI-Easy-Use"
    "https://github.com/ethanfel/ComfyUI-H3-Prompt-IDE"
    "https://github.com/Luisacaotica/ComfyUI-MiniMaxH3Mod"
    "https://github.com/Adudeguyman/ComfyUI-Fantastic-MiniMaxH3-PromptBuilder"
    "https://github.com/igorls/comfyui-h3-editor"
    "https://github.com/matlowai/ComfyUI-MAINodes"
    "https://github.com/tazmannner/ComfyUI-H3-AnimeCadence"
    "https://github.com/ClownsharkBatwing/RES4LYF"
    "https://github.com/GACLove/ComfyUI-VFI"
    "https://github.com/Comfy-Org/Nvidia_RTX_Nodes_ComfyUI"
)

# Packs that break the workflows; deleted from custom_nodes if present
# (folder names, e.g. left over from an earlier run of this script)
CONFLICTING_NODES=(
    "ComfyUI-MiniMax-H3-Extend"
)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

pip_install_requirements() {
    local req="$1"
    if command -v uv >/dev/null 2>&1; then
        uv pip install -q -r "$req"
    else
        pip install -q -r "$req"
    fi
}

download_hf() {
    local subdir="$1" url="$2" outname="${3:-}"
    local dir="$COMFY/models/$subdir"
    local file="${outname:-${url##*/}}"; file="${file%%\?*}"
    mkdir -p "$dir"

    if [ -s "$dir/$file" ]; then
        echo "[skip] $subdir/$file already exists"
        return 0
    fi

    echo "[hf] downloading $subdir/$file"
    local auth=()
    [ -n "${HF_TOKEN:-}" ] && auth=(-H "Authorization: Bearer $HF_TOKEN")

    if curl -fsSL --retry 3 --retry-delay 5 "${auth[@]}" -o "$dir/$file.part" "$url"; then
        mv "$dir/$file.part" "$dir/$file"
        echo "[ok]   $subdir/$file"
    else
        rm -f "$dir/$file.part"
        echo "[FAIL] $subdir/$file ($url)"
        return 1
    fi
}

download_civitai_lora() {
    local name="$1" version_id="$2"
    local dir="$COMFY/models/loras"
    local marker="$STATE_DIR/civitai_${version_id}.done"
    mkdir -p "$dir"

    if [ -f "$marker" ]; then
        echo "[skip] LoRA '$name' ($version_id) already downloaded"
        return 0
    fi
    if [ -z "${CIVITAI_TOKEN:-}" ]; then
        echo "[FAIL] LoRA '$name': CIVITAI_TOKEN is not set"
        return 1
    fi

    echo "[civitai] downloading '$name' (version $version_id)"
    local tmp
    tmp="$(mktemp -d "$STATE_DIR/dl.XXXXXX")"

    # The real filename comes from the Content-Disposition header (-J)
    if (cd "$tmp" && curl -fsSL -J -O --retry 3 --retry-delay 5 \
            "https://${CIVITAI_HOST}/api/download/models/${version_id}?token=${CIVITAI_TOKEN}") \
        && [ -n "$(ls -A "$tmp")" ]; then
        mv "$tmp"/* "$dir"/
        touch "$marker"
        echo "[ok]   LoRA '$name'"
        rmdir "$tmp" 2>/dev/null || true
    else
        echo "[FAIL] LoRA '$name' (version $version_id)"
        rm -rf "$tmp"
        return 1
    fi
}

download_civitai_model() {
    local name="$1" version_id="$2" subdir="$3" pattern="$4"
    local dir="$COMFY/models/$subdir"
    local key; key="$(printf '%s' "$pattern" | tr -c 'A-Za-z0-9' '_')"
    local marker="$STATE_DIR/civitai_${version_id}_${subdir//\//_}_${key}.done"
    mkdir -p "$dir"

    if [ -f "$marker" ]; then
        echo "[skip] '$name' ($version_id) already downloaded"
        return 0
    fi
    if [ -z "${CIVITAI_TOKEN:-}" ]; then
        echo "[FAIL] '$name': CIVITAI_TOKEN is not set"
        return 1
    fi

    # Ask the API which files the version contains and pick the one we want
    local meta picked file url
    meta="$(curl -fsSL --retry 3 --retry-delay 5 \
        -H "Authorization: Bearer ${CIVITAI_TOKEN}" \
        "https://${CIVITAI_HOST}/api/v1/model-versions/${version_id}")" \
        || { echo "[FAIL] '$name': could not read version $version_id from the Civitai API"; return 1; }

    picked="$(printf '%s' "$meta" | python3 -c '
import sys, json, re
pat = re.compile(sys.argv[1], re.I)
files = json.load(sys.stdin).get("files", [])
def hay(f):
    meta = f.get("metadata") or {}
    return f.get("name", "") + " " + " ".join(str(v) for v in meta.values())
cands = [f for f in files if pat.search(hay(f))]
cands.sort(key=lambda f: not f.get("name", "").lower().endswith(".safetensors"))
if not cands:
    print("available files: " + ", ".join(f.get("name", "?") for f in files), file=sys.stderr)
    sys.exit(1)
f = cands[0]
print(f["name"] + "\t" + f["downloadUrl"])
' "$pattern")" || { echo "[FAIL] '$name': no file matching /$pattern/ in version $version_id"; return 1; }

    local tab=$'\t'
    file="${picked%%"$tab"*}"
    url="${picked#*"$tab"}"
    file="$(basename "$file")"
    # use the configured host, and add the token
    url="https://${CIVITAI_HOST}/${url#*://*/}"
    case "$url" in *\?*) url="${url}&token=${CIVITAI_TOKEN}" ;; *) url="${url}?token=${CIVITAI_TOKEN}" ;; esac

    if [ -s "$dir/$file" ]; then
        touch "$marker"
        echo "[skip] $subdir/$file already exists"
        return 0
    fi

    echo "[civitai] downloading '$name' -> $subdir/$file"
    if curl -fsSL --retry 3 --retry-delay 5 -o "$dir/$file.part" "$url"; then
        mv "$dir/$file.part" "$dir/$file"
        touch "$marker"
        echo "[ok]   $subdir/$file"
    else
        rm -f "$dir/$file.part"
        echo "[FAIL] '$name' ($subdir/$file)"
        return 1
    fi
}

install_node() {
    local repo="$1"
    local name; name="$(basename "$repo" .git)"
    local dir="$COMFY/custom_nodes/$name"

    if [ -d "$dir/.git" ]; then
        echo "[skip] node $name already installed"
    else
        echo "[git] cloning $name"
        git clone --depth 1 "$repo" "$dir" || { echo "[FAIL] node $name"; return 1; }
    fi

    if [ -f "$dir/requirements.txt" ]; then
        pip_install_requirements "$dir/requirements.txt" \
            || echo "[warn] requirements install for $name failed"
    fi
    echo "[ok]   node $name"
}

update_comfyui() {
    if [ "$COMFYUI_VERSION" = "skip" ]; then
        echo "[skip] ComfyUI update disabled (COMFYUI_VERSION=skip)"
        return 0
    fi

    cd "$COMFY" || return 1
    git fetch --tags --quiet origin || { echo "[warn] git fetch failed, keeping current ComfyUI"; return 1; }

    local target="$COMFYUI_VERSION"
    if [ "$target" = "latest" ]; then
        target="$(git tag --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -n1)"
    fi
    if [ -z "$target" ]; then
        echo "[warn] could not determine target ComfyUI version"
        return 1
    fi

    local current
    current="$(git describe --tags --exact-match 2>/dev/null || true)"
    if [ "$current" = "$target" ]; then
        echo "[skip] ComfyUI already at $target"
        return 0
    fi

    echo "[comfyui] updating ${current:-unknown version} -> $target"
    if ! git checkout -q "$target"; then
        echo "[FAIL] git checkout $target"
        return 1
    fi

    pip_install_requirements requirements.txt || echo "[warn] ComfyUI requirements install failed"
    echo "[ok]   ComfyUI now at $(git describe --tags 2>/dev/null || echo "$target")"
}

# Start a background job, but never more than MAX_PARALLEL at once.
# A failing job writes a line to FAIL_FILE.
# NOTE: jobs are tracked by explicit PID. A bare "wait" would never return
# here, because the log redirection above (exec > >(tee ...)) keeps a child
# process alive until the script exits.
JOB_PIDS=()
alive_jobs() {
    local n=0 p
    for p in "${JOB_PIDS[@]}"; do
        kill -0 "$p" 2>/dev/null && n=$((n + 1))
    done
    echo "$n"
}
run_job() {
    while [ "$(alive_jobs)" -ge "$MAX_PARALLEL" ]; do
        sleep 1
    done
    ( "$@" || echo "failed: $*" >> "$FAIL_FILE" ) &
    JOB_PIDS+=($!)
}

# Prints the size of all running downloads every PROGRESS_INTERVAL seconds
progress_monitor() {
    while true; do
        sleep "$PROGRESS_INTERVAL"
        local lines
        lines="$(find "$COMFY/models" "$STATE_DIR" -type f \
                \( -name '*.part' -o -path "$STATE_DIR/dl.*/*" \) \
                -printf '%s\t%f\n' 2>/dev/null \
            | awk -F'\t' '{ printf "           %-75s %6.2f GB\n", $2, $1/1073741824 }')"
        if [ -n "$lines" ]; then
            echo "[progress] $(date +%H:%M:%S) active downloads:"
            echo "$lines"
        else
            echo "[progress] $(date +%H:%M:%S) no active downloads (waiting for node installs or remaining jobs)"
        fi
    done
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

if [ ! -d "$COMFY" ]; then
    echo "ERROR: $COMFY not found - check the ComfyUI path of this template"
    exit 1
fi

echo "Free disk space on /workspace:"
df -h /workspace | tail -n 1

# 1) ComfyUI core first (the custom nodes need a recent core)
update_comfyui || echo "[warn] ComfyUI update did not complete - H3 nodes may be missing"

for bad in "${CONFLICTING_NODES[@]}"; do
    for d in "$COMFY/custom_nodes/$bad" "$COMFY/custom_nodes/.disabled/$bad"; do
        if [ -e "$d" ]; then
            echo "[remove] conflicting pack $d"
            rm -rf "$d"
        fi
    done
done

# 2) Start all downloads in the background ...
progress_monitor &
MONITOR_PID=$!
for entry in "${HF_FILES[@]}"; do
    IFS='|' read -r subdir url outname <<< "$entry"
    run_job download_hf "$subdir" "$url" "$outname"
done
for entry in "${CIVITAI_LORAS[@]}"; do
    run_job download_civitai_lora "${entry%%|*}" "${entry#*|}"
done
for entry in "${CIVITAI_MODELS[@]}"; do
    IFS='|' read -r mname mversion msubdir mpattern <<< "$entry"
    run_job download_civitai_model "$mname" "$mversion" "$msubdir" "$mpattern"
done

# 3) ... and install the custom nodes meanwhile (one after another)
for repo in "${CUSTOM_NODES[@]}"; do
    install_node "$repo" || echo "failed: node $repo" >> "$FAIL_FILE"
done

echo "[progress] node installs finished, waiting for the remaining downloads ..."
for pid in "${JOB_PIDS[@]}"; do
    wait "$pid" 2>/dev/null || true
done
kill "$MONITOR_PID" 2>/dev/null || true
wait "$MONITOR_PID" 2>/dev/null || true

failed="$(wc -l < "$FAIL_FILE")"
if [ "$failed" -gt 0 ]; then
    echo "--- failed items:"
    cat "$FAIL_FILE"
fi
rm -f "$FAIL_FILE"

echo "=== Provisioning (H3 Video) finished: $(date) - failed items: $failed ==="
exit 0
